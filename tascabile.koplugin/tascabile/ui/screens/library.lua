--[[--
Libreria: griglia (2 o 3 colonne) o elenco, filtri (preferiti, stati di
lettura, manga/comics, scaricati, raccolte, fonte) e ordinamenti.
Funziona interamente offline.
]]

local C = require("tascabile/ui/components")
local Grid = require("tascabile/ui/grid")
local Library = require("tascabile/storage/library")
local Bulk = require("tascabile/ui/bulk")

local Screen = {}
Screen.__index = Screen

local FILTERS = {
    { id = "all", label = "Tutti" },
    { id = "favorites", label = "Preferiti" },
    { id = "reading", label = "In lettura" },
    { id = "plan", label = "Da leggere" },
    { id = "paused", label = "In pausa" },
    { id = "completed", label = "Completati" },
    { id = "dropped", label = "Abbandonati" },
    { id = "manga", label = "Manga" },
    { id = "comic", label = "Comics" },
    { id = "downloaded", label = "Scaricati" },
}

function Screen.new(app)
    return setmetatable({ app = app, title = "Libreria", page = 1 }, Screen)
end

function Screen:filter_label(id)
    for _, f in ipairs(FILTERS) do
        if f.id == id then return f.label end
    end
    if id:match("^collection:") then return id:sub(12) end
    if id:match("^source:") then
        local s = self.app.ctx:source(id:sub(8))
        local gone = not s and self.app.ctx:gone(id:sub(8))
        return s and s.name or (gone and gone.name) or (id:sub(8) == "local" and "File locali" or id:sub(8))
    end
    return "Tutti"
end

function Screen:top_bar()
    local app = self.app
    return {
        title = "Libreria",
        actions = {
            { icon = "search", callback = function() require("tascabile/ui/screens/explore").global_search(app) end },
            -- download queue, with the number of chapters still to download
            { icon = "download", count = app.ctx.queue:pending_count(),
              callback = function() app:push(require("tascabile/ui/screens/downloads").new(app)) end },
            { icon = app.ctx.settings:get("library_view") == "grid" and "list" or "grid", callback = function()
                local s = app.ctx.settings
                s:set("library_view", s:get("library_view") == "grid" and "list" or "grid")
                app:save_data(s)
                self.page = 1
                app:refresh("flip")
            end },
        },
    }
end

function Screen:on_show() end

function Screen:entries()
    local s = self.app.ctx.settings
    return self.app.ctx.library:list(s:get("library_filter"), s:get("library_sort"))
end

