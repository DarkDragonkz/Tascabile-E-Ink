-- Updates from GitHub Releases: SHA-256, release parsing, download with the .sha256
-- check, installation with folder swap and rollback. Fake network, temp folders.
local T = require("t")
local Http = require("tascabile/network/http")
local Updater = require("tascabile/core/updater")
local fs = require("tascabile/util/fs")
local json = require("tascabile/util/json")
local sha256 = require("tascabile/util/sha256")
local zip = require("tascabile/downloads/zip")

local TAG = "v9.1.0"
local NAME = "tascabile-e-ink-" .. TAG .. ".zip"
local BASE = "https://github.com/" .. Updater.REPO .. "/releases/download/" .. TAG .. "/"

T.test("sha256: vettori FIPS 180-4", function()
    T.eq(sha256.hex(""), "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    T.eq(sha256.hex("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    T.eq(sha256.hex("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"),
        "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")
    local bytes = {}
    for i = 0, 255 do bytes[#bytes + 1] = string.char(i) end
    T.eq(sha256.hex(string.rep(table.concat(bytes), 5)), "d414b085826eb06778483ba35564dc849e643359f69ed9747878ba6e54985bed")
end)

T.test("aggiornamenti: versioni e risposta di releases/latest", function()
    T.eq(Updater.newer("0.7.0", "0.6.0"), true)
    T.eq(Updater.newer("v0.10.0", "0.9.9"), true)
    T.eq(Updater.newer("0.6.0", "0.6.0"), false)
    T.eq(Updater.newer("0.5.9", "0.6.0"), false)
    T.eq(Updater.newer("1.0", "0.6.0"), false, "formato non valido")
    T.eq(Updater.newer("0.12.0", "0.12.0-alpha.1"), true, "la finale dopo la prova")
    T.eq(Updater.newer("0.12.0-alpha.1", "0.12.0"), false)
    T.eq(Updater.newer("0.11.1", "0.12.0-alpha.1"), false, "una stabile più vecchia non è proposta")
    T.eq(Updater.newer("0.12.0-alpha.10", "0.12.0-alpha.2"), true)
    T.eq(Updater.newer("0.12.0-beta.1", "0.12.0-alpha.3"), true)
    T.eq(Updater.newer("0.12.0-alpha.1", "0.12.0-alpha.1"), false)
    T.eq(Updater.parse_version("0.12.0-"), nil, "etichetta vuota")
    T.eq(Updater.parse_version("0.12.0x"), nil)
    local function release(extra)
        local r = { tag_name = TAG, draft = false, prerelease = false, body = "## [9.1.0]\n- novità\n\n## [9.0.0]\n- vecchio",
            assets = { { name = NAME, browser_download_url = BASE .. NAME, size = 1000 },
                       { name = NAME .. ".sha256", browser_download_url = BASE .. NAME .. ".sha256", size = 90 } } }
        for k, v in pairs(extra or {}) do r[k] = v end
        return json.encode(r)
    end
    local rel = assert(Updater.parse_release(release()))
    T.eq(rel.version, "9.1.0")
    T.eq(rel.zip_url, BASE .. NAME)
    T.eq(rel.sha_url, BASE .. NAME .. ".sha256")
    T.eq(Updater.parse_release(release({ prerelease = true })), nil)
    T.eq(Updater.parse_release(release({ draft = true })), nil)
    T.eq(Updater.parse_release(release({ tag_name = "latest" })), nil)
    -- assets served from anywhere else than this repository's release are ignored
    local _, err = Updater.parse_release(release({ assets = { { name = NAME, browser_download_url = "https://evil.example.test/" .. NAME } } }))
    T.contains(err.message, ".sha256")
end)

local function package(dir, version, extra)
    local path = dir .. "/" .. NAME
    local entries = {
        { name = "tascabile.koplugin/main.lua", data = "-- main " .. version },
        { name = "tascabile.koplugin/_meta.lua", data = "return {}" },
        { name = "tascabile.koplugin/tascabile/core/context.lua", data = 'Context.VERSION = "' .. version .. '"\n' },
        { name = "tascabile.koplugin/icons/new.svg", data = "<svg/>" },
    }
    for _, e in ipairs(extra or {}) do entries[#entries + 1] = e end
    assert(zip.write(path, entries))
    return path
end

local function plugin(dir)
    local p = dir .. "/plugins/tascabile.koplugin"
    fs.mkdirp(p .. "/tascabile/core")
    fs.write_atomic(p .. "/tascabile/core/context.lua", "-- context old")
    fs.write_atomic(p .. "/main.lua", "-- main old")
    fs.write_atomic(p .. "/old-only.lua", "x")
    return p
end

T.test("aggiornamenti: download con SHA-256 verificato (redirect di GitHub)", function()
    local dir = T.tmpdir("upd-dl")
    local zpath = package(dir, "9.1.0")
    local data = fs.read(zpath)
    local good = sha256.hex(data) .. "  " .. NAME .. "\n"
    local sha_text = good
    local cdn = "https://release-assets.githubusercontent.com/github-production-release-asset/1/zip"
    local transport = T.fake_transport({
        [Updater.API] = json.encode({ tag_name = TAG, assets = {
            { name = NAME, browser_download_url = BASE .. NAME, size = #data },
            { name = NAME .. ".sha256", browser_download_url = BASE .. NAME .. ".sha256" } }, body = "" }),
        [BASE .. NAME .. ".sha256"] = function() return { status = 200, body = sha_text } end,
        [BASE .. NAME] = { status = 302, headers = { location = cdn } },
        [cdn] = { status = 200, body = data },
    })
    local http = Http.new({ transport = transport, sleep = function() end, retries = 0 })
    local result = assert(Updater.check(http, "0.6.0"))
    T.eq(result.available, true)
    T.eq(assert(Updater.check(http, "9.1.0")).available, false)
    local out = dir .. "/out"
    local path, err = Updater.download(http, result.release, out)
    T.ok(path, err and err.message)
    T.eq(fs.read(path), data)
    -- a different hash: the package is thrown away
    sha_text = string.rep("0", 64) .. "  " .. NAME .. "\n"
    os.remove(path)
    local bad, berr = Updater.download(http, result.release, out)
    T.eq(bad, nil)
    T.contains(berr.message, "SHA-256")
    T.eq(fs.is_file(out .. "/" .. NAME), false)
    -- a .sha256 written for another file is refused before downloading
    sha_text = sha256.hex(data) .. "  altro.zip\n"
    T.eq(Updater.download(http, result.release, out), nil)
end)

T.test("aggiornamenti: GitHub senza release o irraggiungibile → errore chiaro", function()
    local http = Http.new({ transport = T.fake_transport({ [Updater.API] = { status = 404, body = "{}" } }), sleep = function() end })
    local r, err = Updater.check(http, "0.6.0")
    T.eq(r, nil)
    T.contains(err.message, "Nessuna versione")
    http = Http.new({ transport = T.fake_transport({ [Updater.API] = { error = "timeout" } }), sleep = function() end, retries = 0 })
    r, err = Updater.check(http, "0.6.0")
    T.eq(r, nil)
    T.contains(err.message, "GitHub")
end)

T.test("aggiornamenti: installazione con scambio delle cartelle", function()
    local dir = T.tmpdir("upd-inst")
    local p = plugin(dir)
    local zpath = package(dir, "9.1.0")
    local ok, err = Updater.install(zpath, p, "9.1.0")
    T.ok(ok, err and err.message)
    T.eq(fs.read(p .. "/main.lua"), "-- main 9.1.0")
    T.eq(fs.read(p .. "/icons/new.svg"), "<svg/>")
    T.eq(fs.is_file(p .. "/old-only.lua"), false, "i file vecchi spariscono")
    T.eq(fs.exists(p .. ".old"), false)
    T.eq(fs.exists(p .. ".update"), false)
end)

T.test("aggiornamenti: errore di chiusura nello staging lascia il plugin intatto", function()
    local dir = T.tmpdir("upd-close")
    local p = plugin(dir)
    local zpath = package(dir, "9.1.0")
    local open = io.open
    io.open = function(path, mode)
        local f, err = open(path, mode)
        if f and mode == "wb" and path:sub(1, #(p .. ".update/main.lua")) == p .. ".update/main.lua" then
            return {
                write = function() return true end,
                flush = function() return true end,
                close = function() f:close() return nil, "spazio esaurito" end,
            }
        end
        return f, err
    end
    local called, ok, err = pcall(Updater.install, zpath, p, "9.1.0")
    io.open = open
    T.ok(called, ok)
    T.eq(ok, nil)
    T.contains(err.message, "spazio esaurito")
    T.eq(fs.read(p .. "/main.lua"), "-- main old")
    T.eq(fs.exists(p .. ".update"), false)
end)

T.test("aggiornamenti: ripristino fallito conserva la cartella originale e la indica", function()
    local dir = T.tmpdir("upd-rollback")
    local p = plugin(dir)
    local zpath = package(dir, "9.1.0")
    local rename = os.rename
    os.rename = function(from, to)
        if to == p then return nil, "rinomina fallita" end
        return rename(from, to)
    end
    local called, ok, err = pcall(Updater.install, zpath, p, "9.1.0")
    os.rename = rename
    T.ok(called, ok)
    T.eq(ok, nil)
    T.eq(fs.read(p .. ".old/main.lua"), "-- main old")
    T.contains(err.message, p .. ".old")
end)

T.test("aggiornamenti: un aggiornamento interrotto conserva la copia di ripristino", function()
    local dir = T.tmpdir("upd-interrupted")
    local p = plugin(dir)
    local zpath = package(dir, "9.1.0")
    assert(os.rename(p, p .. ".old"))
    assert(fs.mkdirp(p .. ".update"))
    local ok, err = Updater.install(zpath, p, "9.1.0")
    T.eq(ok, nil)
    T.eq(fs.read(p .. ".old/main.lua"), "-- main old")
    T.contains(err.message, p .. ".old")
end)

T.test("aggiornamenti: installazione e download della coda si escludono", function()
    local Async = require("tascabile/network/async")
    local Queue = require("tascabile/downloads/queue")
    local dir = T.tmpdir("upd-queue")
    local ctx = { plugin_dir = plugin(dir), data_dir = dir }
    ctx.queue = Queue.new(ctx)
    local started = 0
    ctx.queue._next_job = function() started = started + 1 end
    local alert, pending, restart_message
    local app = {
        ctx = ctx,
        notice = function() end,
        alert = function(_, message) alert = message end,
        confirm = function(_, message) restart_message = message end,
    }
    local run = Async.run
    local rel = { version = "9.1.0" }
    Async.run = function(_, on_done) pending = on_done end
    local ok, err = pcall(function()
        ctx.queue.current = { job = {} }
        Updater.install_flow(app, rel)
        T.contains(alert, "download in corso")
        T.eq(pending, nil)
        ctx.queue.current = nil
        Updater.install_flow(app, rel)
        T.eq(type(pending), "function")
        ctx.queue:start()
        T.eq(started, 0)
        pending(nil, { message = "Download dell'aggiornamento fallito" })
        T.eq(started, 1)
        T.contains(alert, "Download dell'aggiornamento fallito")
        Updater.install_flow(app, rel)
        pending(rel.version)
        ctx.queue:start()
        T.eq(started, 1, "i download attendono il riavvio anche dopo un aggiornamento riuscito")
        T.contains(restart_message, "Riavvia KOReader")
    end)
    Async.run = run
    Updater.busy, Updater.installed = false, nil
    T.ok(ok, err)
end)

T.test("0.46.1 (revisione 0.46.0, problema 1): i moduli sono caricati prima di cambiare cartella", function()
    -- a folder tree seen through a fake lfs: tascabile/x/probe.lua and tascabile/top.lua
    local tree = {
        ["/p/tascabile"] = { "x", "top.lua", "notes.txt" },
        ["/p/tascabile/x"] = { "probe.lua" },
    }
    local lfs = {
        dir = function(d)
            local list = tree[d]
            if not list then error("cannot open " .. d) end
            local i = 0
            return function() i = i + 1 return list[i] end
        end,
        attributes = function(p, what)
            assert(what == "mode")
            return tree[p] and "directory" or "file"
        end,
    }
    local names, incomplete = Updater.module_names("/p", lfs)
    T.eq(table.concat(names, ","), "tascabile/top,tascabile/x/probe")
    T.eq(incomplete, false)
    -- preload requires every one of them (_G.package.preload stands for the files)
    local loaded = {}
    for _, m in ipairs(names) do
        _G.package.loaded[m] = nil
        _G.package.preload[m] = function() loaded[#loaded + 1] = m return {} end
    end
    local ok, err = pcall(function()
        T.eq(Updater.preload("/p", lfs), true)
        T.eq(table.concat(loaded, ","), "tascabile/top,tascabile/x/probe", "tutti caricati")
        -- a subfolder that cannot be listed: partial list, nothing installed
        -- (0.46.2, revisione P-B: a readable module stays next to it, the list is not empty)
        tree["/p/tascabile/x"] = nil
        tree["/p/tascabile"] = { "x", "top.lua" }
        lfs.attributes = function(p) return (p == "/p/tascabile/x") and "directory" or "file" end
        local part, partial = Updater.module_names("/p", lfs)
        T.eq(table.concat(part, ","), "tascabile/top", "un elenco a metà")
        T.eq(partial, true)
        loaded = {}
        T.eq(Updater.preload("/p", lfs), false)
        T.eq(#loaded, 0, "niente caricato da un elenco a metà")
    end)
    for _, m in ipairs(names) do _G.package.preload[m], _G.package.loaded[m] = nil, nil end
    assert(ok, err)
    -- 0.46.2 (revisione P-A): two levels keep the whole path; hidden names are no modules;
    -- a module that does not load stops the install
    tree = {
        ["/q/tascabile"] = { "ui", "._top.lua", ".hidden" },
        ["/q/tascabile/ui"] = { "screens", "kit.lua" },
        ["/q/tascabile/ui/screens"] = { "deep.lua", "._deep.lua" },
        ["/q/tascabile/.hidden"] = { "secret.lua" },
    }
    lfs.attributes = function(p) return tree[p] and "directory" or "file" end
    local deep = Updater.module_names("/q", lfs)
    T.eq(table.concat(deep, ","), "tascabile/ui/kit,tascabile/ui/screens/deep", "percorso intero, niente nascosti")
    local ok3, err3 = pcall(function()
        for _, m in ipairs(deep) do _G.package.loaded[m] = nil end
        _G.package.preload["tascabile/ui/kit"] = function() return {} end
        _G.package.preload["tascabile/ui/screens/deep"] = function() error("file rovinato") end
        local done, failed = Updater.preload("/q", lfs)
        T.eq(done, false, "un modulo che non si carica ferma l'aggiornamento")
        T.eq(table.concat(failed, ","), "tascabile/ui/screens/deep")
    end)
    for _, m in ipairs(deep) do _G.package.preload[m], _G.package.loaded[m] = nil, nil end
    assert(ok3, err3)
    -- the real plugin folder: the screens two levels down are there
    local real = Updater.module_names("tascabile.koplugin")
    local set = {}
    for _, m in ipairs(real) do set[m] = true end
    T.ok(set["tascabile/ui/screens/series"], "tascabile/ui/screens/series nella cartella vera")
    T.ok(set["tascabile/core/updater"], "e i moduli del primo livello")
    T.ok(#real >= 70, "tutti i moduli: " .. #real)
    -- install_flow: the plugin's files cannot be read → a message, no download
    local Async = require("tascabile/network/async")
    local dir = T.tmpdir("upd-preload")
    local ctx = { plugin_dir = dir .. "/nessuna-cartella", data_dir = dir, queue = {} }
    local alert
    local app = { ctx = ctx, notice = function() end, alert = function(_, m) alert = m end }
    local run, started = Async.run, false
    Async.run = function() started = true end
    local ok2, err2 = pcall(function()
        Updater.install_flow(app, { version = "9.1.0" })
        T.contains(alert or "", "non riesce a leggere i propri file")
        T.eq(started, false, "niente download")
        T.ok(not Updater.busy)
    end)
    Async.run = run
    Updater.busy, Updater.installed = false, nil
    assert(ok2, err2)
end)

T.test("S-09: la release già trovata si ricostruisce senza rete (URL di GitHub, SHA-256 al download)", function()
    local s = {}
    local settings = { get = function(_, k) return s[k] end, set = function(_, k, v) s[k] = v end }
    local ctx = { VERSION = "0.41.0", settings = settings }
    s.update_status = { checked = 1, latest = "0.42.0", notes = "Novità" }
    local rel = Updater.saved_release(ctx)
    T.ok(rel, "stato «available»: c'è")
    T.eq(rel.version, "0.42.0")
    T.eq(rel.zip_name, "tascabile-e-ink-v0.42.0.zip")
    T.eq(rel.zip_url, "https://github.com/" .. Updater.REPO .. "/releases/download/v0.42.0/tascabile-e-ink-v0.42.0.zip")
    T.eq(rel.sha_url, rel.zip_url .. ".sha256", "lo SHA-256 si verifica come sempre")
    T.eq(rel.excerpt, "Novità", "l'estratto salvato, già pronto")
    s.update_status = { checked = 1, latest = "0.41.0" }
    T.eq(Updater.saved_release(ctx), nil, "già installata: niente")
    s.update_status = { checked = 1, latest = "0.42.0/../../x" }
    T.eq(Updater.saved_release(ctx), nil, "versione non valida: niente URL")
    s.update_status = { checked = 1, latest = "0.42.0", error = "GitHub non risponde" }
    T.eq(Updater.saved_release(ctx), nil, "ultimo controllo fallito: si ricontrolla")
    -- the check remembers the excerpt of the notes, for the offer without network
    s = {}
    local notes = "## [0.42.0] — 2026-12-20\n\n- Correzioni varie.\n\n## [0.41.0]\n- Vecchio\n"
    Updater.remember(settings, { release = { version = "0.42.0", notes = notes } }, nil, 7)
    T.eq(s.update_status.latest, "0.42.0")
    T.eq(s.update_status.notes, "• Correzioni varie.")
end)

T.test("aggiornamenti: il controllo terminato dopo la chiusura non offre installazione", function()
    local Async = require("tascabile/network/async")
    local checked_at, pending, offered
    local settings = {
        set = function(_, _, value) checked_at = value end,
        save = function() return true end,
    }
    local app = {
        ctx = { VERSION = "0.8.0", settings = settings },
        notice = function() end,
        confirm = function() offered = true end,
    }
    local run = Async.run
    Async.run = function(_, on_done) pending = on_done end
    local ok, err = pcall(Updater.check_now, app)
    Async.run = run
    T.ok(ok, err)
    app.closed = true
    pending({ available = true, release = { version = "9.1.0" } })
    T.ok(checked_at)
    T.eq(offered, nil)
end)

T.test("aggiornamenti: pacchetti non validi lasciano il plugin com'era", function()
    local dir = T.tmpdir("upd-bad")
    local p = plugin(dir)
    local function refused(zpath, version, what)
        local ok, err = Updater.install(zpath, p, version)
        T.eq(ok, nil, what)
        T.eq(fs.read(p .. "/main.lua"), "-- main old", what)
        T.eq(fs.exists(p .. ".update"), false, what)
        return err
    end
    -- version inside differs from the tag
    T.contains(refused(package(dir, "9.0.0"), "9.1.0", "versione").message, "versione")
    -- files outside the plugin folder
    local out = package(T.tmpdir("upd-bad2"), "9.1.0", { { name = "altro/x.lua", data = "x" } })
    T.contains(refused(out, "9.1.0", "fuori").message, "fuori")
    -- missing entry point
    local missing = dir .. "/missing.zip"
    assert(zip.write(missing, { { name = "tascabile.koplugin/main.lua", data = "x" } }))
    T.contains(refused(missing, "9.1.0", "incompleto").message, "manca")
    -- damaged data (CRC)
    local damaged = package(T.tmpdir("upd-bad3"), "9.1.0")
    local raw = fs.read(damaged)
    local pos = raw:find("<svg/>", 1, true)
    local f = io.open(damaged, "wb")
    f:write(raw:sub(1, pos - 1) .. "<SVG/>" .. raw:sub(pos + 6))
    f:close()
    T.contains(refused(damaged, "9.1.0", "CRC").message, "danneggiati")
end)

T.test("aggiornamenti: novità senza markdown, solo la prima versione", function()
    local notes = "# Changelog\n\nFormato: Keep a Changelog.\n\n## [0.7.1] — 2026-11-30\n\n### Corretto\n"
        .. "- **Novità** leggibili: niente `markdown`\n  su più righe.\n- Secondo punto.\n\n## [0.7.0] — 2026-11-30\n- vecchio\n"
    T.eq(Updater.excerpt(notes), "• Novità leggibili: niente markdown su più righe.\n• Secondo punto.")
    local long = "## [1.0.0]\n- " .. string.rep("parola ", 200) .. "\n## [0.9.0]\n"
    local text = Updater.excerpt(long)
    T.ok(#text <= 510, #text)
    T.ok(text:find("…$"))
    T.eq(Updater.excerpt(""), "")
end)

T.test("aggiornamenti: stato per LibriMela (librimelaUpdateStatus, UI API 1.4)", function()
    local store = {}
    local settings = {
        get = function(_, k) return store[k] end,
        set = function(_, k, v) store[k] = v end,
    }
    local ctx = { VERSION = "0.15.0", settings = settings }
    local s = Updater.status(ctx)
    T.eq(s.installed, "0.15.0")
    T.eq(s.state, "unknown", "mai controllato")
    T.eq(Updater.status(ctx, true).state, "offline", "mai controllato e senza rete")
    Updater.remember(settings, { available = true, release = { version = "0.16.0" } }, nil, 100)
    s = Updater.status(ctx, true)
    T.eq(s.state, "available", "l'ultimo controllo resta valido anche offline")
    T.eq(s.latest, "0.16.0")
    T.eq(s.checked, 100)
    T.eq(store.update_last_check, 100, "il controllo automatico usa la stessa data")
    Updater.remember(settings, { available = false, release = { version = "0.15.0" } }, nil, 200)
    T.eq(Updater.status(ctx).state, "current")
    -- dopo l'aggiornamento, la versione ricordata non è più nuova
    Updater.remember(settings, { available = true, release = { version = "0.16.0" } }, nil, 300)
    T.eq(Updater.status({ VERSION = "0.16.0", settings = settings }).state, "current")
    Updater.remember(settings, nil, { message = "GitHub non raggiungibile: timeout" }, 400)
    s = Updater.status(ctx)
    T.eq(s.state, "error")
    T.contains(s.error, "GitHub")
    T.eq(s.latest, "0.16.0", "l'errore non cancella l'ultima versione vista")
    T.eq(Updater.status(ctx, true).state, "offline", "errore senza rete: offline")
    Updater.installed = "0.16.0"
    s = Updater.status(ctx)
    Updater.installed = nil
    T.eq(s.state, "restart", "0.44.4: installata, da riavviare (non più «available»)")
    T.contains(s.note, "riavvia")
end)

T.test("aggiornamenti: all'avvio si tolgono i resti di un aggiornamento interrotto dopo il cambio di cartella", function()
    local dir = T.tmpdir("upd-cleanup")
    local p = plugin(dir)
    T.ok(fs.mkdirp(p .. ".old/tascabile"))
    T.ok(fs.write_atomic(p .. ".old/main.lua", "-- main old"))
    T.ok(fs.mkdirp(p .. ".update"))
    T.eq(Updater.cleanup(p), 2)
    T.eq(fs.exists(p .. ".old"), false)
    T.eq(fs.exists(p .. ".update"), false)
    T.eq(fs.read(p .. "/main.lua") ~= nil, true, "il plugin resta")
    -- only the old copy left: the plugin is not running from there, nothing is touched
    local q = T.tmpdir("upd-cleanup-only-old") .. "/tascabile.koplugin"
    T.ok(fs.mkdirp(q .. ".old"))
    T.ok(fs.write_atomic(q .. ".old/main.lua", "-- main old"))
    T.eq(Updater.cleanup(q), 0)
    T.eq(fs.read(q .. ".old/main.lua"), "-- main old")
    T.eq(Updater.cleanup(nil), 0)
end)

T.test("Aggiornamento: le novità non mostrano «Da provare sul Kindle»", function()
    local Updater = require("tascabile/core/updater")
    local notes = table.concat({
        "## [0.35.0] — 2026-12-13", "", "Introduzione.", "",
        "### Da provare sul Kindle", "- Spegni il Kindle a metà download.", "",
        "### Corretto", "- La coda AniList si scrive una volta.", "  Seconda riga.", "",
        "## [0.34.0] — 2026-12-12", "- vecchio",
    }, "\n")
    local text = Updater.excerpt(notes)
    T.ok(not text:find("Spegni", 1, true), "le istruzioni di prova restano fuori")
    T.contains(text, "• La coda AniList si scrive una volta. Seconda riga.")
    T.ok(not text:find("vecchio", 1, true))
end)

T.test("Novità: un «## [» dentro un punto non è l'intestazione di una sezione", function()
    -- the 0.39.1 notes: a point quoting «### [X.Y.Z]» cut the dialog to the last point
    local notes = "Ritocchi.\n\n### Documenti\n- README: primo punto.\n\n### Interno\n"
        .. "- Il controllo non accetta una sezione «### [X.Y.Z]» o una\n  versione in un commento.\n"
        .. "- Test del catalogo.\n"
    T.eq(Updater.excerpt(notes), "• README: primo punto.\n• Il controllo non accetta una sezione «### [X.Y.Z]» o una"
        .. " versione in un commento.\n• Test del catalogo.")
    -- the whole CHANGELOG: still only the first section
    local file = "## [2.0.0] — 2026\n\n- Nuovo «## [1.0]» citato.\n\n## [1.0.0] — 2025\n\n- Vecchio.\n"
    T.eq(Updater.excerpt(file), "• Nuovo «## [1.0]» citato.")
end)

T.test("S-05 (0.43.3): dentro LibriMela il controllo automatico segue l'interruttore di LibriMela", function()
    -- the review: inside LibriMela Tascabile's own switch is not shown any more (its updates
    -- live in LibriMela's Altro › Aggiornamenti), but the automatic check kept running. With
    -- UI API MINOR 10 `autoUpdateCheck()` LibriMela's switch decides; without it, as before.
    local LM = require("tascabile/ui/librimela")
    local had = _G.package.loaded[LM.MODULE]
    local s = {}
    local settings = { get = function(_, k) return s[k] end }
    local answer = false
    local api = { API_VERSION = LM.API_VERSION, MINOR = 10, active = function() return true end,
        attach = function() end, autoUpdateCheck = function() return answer end }
    local ok, err = pcall(function()
        _G.package.loaded[LM.MODULE] = nil
        T.eq(Updater.auto_enabled(settings), true, "da solo: il suo interruttore, acceso di serie")
        s.update_check = false
        T.eq(Updater.auto_enabled(settings), false, "da solo e spento: spento")
        _G.package.loaded[LM.MODULE] = api
        s.update_check = true
        T.eq(Updater.auto_enabled(settings), false, "LibriMela spento: niente controllo")
        answer = true
        s.update_check = false
        T.eq(Updater.auto_enabled(settings), true, "LibriMela acceso: decide LibriMela")
        api.MINOR = 9
        T.eq(Updater.auto_enabled(settings), false, "LibriMela 4.11.0 (MINOR 9): come prima")
        api.MINOR, api.autoUpdateCheck = 10, nil
        T.eq(Updater.auto_enabled(settings), false, "senza la funzione: come prima")
        api.autoUpdateCheck = function() error("rotta") end
        s.update_check = nil
        T.eq(Updater.auto_enabled(settings), true, "in errore: come prima")
        api.autoUpdateCheck = function() return "no" end
        s.update_check = false
        T.eq(Updater.auto_enabled(settings), false, "un valore che non è vero o falso: come prima")
        api.autoUpdateCheck, api.API_VERSION = function() return true end, LM.API_VERSION + 1
        T.eq(Updater.auto_enabled(settings), false, "un'altra UI API: come prima")
        -- auto_check does not even start with LibriMela's switch off
        api.API_VERSION, answer = LM.API_VERSION, false
        api.autoUpdateCheck = function() return answer end
        s.update_check = true
        Updater.checking, Updater.installed = false, nil
        local started = false
        local saved_run = require("tascabile/network/async").run
        require("tascabile/network/async").run = function() started = true end
        local net = _G.package.loaded["ui/network/manager"]
        _G.package.loaded["ui/network/manager"] = { isConnected = function() return true end }
        Updater.auto_check({ ctx = { settings = settings } })
        T.eq(started, false, "spento in LibriMela: nessun controllo")
        answer = true
        Updater.auto_check({ ctx = { settings = settings } })
        T.eq(started, true, "acceso in LibriMela: parte")
        Updater.checking = false
        require("tascabile/network/async").run = saved_run
        _G.package.loaded["ui/network/manager"] = net
    end)
    _G.package.loaded[LM.MODULE] = had
    assert(ok, err)
end)

T.test("0.46.0: «Riavvia» manda l'evento Restart (salva il libro) con il riavvio nudo come ripiego", function()
    -- fake KOReader modules (this file runs before test_ui_smoke installs its stubs)
    local names = { "ui/uimanager", "device", "ui/event" }
    local before = {}
    for i, n in ipairs(names) do before[i] = _G.package.loaded[n] end
    local UIManager, Device = {}, {}
    _G.package.loaded["ui/uimanager"], _G.package.loaded["device"] = UIManager, Device
    _G.package.loaded["ui/event"] = { new = function(_, name) return { name = name } end }
    local log = {}
    local later = {}
    UIManager.broadcastEvent = function(_, ev) log[#log + 1] = "event:" .. tostring(ev and ev.name) end
    UIManager.restartKOReader = function() log[#log + 1] = "bare" end
    UIManager.quit = function() log[#log + 1] = "quit" end
    UIManager.scheduleIn = function(_, secs, fn) later[#later + 1] = { secs = secs, fn = fn } end
    local ok, err = pcall(function()
        -- the device can restart: the event first, the bare restart only scheduled
        Device.canRestart = function() return true end
        Updater.restart()
        T.eq(table.concat(log, ","), "event:Restart", "solo l'evento, subito")
        T.eq(#later, 1, "ripiego programmato")
        T.eq(later[1].secs, Updater.RESTART_FALLBACK)
        later[1].fn()
        T.eq(table.concat(log, ","), "event:Restart,bare", "il ripiego è il riavvio di prima")
        -- it cannot: today's path, no event
        log, later = {}, {}
        Device.canRestart = function() return false end
        Updater.restart()
        T.eq(table.concat(log, ","), "bare", "riavvio diretto")
        T.eq(#later, 0)
        -- no restartKOReader: quit
        log = {}
        UIManager.restartKOReader = nil
        Updater.restart()
        T.eq(table.concat(log, ","), "quit")
    end)
    for i, n in ipairs(names) do _G.package.loaded[n] = before[i] end
    if not ok then error(err, 0) end
end)
