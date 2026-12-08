--[[--
Altro / Impostazioni Tascabile (§28, mockup 04): una pagina di categorie (Lettura,
Aspetto, Fonti, Download e archiviazione; Network Gateway, Backup e dati,
Aggiornamenti, Informazioni), ognuna con le sue impostazioni in una pagina propria.
Fuori da LibriMela in cima anche Cronologia e Download.
]]

local C = require("tascabile/ui/components")
local Theme = require("tascabile/ui/theme")

local More = {}
More.__index = More

--- Categorie della prima pagina, nell'ordine del mockup.
More.CATEGORIES = {
    { id = "lettura", title = "Lettura", icon = "book", group = "Preferenze" },
    { id = "aspetto", title = "Aspetto", icon = "sun", group = "Preferenze" },
    { id = "fonti", title = "Fonti", icon = "explore", group = "Preferenze" },
    { id = "archivio", title = "Download e archiviazione", icon = "download", group = "Preferenze" },
    { id = "gateway", title = "Network Gateway", icon = "wifi", group = "Servizi e dati" },
    { id = "anilist", title = "AniList", icon = "bookmark", group = "Servizi e dati", screen = true },
    { id = "dati", title = "Backup e dati", icon = "folder", group = "Servizi e dati" },
    { id = "aggiornamenti", title = "Aggiornamenti", icon = "refresh", group = "Servizi e dati" },
    { id = "info", title = "Informazioni", icon = "info", group = "Servizi e dati" },
}

local function category(id)
    for _, c in ipairs(More.CATEGORIES) do if c.id == id then return c end end
    return nil
end

--- `category`: nil per la prima pagina, altrimenti l'id di una categoria.
function More.new(app, cat)
    local c = cat and category(cat)
    return setmetatable({ app = app, title = c and c.title or "Altro", category = c and c.id or nil, page = 1 }, More)
end

--- Inside LibriMela «Altro» is LibriMela's own screen (I-05): here these are
-- Tascabile's settings. Decided at drawing time: the window joins LibriMela in `show`.
function More:top_bar()
    if self.category then return { title = category(self.category).title } end
    local hub = self.app and self.app.hub and self.app:hub()
    self.title = hub and "Impostazioni Tascabile" or "Altro"
    return { title = self.title }
end

--- Apre la pagina di una categoria.
function More:open(id)
    -- AniList has its own screen (account, QR access, import)
    if id == "anilist" then return self.app:push(require("tascabile/ui/screens/anilist").new(self.app)) end
    self.app:push(More.new(self.app, id))
end

local function on_off(v) return v and "Attivo" or "Disattivo" end

function More:choose_folder(title, current, on_choose)
    -- §30: a Tascabile screen, not KOReader's PathChooser
    self.app:push(require("tascabile/ui/screens/files").new(self.app, {
        title = title, path = current, select = "dir", on_choose = on_choose,
    }))
end