function Screen:choose_filter()
    local app, s = self.app, self.app.ctx.settings
    local function set(id) s:set("library_filter", id) app:save_data(s) self.page = 1 app:refresh("flip") end
    local items = {}
    for _, f in ipairs(FILTERS) do
        items[#items + 1] = { text = (s:get("library_filter") == f.id and "✓ " or "") .. f.label, callback = function() set(f.id) end }
    end
    for _, name in ipairs(app.ctx.library:collections()) do
        local id = "collection:" .. name
        items[#items + 1] = { text = (s:get("library_filter") == id and "✓ " or "") .. "Raccolta: " .. name, callback = function() set(id) end }
    end
    for _, source in ipairs(app.ctx:all_sources()) do
        local id = "source:" .. source.id
        items[#items + 1] = { text = (s:get("library_filter") == id and "✓ " or "") .. "Fonte: " .. source.name, callback = function() set(id) end }
    end
    items[#items + 1] = { text = (s:get("library_filter") == "source:local" and "✓ " or "") .. "Fonte: File locali", callback = function() set("source:local") end }
    items[#items + 1] = { text = "Gestisci raccolte…", callback = function() self:manage_collections() end }
    app:menu("Mostra", items)
end

function Screen:choose_sort()
    local app, s = self.app, self.app.ctx.settings
    local items = {}
    for _, id in ipairs(Library.SORT_ORDER) do
        items[#items + 1] = { text = (s:get("library_sort") == id and "✓ " or "") .. Library.SORT_LABELS[id], callback = function()
            s:set("library_sort", id) app:save_data(s) self.page = 1 app:refresh("flip")
        end }
    end
    local cols = s:get("library_columns")
    local next_cols = cols >= 4 and 2 or cols + 1
    items[#items + 1] = { text = "Colonne: " .. cols .. " (tocca per " .. next_cols .. ")", callback = function()
        s:set("library_columns", next_cols) app:save_data(s) self.page = 1 app:refresh("flip")
    end }
    app:menu("Ordina per", items)
end

function Screen:manage_collections()
    local app, lib = self.app, self.app.ctx.library
    local items = { { text = "+ Nuova raccolta…", callback = function()
        app:prompt("Nuova raccolta", "", "Nome", "Crea", function(name)
            local ok, err = lib:create_collection(name)
            if not ok then app:notice("Raccolta non creata: " .. tostring(err)) end
            app:save_data(lib)
            app:refresh()
        end)
    end } }
    for _, name in ipairs(lib:collections()) do
        items[#items + 1] = { text = "Elimina “" .. name .. "”", callback = function()
            app:confirm("Eliminare la raccolta “" .. name .. "”? Le serie restano in libreria.", "Elimina", function()
                lib:delete_collection(name)
                if app.ctx.settings:get("library_filter") == "collection:" .. name then app.ctx.settings:set("library_filter", "all") end
                app:save_data(lib)
                app:refresh()
            end, { title = "Elimina raccolta" })
        end }
    end
    app:menu("Raccolte", items)
end

--- Pressione lunga su una serie: le stesse azioni della Libreria unificata di
-- LibriMela (librimela_library.item_actions), più gli stati di lettura in chiaro.
function Screen:entry_menu(entry)
    local app, lib = self.app, self.app.ctx.library
    local items = {}
    local info = require("tascabile/ui/resume").for_series(lib, entry.key)
    if info.enabled then
        items[#items + 1] = { text = info.text, callback = function()
            local Bridge = require("tascabile/reader/bridge")
            local ok, err = Bridge.read(app.ctx, entry.key, info.chapter.id, { app = app })
            if not ok and err then app:alert(err) end
        end }
    end
    items[#items + 1] = { text = "Apri scheda", callback = function() app:open_series(entry) end }
    if (tonumber(entry.new_chapters) or 0) > 0 then
        items[#items + 1] = { text = "Mostra le novità (" .. entry.new_chapters .. ")", callback = function()
            app.chapter_filter = "new"
            app:open_series(entry)
        end }
    end
    if entry.source and entry.source ~= "local" then
        items[#items + 1] = { text = "Scarica capitoli…", callback = function()
            app:open_series(entry)
            local stack = app:stack()
            local top = stack[#stack]
            if top and type(top.download_menu) == "function" then top:download_menu() end
        end }
    end
    items[#items + 1] = { text = entry.favorite and "Togli dai preferiti" or "Aggiungi ai preferiti", callback = function()
        lib:set_favorite(entry.key, not entry.favorite) app:save_data(lib) app:refresh()
    end }
    for _, name in ipairs(lib:collections()) do
        local inside = entry.collections and entry.collections[name]
        items[#items + 1] = { text = (inside and "✓ " or "") .. "Raccolta: " .. name, callback = function()
            lib:set_in_collection(entry.key, name, not inside) app:save_data(lib) app:refresh()
        end }
    end
    for _, status in ipairs(Library.STATUSES) do
        items[#items + 1] = { text = (entry.reading_status == status and "✓ " or "") .. Library.STATUS_LABELS[status], callback = function()
            lib:set_status(entry.key, status) app:save_data(lib) app:refresh()
        end }
    end
    -- TS-UI-06: «Segna tutto come…» and «Elimina capitoli scaricati» as in LibriMela's
    -- unified Library (librimela_library.item_actions) and the series page; marking is
    -- reversible (no confirmation), deleting files asks
    local total, done = tonumber(entry.chapter_count) or 0, tonumber(entry.completed_count) or 0
    if total > 0 and done < total then
        items[#items + 1] = { text = "Segna tutto come letto", callback = function()
            lib:set_read_upto(entry.key, nil, true) app:save_data(lib) app:refresh()
        end }
    end
    if done > 0 then
        items[#items + 1] = { text = "Segna tutto come non letto", callback = function()
            lib:set_read_upto(entry.key, nil, false) app:save_data(lib) app:refresh()
        end }
    end
    local n = entry.source ~= "local" and app.ctx.queue:count_downloads(entry.key) or 0
    if n > 0 then
        items[#items + 1] = { text = "Elimina capitoli scaricati (" .. n .. ")…", callback = function()
            Bulk.delete_downloads(app, entry.key, nil)
        end }
    end
    -- no file is deleted: at once, with a notice
    items[#items + 1] = { text = "Togli dalla Libreria", callback = function()
        Bulk.remove_from_library(app, entry.key)
    end }
    app:menu(entry.title, items, { split = true })
end

function Screen:on_page(delta)
    local target = self.page + delta
    if target < 1 or target > (self.pages or 1) then return end
    self.page = target
    self.app:refresh("flip")
end

--- Riepilogo dell'ultima importazione da AniList (mockup «Libreria»): resta finché
-- non si chiude con un tocco.
function Screen:import_banner(w)
    local tracker = self.app.ctx.tracker
    local last = tracker and tracker.data.last_import
    if type(last) ~= "table" or last.dismissed then return nil end
    local theme = self.app.theme
    local Import = require("tascabile/core/anilist_import")
    local Logos = require("tascabile/ui/logos")
    local h = C.px(52)
    local close = C.text(theme, "Chiudi", 15, { bold = true })
    local cw = close:getSize().w + C.px(24)
    local logo_w = C.px(40)
    local tw = w - C.px(16) - logo_w - cw
    local function dismiss()
        last.dismissed = true
        tracker.store:mark_dirty()
        self.app:save_data(tracker.store)
        self.app:refresh()
    end
    -- the manga not added stay reachable: a tap on the summary lists them
    local left = Import.skipped(last, self.app.ctx.library)
    local has_list = #left.missing + #left.unreachable > 0
    -- counts of what is still missing (added later by hand = no longer counted)
    local shown = setmetatable({ missing = left.missing, unreachable = left.unreachable }, { __index = last })
    local label = Import.summary_text(shown) .. (has_list and " ›" or "")
    local info = C.hgroup({ C.hspace(C.px(16)), C.left(logo_w, h, Logos.widget(theme, "anilist", 28)),
        C.left(tw, h, C.textbox(theme, label, tw, 14, { bold = true, height = C.px(40) })) })
    if not has_list then
        return C.tap(C.hgroup({ info, C.center(cw, h, close) }), dismiss, nil, w, h)
    end
    return C.hgroup({
        C.tap(info, function() self.app:push(require("tascabile/ui/screens/import_missing").new(self.app)) end,
            nil, w - cw, h),
        C.tap(C.center(cw, h, close), dismiss, nil, cw, h),
    })
end

function Screen:build(w, h)
    local app, theme = self.app, self.app.theme
    local s = app.ctx.settings
    local entries = self:entries()
    local bar_h = C.px(56)
    -- V-01: an arrow icon says that the chip opens a choice (no «▾» in the text)
    local filter_chip = C.chip(theme, self:filter_label(s:get("library_filter")), { dropdown = true, callback = function() self:choose_filter() end })
    local sort_chip = C.chip(theme, Library.SORT_LABELS[s:get("library_sort")], { dropdown = true, callback = function() self:choose_sort() end })
    local count = C.text(theme, #entries .. (#entries == 1 and " serie" or " serie"), 14, { color = theme.text2 })
    local bar = C.hgroup({ C.hspace(C.px(16)), filter_chip, C.hspace(C.px(10)), sort_chip, C.hspace(C.px(14)), count })
    local top = C.center(w, bar_h, C.left(w, bar_h, bar))
    local banner = self:import_banner(w)
    if banner then
        top = C.vgroup({ top, banner })
        bar_h = top:getSize().h
    end

    if #entries == 0 then
        local all_empty = #app.ctx.library:list("all") == 0
        return C.vgroup({ top, C.empty_state(theme, w, h - bar_h,
            all_empty and "La libreria è vuota" or "Nessuna serie con questo filtro",
            all_empty and "Aggiungi le serie dalla loro scheda, oppure importa una cartella di CBZ da " .. app:settings_path("Download e archiviazione") .. "." or "Cambia filtro per vedere le altre serie.",
            all_empty and "Esplora" or "Mostra tutti",
            function()
                if all_empty then app:open_section("explore") else s:set("library_filter", "all") app:save_data(s) app:refresh() end
            end) })
    end

    local items = {}
    for _, e in ipairs(entries) do items[#items + 1] = Grid.from_entry(e) end
    local opts = {
        on_tap = function(item) app:open_series(item.entry) end,
        on_hold = function(item) self:entry_menu(item.entry) end,
    }
    -- the user's column choice (with or without LibriMela), reduced only when the
    -- width cannot fit readable covers; the saved preference is not touched
    local cols = Grid.columns(w, s:get("library_columns"), h)
    self.columns = cols
    local body = C.paged(theme, w, h - bar_h, function(body_h)
        local grid, L
        if s:get("library_view") == "list" then
            grid, L = Grid.build_list(app, self, items, self.page, w, body_h, opts)
        else
            grid, L = Grid.build(app, self, items, self.page, w, body_h, cols, opts)
        end
        self.pages = math.max(1, math.ceil(#items / L.per_page))
        if self.page > self.pages then
            self.page = self.pages
            if s:get("library_view") == "list" then
                grid = Grid.build_list(app, self, items, self.page, w, body_h, opts)
            else
                grid = Grid.build(app, self, items, self.page, w, body_h, cols, opts)
            end
        end
        return grid, self.pages
    end, function() return self.page end, function(p) self:on_page(p - self.page) end)
    -- top-aligned: with a few series a vertically centred grid floated mid-screen
    return C.vgroup({ top, body })
end

return Screen
