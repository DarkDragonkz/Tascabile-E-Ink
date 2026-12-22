--[[--
Aggiornamenti del plugin da **GitHub Releases** (regola del proprietario, 29/11/2026).

- Solo l'ultima release pubblicata (non bozze né pre-release) del repository
  `Updater.REPO`, mai l'ultimo commit di un ramo.
- Lo ZIP si installa solo se il suo SHA-256 coincide con il file `.sha256`
  pubblicato nella stessa release, se contiene la cartella del plugin con i file
  essenziali e se la versione scritta dentro coincide con il tag.
- Controllo automatico all'apertura di Tascabile al massimo una volta al giorno,
  solo con la rete già attiva e disattivabile; l'installazione chiede sempre
  conferma. L'unica richiesta è a GitHub e non contiene dati dell'utente.
- Installazione: estrazione in `<plugin>.update`, scambio delle cartelle con
  ripristino della vecchia se qualcosa va storto, poi riavvio di KOReader.
]]

local fs = require("tascabile/util/fs")
local json = require("tascabile/util/json")
local sha256 = require("tascabile/util/sha256")
local zip = require("tascabile/downloads/zip")

local Updater = {}

Updater.REPO = "DarkDragonkz/Tascabile-E-Ink"
Updater.API = "https://api.github.com/repos/" .. Updater.REPO .. "/releases/latest"
-- release assets redirect from github.com to GitHub's download hosts
Updater.HOSTS = { "api.github.com", "github.com", "objects.githubusercontent.com", "release-assets.githubusercontent.com" }
Updater.MAX_ZIP = 20 * 1024 * 1024
Updater.CHECK_INTERVAL = 24 * 3600
local PREFIX = "tascabile.koplugin/"
local REQUIRED = { "main.lua", "_meta.lua", "tascabile/core/context.lua" }

local function fail(message) return { kind = "update", message = message } end

--- "v1.2.3", "1.2.3" o "1.2.3-alpha.1" → { 1, 2, 3, pre = "alpha.1" | nil }, oppure nil.
function Updater.parse_version(text)
    local a, b, c, pre = tostring(text or ""):match("^v?(%d+)%.(%d+)%.(%d+)(.*)$")
    if not a then return nil end
    if pre ~= "" then
        pre = pre:match("^%-([%w%.]+)$")
        if not pre then return nil end
    else
        pre = nil
    end
    return { tonumber(a), tonumber(b), tonumber(c), pre = pre }
end