--- Network Gateway personale: indirizzo, token (mai mostrato), verifica, rimozione.
function More:gateway_rows(row)
    local app, ctx = self.app, self.app.ctx
    local s = ctx.settings
    local Gateway = require("tascabile/network/gateway")
    local origin = s:get("gateway_url")
    local token = s:get("gateway_token")
    local has_token = Gateway.valid_token(token)
    local function applied(ok, warning)
        if not ok then return app:alert(warning) end
        ctx:reload_gateway()
        app:refresh()
        if warning then app:alert(warning) end
    end
    row({ title = "Network Gateway (facoltativo)", subtitle = "Indirizzo, per le fonti protette (BatCave, Read Comics Online)",
        right = origin and (Gateway.parse_origin(origin) or {}).host or "Non impostato", callback = function()
        C.ask("Indirizzo del Network Gateway", "https://server[:porta]", "Salva", function(value)
            value = (value or ""):gsub("^%s+", ""):gsub("%s+$", "")
            applied(s:save_gateway(value ~= "" and value or nil, token))
        end, { value = origin or "" })
    end })
    row({ title = "Token del Network Gateway", subtitle = "Non viene mai mostrato né scritto nei registri",
        right = has_token and "Impostato" or "Non impostato", callback = function()
        C.ask("Token del Network Gateway", "64 caratteri esadecimali (vuoto = rimuovi)", "Salva", function(value)
            value = (value or ""):gsub("%s", "")
            applied(s:save_gateway(origin, value ~= "" and value or nil))
        end, { password = true })
    end })
    row({ title = "Verifica il Network Gateway", subtitle = ctx.gateway and "Controlla il server e le fonti attive" or "Inserisci prima indirizzo e token",
        callback = function()
        local gateway = ctx.gateway
        if not gateway then return app:notice("Inserisci prima indirizzo e token") end
        app:notice("Verifica del Network Gateway…", 2)
        app:task(self, function()
            local healthy, herr = gateway:health()
            if not healthy then return nil, { step = "server", err = herr } end
            local status, serr = gateway:status()
            if not status then return nil, { step = "token", err = serr } end
            return status
        end, function(status, failure)
            -- address or token changed while checking: the answer is about the old ones
            if ctx.gateway ~= gateway then
                return app:alert("Le impostazioni del Network Gateway sono cambiate durante la verifica. Verifica di nuovo.")
            end
            if not status then return app:alert(More.gateway_failure(failure)) end
            -- which sources get their images from the gateway, until the next check
            ctx:remember_gateway_status(status, nil, gateway)
            local lines, rco, no_images = {}, false, {}
            for _, src in ipairs(type(status.sources) == "table" and status.sources or {}) do
                if type(src) == "table" and type(src.id) == "string" then
                    local state = src.enabled == true and (src.images == true and " — attiva, immagini comprese" or " — attiva")
                        or " — non attiva"
                    lines[#lines + 1] = "• " .. src.id .. state
                    if src.id == "readcomicsonline" and src.enabled == true then rco = true end
                    -- sources whose images need the gateway, on a server without the image route
                    for _, own in ipairs(ctx:all_sources()) do
                        if own.gateway_id == src.id and src.enabled == true and src.images ~= true then
                            no_images[#no_images + 1] = own.name
                        end
                    end
                end
            end
            app:alert("Network Gateway raggiungibile e token accettato."
                .. (status.protocol and ("\nProtocollo del server: " .. status.protocol) or "")
                .. "\n\nFonti del registro:\n"
                .. (#lines > 0 and table.concat(lines, "\n") or "(nessuna)")
                .. (#no_images > 0 and ("\n\n" .. table.concat(no_images, ", ")
                    .. ": il gateway non scarica le immagini, che arrivano direttamente dalla fonte.") or "")
                .. (rco and "\n\nRead Comics Online passerà dal gateway."
                    or "\n\nRead Comics Online non è ancora attiva sul gateway: va aggiunta sul server."))
        end)
    end })
    if origin or has_token then
        row({ title = "Rimuovi indirizzo e token del Gateway", callback = function()
            app:confirm("Rimuovere indirizzo e token del Network Gateway?", "Rimuovi", function()
                applied(s:clear_gateway())
            end)
        end })
    end
end

--- Messaggio di una verifica non riuscita: quale passo, cosa ha risposto il server
-- e il codice (mai intestazioni o token: gli errori del gateway non li contengono).
function More.gateway_failure(failure)
    failure = type(failure) == "table" and failure or {}
    local err = type(failure.err) == "table" and failure.err or {}
    local step = failure.step == "token" and "Server raggiungibile, ma la verifica del token non è riuscita."
        or "Il server del Network Gateway non risponde correttamente."
    local lines = { step, "", err.message or "Errore sconosciuto." }
    local detail = {}
    if type(err.code) == "string" then detail[#detail + 1] = "codice " .. err.code end
    if type(err.status) == "number" then detail[#detail + 1] = "HTTP " .. err.status end
    if #detail > 0 then lines[#lines + 1] = "\n(" .. table.concat(detail, ", ") .. ")" end
    return table.concat(lines, "\n")
end

--- Descrizione di "Colori" secondo la scelta e lo schermo.
function More.color_description(screen_color, mode, night)
    if not screen_color then return "Lo schermo mostra solo toni di grigio", "Bianco e nero" end
    if mode == "gray" then
        return "Copertine, icone e accenti in grigio anche sullo schermo a colori", "Bianco e nero"
    end
    return "Copertine e accento a colori" .. (night and "; in modalità notte i colori sono attenuati" or ""), "A colori"
end

--- Riga di una categoria nella prima pagina: icona, nome, riassunto.
function More:category_row(row, id, subtitle)
    local c = category(id)
    row({ title = c.title, subtitle = subtitle, icon = c.icon, callback = function() self:open(id) end })
end

--- Prima pagina: le categorie (mockup 04); fuori da LibriMela, in cima, Cronologia e
-- Download (dentro LibriMela sono in Esplora). Senza scelte: ogni riga apre una pagina.
function More:root_rows()
    local app, ctx = self.app, self.app.ctx
    local s, queue = ctx.settings, ctx.queue
    local rows = {}
    local function section(title) rows[#rows + 1] = { section = title } end
    local function row(t) rows[#rows + 1] = t end
    local hub = app.hub and app:hub()
    if not hub then
        section("Libreria")
        -- every style: the Home links to it only in the Mela style (B and C had no way in)
        local recent = #ctx.library:history(200)
        row({ title = "Cronologia", subtitle = "I capitoli letti di recente", icon = "clock",
            right = recent > 0 and tostring(recent) or "Vuota",
            callback = function() app:push(require("tascabile/ui/screens/history").new(app)) end })
        local pending = queue:pending_count()
        row({ title = "Download", subtitle = "Coda, capitoli scaricati e spazio occupato", icon = "download",
            right = (pending > 0 and (pending .. " da scaricare") or "Vuota") .. (queue.paused and pending > 0 and " · in pausa" or ""),
            callback = function() app:push(require("tascabile/ui/screens/downloads").new(app)) end })
    end
    section("Preferenze")
    self:category_row(row, "lettura", "Direzione, doppie pagine e fine capitolo")
    self:category_row(row, "aspetto", app.integrated and "Colori e aggiornamento E-Ink; stile senza " .. (app.host_name or "SimpleUI")
        or "Colori, aggiornamento E-Ink, stile e tema")
    self:category_row(row, "fonti", "Cataloghi, lingue e contenuti per adulti")
    self:category_row(row, "archivio", "Cartella, cache e spazio libero")
    section("Servizi e dati")
    local Gateway = require("tascabile/network/gateway")
    local gw_set = s:get("gateway_url") and Gateway.valid_token(s:get("gateway_token"))
    self:category_row(row, "gateway", gw_set and "Configurato · connessione e diagnostica" or "Facoltativo · per le fonti protette")
    local tracker = ctx.tracker
    local user = tracker and tracker.account:user()
    self:category_row(row, "anilist", tracker and tracker:logged_in()
        and ("Collegato" .. (user and user.name and (" come " .. user.name) or "") .. " · tracking dei manga")
        or (tracker and tracker.account:token() and "Accesso scaduto · collegati di nuovo")
        or "Facoltativo · tracking dei manga e importazione della lista")
    self:category_row(row, "dati", "Esporta, crea e ripristina backup")
    self:category_row(row, "aggiornamenti", "Versione installata " .. ctx.VERSION)
    self:category_row(row, "info", "Plugin, integrazione e licenze")
    return rows
end

--- Righe della pagina: la prima pagina o quella della categoria.
function More:rows()
    if not self.category then return self:root_rows() end
    local app, ctx = self.app, self.app.ctx
    local s = ctx.settings
    local queue = ctx.queue
    local rows = {}
    local function section(title) rows[#rows + 1] = { section = title } end
    local function row(t) rows[#rows + 1] = t end
    local function pick(title, current, choices, on_pick)
        -- N-12: a choice opens a list with the current one ticked, never a toggle
        local items = {}
        for _, c in ipairs(choices) do
            items[#items + 1] = { text = (current == c[1] and "✓ " or "") .. c[2], callback = function() on_pick(c[1]) end }
        end
        app:menu(title, items)
    end
    local cat = self.category

    if cat == "archivio" then
    section("Download")
    local pending = queue:pending_count()
    row({ title = "Coda dei download", subtitle = app.hub and app:hub() and "Anche dal pulsante Download in Esplora" or "Anche dal pulsante Download in Libreria",
        right = (pending > 0 and (pending .. " da scaricare") or "Vuota") .. (queue.paused and pending > 0 and " · in pausa" or ""),
        callback = function() app:push(require("tascabile/ui/screens/downloads").new(app)) end })
    row({ title = "Elimina capitoli già letti", subtitle = "In tutte le serie; i progressi restano",
        right = tostring(queue:count_downloads(nil, function(key, id) return ctx.library:is_read(key, id) end)),
        callback = function() require("tascabile/ui/screens/downloads").delete_read({ app = app }) end })
    section("Archiviazione")
    row({ title = "Cartella dei download", subtitle = ctx:download_dir(), callback = function()
        self:choose_folder("Cartella dei download", ctx:download_dir(), function(path)
            s:set("download_dir", path) s:save() app:refresh()
        end)
    end })
    row({ title = "Cache per la lettura online", subtitle = "Capitoli aperti senza scaricarli",
        right = s:get("online_cache_mb") .. " MB", callback = function()
        local items = {}
        for _, mb in ipairs({ 100, 300, 600, 1000 }) do
            items[#items + 1] = { text = (s:get("online_cache_mb") == mb and "✓ " or "") .. mb .. " MB", callback = function()
                s:set("online_cache_mb", mb) s:save() queue:evict_online(mb) app:refresh()
            end }
        end
        items[#items + 1] = { text = "Svuota ora…", callback = function() require("tascabile/ui/bulk").clear_cache(app) end }
        app:menu("Cache per la lettura online", items)
    end })
    row({ title = "Spazio libero minimo", subtitle = "I download si fermano sotto questa soglia",
        right = s:get("min_free_mb") .. " MB", callback = function()
        local choices = {}
        for _, mb in ipairs({ 100, 200, 500, 1000 }) do choices[#choices + 1] = { mb, mb .. " MB" } end
        pick("Spazio libero minimo", s:get("min_free_mb"), choices, function(mb) s:set("min_free_mb", mb) s:save() app:refresh() end)
    end })
    row({ title = "Importa una cartella di file", subtitle = "CBZ, CBR e PDF già presenti sul dispositivo", callback = function()
        self:choose_folder("Cartella da importare", ctx:download_dir(), function(path)
            local Importer = require("tascabile/storage/importer")
            local series, files = Importer.import_folder(ctx.library, path)
            app:notice(series .. " serie e " .. files .. " file importati", 3)
            app:refresh()
        end)
    end })

    elseif cat == "lettura" then
    section("Capitoli")
    row({ title = "Manga da destra a sinistra", subtitle = "Si applica ai capitoli aperti per la prima volta",
        right = on_off(s:get("manga_rtl")), switch = s:get("manga_rtl") and true or false, callback = function() s:set("manga_rtl", not s:get("manga_rtl")) s:save() app:refresh() end })
    row({ title = "Doppie pagine", subtitle = "Immagini larghe al download; nei manga prima la destra",
        right = s:get("spreads") == "split" and "Dividi in due" or "Lascia intere", callback = function()
        pick("Doppie pagine", s:get("spreads"), { { "split", "Dividi in due" }, { "keep", "Lascia intere" } },
            function(v) s:set("spreads", v) s:save() app:refresh() end)
    end })
    row({ title = "Fine del capitolo", subtitle = "Cosa mostrare all'ultima pagina",
        right = s:get("chapter_end") == "ask" and "Capitolo successivo" or "Come KOReader", callback = function()
        pick("Fine del capitolo", s:get("chapter_end"), { { "ask", "Capitolo successivo" },
            { "koreader", "Come KOReader" } },
            function(v) s:set("chapter_end", v) s:save() app:refresh() end)
    end })
    row({ title = "Barra di stato nei capitoli", subtitle = s:get("reader_footer") == "hide" and "Nascosta: la tavola usa tutto lo schermo"
        or "Quella di KOReader, come negli altri documenti",
        right = s:get("reader_footer") == "hide" and "Nascosta" or "Come KOReader", callback = function()
        pick("Barra di stato nei capitoli", s:get("reader_footer") == "hide" and "hide" or "show",
            { { "hide", "Nascosta" }, { "show", "Come KOReader" } },
            function(v) s:set("reader_footer", v) s:save() app:refresh() end)
    end })
    section("Dopo la lettura")
    row({ title = "Torna a Tascabile dopo la lettura", subtitle = "Chiudendo il capitolo si riapre la scheda",
        right = on_off(s:get("return_after_reading")), switch = s:get("return_after_reading") and true or false,
        callback = function() s:set("return_after_reading", not s:get("return_after_reading")) s:save() app:refresh() end })

    elseif cat == "aspetto" then
    section("Schermo")
    local screen_color = require("tascabile/ui/theme").screen_color()
    local desc, value = More.color_description(screen_color, s:get("color_mode"), app.theme and app.theme.night)
    if screen_color then
        row({ title = "Colori", subtitle = desc, subtitle_lines = 2, right = value, callback = function()
            pick("Colori", s:get("color_mode") == "gray" and "gray" or "auto",
                { { "auto", "A colori" }, { "gray", "Bianco e nero" } },
                function(v) if v ~= (s:get("color_mode") == "gray" and "gray" or "auto") then app:set_color_mode(v) end end)
        end })
    else
        row({ title = "Colori", subtitle = desc, right = value, chevron = false })
    end
    row({ title = "Refresh completo", subtitle = "Ogni quanti cambi di pagina pulire lo schermo",
        right = s:get("full_refresh_every") == 0 and "Mai" or ("Ogni " .. s:get("full_refresh_every")), callback = function()
        local choices = {}
        for _, n in ipairs({ 1, 3, 6, 10, 0 }) do choices[#choices + 1] = { n, n == 0 and "Mai" or ("Ogni " .. n) } end
        pick("Refresh completo", s:get("full_refresh_every"), choices, function(n) s:set("full_refresh_every", n) s:save() app:refresh() end)
    end })
    -- style and theme: here without SimpleUI, in "Modalità autonoma" inside it
    if app.integrated then
        section("Modalità autonoma")
        self:style_rows(row, true)
    else
        section("Stile e tema")
        self:style_rows(row)
    end

    elseif cat == "fonti" then
    section("Fonti")
    row({ title = "Gestione delle fonti", subtitle = "MangaWorld, WeebCentral, Read Comics Online, BatCave",
        callback = function() app:push(require("tascabile/ui/screens/sources").new(app)) end })
    section("Contenuti")
    row({ title = "Contenuti per adulti", subtitle = "Titoli segnalati 18+ dalle fonti",
        right = s:get("show_adult") and "Mostra" or "Nascondi", callback = function()
        pick("Contenuti per adulti", s:get("show_adult") and "show" or "hide", { { "hide", "Nascondi" }, { "show", "Mostra" } }, function(v)
            if v == "hide" then
                s:set("show_adult", false) s:save() app:refresh()
            elseif not s:get("show_adult") then
                app:confirm("Mostrare i titoli che le fonti segnalano come contenuti per adulti?", "Mostra", function()
                    s:set("show_adult", true) s:save() app:refresh()
                end)
            end
        end)
    end })

    elseif cat == "gateway" then
    section("Network Gateway")
    self:gateway_rows(row)

    elseif cat == "dati" then
    section("Backup")
    row({ title = "Crea un backup", subtitle = "Libreria, progressi e raccolte", callback = function()
        local path = ctx:download_dir() .. "/Tascabile-backup-" .. os.date("%Y%m%d-%H%M%S") .. ".lua"
        require("tascabile/util/fs").mkdirp(ctx:download_dir())
        local ok, err = ctx.library:backup_to(path)
        app:alert(ok and ("Backup salvato in:\n" .. path) or ("Backup non riuscito: " .. tostring(err)))
    end })
    row({ title = "Ripristina un backup", subtitle = "Lo stato attuale viene salvato prima", callback = function()
        app:push(require("tascabile/ui/screens/files").new(app, {
            title = "Scegli il file di backup",
            path = ctx:download_dir(),
            select = "file",
            filter = function(name)
                return name == "before-restore.lua" or name:match("^Tascabile%-backup.*%.lua$") ~= nil
            end,
            on_choose = function(file)
                app:confirm("Sostituire libreria e progressi con il backup?\nLo stato attuale viene salvato in before-restore.lua.", "Ripristina", function()
                    local ok, err = ctx.library:restore_from(file)
                    app:alert(ok and "Backup ripristinato." or ("Ripristino non riuscito: " .. tostring(err)))
                    app:refresh()
                end)
            end,
        }))
    end })
    section("Esportazione")
    row({ title = "Esporta libreria e progressi (JSON)", subtitle = "Nella cartella dei download", callback = function()
        local path = ctx:download_dir() .. "/Tascabile-export-" .. os.date("%Y%m%d-%H%M%S") .. ".json"
        require("tascabile/util/fs").mkdirp(ctx:download_dir())
        local ok, err = ctx.library:export_json(path)
        app:alert(ok and ("Esportazione salvata in:\n" .. path) or ("Esportazione non riuscita: " .. tostring(err)))
    end })

    elseif cat == "aggiornamenti" then
    section("Tascabile E-Ink")
    row({ title = "Versione installata", right = ctx.VERSION, chevron = false })
    local Updater = require("tascabile/core/updater")
    local progress = Updater.progress()
    if progress then
        -- A32: how far the download is (refreshed every 2 s while this page is open)
        local pct = progress.total and progress.total > 0 and math.min(100, math.floor(progress.done * 100 / progress.total))
        row({ title = (progress.phase == "verify" and "Verifica e installazione di " or "Scaricamento di ") .. progress.version,
            subtitle = Updater.format_size(progress.done) .. (progress.total and (" di " .. Updater.format_size(progress.total)) or ""),
            right = pct and (pct .. "%") or nil, chevron = false })
    end
    row({ title = "Controlla aggiornamenti", subtitle = "Da GitHub Releases, con verifica SHA-256",
        callback = function() require("tascabile/core/updater").check_now(app) end })
    row({ title = "Controllo automatico", subtitle = "All'apertura, una volta al giorno, solo con il Wi-Fi acceso",
        right = s:get("update_check") == false and "Spento" or "Attivo", switch = s:get("update_check") ~= false,
        callback = function()
        s:set("update_check", s:get("update_check") == false)
        s:save()
        app:refresh()
    end })

    elseif cat == "info" then
    self:info_rows(section, row)
    end
    return rows
end

--- Informazioni: versione, integrazione in uso, licenza (il testo, se è nel
-- pacchetto installato) e progetto.
function More:info_rows(section, row)
    local app, ctx = self.app, self.app.ctx
    section("Plugin")
    row({ title = "Tascabile E-Ink", subtitle = "Manga e comics per KOReader", right = "v" .. ctx.VERSION, chevron = false })
    local host
    if app.host == "librimela" then
        local minor = app.lm_api and tonumber(app.lm_api.MINOR)
        host = "LibriMela" .. (minor and (" · UI API 1." .. minor) or "")
    elseif app.host == "simpleui" then
        host = "SimpleUI"
    end
    row({ title = "Integrazione", subtitle = host and "Le schermate di Tascabile dentro l'altra interfaccia" or "Tascabile si apre da solo, dal menu di KOReader",
        right = host or "Nessuna", chevron = false })
    section("Licenze")
    local dir = ctx.plugin_dir
    local fs = require("tascabile/util/fs")
    local function viewer(title, file)
        local path = dir and (dir .. "/" .. file)
        if not (path and fs.is_file(path)) then return nil end
        return function()
            -- §30: a Tascabile page, not KOReader's TextViewer
            self.app:push(require("tascabile/ui/screens/textpage").new(self.app, title, fs.read(path) or ""))
        end
    end
    local license = viewer("Licenza", "LICENSE")
    row({ title = "Licenza", subtitle = "GNU AGPL-3.0 o successiva, come KOReader", callback = license, chevron = license ~= nil })
    local notices = viewer("Componenti di terze parti", "THIRD_PARTY_NOTICES.md")
    row({ title = "Componenti di terze parti", subtitle = "Librerie e materiali usati", callback = notices, chevron = notices ~= nil })
    section("Progetto")
    row({ title = "Codice e segnalazioni", subtitle = "github.com/DarkDragonkz/Tascabile-E-Ink", chevron = false })
end

--- Stile e tema. Dentro SimpleUI valgono solo quando Tascabile è aperto senza SimpleUI.
function More:style_rows(row, standalone_only)
    local app, s = self.app, self.app.ctx.settings
    local Style = require("tascabile/ui/style")
    local style = Style.get(s:get("style"))
    local host = app.host_name or "SimpleUI"
    row({ title = standalone_only and ("Stile senza " .. host) or "Stile", subtitle = style.hint, subtitle_lines = 2,
        right = style.letter .. " · " .. style.name, callback = function()
        local items = {}
        for _, id in ipairs(Style.ORDER) do
            local def = Style.DEFS[id]
            items[#items + 1] = { text = (s:get("style") == id and "✓ " or "") .. def.letter .. " · " .. def.name,
                callback = function() app:set_style(id) end }
        end
        app:menu(standalone_only and ("Stile senza " .. host) or "Stile", items)
    end })
    row({ title = standalone_only and ("Tema senza " .. host) or "Tema", right = Theme.PALETTES[s:get("theme")].name, callback = function()
        local items = {}
        for _, id in ipairs(Theme.ORDER) do
            items[#items + 1] = { text = (s:get("theme") == id and "✓ " or "") .. Theme.PALETTES[id].name, callback = function() app:set_theme(id) end }
        end
        app:menu(standalone_only and ("Tema senza " .. host) or "Tema", items)
    end })
end

function More:on_page(delta)
    local target = self.page + delta
    if target < 1 or target > (self.pages or 1) then return end
    self.page = target
    self.app:refresh("flip")
end

--- Divide le righe in pagine misurando i widget veri; un titolo di sezione non
-- resta mai da solo in fondo a una pagina (va con la riga che lo segue).
-- Una pagina che comincia a metà di un gruppo ne ripete il titolo (V-09):
-- `pages[n].continued` è l'indice di quel titolo, già contato nell'altezza.
function More.paginate(heights, sections, avail)
    local pages, current, used = { {} }, 1, 0
    local last_section
    local i = 1
    while i <= #heights do
        -- a section header travels with the next row
        local block = { i }
        local bh = heights[i]
        if sections[i] and heights[i + 1] then
            block[2] = i + 1
            bh = bh + heights[i + 1]
        end
        if used + bh > avail and #pages[current] > 0 then
            current = current + 1
            pages[current] = {}
            used = 0
            if not sections[i] and last_section then
                pages[current].continued = last_section
                used = heights[last_section]
            end
        end
        if sections[i] then last_section = i end
        for _, idx in ipairs(block) do pages[current][#pages[current] + 1] = idx end
        used = used + bh
        i = i + #block
    end
    return pages
end

--- Mela: each section as an iOS-style group (grey heading, rounded card whose
-- rows are split by inset rules), paginated like the plain list.
function More:build_mela(w, h)
    local theme = self.app.theme
    local rows = self:rows()
    local inner = C.group_inner_w(w)
    local widgets, heights, sections = {}, {}, {}
    local border = 2 * math.max(1, C.px(1))
    for i, r in ipairs(rows) do
        if r.section then
            widgets[i] = C.group_header(theme, w, r.section)
            -- the card's border travels with its heading
            heights[i] = widgets[i]:getSize().h + border
            sections[i] = true
        else
            local opts = r
            if r.icon then
                opts = {}
                for k, v in pairs(r) do opts[k] = v end
                opts.leading, opts.leading_w = C.icon(theme, r.icon, C.px(24)), C.px(40)
            end
            if r.switch ~= nil then
                -- on/off settings: LibriMela's switch instead of the word
                opts = {}
                for k, v in pairs(r) do opts[k] = v end
                opts.right, opts.trailing = nil, C.switch(theme, r.switch, r.callback)
            end
            widgets[i] = C.row(theme, inner, opts)
            heights[i] = widgets[i]:getSize().h + 1 -- + the inset rule
        end
    end
    local pages = More.paginate(heights, sections, h)
    local pager_h = 0
    if #pages > 1 then
        pager_h = C.px(48)
        pages = More.paginate(heights, sections, h - pager_h)
    end
    self.pages = #pages
    self.page_rows = pages
    if self.page > #pages then self.page = #pages end
    local items, run = {}, {}
    local function close_run()
        if #run > 0 then items[#items + 1] = C.group(theme, w, run) end
        run = {}
    end
    local cont = pages[self.page].continued
    if cont then items[#items + 1] = C.group_header(theme, w, rows[cont].section) end
    for _, idx in ipairs(pages[self.page]) do
        if sections[idx] then
            close_run()
            items[#items + 1] = widgets[idx]
        else
            run[#run + 1] = widgets[idx]
        end
    end
    close_run()
    if #pages <= 1 then return C.top(w, h, C.vgroup(items)) end
    return C.vgroup({
        C.top(w, h - pager_h, C.vgroup(items)),
        C.pager(theme, w, self.page, self.pages, function(p) self:on_page(p - self.page) end),
    })
end

function More:build(w, h)
    if C.style.mela then return self:build_mela(w, h) end
    local theme = self.app.theme
    local rows = self:rows()
    local widgets, heights, sections = {}, {}, {}
    for i, r in ipairs(rows) do
        local wd
        if r.section then
            wd = C.vgroup({ C.vspace(C.px(4)),
                C.hgroup({ C.hspace(C.px(16)), C.left(w, C.px(40), C.text(theme, r.section, 16, { bold = true, color = theme.text2 })) }) })
            sections[i] = true
        else
            local opts = r
            if r.icon then
                opts = {}
                for k, v in pairs(r) do opts[k] = v end
                opts.leading, opts.leading_w = C.icon(theme, r.icon, C.px(24)), C.px(40)
            end
            wd = C.vgroup({ C.row(theme, w, opts), C.separator(theme, w) })
        end
        widgets[i], heights[i] = wd, wd:getSize().h
    end
    local pages = More.paginate(heights, sections, h)
    local pager_h = 0
    if #pages > 1 then
        pager_h = C.px(48)
        pages = More.paginate(heights, sections, h - pager_h)
    end
    self.pages = #pages
    self.page_rows = pages
    if self.page > #pages then self.page = #pages end
    local items = {}
    local cont = pages[self.page].continued
    if cont then items[#items + 1] = widgets[cont] end
    for _, idx in ipairs(pages[self.page]) do items[#items + 1] = widgets[idx] end
    if #pages <= 1 then return C.top(w, h, C.vgroup(items)) end
    return C.vgroup({
        C.top(w, h - pager_h, C.vgroup(items)),
        C.pager(theme, w, self.page, self.pages, function(p) self:on_page(p - self.page) end),
    })
end

return More
