--[[--
Esplora: le fonti in cima come schede (quella scelta è nera, il numero dice i capitoli
nuovi che arrivano da lì); sotto, la ricerca in tutte le fonti, le tue serie della fonte
scelta in copertina (prima quelle con capitoli nuovi) e i suoi cataloghi a riquadri.
È la base di Tascabile, dentro e fuori LibriMela (0.40.0: niente Home, Libreria e
Cronologia proprie; sono quelle di LibriMela).

0.44.0: mockup «D2» scelto dall'utente il 15/12/2026 («usa bene tutto lo spazio»): lo
spazio che resta sotto le schede va alle copertine e ai riquadri, niente bianco in fondo.
Toccare la scheda già scelta apre la pagina della fonte (`tascabile/ui/screens/source`:
avvisi, ricerca solo lì).
]]

local C = require("tascabile/ui/components")
local Grid = require("tascabile/ui/grid")
local FrameContainer = require("ui/widget/container/framecontainer")
local logger = require("logger")

local Explore = {}
Explore.__index = Explore

--- Icona di ogni catalogo, dal suo id (le fonti chiamano allo stesso modo elenchi simili).
Explore.LISTING_ICONS = {
    latest = "clock", popular = "flame", subscribed = "bookmark", top_rated = "star",
    newest = "plus", recent = "plus", az = "list",
}

function Explore.new(app)
    return setmetatable({ app = app, title = "Esplora" }, Explore)
end

function Explore.open_listing(app, source, listing)
    local Catalog = require("tascabile/ui/screens/catalog")
    app:push(Catalog.new(app, { source = source, listing = listing }))
end

function Explore.open_source(app, source)
    app:push(require("tascabile/ui/screens/source").new(app, source))
end

--- Chiede il testo e mostra i risultati raggruppati per fonte.
function Explore.global_search(app, scope)
    app:prompt("Cerca manga e comics", "", "Titolo", "Cerca", function(query)
        query = (query or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if query == "" then return end
        local Search = require("tascabile/ui/screens/search")
        if app.tab ~= "explore" then app:switch("explore") end
        app:open_search(Search.new(app, query, scope or "all"))
    end)
end

function Explore:top_bar()
    local app = self.app
    if app.hub and app:hub() and #app:stack() == 1 then
        -- inside LibriMela: Download and Tascabile's settings as round buttons (its
        -- bottom bar has no room for them), with their names below (S-14)
        local pending = app.ctx.queue:pending_count()
        return { title = "Esplora", actions = {
            { icon = "download", label = "Download", count = pending, callback = function()
                app:push(require("tascabile/ui/screens/downloads").new(app)) end },
            { icon = "settings", label = "Impostazioni", callback = function() app:open_section("more") end },
        } }
    end
    -- the search field is right below the source cards, a magnifier as well was doubled
    return { title = "Esplora", actions = {} }
end

--- Tipo e lingua di una fonte (§22). Lo stato lo dice l'icona (Explore.source_icon).
function Explore:source_value(source)
    local kind = source.kind == "comic" and "Comics" or "Manga"
    return kind .. " · " .. (source.lang == "it" and "Italiano" or "Inglese")
end

--- Icona dello stato di una fonte, presente sia in LibriMela sia in Tascabile:
-- «warning» accesso limitato, «wifi» attraverso il Network Gateway, «explore» diretta.
function Explore.source_icon(source)
    if type(source.notice_text) == "function" and select(2, source:notice_text()) then return "warning" end
    if source.gateway and source.gateway_id then return "wifi" end
    return "explore"
end

--- Riga sotto il nome di una scheda: tipo e lingua, o l'accesso limitato. 0.44.3
-- (revisione della 0.44.1, 7): «via gateway» di nuovo, come nella riga della 0.43.5.
function Explore:card_caption(source)
    local icon = Explore.source_icon(source)
    if icon == "warning" then return "Accesso limitato" end
    -- the language and the gateway (kind · language · via gateway did not fit a card)
    if icon == "wifi" then return (source.lang == "it" and "Italiano" or "Inglese") .. " · via gateway" end
    return self:source_value(source)
end

--- Titolo dei cataloghi: dice anche se il dispositivo è offline.
function Explore.catalogs_caption(source)
    local offline = require("tascabile/network/status").offline()
    return "Cataloghi di " .. source.name .. (offline and " · sei offline" or "")
