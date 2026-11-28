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

local function on_off(v) return v and "Attivo" or "Disattivo" end

function More:choose_folder(title, current, on_choose)
    local UIManager = require("ui/uimanager")
    local PathChooser = require("ui/widget/pathchooser")
    UIManager:show(PathChooser:new({
        title = title,
        path = current,
        select_directory = true,
        select_file = false,
        onConfirm = function(path) on_choose(path) end,
    }))
end

function More:rows()
    local app, ctx = self.app, self.app.ctx
    local s = ctx.settings
    local rows = {}
    local function section(title) rows[#rows + 1] = { section = title } end
    local function row(t) rows[#rows + 1] = t end

    section("Aspetto")
    row({ title = "Tema", right = Theme.PALETTES[s:get("theme")].name, callback = function()
        local items = {}
        for _, id in ipairs(Theme.ORDER) do
            items[#items + 1] = { text = (s:get("theme") == id and "✓ " or "") .. Theme.PALETTES[id].name, callback = function() app:set_theme(id) end }
        end
        app:menu("Tema dell'interfaccia", items)
    end })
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

    section("Lettura")
    row({ title = "Manga da destra a sinistra", subtitle = "Si applica ai capitoli aperti per la prima volta",
        right = on_off(s:get("manga_rtl")), callback = function() s:set("manga_rtl", not s:get("manga_rtl")) s:save() app:refresh() end })
    row({ title = "Torna a Tascabile dopo la lettura", right = on_off(s:get("return_after_reading")),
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

    section("Download")
    local queue = ctx.queue
    row({ title = "Coda dei download", right = #queue:jobs() .. (queue.paused and " · in pausa" or ""),
        callback = function() app:push(require("tascabile/ui/screens/downloads").new(app)) end })
    row({ title = "Cartella dei download", subtitle = ctx:download_dir(), callback = function()
        self:choose_folder("Cartella dei download", ctx:download_dir(), function(path)
            s:set("download_dir", path) s:save() app:refresh()
        end)
    end })
    row({ title = "Cache per la lettura online", right = s:get("online_cache_mb") .. " MB", callback = function()
        local items = {}
        for _, mb in ipairs({ 100, 300, 600, 1000 }) do
            items[#items + 1] = { text = mb .. " MB", callback = function()
                s:set("online_cache_mb", mb) s:save() queue:evict_online(mb) app:refresh()
            end }
        end
        items[#items + 1] = { text = "Svuota ora", callback = function()
            local removed = queue:evict_online(0) app:toast(removed .. " capitoli rimossi dalla cache") app:refresh()
        end }
        app:menu("Cache online", items)
    end })
    row({ title = "Spazio libero minimo", right = s:get("min_free_mb") .. " MB", callback = function()
        local items = {}
        for _, mb in ipairs({ 100, 200, 500, 1000 }) do
            items[#items + 1] = { text = mb .. " MB", callback = function() s:set("min_free_mb", mb) s:save() app:refresh() end }
        end
        app:menu("Spazio libero da lasciare", items)
    end })

    section("Fonti")
    row({ title = "Gestione delle fonti", subtitle = "MangaWorld, WeebCentral, Read Comics Online",
        callback = function() app:push(require("tascabile/ui/screens/sources").new(app)) end })

    section("Dati")
    row({ title = "Importa una cartella di file", subtitle = "CBZ, CBR e PDF già presenti sul dispositivo", callback = function()
        self:choose_folder("Cartella da importare", ctx:download_dir(), function(path)
            local Importer = require("tascabile/storage/importer")
            local series, files = Importer.import_folder(ctx.library, path)
            app:toast(series .. " serie e " .. files .. " file importati", 3)
            app:refresh()
        end)
    end })
    row({ title = "Crea un backup", subtitle = "Libreria, progressi e raccolte", callback = function()
        local path = ctx:download_dir() .. "/Tascabile-backup-" .. os.date("%Y%m%d-%H%M%S") .. ".lua"
        require("tascabile/util/fs").mkdirp(ctx:download_dir())
        local ok, err = ctx.library:backup_to(path)
        app:alert(ok and ("Backup salvato in:\n" .. path) or ("Backup non riuscito: " .. tostring(err)))
    end })
    row({ title = "Ripristina un backup", callback = function()
        local UIManager = require("ui/uimanager")
        local PathChooser = require("ui/widget/pathchooser")
        UIManager:show(PathChooser:new({
            title = "Scegli il file di backup",
            path = ctx:download_dir(),
            select_directory = false, select_file = true,
            file_filter = function(name) return name:match("^Tascabile%-backup.*%.lua$") ~= nil end,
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

    section("Informazioni")
    row({ title = "Tascabile E-Ink", right = "v" .. ctx.VERSION, chevron = false })
    row({ title = "Aggiornamenti", subtitle = "Scarica le nuove versioni solo da GitHub Releases del progetto", chevron = false })
    return rows
end

function More:on_page(delta)
    local target = self.page + delta
    if target < 1 or target > (self.pages or 1) then return end
    self.page = target
    self.app:refresh("flip")
end

function More:build(w, h)
    local theme = self.app.theme
    local rows = self:rows()
    local pager_h = C.px(48)
    -- paginate by height: sections are 40px, rows 64px
    local pages, current, used = { {} }, 1, 0
    for _, r in ipairs(rows) do
        local rh = r.section and C.px(44) or (C.px(r.subtitle and 64 or 52) + 1)
        if used + rh > h - pager_h and #pages[current] > 0 then
            current = current + 1
            pages[current] = {}
            used = 0
        end
        pages[current][#pages[current] + 1] = r
        used = used + rh
    end
    self.pages = #pages
    if self.page > #pages then self.page = #pages end
    local items = {}
    for _, r in ipairs(pages[self.page]) do
        if r.section then
            items[#items + 1] = C.vspace(C.px(4))
            items[#items + 1] = C.hgroup({ C.hspace(C.px(16)), C.left(w, C.px(40), C.text(theme, r.section, 16, { bold = true, color = theme.text2 })) })
        else
            items[#items + 1] = C.row(theme, w, r)
            items[#items + 1] = C.separator(theme, w)
        end
    end
    return C.vgroup({
        C.left(w, h - pager_h, C.vgroup(items)),
        C.pager(theme, w, self.page, self.pages, function(p) self:on_page(p - self.page) end),
    })
end

return More
