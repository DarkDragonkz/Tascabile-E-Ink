--[[--
Ricerca globale: interroga tutte le fonti attive (o una sola) e mostra i
risultati raggruppati per fonte. Ogni fonte ha il proprio stato (caricamento,
errore, risultati): una fonte lenta o bloccata non nasconde le altre.
]]

local C = require("tascabile/ui/components")
local Grid = require("tascabile/ui/grid")

local Search = {}
Search.__index = Search

local PER_GROUP = 3

function Search.new(app, query, scope)
    local self = setmetatable({ app = app, query = query, scope = scope or "all", groups = {} }, Search)
    self.title = "“" .. query .. "”"
    for _, source in ipairs(app.ctx:enabled_sources()) do
        if self.scope == "all" or self.scope == source.id then
            self.groups[#self.groups + 1] = { source = source, loading = true }
        end
    end
    return self
end

function Search:top_bar()
    return { title = self.title, actions = { { icon = "search", callback = function()
        require("tascabile/ui/screens/explore").global_search(self.app, self.scope)
    end } } }
end

function Search:on_enter()
    local app = self.app
    local show_adult = app.ctx.settings:get("show_adult")
    app:online(function()
        for _, group in ipairs(self.groups) do
            local source, query = group.source, self.query
            app:task(self, function()
                return source:search(query, 1, {}, { show_adult = show_adult })
            end, function(result, err)
                group.loading = false
                group.result = result
                group.error = err
                app:refresh_soon(self)
            end)
        end
    end)
end

--- Risultati per fonte che entrano in `h`: 3 con poche fonti, meno con quattro o più
-- (con BatCave le fonti sono quattro e la ricerca usciva dallo schermo).
function Search:per_group(h)
    local with_results, fixed = 0, 0
    for _, group in ipairs(self.groups) do
        fixed = fixed + C.px(66) -- title + gap
        if group.result and #group.result.items > 0 then
            with_results = with_results + 1
        else
            fixed = fixed + C.px(90) -- loading, error text or "no results"
        end
    end
    if with_results == 0 then return PER_GROUP end
    local per = math.floor((h - fixed) / (with_results * C.px(97)))
    return math.max(1, math.min(PER_GROUP, per))
end

function Search:build(w, h)
    local app, theme = self.app, self.app.theme
    local items = {}
    local per_group = self:per_group(h)
    for _, group in ipairs(self.groups) do
        local source = group.source
        local count = group.result and #group.result.items or 0
        local more = group.result and (count > per_group or group.result.has_more)
        items[#items + 1] = C.section_title(theme, w, source.name, more and "Tutti" or nil, function()
            local Catalog = require("tascabile/ui/screens/catalog")
            app:push(Catalog.new(app, { source = source, query = self.query }))
        end)
        if group.loading then
            items[#items + 1] = C.row(theme, w, { title = "Ricerca in corso…", chevron = false, height = C.px(48) })
        elseif group.error then
            items[#items + 1] = C.hgroup({ C.hspace(C.px(16)),
                C.textbox(theme, group.error.message or "Errore", w - C.px(32), 15, { color = theme.text2 }) })
        elseif count == 0 then
            items[#items + 1] = C.row(theme, w, { title = "Nessun risultato", chevron = false, height = C.px(48) })
        else
            local shown = {}
            for i = 1, math.min(per_group, count) do shown[i] = group.result.items[i] end
            items[#items + 1] = (Grid.build_list(app, self, shown, 1, w, C.px(97) * per_group, {
                on_tap = function(item) app:open_series(item) end,
            }))
        end
        items[#items + 1] = C.vspace(C.px(10))
    end
    if #self.groups == 0 then
        return C.empty_state(theme, w, h, "Nessuna fonte attiva", "Attiva una fonte in Altro → Gestione delle fonti.")
    end
    return C.vgroup(items)
end

return Search