end

--- La fonte scelta: quella salvata se ancora attiva, altrimenti la prima.
function Explore:selected(sources)
    local id = self.app.ctx.settings:get("explore_source")
    for _, s in ipairs(sources) do
        if s.id == id then return s end
    end
    return sources[1]
end

--- Tocco su una scheda: la sceglie; se è già scelta, apre la pagina della fonte.
function Explore:tap_source(source, chosen)
    if chosen then return Explore.open_source(self.app, source) end
    self.app.ctx.settings:set("explore_source", source.id)
    self.app:refresh()
end

--- Le serie che segui, per fonte: prima quelle con capitoli nuovi, nell'ordine di
-- «updated»; e i capitoli nuovi per fonte. Le serie abbandonate non ci sono.
function Explore:library_by_source()
    local by, news = {}, {}
    for _, e in ipairs(self.app.ctx.library:list("all", "updated")) do
        if e.source and e.source ~= "local" and e.reading_status ~= "dropped" then
            local n = tonumber(e.new_chapters) or 0
            local slot = by[e.source] or { fresh = {}, rest = {} }
            by[e.source] = slot
            if n > 0 then
                slot.fresh[#slot.fresh + 1] = e
                news[e.source] = (news[e.source] or 0) + n
            else
                slot.rest[#slot.rest + 1] = e
            end
        end
    end
    local out = {}
    for id, slot in pairs(by) do
        local list = slot.fresh
        for _, e in ipairs(slot.rest) do list[#list + 1] = e end
        out[id] = list
    end
    return out, news
end

-- ----------------------------------------------------------------- pezzi --

local function frame(w, h, bg, radius, child)
    return FrameContainer:new({
        bordersize = 0, padding = 0, margin = 0, radius = radius,
        background = bg, width = w, height = h, child,
    })
end

--- Scheda di una fonte: iniziale in un quadrato, capitoli nuovi in un ovale, nome con le
-- grazie e tipo · lingua. Quella scelta è nera. Alta (una riga di schede): l'iniziale sopra
-- il nome; bassa (due righe, 4 o più fonti): l'iniziale accanto al nome, così le schede
-- lasciano spazio alle copertine.
function Explore:source_card(source, w, h, chosen, count)
    local theme = self.app.theme
    local fg = chosen and theme.bg or theme.text
    local big = h >= C.px(90)
    local pad = C.px(12)
    local sq = C.px(big and 34 or 32)
    local letter = C.title_text(theme, (source.name or "?"):sub(1, 1):upper(), 18,
        { color = chosen and theme.text or theme.bg })
    local initial = frame(sq, sq, chosen and theme.bg or theme.text, C.px(9), C.center(sq, sq, letter))
    local badge, bw, bh = nil, 0, C.px(big and 22 or 20)
    if (count or 0) > 0 then
        local t = C.text(theme, "+" .. count, big and 12 or 11, { bold = true, color = chosen and theme.text or theme.bg })
        bw = math.max(bh, t:getSize().w + C.px(big and 14 or 10))
        badge = frame(bw, bh, chosen and theme.bg or theme.text, math.floor(bh / 2), C.center(bw, bh, t))
    end
    -- low card: the count sits on the corner of the initial, so the name keeps its room
    local mark = initial
    if not big and badge then
        local ow, oh = sq + math.ceil(bw / 2), sq + math.ceil(bh / 2)
        mark = C.overlap(ow, oh, {
            C.vgroup({ C.vspace(oh - sq), initial }),
            C.hgroup({ C.hspace(ow - bw), badge }),
        })
    end
    local text_w = big and (w - pad * 2) or (w - pad * 2 - C.px(10) - mark:getSize().w)
    -- 0.44.5 (revisione della 0.44.3, 3): a low and narrow card (landscape) leaves the
    -- name the whole row: no initial, the count goes beside the line under the name
    local compact = not big and text_w < C.px(Explore.NAME_MIN_W)
    if compact then text_w = w - pad * 2 end
    local name_size = big and 19 or 15
    if compact then
        -- a long name («Read Comics Online») shrinks down to 11 pt to stay whole
        while name_size > 11 and C.title_text(theme, source.name or "", name_size):getSize().w > text_w do
            name_size = name_size - 1
        end
    end
    local name = C.title_text(theme, source.name or "", name_size, { color = fg, max_width = text_w })
    local sub_w = (compact and badge) and (text_w - bw - C.px(8)) or text_w
    -- (revisione della 0.44.3, 4): when «Inglese · via gateway» does not fit, only
    -- «via gateway», the part that says how the source is reached
    local caption = self:card_caption(source)
    if Explore.source_icon(source) == "wifi" and C.text(theme, caption, 12):getSize().w > sub_w then
        caption = "via gateway"
    end
    local sub = C.text(theme, caption, 12, { color = chosen and theme.bg or theme.text2, max_width = sub_w })
    local body
    if compact then
        local second = badge and C.hgroup({ badge, C.hspace(C.px(8)), sub }, "center") or sub
        body = C.left(w, h, C.hgroup({ C.hspace(pad), C.vgroup({ name, C.vspace(C.px(4)), second }, "left") }, "center"))
    elseif big then
        local top = { C.hspace(pad), initial }
        if badge then
            top[#top + 1] = C.hspace(math.max(0, w - pad * 2 - sq - bw))
            top[#top + 1] = badge
        end
        local fill = h - pad * 2 - sq - name:getSize().h - sub:getSize().h
        body = C.top(w, h, C.vgroup({
            C.vspace(pad), C.hgroup(top, "center"), C.vspace(math.max(0, fill)),
            C.hgroup({ C.hspace(pad), name }), C.hgroup({ C.hspace(pad), sub }),
        }, "left"))
    else
        local words = C.vgroup({ name, sub }, "left")
        body = C.left(w, h, C.hgroup({ C.hspace(pad), mark, C.hspace(C.px(10)), C.left(text_w, h, words) }, "center"))
    end
    local card = frame(w, h, chosen and theme.text or theme.surface, C.px(16), body)
    return C.tap(card, function() self:tap_source(source, chosen) end, nil, w, h)
end

--- Colonne e righe delle schede: fino a 3 per riga (4 fonti: 2 per riga). 0.44.3
-- (revisione della 0.44.1, 2): meno colonne quando una scheda sarebbe più stretta di
-- CARD_MIN_W (in orizzontale la colonna di sinistra è stretta: nomi di 10-29 px).
Explore.CARD_MIN_W = 120   -- dp
--- 0.44.5: under this room for the name a low card drops its initial (see source_card)
Explore.NAME_MIN_W = 90    -- dp
function Explore.card_layout(w, n)
    local gap = C.px(10)
    local cols = n == 4 and 2 or math.min(3, n)
    while cols > 1 and math.floor((w - gap * (cols - 1)) / cols) < C.px(Explore.CARD_MIN_W) do
        cols = cols - 1
    end
    cols = math.max(1, cols)
    return cols, math.ceil(n / cols)
end

--- Le schede delle fonti, larghe quanto la riga.
function Explore:source_cards(w, sources, chosen, news, card_h)
    local n = #sources
    local cols = Explore.card_layout(w, n)
    local gap = C.px(10)
    local rows = {}
    for first = 1, n, cols do
        local last = math.min(n, first + cols - 1)
        local k = last - first + 1
        local cw = math.floor((w - gap * (k - 1)) / k)
        local cells = {}
        for i = first, last do
            if i > first then cells[#cells + 1] = C.hspace(gap) end
            local s = sources[i]
            cells[#cells + 1] = self:source_card(s, cw, card_h, s == chosen, news[s.id])
        end
        if #rows > 0 then rows[#rows + 1] = C.vspace(gap) end
        rows[#rows + 1] = C.hgroup(cells, "top")
    end
    return C.vgroup(rows, "left")
end

--- Etichetta di sezione: quadratino d'accento, maiuscoletto, riga nera sotto; a destra
-- un collegamento facoltativo.
function Explore:label(w, text, right, right_cb)
    local theme = self.app.theme
    local h = C.px(30)
    local sq = C.px(9)
    local mark = C.tint(theme, C.box(sq, sq, theme.text))
    local rw = 0
    local link
    if right then
        local r = C.text(theme, right, 13, { bold = true, color = theme.text, max_width = math.floor(w * 0.55) })
        rw = r:getSize().w + C.px(4)
        link = C.right(rw, h, r)
        if right_cb then link = C.tap(link, right_cb, nil, rw, h) end
    end
    local l = C.label_text(theme, C.upper(text), 13, { color = theme.text, max_width = w - rw - sq - C.px(12) })
    local line = { C.left(w - rw, h, C.hgroup({ mark, C.hspace(C.px(8)), l }, "center")) }
    if link then line[#line + 1] = link end
    return C.vgroup({ C.hgroup(line, "center"), C.box(w, math.max(1, C.px(1.5)), theme.text) }, "left")
end

--- Riquadro di un catalogo: icona in un cerchio bianco, nome.
function Explore:tile(source, listing, w, h)
    local theme = self.app.theme
    local d = C.px(40)
    local pad = C.px(14)
    local icon = frame(d, d, theme.bg, math.floor(d / 2),
        C.center(d, d, C.icon(theme, Explore.LISTING_ICONS[listing.id] or "list", C.px(22))))
    local tw = w - pad * 2 - d - C.px(12)
    local title = C.text(theme, listing.title or "", 17, { bold = true })
    if title:getSize().w > tw then title = C.text(theme, listing.title or "", 15, { bold = true }) end
    if title:getSize().w > tw then
        -- a long name in a narrow tile: two lines rather than cut
        title = C.textbox(theme, listing.title or "", tw, 15, { bold = true, bg = theme.surface })
        if title:getSize().h > h - C.px(8) then
            title = C.textbox(theme, listing.title or "", tw, 15, { bold = true, bg = theme.surface, height = h - C.px(8) })
        end
    end
    local body = C.hgroup({ C.hspace(pad), icon, C.hspace(C.px(12)), title }, "center")
    local tile = frame(w, h, theme.surface, C.px(16), C.left(w, h, body))
    return C.tap(tile, function() Explore.open_listing(self.app, source, listing) end, nil, w, h)
end

--- I cataloghi a riquadri, 2 per riga (uno dispari prende tutta la riga).
function Explore:tiles(source, w, tile_h)
    local gap = C.px(10)
    local list = source.listings or {}
    local rows = {}
    for i = 1, #list, 2 do
        if #rows > 0 then rows[#rows + 1] = C.vspace(gap) end
        if list[i + 1] then
            local tw = math.floor((w - gap) / 2)
            rows[#rows + 1] = C.hgroup({ self:tile(source, list[i], tw, tile_h), C.hspace(gap),
                self:tile(source, list[i + 1], w - gap - tw, tile_h) }, "top")
        else
            rows[#rows + 1] = self:tile(source, list[i], w, tile_h)
        end
    end
    return C.vgroup(rows, "left")
end

Explore.TILE_H = 60      -- dp: altezza minima di un riquadro
Explore.TILE_MAX = 92    -- dp: quanto può crescere quando avanza spazio
Explore.CARD_H = 100     -- dp: schede delle fonti su una riga
Explore.CARD_H2 = 60     -- dp: su due righe (iniziale accanto al nome)
Explore.COVER_MIN = 80   -- dp: sotto, le copertine non si leggono e lasciano il posto a una riga di testo
Explore.SHELF_COLS = 4

--- Righe di riquadri di una fonte.
local function tile_rows(source) return math.ceil(#(source.listings or {}) / 2) end

--- Altezza della didascalia sotto una copertina dello scaffale (solo il titolo).
function Explore.caption_h(theme)
    return C.px(6) + C.text(theme, "Ag", 15, { bold = true }):getSize().h
end

--- Le tue serie in una riga di testo, quando le copertine non ci stanno.
function Explore:series_line(series)
    local parts = {}
    for i = 1, math.min(3, #series) do
        local n = tonumber(series[i].new_chapters) or 0
        parts[#parts + 1] = (series[i].title or "") .. (n > 0 and (" +" .. n) or "")
    end
    if #series > 3 then parts[#parts + 1] = "altre " .. (#series - 3) end
    return table.concat(parts, " · ")
end

--- Le copertine delle tue serie nella fonte: una riga, alta `cover_h`.
function Explore:shelf(w, items, cols, cover_h)
    local app = self.app
    local gap = C.px(12)
    local cell_w = math.floor((w - gap * (cols - 1)) / cols)
    local L = { cell_w = cell_w, cover_h = cover_h, cell_h = cover_h + Explore.caption_h(app.theme) }
    local cells = {}
    for i = 1, math.min(cols, #items) do
        if i > 1 then cells[#cells + 1] = C.hspace(gap) end
        -- the title only: the new chapters are the number on the cover
        cells[#cells + 1] = Grid.cell(app, self, Grid.from_entry(items[i]), L,
            { subtitle = false, on_tap = function(it) app:open_series(it) end })
    end
    return C.hgroup(cells, "top"), L.cell_h
end

--- Le parti sotto la ricerca per la fonte `source`, alte al massimo `avail` (nil: senza
-- limite): le tue serie in copertina e i cataloghi; quello che avanza va alle copertine
-- e poi ai riquadri, così la schermata è piena.
function Explore:source_body(w, avail, source, series, news)
    local app = self.app
    local gap = C.px(18)
    local rows = tile_rows(source)
    local tile_gap = C.px(10)
    local label_h = C.px(30) + math.max(1, C.px(1.5))
    local tiles_min = rows * C.px(Explore.TILE_H) + math.max(0, rows - 1) * tile_gap
    local sgap = C.px(12)
    local cols = math.max(2, math.min(Explore.SHELF_COLS, math.floor((w + sgap) / (C.px(100) + sgap))))
    local cell_w = math.floor((w - sgap * (cols - 1)) / cols)
    local caption_h = Explore.caption_h(app.theme)
    local ideal = math.floor(cell_w * 1.5)
    local cover_h = 0
    if #series > 0 then
        cover_h = ideal
        if avail then
            local room = avail - (label_h + C.px(10) + caption_h + gap) - (label_h + C.px(10) + tiles_min)
                - C.px(4)
            cover_h = math.min(ideal, room)
        end
        if cover_h < C.px(Explore.COVER_MIN) then
            cover_h = 0
        elseif cover_h < ideal then
            -- lower covers are narrower too (2:3): more of them in the row, not a white band
            cols = math.max(cols, math.floor((w + sgap) / (math.floor(cover_h / 1.5) + sgap)))
        end
    end
    -- the label is always there: its «Novità ›» is the way to all the news (also
    -- without LibriMela, where Novità was a row of Esplora)
    local total = news[source.id] or 0
    local right = total > 0 and ((total == 1 and "1 capitolo nuovo" or (total .. " capitoli nuovi")) .. " · Novità ›")
        or "Novità ›"
    local items = { self:label(w, "Le tue serie qui", right, function() app:open_section("updates") end),
        C.vspace(C.px(10)) }
    local used = label_h + C.px(10)
    if cover_h > 0 then
        local shelf, sh = self:shelf(w, series, cols, cover_h)
        items[#items + 1] = shelf
        used = used + sh
    else
        -- no room for covers, or nothing followed here: one line instead
        local line = #series == 0 and ("Non segui ancora serie su " .. source.name .. ": aprine una da un catalogo.")
            or self:series_line(series)
        local t = C.textbox(app.theme, line, w, 15, { color = app.theme.text2 })
        local need = used + t:getSize().h + gap + label_h + C.px(10) + tiles_min
        -- very little height: the line goes first, then the label, so the tiles still fit
        if not avail or need <= avail then
            items[#items + 1] = t
            used = used + t:getSize().h
        end
        -- very little height: only the line goes, the label (and its «Novità ›») stays
        -- (0.44.3, revisione della 0.44.1, 3)
    end
    items[#items + 1] = C.vspace(gap)
    used = used + gap
    local tile_h = C.px(Explore.TILE_H)
    if avail and rows > 0 then
        local left = avail - used - label_h - C.px(10) - tiles_min
        tile_h = math.min(C.px(Explore.TILE_MAX), tile_h + math.max(0, math.floor(left / rows)))
    end
    items[#items + 1] = self:label(w, Explore.catalogs_caption(source))
    items[#items + 1] = C.vspace(C.px(10))
    items[#items + 1] = self:tiles(source, w, tile_h)
    return C.vgroup(items, "left")
end

--- In cima: le schede delle fonti e la ricerca in tutte le fonti.
function Explore:head(w, sources, chosen, news)
    local app, theme = self.app, self.app.theme
    local _, card_rows = Explore.card_layout(w, #sources)
    local card_h = C.px(card_rows > 1 and Explore.CARD_H2 or Explore.CARD_H)
    return C.vgroup({
        C.vspace(C.px(14)),
        self:source_cards(w, sources, chosen, news, card_h),
        C.vspace(C.px(14)),
        C.search_field(theme, w, "Cerca in tutte le fonti", function() Explore.global_search(app, "all") end),
        C.vspace(C.px(18)),
    }, "left")
end

--- Senza LibriMela: dove sono Libreria e Cronologia (riga che non si tocca).
function Explore:no_library(w)
    local theme = self.app.theme
    local ic = C.px(20)
    return C.vgroup({ C.hgroup({ C.icon(theme, "library", ic), C.hspace(C.px(10)),
        C.textbox(theme, require("tascabile/ui/screens/more").no_library_text(self.app), w - ic - C.px(10), 15,
            { color = theme.text2 }) }, "center"), C.vspace(C.px(16)) }, "left")
end

--- 0.44.3 (revisione della 0.44.1, 4): la parte della fonte scelta con un ripiego suo.
-- Un errore nelle copertine o nei riquadri non fa più di tutta Esplora una schermata
-- d'errore: prima solo l'etichetta dei cataloghi e i riquadri, poi l'elenco delle fonti.
function Explore:safe_body(w, avail, chosen, series, news, sources)
    local ok, body = pcall(self.source_body, self, w, avail, chosen, series, news)
    if ok and body then return body end
    logger.warn("Tascabile: Esplora, parte della fonte semplificata:", body)
    local ok2, plain = pcall(function()
        return C.vgroup({ self:label(w, Explore.catalogs_caption(chosen)), C.vspace(C.px(10)),
            self:tiles(chosen, w, C.px(Explore.TILE_H)) }, "left")
    end)
    if ok2 and plain then return plain end
    logger.warn("Tascabile: Esplora, solo l'elenco delle fonti:", plain)
    local app, theme = self.app, self.app.theme
    local rows = {}
    for _, s in ipairs(sources or { chosen }) do
        rows[#rows + 1] = C.row(theme, w, { title = s.name, subtitle = self:source_value(s),
            callback = function() Explore.open_source(app, s) end })
    end
    return C.vgroup(rows, "left")
end

--- Senza fonti attive: «Novità ›» resta (le serie seguite e le loro novità ci sono
-- ancora). 0.44.3, revisione della 0.44.1, 3.
function Explore:news_link(w)
    local app = self.app
    return self:label(w, "Le tue serie", "Novità ›", function() app:open_section("updates") end)
end

function Explore:build(w, h)
    local app, theme = self.app, self.app.theme
    -- inside LibriMela: its page margin, so everything lines up with its title
    local pad = theme.margin or C.px(18)
    local sources = app.ctx:enabled_sources()
    local function inset(widget) return C.hgroup({ C.hspace(pad), widget }) end
    if #sources == 0 then
        return C.vgroup({
            C.vspace(C.px(14)),
            inset(C.search_field(theme, w - pad * 2, "Cerca in tutte le fonti", function() Explore.global_search(app, "all") end)),
            C.vspace(C.px(18)),
            inset(self:news_link(w - pad * 2)),
            C.empty_state(theme, w, C.px(300), "Nessuna fonte attiva",
                "Attiva almeno una fonte in " .. app:settings_path("Fonti") .. ".", "Gestisci fonti",
                function() app:push(require("tascabile/ui/screens/sources").new(app)) end),
        }, "left")
    end
    local chosen = self:selected(sources)
    local by, news = self:library_by_source()
    local series = by[chosen.id] or {}
    if h and w > h * 1.15 then
        -- landscape: cards and search on the left, the chosen source on the right
        local lw = math.floor(w * 0.42)
        local left = self:head(lw - pad * 2, sources, chosen, news)
        if not (app.hub and app:hub()) then left = C.vgroup({ left, self:no_library(lw - pad * 2) }, "left") end
        local rw = w - lw - pad
        return C.hgroup({ C.hspace(pad), C.top(lw - pad, h, left),
            C.top(rw, h, C.vgroup({ C.vspace(C.px(14)), self:safe_body(rw - pad, h - C.px(14), chosen, series, news, sources) }, "left")) }, "top")
    end
    local cw = w - pad * 2
    local head = self:head(cw, sources, chosen, news)
    if not (app.hub and app:hub()) then head = C.vgroup({ head, self:no_library(cw) }, "left") end
    local avail = h and (h - head:getSize().h - C.px(8)) or nil
    return C.vgroup({ inset(head), inset(self:safe_body(cw, avail, chosen, series, news, sources)) }, "left")
end

return Explore
