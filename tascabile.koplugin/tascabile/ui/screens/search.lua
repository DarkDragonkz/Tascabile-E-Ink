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
    self.app:online(function()
        for _, group in ipairs(self.groups) do self:run(group) end
    end, function(err) self:set_offline(err) end)
end

--- Ritorno dalla lettura (App:restore): i risultati restano; solo le fonti la cui
-- ricerca era in corso (annullata alla chiusura) vengono interrogate di nuovo.
function Search:on_restore()
    local pending = {}
    for _, group in ipairs(self.groups) do
        if group.loading then pending[#pending + 1] = group end
    end
    if #pending == 0 then return end
    self.app:online(function()
        for _, group in ipairs(pending) do self:run(group) end
    end, function(err) self:set_offline(err) end)
end

--- Il dispositivo è offline: nessuna fonte viene interrogata finché non torna la rete.
function Search:set_offline(err)
    for _, group in ipairs(self.groups) do group.loading, group.error = false, err end
end

--- Errore comune a tutte le fonti (offline): una pagina sola invece di N righe uguali.
function Search:common_offline_error()
    local first = self.groups[1]
    if not first or not C.is_offline_error(first.error) then return nil end
    for _, group in ipairs(self.groups) do
        if not (group.error and group.error.kind == first.error.kind) then return nil end
    end
    return first.error
end

function Search:retry_all()
    self.app:online(function()
        for _, group in ipairs(self.groups) do self:run(group) end
        self.app:refresh()
    end, function(err) self:set_offline(err) self.app:refresh() end)
end

--- Cerca in una fonte (anche di nuovo, con «Riprova» dopo un errore).
function Search:run(group)
    local app = self.app
    local source, query = group.source, self.query
    local show_adult = app.ctx.settings:show_adult(source.id)
    group.loading, group.error = true, nil
    app:task(self, function()
        return source:search(query, 1, {}, { show_adult = show_adult })
    end, function(result, err)
        group.loading = false
        group.result = result
        group.error = err
        app:refresh_soon(self)
    end)
end

function Search:retry(group)
    self.app:online(function()
        self:run(group)
        self.app:refresh()
    end, function(err) group.loading, group.error = false, err self.app:refresh() end)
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

--- §23: righe di risultati per fonte che entrano in `free` righe. Ognuna ne ha
-- almeno una; le altre vanno a turno alle fonti che hanno ancora risultati da
-- mostrare (al massimo `cap`), così lo spazio libero non resta vuoto quando
-- una fonte ha un risultato solo o un errore.
function Search.share_rows(groups, free, cap)
    local per, want = {}, {}
    local list = {}
    for _, group in ipairs(groups) do
        local count = group.result and #group.result.items or 0
        if count > 0 then
            per[group] = 1
            want[group] = math.min(cap, count)
            list[#list + 1] = group
        end
    end
    free = (free or 0) - #list
    local given = true
    while free > 0 and given do
        given = false
        for _, group in ipairs(list) do
            if free > 0 and per[group] < want[group] then
                per[group] = per[group] + 1
                free = free - 1
                given = true
            end
        end
    end
    return per
end

--- Mela: una didascalia per fonte (nome e numero di risultati) e un gruppo
-- arrotondato con i risultati; in fondo al gruppo «Mostra tutti» (con poco spazio,
-- «Tutti ›» nella didascalia).
function Search:build_mela(w, h)
    local inner = C.group_inner_w(w)
    local row_h = C.px(76)
    local thumb_w, thumb_h = C.px(40), C.px(60)
    -- results per source that fit: headers and one status row per group are fixed
    local fixed, with_results = 0, 0
    for _, group in ipairs(self.groups) do
        fixed = fixed + C.px(44)
        if group.result and #group.result.items > 0 then
            with_results = with_results + 1
            if #group.result.items > 1 or group.result.has_more then fixed = fixed + C.px(52) end
        elseif group.error then
            fixed = fixed + C.px(96) -- title and a message on two lines
        else
            fixed = fixed + C.px(64)
        end
    end
    local per_of = Search.share_rows(self.groups, math.floor((h - fixed) / row_h), PER_GROUP)
    -- the estimate above is only a start: with five sources (MangaDot, 0.30.0) it came out
    -- ~200 px too tall. Measure: take a row from the group with the most; with one row
    -- each, the compact form («Tutti» in the caption, errors on one line).
    local compact = false
    local built = self:_mela_groups(w, inner, row_h, thumb_w, thumb_h, per_of, compact)
    while built:getSize().h > h do
        local victim
        for _, group in ipairs(self.groups) do
            local per = per_of[group]
            if per and per > 1 and (not victim or per >= per_of[victim]) then victim = group end
        end
        if victim then
            per_of[victim] = per_of[victim] - 1
        elseif not compact then
            compact = true
        else
            break
        end
        built = self:_mela_groups(w, inner, row_h, thumb_w, thumb_h, per_of, compact)
    end
    return built
end

--- «In Libreria» per un risultato già nella Libreria, altrimenti nil.
function Search:library_mark(item, source)
    local model = require("tascabile/core/model")
    local entry = item.id and self.app.ctx.library:get(model.series_key(item.source or source.id, item.id))
    return entry and entry.in_library and "In Libreria" or nil
end

function Search:_mela_groups(w, inner, row_h, thumb_w, thumb_h, per_of, compact)
    local app, theme = self.app, self.app.theme
    local items = {}
    for _, group in ipairs(self.groups) do
        local source = group.source
        local count = group.result and #group.result.items or 0
        local label = source.name
        if count > 0 then
            label = label .. " · " .. count .. ((group.result.has_more and "+") or "") .. (count == 1 and " risultato" or " risultati")
        end
        local per = per_of[group] or 1
        local more = count > 0 and (count > per or group.result.has_more)
        local function show_all()
            local Catalog = require("tascabile/ui/screens/catalog")
            app:push(Catalog.new(app, { source = source, query = self.query }))
        end
        if compact and more then
            local header = C.group_header(theme, w, label, "Tutti ›")
            local size = header:getSize()
            items[#items + 1] = C.tap(header, show_all, nil, size.w, size.h)
        else
            items[#items + 1] = C.group_header(theme, w, label)
        end
        local rows = {}
        if group.loading then
            rows[1] = C.row(theme, inner, { title = "Ricerca in corso…", chevron = false, height = C.px(52) })
        elseif group.error then
            rows[1] = C.row(theme, inner, { title = C.error_title(group.error, "Ricerca non riuscita"), subtitle = group.error.message or "Errore",
                subtitle_lines = compact and 1 or 2, right = "Riprova", callback = function() self:retry(group) end })
        elseif count == 0 then
            rows[1] = C.row(theme, inner, { title = "Nessun risultato", chevron = false, height = C.px(52) })
        else
            for i = 1, math.min(per, count) do
                local item = group.result.items[i]
                local path = app:cover_path(self, item.cover_url, Grid.referer_for(item.source or source.id))
                rows[#rows + 1] = C.row(theme, inner, { title = item.title, subtitle = item.subtitle,
                    right = self:library_mark(item, source), height = row_h, leading = C.cover(theme, path, thumb_w, thumb_h, ""), leading_w = thumb_w + C.px(12),
                    callback = function() app:open_series(item) end })
            end
            if more and not compact then
                rows[#rows + 1] = C.row(theme, inner, { title = "Mostra tutti", height = C.px(52), callback = show_all })
            end
        end
        items[#items + 1] = C.group(theme, w, rows)
    end
    return C.vgroup(items)
end

function Search:build(w, h)
    local app, theme = self.app, self.app.theme
    local offline = self:common_offline_error()
    if offline then
        return C.error_state(theme, w, h, offline, {
            retry = function() self:retry_all() end,
            library = function() app:open_section("library") end,
        })
    end
    if C.style.mela and #self.groups > 0 then return self:build_mela(w, h) end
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
            for i = 1, math.min(per_group, count) do
                local item = group.result.items[i]
                local mark = self:library_mark(item, source)
                if mark then
                    local copy = {}
                    for k, v in pairs(item) do copy[k] = v end
                    copy.badge = mark
                    item = copy
                end
                shown[i] = item
            end
            items[#items + 1] = (Grid.build_list(app, self, shown, 1, w, C.px(97) * per_group, {
                on_tap = function(item) app:open_series(item) end,
            }))
        end
        items[#items + 1] = C.vspace(C.px(10))
    end
    if #self.groups == 0 then
        return C.empty_state(theme, w, h, "Nessuna fonte attiva", "Attiva una fonte in " .. app:settings_path("Fonti", "Gestione delle fonti") .. ".")
    end
    return C.vgroup(items)
end

return Search
