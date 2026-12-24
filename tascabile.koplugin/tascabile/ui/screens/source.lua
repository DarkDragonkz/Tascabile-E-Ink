--[[--
Pagina di una fonte: cataloghi disponibili, ricerca solo in questa fonte (la lente in
alto: S-06, niente riga doppia) e avviso sulle limitazioni note (es. verifica Cloudflare
di Read Comics Online).

G-1 (0.46.0): piena come Esplora, con le sue etichette (C.section_label, quadratino):
- «Le tue serie qui»: le copertine delle serie seguite in questa fonte (se ce ne sono);
- «Cataloghi»: capsule in righe compatte;
- il primo catalogo (di solito «Ultimi capitoli») in griglia fino in fondo alla pagina,
  con «Tutti ›» che apre il catalogo intero. Si carica aprendo la pagina, solo con la
  rete già accesa (offline la pagina non chiede il Wi-Fi: resta il resto).
Ogni parte ha il suo ripiego: un errore in una non fa cadere la pagina.
]]

local C = require("tascabile/ui/components")
local Grid = require("tascabile/ui/grid")

local SourceScreen = {}
SourceScreen.__index = SourceScreen

function SourceScreen.new(app, source)
    return setmetatable({ app = app, source = source, title = source.name }, SourceScreen)
end

