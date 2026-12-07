--[[--
Altro: impostazioni, download, fonti, dati (backup, ripristino, esportazione,
importazione di file locali) e informazioni sulla versione.
]]

local C = require("tascabile/ui/components")
local Theme = require("tascabile/ui/theme")

local More = {}
More.__index = More

function More.new(app)
    return setmetatable({ app = app, title = "Altro", page = 1 }, More)
end

--- Inside LibriMela «Altro» is LibriMela's own screen (I-05): here these are
-- Tascabile's settings. Decided at drawing time: the window joins LibriMela in `show`.
function More:top_bar()
    local hub = self.app and self.app.hub and self.app:hub()
    self.title = hub and "Impostazioni Tascabile" or "Altro"
    return { title = self.title }
end

local function on_off(v) return v and "Attivo" or "Disattivo" end

function More:choose_folder(title, current, on_choose)
    local PathChooser = require("ui/widget/pathchooser")
    require("tascabile/ui/present").show(PathChooser:new({
        title = title,
        path = current,
        select_directory = true,
        covers_fullscreen = true, -- LibriMela's top drawer (ui/present.lua)
        select_file = false,
        onConfirm = function(path) on_choose(path) end,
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
            if not healthy then return nil, herr end
            return gateway:status()
        end, function(status, err)
            if not status then return app:alert(err and err.message or "Network Gateway: errore") end
            local lines, rco, no_images = {}, false, {}
            for _, src in ipairs(type(status.sources) == "table" and status.sources or {}) do
                if type(src) == "table" and type(src.id) == "string" then
                    local state = src.enabled == true and (src.images == true and " — attiva, immagini comprese" or " — attiva")
                        or " — non attiva"
                    lines[#lines + 1] = "• " .. src.id .. state
                    if src.id == "readcomicsonline" and src.enabled == true then rco = true end
                    -- sources whose images need the gateway, on a server without the image route
                    for _, own in ipairs(ctx:all_sources()) do
                        if own.gateway_id == src.id and own.gateway_images and src.enabled == true and src.images ~= true then
                            no_images[#no_images + 1] = own.name
                        end
                    end
                end
            end
            app:alert("Network Gateway raggiungibile e token accettato.\n\nFonti del registro:\n"
                .. (#lines > 0 and table.concat(lines, "\n") or "(nessuna)")
                .. (#no_images > 0 and ("\n\n" .. table.concat(no_images, ", ")
                    .. ": il gateway non scarica ancora le immagini. Aggiornalo e ricostruiscilo sul server.") or "")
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

--- Descrizione di "Colori" secondo la scelta e lo schermo.
function More.color_description(screen_color, mode, night)
    if not screen_color then return "Lo schermo mostra solo toni di grigio", "Bianco e nero" end
    if mode == "gray" then
        return "Copertine, icone e accenti in grigio anche sullo schermo a colori", "Bianco e nero"
    end
    return "Copertine e accento a colori" .. (night and "; in modalità notte i colori sono attenuati" or ""), "A colori"
end

function More:rows()
    local app, ctx = self.app, self.app.ctx
    local s = ctx.settings
    local queue = ctx.queue
    local rows = {}
    local function section(title) rows[#rows + 1] = { section = title } end
    local function row(t) rows[#rows + 1] = t end

    -- ------------------------------------------------ Libreria e download
    section("Libreria e download")
    -- every mode: the Home links to it only in the Mela style (B and C had no way in)
    local recent = #ctx.library:history(200)
    row({ title = "Cronologia", subtitle = "I capitoli letti di recente",
        right = recent > 0 and tostring(recent) or "Vuota",
        callback = function() app:push(require("tascabile/ui/screens/history").new(app)) end })
    local pending = queue:pending_count()
    row({ title = "Coda dei download", subtitle = "Anche dall'icona ↓ in Libreria",
        right = (pending > 0 and (pending .. " da scaricare") or "Vuota") .. (queue.paused and " · in pausa" or ""),
        callback = function() app:push(require("tascabile/ui/screens/downloads").new(app)) end })
    row({ title = "Elimina capitoli già letti", subtitle = "In tutte le serie; i progressi restano",
        right = tostring(queue:count_downloads(nil, function(key, id) return ctx.library:is_read(key, id) end)),
        callback = function() require("tascabile/ui/screens/downloads").delete_read({ app = app }) end })
    row({ title = "Cartella dei download", subtitle = ctx:download_dir(), callback = function()
        self:choose_folder("Cartella dei download", ctx:download_dir(), function(path)
            s:set("download_dir", path) s:save() app:refresh()
        end)
    end })
    row({ title = "Cache per la lettura online", subtitle = "Capitoli aperti senza scaricarli",
        right = s:get("online_cache_mb") .. " MB", callback = function()
        local items = {}
        for _, mb in ipairs({ 100, 300, 600, 1000 }) do
            items[#items + 1] = { text = mb .. " MB", callback = function()
                s:set("online_cache_mb", mb) s:save() queue:evict_online(mb) app:refresh()
            end }
        end
        items[#items + 1] = { text = "Svuota ora…", callback = function() require("tascabile/ui/bulk").clear_cache(app) end }
        app:menu("Cache online", items)
    end })
    row({ title = "Spazio libero minimo", subtitle = "I download si fermano sotto questa soglia",
        right = s:get("min_free_mb") .. " MB", callback = function()
        local items = {}
        for _, mb in ipairs({ 100, 200, 500, 1000 }) do
            items[#items + 1] = { text = mb .. " MB", callback = function() s:set("min_free_mb", mb) s:save() app:refresh() end }
        end
        app:menu("Spazio libero da lasciare", items)
    end })
    row({ title = "Importa una cartella di file", subtitle = "CBZ, CBR e PDF già presenti sul dispositivo", callback = function()
        self:choose_folder("Cartella da importare", ctx:download_dir(), function(path)
            local Importer = require("tascabile/storage/importer")
            local series, files = Importer.import_folder(ctx.library, path)
            app:notice(series .. " serie e " .. files .. " file importati", 3)
            app:refresh()
        end)
    end })

    -- ------------------------------------------------------------- Lettura
    section("Lettura")
    row({ title = "Manga da destra a sinistra", subtitle = "Si applica ai capitoli aperti per la prima volta",
        right = on_off(s:get("manga_rtl")), switch = s:get("manga_rtl") and true or false, callback = function() s:set("manga_rtl", not s:get("manga_rtl")) s:save() app:refresh() end })
    row({ title = "Doppie pagine", subtitle = "Immagini larghe divise in due pagine al download",
        right = s:get("spreads") == "split" and "Dividi" or "Lascia intere", callback = function()
        app:menu("Doppie pagine", {
            { text = (s:get("spreads") == "split" and "✓ " or "") .. "Dividi in due pagine (manga: prima la destra)",
              callback = function() s:set("spreads", "split") s:save() app:refresh() end },
            { text = (s:get("spreads") == "keep" and "✓ " or "") .. "Lascia intere",
              callback = function() s:set("spreads", "keep") s:save() app:refresh() end },
        })
    end })
    row({ title = "Fine del capitolo", subtitle = "Cosa mostrare all'ultima pagina",
        right = s:get("chapter_end") == "ask" and "Capitolo successivo" or "Come KOReader", callback = function()
        app:menu("Fine del capitolo", {
            { text = (s:get("chapter_end") == "ask" and "✓ " or "") .. "Proponi il capitolo successivo",
              callback = function() s:set("chapter_end", "ask") s:save() app:refresh() end },
            { text = (s:get("chapter_end") == "koreader" and "✓ " or "") .. "Usa l'azione di fine documento di KOReader",
              callback = function() s:set("chapter_end", "koreader") s:save() app:refresh() end },
        })
    end })
    row({ title = "Barra di stato nei capitoli", subtitle = "Nascosta: la tavola usa tutto lo schermo",
        right = s:get("reader_footer") == "hide" and "Nascosta" or "Come KOReader", callback = function()
        s:set("reader_footer", s:get("reader_footer") == "hide" and "show" or "hide")
        s:save()
        app:refresh()
    end })
    row({ title = "Torna a Tascabile dopo la lettura", subtitle = "Chiudendo il capitolo si riapre la scheda",
        right = on_off(s:get("return_after_reading")), switch = s:get("return_after_reading") and true or false,
        callback = function() s:set("return_after_reading", not s:get("return_after_reading")) s:save() app:refresh() end })
    row({ title = "Contenuti per adulti", subtitle = "Titoli segnalati 18+ dalle fonti",
        right = s:get("show_adult") and "Mostra" or "Nascondi", callback = function()
        if s:get("show_adult") then
            s:set("show_adult", false) s:save() app:refresh()
        else
            app:confirm("Mostrare i titoli che le fonti segnalano come contenuti per adulti?", "Mostra", function()
                s:set("show_adult", true) s:save() app:refresh()
            end)
        end
    end })

    -- ------------------------------------------------------------- Aspetto
    section("Aspetto")
    local Device = require("device")
    local screen_color = Device.screen.isColorEnabled and Device.screen:isColorEnabled() or false
    local desc, value = More.color_description(screen_color, s:get("color_mode"), app.theme and app.theme.night)
    if screen_color then
        row({ title = "Colori", subtitle = desc, right = value, callback = function()
            app:set_color_mode(s:get("color_mode") == "gray" and "auto" or "gray")
        end })
    else
        row({ title = "Colori", subtitle = desc, right = value, chevron = false })
    end
    row({ title = "Refresh completo", subtitle = "Ogni quanti cambi di pagina pulire lo schermo",
        right = s:get("full_refresh_every") == 0 and "Mai" or ("ogni " .. s:get("full_refresh_every")), callback = function()
        local items = {}
        for _, n in ipairs({ 1, 3, 6, 10, 0 }) do
            items[#items + 1] = { text = n == 0 and "Mai" or ("Ogni " .. n), callback = function()
                s:set("full_refresh_every", n) s:save() app:refresh()
            end }
        end
        app:menu("Refresh completo", items)
    end })
    -- style and theme: here without SimpleUI, in "Modalità autonoma" inside it
    if not app.integrated then self:style_rows(row) end

    -- ---------------------------------------------------- Modalità autonoma
    if app.integrated then
        section("Modalità autonoma")
        self:style_rows(row, true)
    end

    -- ------------------------------------------------- Fonti e manutenzione
    section("Fonti e manutenzione")
    row({ title = "Gestione delle fonti", subtitle = "MangaWorld, WeebCentral, Read Comics Online, BatCave",
        callback = function() app:push(require("tascabile/ui/screens/sources").new(app)) end })
    self:gateway_rows(row)
    row({ title = "Crea un backup", subtitle = "Libreria, progressi e raccolte", callback = function()
        local path = ctx:download_dir() .. "/Tascabile-backup-" .. os.date("%Y%m%d-%H%M%S") .. ".lua"
        require("tascabile/util/fs").mkdirp(ctx:download_dir())
        local ok, err = ctx.library:backup_to(path)
        app:alert(ok and ("Backup salvato in:\n" .. path) or ("Backup non riuscito: " .. tostring(err)))
    end })
    row({ title = "Ripristina un backup", subtitle = "Lo stato attuale viene salvato prima", callback = function()
        local PathChooser = require("ui/widget/pathchooser")
        require("tascabile/ui/present").show(PathChooser:new({
            title = "Scegli il file di backup",
            path = ctx:download_dir(),
            select_directory = false, select_file = true,
            covers_fullscreen = true,
            file_filter = function(name)
                return name == "before-restore.lua" or name:match("^Tascabile%-backup.*%.lua$") ~= nil
            end,
            onConfirm = function(file)
                app:confirm("Sostituire libreria e progressi con il backup?\nLo stato attuale viene salvato in before-restore.lua.", "Ripristina", function()
                    local ok, err = ctx.library:restore_from(file)
                    app:alert(ok and "Backup ripristinato." or ("Ripristino non riuscito: " .. tostring(err)))
                    app:refresh()
                end)
            end,
        }))
    end })
    row({ title = "Esporta libreria e progressi (JSON)", callback = function()
        local path = ctx:download_dir() .. "/Tascabile-export-" .. os.date("%Y%m%d-%H%M%S") .. ".json"
        require("tascabile/util/fs").mkdirp(ctx:download_dir())
        local ok, err = ctx.library:export_json(path)
        app:alert(ok and ("Esportazione salvata in:\n" .. path) or ("Esportazione non riuscita: " .. tostring(err)))
    end })
    row({ title = "Tascabile E-Ink", right = "v" .. ctx.VERSION, chevron = false })
    row({ title = "Controlla aggiornamenti", subtitle = "Da GitHub Releases, con verifica SHA-256",
        callback = function() require("tascabile/core/updater").check_now(app) end })
    row({ title = "Controllo automatico", subtitle = "All'apertura, una volta al giorno, solo con il Wi-Fi acceso",
        right = s:get("update_check") == false and "Spento" or "Attivo", switch = s:get("update_check") ~= false,
        callback = function()
        s:set("update_check", s:get("update_check") == false)
        s:save()
        app:refresh()
    end })
    return rows
end

--- Stile e tema. Dentro SimpleUI valgono solo quando Tascabile è aperto senza SimpleUI.
function More:style_rows(row, standalone_only)
    local app, s = self.app, self.app.ctx.settings
    local Style = require("tascabile/ui/style")
    local style = Style.get(s:get("style"))
    local host = app.host_name or "SimpleUI"
    row({ title = standalone_only and ("Stile senza " .. host) or "Stile", subtitle = style.hint,
        right = style.letter .. " · " .. style.name, callback = function()
        local items = {}
        for _, id in ipairs(Style.ORDER) do
            local def = Style.DEFS[id]
            items[#items + 1] = { text = (s:get("style") == id and "✓ " or "") .. def.letter .. " · " .. def.name .. " — " .. def.hint,
                callback = function() app:set_style(id) end }
        end
        app:menu("Stile dell'interfaccia (cambia anche tema e vista della libreria)", items)
    end })
    row({ title = standalone_only and ("Tema senza " .. host) or "Tema", right = Theme.PALETTES[s:get("theme")].name, callback = function()
        local items = {}
        for _, id in ipairs(Theme.ORDER) do
            items[#items + 1] = { text = (s:get("theme") == id and "✓ " or "") .. Theme.PALETTES[id].name, callback = function() app:set_theme(id) end }
        end
        app:menu("Tema dell'interfaccia", items)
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
function More.paginate(heights, sections, avail)
    local pages, current, used = { {} }, 1, 0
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
        end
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
            wd = C.vgroup({ C.row(theme, w, r), C.separator(theme, w) })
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
    for _, idx in ipairs(pages[self.page]) do items[#items + 1] = widgets[idx] end
    if #pages <= 1 then return C.top(w, h, C.vgroup(items)) end
    return C.vgroup({
        C.top(w, h - pager_h, C.vgroup(items)),
        C.pager(theme, w, self.page, self.pages, function(p) self:on_page(p - self.page) end),
    })
end

return More
