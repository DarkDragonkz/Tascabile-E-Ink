--[[--
Catalogo o ricerca di una singola fonte: griglia paginata, filtri e
caricamento incrementale delle pagine del sito (una richiesta alla volta,
solo quando serve). I risultati restano in memoria finché la schermata è
aperta, così tornare indietro non rifà le richieste.
]]

local C = require("tascabile/ui/components")
local Grid = require("tascabile/ui/grid")

local Catalog = {}
Catalog.__index = Catalog

--- @param opts { source, listing = {id,title} | nil, query = string | nil, filters = {} }
function Catalog.new(app, opts)
    local self = setmetatable({
        app = app,
        source = opts.source,
        listing = opts.listing,
        query = opts.query,
        filters = opts.filters or {},
        items = {},
        seen = {},
        site_page = 0,
        has_more = true,
        page = 1,
        loading = false,
        error = nil,
    }, Catalog)
    self.title = opts.query and ("“" .. opts.query .. "”") or (opts.listing and opts.listing.title or opts.source.name)
    self.is_search_result = opts.query ~= nil -- S-06: a new search takes its place
    return self
end

function Catalog:top_bar()
    local actions = {}
    if self.source.filters and #self.source.filters > 0 then
        actions[#actions + 1] = { icon = "filter", callback = function() self:edit_filters() end }
    end
    actions[#actions + 1] = { icon = "search", callback = function() self:search_here() end }
    -- TE-031/032: a search inside one source says which source it is
    return { title = self.title, trailing = self.query and self.source.name or nil, actions = actions }
end

function Catalog:on_enter()
    self:load_more()
end

function Catalog:search_here()
    local app = self.app
    app:prompt("Cerca in " .. self.source.name, self.query or "", "Titolo", "Cerca", function(q)
        q = (q or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if q == "" then return end
        app:open_search(Catalog.new(app, { source = self.source, query = q, filters = self.filters }))
    end)
end

function Catalog:reset()
    self.app:cancel_tasks(self)
    self.items, self.seen = {}, {}
    self.site_page, self.has_more, self.page, self.error, self.loading = 0, true, 1, nil, false
    self.empty_run, self.stalled = 0, false
    self:load_more()
end

function Catalog:per_page()
    local cols = self.app.ctx.settings:get("library_columns")
    return self.layout_per_page or cols * 3, cols
end

-- site pages the 18+ filter emptied, asked in a row without a tap
Catalog.MAX_EMPTY_RUN = 3

--- Carica la pagina successiva del sito.
function Catalog:load_more()
    if self.loading or not self.has_more then return end
    self.loading = true
    self.error = nil
    local app = self.app
    local source, listing, query, filters = self.source, self.listing, self.query, self.filters
    local site_page = self.site_page + 1
    local gen = (self.net_gen or 0) + 1
    self.net_gen = gen
    app:online(function()
        -- a newer «Riprova» (or leaving the screen) supersedes this request
        if self.net_gen ~= gen or self.left then return end
        self.loading, self.error = true, nil
        app:task(self, function()
            if query then return source:search(query, site_page, filters) end
            return source:catalog(listing.id, site_page, filters)
        end, function(result, err)
            self.loading = false
            if not result then
                self.error = err or { message = "Errore sconosciuto." }
            else
                self.site_page = site_page
                -- a page whose titles were all filtered out or already shown (site_count) is not the end of the list
                self.has_more = result.has_more and (#result.items > 0 or (result.site_count or 0) > 0)
                local added = 0
                for _, item in ipairs(result.items) do
                    if not self.seen[item.key] then
                        self.seen[item.key] = true
                        self.items[#self.items + 1] = item
                        added = added + 1
                    end
                end
                -- nothing to show from this page: ask the next one at once, a few times,
                -- then stop and offer «Carica altri» (never «Caricamento…» with no request)
                self.empty_run = added > 0 and 0 or (self.empty_run or 0) + 1
                self.stalled = false
                if added == 0 and self.has_more and not self.left then
                    if self.empty_run < Catalog.MAX_EMPTY_RUN then
                        return self:load_more()
                    end
                    self.stalled = true
                end
            end
            app:refresh_if_current(self)
        end)
    end, function(err)
        self.loading, self.error = false, err
    end)
    app:refresh_if_current(self)
end

function Catalog:page_count()
    local per = self:per_page()
    local pages = math.max(1, math.ceil(#self.items / per))
    if self.has_more then pages = pages + 1 end
    return pages
end

function Catalog:on_page(delta)
    local per = self:per_page()
    local target = self.page + delta
    if target < 1 then return end
    if (target - 1) * per >= #self.items then
        -- 0.38.3: past the end of a finished list the page does not change: no redraw
        if not self.has_more then return end
        self.page = target
        self:load_more()
        return self.app:refresh("page")
    end
    self.page = target
    -- prefetch the next site page when the user reaches the last loaded page
    if target * per >= #self.items and self.has_more then self:load_more() end
    self.app:refresh("page")
end

function Catalog:edit_filters()
    local app = self.app
    local items = {}
    for _, def in ipairs(self.source.filters) do
        local current = self.filters[def.id]
        local current_label = "Qualsiasi"
        for _, opt in ipairs(def.options) do
            if opt[1] == current then current_label = opt[2] end
        end
        items[#items + 1] = { text = def.title .. ": " .. current_label, callback = function()
            -- V-02: the current value ticked
            local choices = { { text = (current == nil and "✓ " or "") .. "Qualsiasi", callback = function() self.filters[def.id] = nil self:reset() end } }
            for _, opt in ipairs(def.options) do
                choices[#choices + 1] = { text = (opt[1] == current and "✓ " or "") .. opt[2], callback = function() self.filters[def.id] = opt[1] self:reset() end }
            end
            app:menu(def.title, choices)
        end }
    end
    items[#items + 1] = { text = "Azzera filtri", callback = function() self.filters = {} self:reset() end }
    app:menu("Filtri · " .. self.source.name, items)
end

function Catalog:build(w, h)
    local app, theme = self.app, self.app.theme
    local pager_h = C.px(48)
    local cols = Grid.columns(w, app.ctx.settings:get("library_columns"), h)
    local L = Grid.layout(w, h - pager_h, cols)
    self.layout_per_page = L.per_page
    local per = L.per_page
    local first = (self.page - 1) * per + 1

    if #self.items < first then
        if self.error then
            return C.error_state(theme, w, h, self.error, {
                retry = function()
                    self.has_more = true
                    self:load_more()
                end,
                downloaded = function() app:push(require("tascabile/ui/screens/downloads").new(app)) end,
            })
        end
        if self.stalled and not self.loading then
            return C.empty_state(theme, w, h, "Nessun titolo in queste pagine",
                self.source.hides_adult
                    and "Le ultime pagine del sito avevano solo titoli già mostrati o segnati dal sito come per adulti, che Tascabile non mostra."
                    or "Le ultime pagine del sito avevano solo titoli già mostrati.",
                "Carica altri", function()
                    self.empty_run, self.stalled = 0, false
                    self:load_more()
                end)
        end
        if self.loading or self.has_more then
            return C.empty_state(theme, w, h, "Caricamento…", self.source.name)
        end
        return C.empty_state(theme, w, h, "Nessun risultato",
            self.query and "Prova con un altro titolo o con meno filtri." or "Questa lista è vuota.")
    end
    return (C.paged(theme, w, h, function(body_h)
        self.layout_per_page = Grid.layout(w, body_h, cols).per_page
        local items = self.items
        if self.query then items = Grid.mark_library(app.ctx, items, self.source and self.source.id) end
        local grid = Grid.build(app, self, items, self.page, w, body_h, cols, {
            on_tap = function(item) app:open_series(item) end,
        })
        return grid, self:page_count()
    end, function() return self.page end, function(p) self:on_page(p - self.page) end))
end

return Catalog