--- Confronto delle etichette di prova: "alpha.2" < "alpha.10" < "beta.1".
local function pre_less(x, y)
    local xs, ys = {}, {}
    for part in x:gmatch("[^%.]+") do xs[#xs + 1] = part end
    for part in y:gmatch("[^%.]+") do ys[#ys + 1] = part end
    for i = 1, math.max(#xs, #ys) do
        local p, q = xs[i], ys[i]
        if p == nil then return true end
        if q == nil then return false end
        if p ~= q then
            local np, nq = tonumber(p), tonumber(q)
            if np and nq then return np < nq end
            return p < q
        end
    end
    return false
end

--- `a` è più recente di `b`?
function Updater.newer(a, b)
    local va, vb = Updater.parse_version(a), Updater.parse_version(b)
    if not va or not vb then return false end
    for i = 1, 3 do
        if va[i] ~= vb[i] then return va[i] > vb[i] end
    end
    -- stessi numeri: la versione finale viene dopo quelle di prova (0.12.0 > 0.12.0-alpha.1)
    if va.pre == vb.pre then return false end
    if not va.pre then return true end
    if not vb.pre then return false end
    return pre_less(vb.pre, va.pre)
end

--- Dati utili della risposta di `releases/latest`, oppure nil, errore.
function Updater.parse_release(text)
    local data = json.decode(text or "")
    if type(data) ~= "table" or type(data.tag_name) ~= "string" then return nil, fail("Risposta di GitHub non valida.") end
    if data.draft == true or data.prerelease == true then return nil, fail("Nessuna versione stabile pubblicata.") end
    local tag = data.tag_name
    if not Updater.parse_version(tag) or not tag:match("^v") then return nil, fail("Versione della release non valida: " .. tag) end
    local version = tag:sub(2)
    local zip_name = "tascabile-e-ink-" .. tag .. ".zip"
    local base = "https://github.com/" .. Updater.REPO .. "/releases/download/" .. tag .. "/"
    local rel = { tag = tag, version = version, zip_name = zip_name }
    for _, asset in ipairs(type(data.assets) == "table" and data.assets or {}) do
        if type(asset) == "table" and asset.browser_download_url == base .. tostring(asset.name) then
            if asset.name == zip_name then
                rel.zip_url = asset.browser_download_url
                rel.size = tonumber(asset.size)
            elseif asset.name == zip_name .. ".sha256" then
                rel.sha_url = asset.browser_download_url
            end
        end
    end
    if not rel.zip_url or not rel.sha_url then return nil, fail("La release " .. tag .. " non contiene lo ZIP e il file .sha256.") end
    if rel.size and rel.size > Updater.MAX_ZIP then return nil, fail("Il pacchetto della release è troppo grande.") end
    rel.notes = type(data.body) == "string" and data.body or ""
    return rel
end

--- Ultima release: { available = bool, release } oppure nil, errore.
function Updater.check(http, current)
    local text, err = http:get_text(Updater.API, {
        allowed_hosts = Updater.HOSTS,
        headers = { Accept = "application/vnd.github+json", ["X-GitHub-Api-Version"] = "2022-11-28" },
        max_bytes = 1024 * 1024,
        retries = 0,
        verified = true,
    })
    if not text then
        if err and err.kind == "not_found" then return nil, fail("Nessuna versione pubblicata su GitHub.") end
        local tls = require("tascabile/network/http").tls_problem(err)
        if tls == "ca_missing" then return nil, fail("Certificati di sistema non trovati: impossibile verificare GitHub.") end
        if tls == "invalid" then return nil, fail("Certificato di GitHub non valido: controllo annullato.") end
        return nil, fail("GitHub non raggiungibile: " .. tostring(err and err.message or err and err.kind or "errore di rete"))
    end
    local rel, perr = Updater.parse_release(text)
    if not rel then return nil, perr end
    return { available = Updater.newer(rel.version, current), release = rel }
end

--- Scarica lo ZIP della release in `dir` e ne verifica lo SHA-256.
-- @return percorso dello ZIP oppure nil, errore
function Updater.download(http, rel, dir)
    local text, err = http:get_text(rel.sha_url, { allowed_hosts = Updater.HOSTS, headers = { Accept = "*/*" }, max_bytes = 4096,
        verified = true })
    if not text then return nil, fail("Impossibile scaricare il file .sha256: " .. tostring(err and err.kind)) end
    local expected, name = text:match("^%s*(%x+)%s+%*?(%S+)")
    if not expected or #expected ~= 64 or name ~= rel.zip_name then return nil, fail("File .sha256 della release non valido.") end
    local created, dir_err = fs.mkdirp(dir)
    if not created then return nil, fail("Impossibile creare la cartella di aggiornamento: " .. tostring(dir_err)) end
    local path = dir .. "/" .. rel.zip_name
    local resp, derr = http:request(rel.zip_url, {
        allowed_hosts = Updater.HOSTS,
        headers = { Accept = "application/octet-stream" },
        sink_path = path,
        max_bytes = Updater.MAX_ZIP,
        verified = true,
    })
    if not resp then
        os.remove(path)
        return nil, fail("Download non riuscito: " .. tostring(derr and derr.kind))
    end
    local actual = sha256.file(path)
    if actual ~= expected:lower() then
        os.remove(path)
        return nil, fail("Lo SHA-256 del pacchetto non corrisponde a quello della release: aggiornamento scartato.")
    end
    return path
end

local function safe_relative(rel)
    return rel ~= "" and not rel:find("..", 1, true) and not rel:find("\\", 1, true)
        and rel:sub(1, 1) ~= "/" and not rel:find("[%c]")
end

--- Installa lo ZIP verificato al posto della cartella `plugin_dir`.
-- @return true oppure nil, errore (incluso il percorso della copia se il ripristino fallisce)
function Updater.install(zip_path, plugin_dir, version)
    local parent = plugin_dir:match("^(.*)/[^/]+$")
    if not parent then return nil, fail("Cartella del plugin sconosciuta.") end
    local entries, err = zip.list(zip_path)
    if not entries then return nil, fail("Pacchetto non valido: " .. tostring(err)) end
    local files, seen = {}, {}
    for _, e in ipairs(entries) do
        if e.name:sub(1, #PREFIX) ~= PREFIX then return nil, fail("Pacchetto non valido: file fuori dalla cartella del plugin.") end
        local rel = e.name:sub(#PREFIX + 1)
        if rel ~= "" and rel:sub(-1) ~= "/" then
            if not safe_relative(rel) then return nil, fail("Pacchetto non valido: percorso non sicuro.") end
            files[#files + 1] = { entry = e, rel = rel }
            seen[rel] = e
        end
    end
    for _, rel in ipairs(REQUIRED) do
        if not seen[rel] then return nil, fail("Pacchetto incompleto: manca " .. rel .. ".") end
    end
    local context_src = zip.read(zip_path, seen["tascabile/core/context.lua"])
    local inside = context_src and context_src:match('Context%.VERSION = "([^"]+)"')
    if inside ~= version then return nil, fail("La versione nel pacchetto non coincide con la release.") end

    local staging, old = plugin_dir .. ".update", plugin_dir .. ".old"
    if fs.exists(old) then
        return nil, fail("Aggiornamento precedente da verificare. La copia precedente è in " .. old
            .. ". Se manca la cartella del plugin, ripristinala rinominando questa copia a KOReader chiuso.")
    end
    if fs.exists(staging) then
        local removed, remove_err = fs.remove_tree(staging, parent)
        if not removed then return nil, fail("Impossibile pulire la cartella di aggiornamento: " .. tostring(remove_err)) end
    end
    for _, item in ipairs(files) do
        local data, rerr = zip.read(zip_path, item.entry)
        local target = staging .. "/" .. item.rel
        local ok, werr
        if data then
            ok, werr = fs.mkdirp(target:match("^(.*)/[^/]+$"))
            if ok then ok, werr = fs.write_atomic(target, data) end
        end
        if not ok then
            fs.remove_tree(staging, parent)
            return nil, fail("Estrazione non riuscita: " .. tostring(rerr or werr or item.rel))
        end
    end
    local ok, rerr = os.rename(plugin_dir, old)
    if not ok then
        fs.remove_tree(staging, parent)
        return nil, fail("Impossibile sostituire la cartella del plugin: " .. tostring(rerr))
    end
    ok, rerr = os.rename(staging, plugin_dir)
    if not ok then
        local restored = os.rename(old, plugin_dir)
        fs.remove_tree(staging, parent)
        if not restored then
            return nil, fail("Impossibile ripristinare la cartella del plugin. A KOReader chiuso, rinomina "
                .. old .. " in " .. plugin_dir .. ".")
        end
        return nil, fail("Impossibile sostituire la cartella del plugin: " .. tostring(rerr))
    end
    fs.remove_tree(old, parent)
    return true
end

--- All'avvio, con il plugin caricato da `plugin_dir`: un aggiornamento interrotto
-- dopo il cambio di cartella (KOReader spento mentre cancellava la copia vecchia)
-- lascia `.old`, che bloccherebbe il prossimo aggiornamento; un'estrazione
-- interrotta lascia `.update`. Il plugin che gira è completo: si tolgono entrambe.
-- Non copre il caso opposto (resta solo `.old`): senza la cartella del plugin
-- KOReader non carica Tascabile, e nessun suo codice può partire.
-- @return numero di cartelle rimosse
function Updater.cleanup(plugin_dir)
    if type(plugin_dir) ~= "string" or not fs.is_file(plugin_dir .. "/main.lua") then return 0 end
    local parent = plugin_dir:match("^(.*)/[^/]+$")
    if not parent then return 0 end
    local removed = 0
    for _, leftover in ipairs({ plugin_dir .. ".old", plugin_dir .. ".update" }) do
        if fs.is_dir(leftover) and fs.remove_tree(leftover, parent) then removed = removed + 1 end
    end
    return removed
end

-- ------------------------------------------------------------- interfaccia --

--- Novità leggibili sull'e-reader: la prima sezione del CHANGELOG (le note della
-- release sono il file intero) senza markdown, un punto per riga.
function Updater.excerpt(notes)
    local body = (notes or ""):gsub("\r", "")
    -- a section heading starts its line («## [x]»); the same text inside a point is not one
    local lined = "\n" .. body
    body = lined:match("\n##%s*%[[^\n]*\n(.-)\n##%s*%[") or lined:match("\n##%s*%[[^\n]*\n(.*)$") or body
    local items = {}
    -- the test instructions for the Kindle are not news: left out of the dialog
    local skipping, last_kept = false, false
    for line in (body .. "\n"):gmatch("([^\n]*)\n") do
        if line:match("^%s*#") then
            skipping = line:lower():find("da provare", 1, true) ~= nil
            last_kept = false
        elseif skipping then
            last_kept = false
        elseif line:match("^%s*[-*]%s") then
            items[#items + 1] = (line:gsub("^%s*[-*]%s+", ""))
            last_kept = true
        elseif line:match("%S") and last_kept then
            items[#items] = items[#items] .. " " .. (line:gsub("^%s+", ""))
        end
    end
    local text = table.concat(items, "\n• ")
    text = (#items > 0 and "• " or "") .. text
    text = text:gsub("%*%*", ""):gsub("`", ""):gsub("%*", "")
    if #text > 500 then
        text = (text:sub(1, 500):match("^(.*)%s") or text:sub(1, 500)) .. " …"
    end
    return text
end

--- Riavvia KOReader dopo l'aggiornamento. 0.46.0 (come LibriMela 4.15.0): dove il
-- dispositivo sa riavviarsi si manda l'evento «Restart» (DeviceListener:onRestart →
-- menu:exitOrRestart), che chiude il libro aperto salvandone posizione e statistiche;
-- il riavvio nudo resta come ripiego dopo 3 s se nessuno gestisce l'evento. Altrimenti
-- il percorso di prima (UIManager:restartKOReader, poi quit).
Updater.RESTART_FALLBACK = 3 -- seconds

function Updater.restart()
    local UIManager = require("ui/uimanager")
    local function bare()
        if type(UIManager.restartKOReader) == "function" then
            UIManager:restartKOReader()
        elseif type(UIManager.quit) == "function" then
            UIManager:quit()
        end
    end
    local ok_dev, Device = pcall(require, "device")
    local can = ok_dev and Device and type(Device.canRestart) == "function" and Device:canRestart()
    if can and type(UIManager.broadcastEvent) == "function" then
        local Event = require("ui/event")
        UIManager:broadcastEvent(Event:new("Restart"))
        UIManager:scheduleIn(Updater.RESTART_FALLBACK, bare)
        return
    end
    bare()
end

--- A32: avanzamento dell'installazione in corso, letto dalla dimensione del file
-- che il sottoprocesso sta scrivendo: { version, done, total (byte, o nil),
-- phase = "download" | "verify" } oppure nil.
function Updater.progress()
    local job = Updater.busy and Updater.job
    if not job then return nil end
    local done = fs.size(job.path) or 0
    local phase = (job.total and done >= job.total) and "verify" or "download"
    return { version = job.version, done = done, total = job.total, phase = phase }
end

--- «1,2 MB», «850 kB».
function Updater.format_size(bytes)
    bytes = tonumber(bytes) or 0
    if bytes < 1000 * 1000 then return string.format("%d kB", math.floor(bytes / 1000 + 0.5)) end
    return (string.format("%.1f MB", bytes / (1000 * 1000)):gsub("%.", ","))
end

--- 0.46.1 (revisione 0.46.0, problema 1): every module of `plugin_dir/tascabile` is
-- loaded before the folder is swapped, as LibriMela does (main.lua installUpdate): the
-- closing code that runs before «Riavvia» restarts (ReaderUI:onClose, FileManager:onClose,
-- Tascabile's handlers) then never `require`s a file of the new version. Returns the
-- module names and true when a folder could not be listed (a partial list would mix two
-- versions: the install stops). `lfs` is fs.lfs, passed for the tests.
function Updater.module_names(plugin_dir, lfs)
    lfs = lfs or fs.lfs
    local out, incomplete = {}, false
    local root = plugin_dir .. "/tascabile"
    -- the names in `dir`, or nil when it cannot be listed (without lfs, in the tests: fs.list)
    local function names_in(dir)
        if not lfs then return fs.is_dir(dir) and fs.list(dir) or nil end
        local ok, iter, obj = pcall(lfs.dir, dir)
        if not ok or not iter then return nil end
        local list = {}
        for name in iter, obj do
            if name ~= "." and name ~= ".." then list[#list + 1] = name end
        end
        return list
    end
    local function is_dir(p)
        if lfs then return lfs.attributes(p, "mode") == "directory" end
        return fs.is_dir(p)
    end
    local function walk(dir, prefix)
        local list = names_in(dir)
        if not list then
            incomplete = true
            return
        end
        for _, name in ipairs(list) do
            local p = dir .. "/" .. name
            -- 0.46.2: hidden names (macOS «._x.lua») are not modules
            local hidden = name:sub(1, 1) == "."
            if not hidden and is_dir(p) then walk(p, prefix .. name .. "/")
            elseif not hidden and name:match("%.lua$") then
                out[#out + 1] = "tascabile/" .. prefix .. (name:gsub("%.lua$", ""))
            end
        end
    end
    walk(root, "")
    table.sort(out)
    return out, incomplete
end

--- Loads the modules listed by module_names; false when the list is empty or partial,
-- or (0.46.2, revisione 0.46.1 problema 3) when a module does not load: a damaged file
-- would otherwise come from the new version at the restart, mixed with the old ones.
-- Second result: the names that did not load (written to the log).
function Updater.preload(plugin_dir, lfs)
    local names, incomplete = Updater.module_names(plugin_dir, lfs)
    if #names == 0 or incomplete then return false, {} end
    local failed = {}
    for _, m in ipairs(names) do
        local ok, err = pcall(require, m)
        if not ok then
            failed[#failed + 1] = m
            require("tascabile/util/log").warn("modulo non caricato prima dell'aggiornamento:", m, tostring(err))
        end
    end
    return #failed == 0, failed
end

function Updater.install_flow(app, rel)
    if app.closed then return end
    local ctx = app.ctx
    if not ctx.plugin_dir then return app:alert("Cartella del plugin sconosciuta: aggiorna copiando lo ZIP a mano.") end
    if Updater.busy then return end
    if Updater.installed then return app:alert("Aggiornamento installato: riavvia KOReader.") end
    -- T-8: nobody waits for a chapter prepared on its own
    if ctx.queue.drop_prefetch then ctx.queue:drop_prefetch() end
    if ctx.queue.current then return app:alert("Attendi la fine del download in corso prima di installare l'aggiornamento.") end
    -- 0.46.1: this session keeps running the version it started with until the restart
    if not Updater.preload(ctx.plugin_dir) then
        return app:alert("Tascabile non riesce a leggere i propri file: riavvia KOReader e riprova.",
            "Aggiornamento non installato")
    end
    Updater.busy = true
    ctx.update_installing = true
    app:notice("Scarico e verifico Tascabile " .. rel.version .. "…", 3)
    local dir = ctx.data_dir .. "/update"
    Updater.job = { path = dir .. "/" .. tostring(rel.zip_name), total = rel.size, version = rel.version }
    -- A32: the Aggiornamenti page shows how far the download is, while it is open
    local ok_ui, UIManager = pcall(require, "ui/uimanager")
    local function refresh_page()
        local screen = not app.closed and app.current and app:current()
        if screen and screen.category == "aggiornamenti" then app:refresh_if_current(screen) end
    end
    local function tick()
        if not Updater.busy or app.closed then return end
        refresh_page()
        UIManager:scheduleIn(2, tick)
    end
    if ok_ui and UIManager.scheduleIn then UIManager:scheduleIn(2, tick) end
    require("tascabile/network/async").run(function()
        local path, err = Updater.download(ctx.http, rel, dir)
        if not path then return nil, err end
        local ok, ierr = Updater.install(path, ctx.plugin_dir, rel.version)
        os.remove(path)
        if not ok then return nil, ierr end
        return rel.version
    end, function(version, err)
        Updater.busy = false
        Updater.job = nil
        refresh_page()
        if not version then
            if fs.is_dir(ctx.plugin_dir) then
                ctx.update_installing = nil
                ctx.queue:start()
            end
            return app:alert(tostring(err and err.message or err), "Aggiornamento non riuscito")
        end
        -- La coda riparte con i moduli della nuova installazione dopo il riavvio.
        Updater.installed = version
        app:confirm("Tascabile aggiornato alla versione " .. version
            .. " (SHA-256 verificato).\n\nRiavvia KOReader per usarla e riprendere i download.", "Riavvia", function() Updater.restart() end,
            { title = "Aggiornamento installato" })
    end)
end

function Updater.offer(app, rel)
    -- a release rebuilt from the saved status (S-09) carries the excerpt already made
    local notes = rel.excerpt or Updater.excerpt(rel.notes)
    app:confirm("È disponibile Tascabile E-Ink " .. rel.version .. " (installata: " .. app.ctx.VERSION .. ")."
        .. (notes ~= "" and ("\n\n" .. notes) or "")
        .. "\n\nScaricarla da GitHub e installarla?", "Installa", function()
        Updater.install_flow(app, rel)
    end, { title = "Aggiornamento disponibile" })
end

--- Ricorda l'esito dell'ultimo controllo (per il centro aggiornamenti di LibriMela):
-- { checked, latest, error } nelle impostazioni, sopravvive al riavvio.
function Updater.remember(settings, result, err, now)
    now = now or os.time()
    settings:set("update_last_check", now)
    if result and result.release then
        -- S-09: the excerpt of the notes too, to offer the install without a second check
        local notes = Updater.excerpt(result.release.notes)
        settings:set("update_status", { checked = now, latest = result.release.version,
            notes = notes ~= "" and notes or nil })
    elseif err then
        local prev = settings:get("update_status")
        settings:set("update_status", { checked = now, latest = type(prev) == "table" and prev.latest or nil,
            error = tostring(type(err) == "table" and err.message or err) })
    end
end

--- Stato per la riga «Tascabile» di LibriMela › Altro › Aggiornamenti (UI API 1.4,
-- `librimelaUpdateStatus`): { installed, latest, state, checked, error, note }.
-- Solo dati locali: nessuna richiesta di rete.
function Updater.status(ctx, offline)
    local installed = ctx.VERSION
    local saved = ctx.settings:get("update_status")
    saved = type(saved) == "table" and saved or {}
    -- before 0.16 only the date of the last check was saved: shown, outcome unknown
    local out = { installed = installed, latest = saved.latest,
        checked = tonumber(saved.checked) or tonumber(ctx.settings:get("update_last_check")) }
    if Updater.installed then
        -- 0.44.4: «restart» (LibriMela 4.14.7+ offers «Riavvia», not «Aggiorna» again; an
        -- older LibriMela shows the note and «Controlla», which says «riavvia KOReader»)
        out.latest, out.state = Updater.installed, "restart"
        out.note = "Installata la " .. Updater.installed .. ": riavvia KOReader"
    elseif saved.error then
        out.state, out.error = "error", saved.error
    elseif saved.latest then
        out.state = Updater.newer(saved.latest, installed) and "available" or "current"
    elseif offline then
        out.state = "offline"
    else
        out.state = "unknown"
    end
    if out.state == "error" and offline then out.state = "offline" end
    return out
end

--- S-09: la release trovata dall'ultimo controllo (riga «Aggiorna» di LibriMela),
-- ricostruita senza rete: le URL di una release sono fisse (come in `parse_release`) e lo
-- SHA-256 si verifica al download come sempre. nil se l'ultimo controllo è fallito, se la
-- versione salvata non è valida o non è più nuova di quella installata.
function Updater.saved_release(ctx)
    local saved = ctx.settings:get("update_status")
    if type(saved) ~= "table" or saved.error or type(saved.latest) ~= "string" then return nil end
    local version = saved.latest
    -- `newer` is false for a version that does not parse: no URL from a bad value
    if not Updater.newer(version, ctx.VERSION) then return nil end
    local tag = "v" .. version
    local zip_name = "tascabile-e-ink-" .. tag .. ".zip"
    local base = "https://github.com/" .. Updater.REPO .. "/releases/download/" .. tag .. "/"
    return { tag = tag, version = version, zip_name = zip_name, zip_url = base .. zip_name,
        sha_url = base .. zip_name .. ".sha256", excerpt = type(saved.notes) == "string" and saved.notes or "" }
end

--- Controllo richiesto dall'utente (Altro → Aggiornamenti).
--- `done` (facoltativo): chiamata a controllo finito, dopo aver salvato l'esito
-- (LibriMela 4.10 ridisegna subito la riga di Tascabile).
function Updater.check_now(app, done)
    local ctx = app.ctx
    if Updater.installed then return app:alert("Aggiornamento installato: riavvia KOReader.") end
    -- S-09: LibriMela's row already says «Aggiorna» (done given): the install is offered at
    -- once, without a second check (its confirmation stays)
    local known = done and Updater.saved_release(ctx)
    if known then
        pcall(done)
        return Updater.offer(app, known)
    end
    app:notice("Controllo degli aggiornamenti…", 2)
    require("tascabile/network/async").run(function()
        return Updater.check(ctx.http, ctx.VERSION)
    end, function(result, err)
        Updater.remember(ctx.settings, result, err)
        ctx.settings:save()
        if done then pcall(done) end
        if app.closed then return end
        if not result then return app:alert(tostring(err and err.message or err), "Controllo non riuscito") end
        if result.available then return Updater.offer(app, result.release) end
        -- S-09: from LibriMela (done) its row already says it is the latest: no alert to close
        if not done then app:alert("Hai già l'ultima versione (" .. ctx.VERSION .. ").") end
    end)
end

--- Il controllo automatico è acceso? S-05 (0.43.3): dentro LibriMela, che ha gli
-- aggiornamenti in Altro › Aggiornamenti, decide il suo interruttore (UI API MINOR 10, LibriMela 4.11.1);
-- altrimenti quello di Tascabile, come prima.
function Updater.auto_enabled(settings)
    local ok, LM = pcall(require, "tascabile/ui/librimela")
    local host
    if ok and type(LM) == "table" and LM.auto_update_check then host = LM.auto_update_check() end
    if host ~= nil then return host end
    return settings:get("update_check") ~= false
end

--- Controllo automatico all'apertura: una volta al giorno, solo con la rete attiva,
-- in silenzio se non c'è niente di nuovo o se GitHub non risponde.
function Updater.auto_check(app)
    local ctx = app.ctx
    local s = ctx.settings
    if not Updater.auto_enabled(s) or Updater.installed or Updater.checking then return end
    local last = tonumber(s:get("update_last_check")) or 0
    local now = os.time()
    if now >= last and now - last < Updater.CHECK_INTERVAL then return end
    local ok_nm, NetworkMgr = pcall(require, "ui/network/manager")
    if not ok_nm or type(NetworkMgr.isConnected) ~= "function" or not NetworkMgr:isConnected() then return end
    Updater.checking = true
    require("tascabile/network/async").run(function()
        return Updater.check(ctx.http, ctx.VERSION)
    end, function(result, err)
        Updater.checking = false
        Updater.remember(s, result, err, now)
        s:save()
        if not app.closed and result and result.available then Updater.offer(app, result.release) end
    end)
end

return Updater
