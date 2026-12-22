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
    local self = setmetatable({ app = app, query = query, scope = scope or "all", groups = {},
        is_search_result = true }, Search)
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
    group.loading, group.error = true, nil
    app:task(self, function()
        return source:search(query, 1, {})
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
-- «Mostra tutti ›» nella didascalia: S-07, la stessa parola).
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
    return Grid.library_mark(self.app.ctx, item, source.id)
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
            local header = C.group_header(theme, w, label, "Mostra tutti ›")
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
                local path = app:cover_path(self, item.cover_url, Grid.referer_for(item.source or source.id), item.source or source.id)
                rows[#rows + 1] = C.row(theme, inner, { title = item.title, subtitle = item.subtitle,
                    right = self:library_mark(item, source), height = row_h, leading = C.cover(theme, path, thumb_w, thumb_h, ""), leading_w = thumb_w + C.px(12),
                    callback = function() app:open_series(item) end, hold = function() Grid.hold_menu(app, item) end })
            end
            if more and not compact then
                rows[#rows + 1] = C.row(theme, inner, { title = "Mostra tutti", height = C.px(52), callback = show_all })
            end
        end
        items[#items + 1] = C.group(theme, w, rows)
    end
    return C.vgroup(items)
end

--- 0.45.0 («Mela × giornale»): per ogni fonte l'etichetta col numero dei risultati e
-- «Mostra tutti ›», sotto una fila di copertine (come «Le tue serie qui» di Esplora):
-- più risultati a colpo d'occhio dell'elenco. Ricerca in corso, errori (con «Riprova») e
-- «Nessun risultato» restano una riga di testo. nil se le copertine verrebbero troppo
-- basse: allora resta l'elenco (build_mela).
Search.STRIP_MIN = 90 -- dp
Search.STRIP_CELL = 96 -- dp: larghezza minima di una copertina

function Search:build_strips(w, h)
    local app, theme = self.app, self.app.theme
    local pad = C.page_pad(C.px(16))
    local inner = w - pad * 2
    local label_h = C.section_label_h()
    local after_label, block_gap, line_h = C.px(8), C.px(14), C.px(52)
    local caption_h = C.px(6) + C.text(theme, "Ag", 15, { bold = true }):getSize().h
        + C.text(theme, "Ag", 13):getSize().h
    local with, fixed = 0, C.px(6)
    for _, group in ipairs(self.groups) do
        fixed = fixed + label_h + after_label + block_gap
        if group.result and #group.result.items > 0 and not group.loading and not group.error then
            with = with + 1
        else
            fixed = fixed + line_h
        end
    end
    if with == 0 then return nil end
    local sgap = C.px(12)
    local cols = math.max(3, math.min(6, math.floor((inner + sgap) / (C.px(Search.STRIP_CELL) + sgap))))
    local cell_w = math.floor((inner - sgap * (cols - 1)) / cols)
    local cover_h = math.min(math.floor(cell_w * 1.5), math.floor((h - fixed) / with) - caption_h)
    if cover_h < C.px(Search.STRIP_MIN) then return nil end
    if cover_h < math.floor(cell_w * 1.5) then
        -- lower covers are narrower too (2:3): more of them in the row
        cols = math.max(cols, math.min(8, math.floor((inner + sgap) / (math.floor(cover_h / 1.5) + sgap))))
        cell_w = math.min(math.floor((inner - sgap * (cols - 1)) / cols), math.floor(cover_h / 1.5))
    end
    local spacing = cols > 1 and math.floor((inner - cell_w * cols) / (cols - 1)) or 0
    local L = { cell_w = cell_w, cover_h = cover_h, cell_h = cover_h + caption_h }
    local items = { C.vspace(C.px(6)) }
    local function line(widget) return C.hgroup({ C.hspace(pad), C.left(inner, line_h, widget) }) end
    for _, group in ipairs(self.groups) do
        local source = group.source
        local count = group.result and #group.result.items or 0
        local label = source.name
        if count > 0 then
            label = label .. " · " .. count .. ((group.result.has_more and "+") or "") .. (count == 1 and " risultato" or " risultati")
        end
        local more = count > 0 and (count > cols or group.result.has_more)
        local function show_all()
            local Catalog = require("tascabile/ui/screens/catalog")
            app:push(Catalog.new(app, { source = source, query = self.query }))
        end
        items[#items + 1] = C.hgroup({ C.hspace(pad), C.section_label(theme, inner, label,
            more and "Mostra tutti ›" or nil, more and show_all or nil) })
        items[#items + 1] = C.vspace(after_label)
        if group.loading then
            items[#items + 1] = line(C.text(theme, "Ricerca in corso…", 16, { color = theme.text2 }))
        elseif group.error then
            local msg = C.error_title(group.error, "Ricerca non riuscita") .. ": " .. (group.error.message or "Errore")
            local t = C.textbox(theme, msg .. " · Riprova", inner, 14, { height = line_h })
            items[#items + 1] = C.tap(line(t), function() self:retry(group) end, nil, w, line_h)
        elseif count == 0 then
            items[#items + 1] = line(C.text(theme, "Nessun risultato", 16, { color = theme.text2 }))
        else
            local marked = Grid.mark_library(app.ctx, group.result.items, source.id)
            local cells = { C.hspace(pad) }
            for i = 1, math.min(cols, count) do
                if i > 1 then cells[#cells + 1] = C.hspace(spacing) end
                cells[#cells + 1] = Grid.cell(app, self, marked[i], L, { on_tap = function(it) app:open_series(it) end,
                    on_hold = function(it) Grid.hold_menu(app, it) end })
            end
            items[#items + 1] = C.hgroup(cells, "top")
        end
        items[#items + 1] = C.vspace(block_gap)
    end
    local built = C.vgroup(items, "left")
    if built:getSize().h > h then return nil end
    return built
end

function Search:build(w, h)
    local app, theme = self.app, self.app.theme
    local offline = self:common_offline_error()
    if offline then
        return C.error_state(theme, w, h, offline, {
            retry = function() self:retry_all() end,
            downloaded = function() app:push(require("tascabile/ui/screens/downloads").new(app)) end,
        })
    end
    if #self.groups == 0 then
        return C.empty_state(theme, w, h, "Nessuna fonte attiva", "Attiva una fonte in " .. app:settings_path("Fonti") .. ".")
    end
    -- X-2: how many sources have answered, and «Annulla», until the last one has
    local waiting = 0
    for _, group in ipairs(self.groups) do if group.loading then waiting = waiting + 1 end end
    if waiting == 0 then return self:build_strips(w, h) or self:build_mela(w, h) end
    local n = #self.groups
    local head = C.wait_line(theme, w, { text = "Cerco · " .. (n - waiting) .. " di " .. n .. (n == 1 and " fonte" or " fonti"),
        fraction = (n - waiting) / n, on_cancel = function() self:cancel_search() end })
    local rest = h - head:getSize().h
    return C.vgroup({ head, self:build_strips(w, rest) or self:build_mela(w, rest) }, "left")
end

--- X-2: «Annulla»: i risultati arrivati restano, le altre fonti offrono «Riprova».
function Search:cancel_search()
    self.app:cancel_tasks(self)
    for _, group in ipairs(self.groups) do
        if group.loading then group.loading, group.error = false, C.cancelled("Ricerca fermata.") end
    end
    self.app:refresh_if_current(self)
end

return Search