function SourceScreen:search()
    local app, source = self.app, self.source
    app:prompt("Cerca in " .. source.name, "", "Titolo", "Cerca", function(q)
        q = (q or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if q == "" then return end
        app:open_search(require("tascabile/ui/screens/catalog").new(app, { source = source, query = q }))
    end)
end

function SourceScreen:top_bar()
    return { title = self.source.name, actions = { { icon = "search", callback = function() self:search() end } } }
end

SourceScreen.PREVIEW_MIN = 170 -- dp: a row of covers of the first catalogue, with captions

--- Il primo catalogo, mostrato in fondo alla pagina (G-1); nil se la fonte non ne ha.
function SourceScreen:preview()
    local listing = (self.source.listings or {})[1]
    if not listing then return nil end
    if not self._preview then
        local Catalog = require("tascabile/ui/screens/catalog")
        self._preview = Catalog.new(self.app, { source = self.source, listing = listing, owner = self, quiet = true })
    end
    return self._preview
end

function SourceScreen:on_enter()
    local p = self:preview()
    if p and #p.items == 0 and not p.loading then
        p.left = nil
        p.has_more, p.error = true, nil
        local ok, err = pcall(p.load_more, p)
        if not ok then require("logger").warn("Tascabile: catalogo della fonte non caricato:", err) end
    end
end

--- Ritorno dalla lettura: la finestra è nuova e ciò che il catalogo chiedeva è annullato.
function SourceScreen:on_restore()
    local p = self._preview
    if p then p.app, p.loading = self.app, false end
    self:on_enter()
end

function SourceScreen:on_leave()
    local p = self._preview
    if p then
        -- its late network work does not start (TS-UI-07), and a return asks again
        p.left = true
        self.app:cancel_tasks(p)
        if p.loading then p.loading = false end
    end
end

local function guarded(name, fallback, fn, ...)
    local ok, a = pcall(fn, ...)
    if ok then return a end
    require("logger").warn("Tascabile: pagina della fonte, parte non disegnata:", name, a)
    return fallback
end

--- Una fila di copertine (le tue serie, o il primo catalogo) alta al massimo `max_h`:
-- `items` già nella forma di Grid (Grid.from_entry per le serie). nil se le copertine
-- sarebbero più basse di 80. Le due file hanno la stessa misura (0.46.0: il catalogo in
-- griglia con le colonne della Libreria restava con copertine minuscole).
function SourceScreen:shelf(inner, items, max_h, on_hold)
    local app = self.app
    local gap = C.px(12)
    local cols = math.max(3, math.min(5, math.floor((inner + gap) / (C.px(110) + gap))))
    local cell_w = math.floor((inner - gap * (cols - 1)) / cols)
    local caption_h = C.px(6) + C.text(app.theme, "Ag", 15, { bold = true }):getSize().h
    local cover_h = math.min(math.floor(cell_w * 1.5), max_h - caption_h)
    if cover_h < C.px(80) then return nil end
    local L = { cell_w = math.min(cell_w, math.floor(cover_h / 1.5)), cover_h = cover_h, cell_h = cover_h + caption_h }
    local cells = {}
    for i = 1, math.min(cols, #items) do
        if i > 1 then cells[#cells + 1] = C.hspace(gap + cell_w - L.cell_w) end
        cells[#cells + 1] = Grid.cell(app, self, items[i], L,
            { subtitle = false, on_tap = function(it) app:open_series(it) end, on_hold = on_hold })
    end
    return C.hgroup(cells, "top")
end

--- I cataloghi come capsule, su righe compatte larghe `inner`.
function SourceScreen:chips(inner)
    local app, theme, source = self.app, self.app.theme, self.source
    local Explore = require("tascabile/ui/screens/explore")
    local chip_h = C.px(44) -- S-11
    local gap = C.px(10)
    local lines, line, used = {}, {}, 0
    for _, listing in ipairs(source.listings or {}) do
        local chip = C.chip(theme, listing.title or "", {})
        local cw = math.min(chip:getSize().w, inner)
        if used > 0 and used + gap + cw > inner then
            lines[#lines + 1] = C.hgroup(line, "center")
            line, used = {}, 0
        end
        if used > 0 then line[#line + 1] = C.hspace(gap) used = used + gap end
        line[#line + 1] = C.tap(C.center(cw, chip_h, chip), function() Explore.open_listing(app, source, listing) end, nil, cw, chip_h)
        used = used + cw
    end
    if #line > 0 then lines[#lines + 1] = C.hgroup(line, "center") end
    local rows = {}
    for i, l in ipairs(lines) do
        if i > 1 then rows[#rows + 1] = C.vspace(C.px(8)) end
        rows[#rows + 1] = l
    end
    return C.vgroup(rows, "left")
end

--- Il primo catalogo in griglia, alto al massimo `room` (etichetta compresa); nil se non
-- c'è posto per una riga di copertine o se offline non c'è niente da mostrare.
function SourceScreen:preview_block(w, inner, pad, room, max_h)
    local p = self:preview()
    if not p then return nil end
    local app, theme = self.app, self.app.theme
    local Explore = require("tascabile/ui/screens/explore")
    local label = C.section_label(theme, inner, p.listing.title or "Catalogo", "Tutti ›",
        function() Explore.open_listing(app, self.source, p.listing) end)
    local label_h = label:getSize().h + C.px(10)
    local grid_h = room - label_h
    if grid_h < C.px(SourceScreen.PREVIEW_MIN) then return nil end
    local body
    if #p.items > 0 then
        -- one row as large as «Le tue serie qui» (max_h), never a squeezed grid
        local row = self:shelf(inner, p.items, math.min(grid_h, max_h or grid_h),
            function(item) Grid.hold_menu(app, item) end)
        if not row then return nil end
        body = C.hgroup({ C.hspace(pad), row })
    else
        local msg = p.loading and "Caricamento… · Annulla"
            or (p.error and (C.error_title(p.error, "Catalogo non caricato") .. " · Riprova"))
            or "Questa lista è vuota."
        local t = C.text(theme, msg, 15, { color = theme.text2, max_width = inner })
        body = C.hgroup({ C.hspace(pad), C.left(inner, C.px(44), t) })
        if p.loading then
            body = C.tap(body, function() p:cancel_load() end, nil, w, C.px(44)) -- X-2
        elseif p.error then
            body = C.tap(body, function()
                p.has_more, p.error = true, nil
                -- 0.46.1 (revisione, problema 3): a tap asks for the Wi-Fi, the automatic
                -- load at the opening stays quiet
                local quiet = p.quiet
                p.quiet = false
                local ok, err = pcall(p.load_more, p)
                p.quiet = quiet -- 0.46.2: back to quiet even after an error
                if not ok then error(err, 0) end
            end, nil, w, C.px(44))
        end
    end
    return C.vgroup({ C.hgroup({ C.hspace(pad), label }), C.vspace(C.px(10)), body }, "left")
end

function SourceScreen:build(w, h)
    local app, theme, source = self.app, self.app.theme, self.source
    local lang = source.lang == "it" and "Italiano" or "Inglese"
    local kind = source.kind == "comic" and "Comics occidentali" or "Manga, manhwa, manhua"
    local pad = C.page_pad(C.px(20))
    local inner = w - pad * 2
    local items = {
        C.vspace(C.px(10)),
        C.hgroup({ C.hspace(pad), C.text(theme, lang .. " · " .. kind .. " · " .. source.base_url:gsub("^https://", ""), 15,
            { color = theme.text2, max_width = inner }) }),
    }
    local notice, limited = source:notice_text()
    if notice then
        items[#items + 1] = C.vspace(C.px(8))
        items[#items + 1] = C.hgroup({ C.hspace(pad), C.notice(theme, inner, notice, limited, 15) })
    end
    items[#items + 1] = C.vspace(C.px(16))
    local function used() return C.vgroup(items):getSize().h end
    -- the catalogues first in the height count (always there), the covers take what is left
    local catalogs = guarded("catalogs", nil, function()
        return C.vgroup({ C.hgroup({ C.hspace(pad), C.section_label(theme, inner, "Cataloghi") }), C.vspace(C.px(10)),
            C.hgroup({ C.hspace(pad), self:chips(inner) }), C.vspace(C.px(18)) }, "left")
    end)
    local catalogs_h = catalogs and catalogs:getSize().h or 0
    local series = guarded("series", {}, function()
        local Explore = require("tascabile/ui/screens/explore")
        local by = Explore.new(app):library_by_source()
        return by[source.id] or {}
    end)
    local shelf_h
    if #series > 0 then
        local label = C.section_label(theme, inner, "Le tue serie qui", "Novità ›", function() app:open_section("updates") end)
        local label_h = label:getSize().h + C.px(10)
        -- the covers leave room for the catalogues and a row of the first catalogue
        local left = h - used() - catalogs_h - label_h - C.px(18)
        local reserve = self:preview() and (C.section_label_h() + C.px(10) + C.px(SourceScreen.PREVIEW_MIN)) or 0
        local max_h = math.min(math.floor(left * 0.5), left - reserve)
        local list = {}
        for i, e in ipairs(series) do list[i] = Grid.from_entry(e) end
        shelf_h = max_h
        local shelf = guarded("shelf", nil, self.shelf, self, inner, list, max_h)
        if shelf then
            items[#items + 1] = C.hgroup({ C.hspace(pad), label })
            items[#items + 1] = C.vspace(C.px(10))
            items[#items + 1] = C.hgroup({ C.hspace(pad), shelf })
            items[#items + 1] = C.vspace(C.px(18))
        end
    end
    if catalogs then items[#items + 1] = catalogs end
    local preview = guarded("preview", nil, self.preview_block, self, w, inner, pad, h - used(), shelf_h)
    if preview then items[#items + 1] = preview end
    return C.vgroup(items)
end

return SourceScreen
