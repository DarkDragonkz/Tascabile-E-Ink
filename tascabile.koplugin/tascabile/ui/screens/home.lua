--[[--
Home, in tre impaginazioni secondo lo stile (vedi ui/style):

- Libreria (A): "Continua a leggere" con copertine grandi e, sotto, le novità
  della libreria (o gli accessi alle fonti quando non ce ne sono).
- Scaffale (B): schede "In lettura / Novità / Tutte" su una griglia densa a 4
  colonne con il numero di capitoli nuovi sull'angolo, paginata.
- Indice (C): blocco "Riprendi" tipografico, poi elenchi numerati "In lettura"
  e "Usciti da poco".

Dati reali della libreria, utilizzabili offline. Nessun contenuto si aggiorna
da solo: la Home cambia solo quando cambiano i dati.
]]

local Bridge = require("tascabile/reader/bridge")
local C = require("tascabile/ui/components")
local FrameContainer = require("ui/widget/container/framecontainer")
local Grid = require("tascabile/ui/grid")
local Resume = require("tascabile/ui/resume")

local Home = {}
Home.__index = Home

function Home.new(app)
    return setmetatable({ app = app, title = "Tascabile", segment = "reading", page = 1 }, Home)
end

function Home:top_bar()
    local app = self.app
    return {
        title = "Tascabile",
        actions = {
            { icon = "search", callback = function() require("tascabile/ui/screens/explore").global_search(app) end },
            { icon = "settings", callback = function() app:switch("more") end },
        },
    }
end

function Home:on_show() end

--- Copertina di "Continua a leggere": la didascalia dice cosa si apre col tocco
-- (stessa regola della scheda e della Home di LibriMela).
local function continue_item(entry, library)
    local item = Grid.from_entry(entry)
    item.badge = nil
    if library then
        local info = Resume.for_series(library, entry.key)
        if info.short ~= "" then item.subtitle = info.short end
    end
    return item
end

--- Continua: stessa regola della scheda e della Home di LibriMela (Library:resume).
-- In pari o senza capitoli: apre la scheda.
function Home:resume(entry)
    local info = Resume.for_series(self.app.ctx.library, entry.key)
    if not info.enabled then return self.app:open_series(entry) end
    local ok, err = Bridge.read(self.app.ctx, entry.key, info.chapter.id, { app = self.app })
    if not ok and err then self.app:alert(err) end
end

function Home:open_updates()
    self.app:push(require("tascabile/ui/screens/updates").new(self.app))
end

--- Serie della libreria con capitoli nuovi, le più recenti prima.
function Home:updated()
    local list = {}
    for _, e in ipairs(self.app.ctx.library:list("all", "updated")) do
        if (e.new_chapters or 0) > 0 then list[#list + 1] = e end
    end
    return list
end

function Home:links()
    local app, ctx = self.app, self.app.ctx
    local Explore = require("tascabile/ui/screens/explore")
    local links = {}
    for _, source in ipairs(ctx:enabled_sources()) do
        local label = (source.kind == "comic" and "Comics in " or "Manga in ") .. (source.lang == "it" and "italiano" or "inglese")
        links[#links + 1] = { title = label, right = source.name, source = true, callback = function()
            Explore.open_listing(app, source, source.listings[1])
        end }
    end
    local updates = #self:updated()
    local queue_jobs = #ctx.queue:jobs()
    links[#links + 1] = { title = "Ultimi aggiornamenti", right = updates > 0 and (updates .. " serie") or nil,
        callback = function() self:open_updates() end }
    links[#links + 1] = { title = "Download", right = queue_jobs > 0 and (queue_jobs .. " in coda") or nil,
        callback = function() app:push(require("tascabile/ui/screens/downloads").new(app)) end }
    links[#links + 1] = { title = "Gestione delle fonti",
        callback = function() app:push(require("tascabile/ui/screens/sources").new(app)) end }
    return links
end

local function source_name(ctx, entry)
    local src = entry.source and ctx:source(entry.source)
    if src then return src.name end
    local gone = ctx:gone(entry.source)
    return gone and (gone.name .. " · non più disponibile") or "File locali"
end

local function new_label(n)
    return n == 1 and "1 nuovo" or (n .. " nuovi")
end

function Home:build(w, h)
    local id = C.style.id
    if id == "scaffale" then return self:build_shelf(w, h) end
    if id == "indice" then return self:build_index(w, h) end
    return self:build_library(w, h)
end

function Home:on_page(delta)
    if C.style.id ~= "scaffale" then return end
    local target = self.page + delta
    if target >= 1 and target <= (self.pages or 1) then
        self.page = target
        self.app:refresh("page")
    end
end

-- ------------------------------------------------------------ A · Libreria --

--- Orizzontale con letture in corso e senza novità: due colonne, le copertine a
-- sinistra e «Esplora» a destra con tutte le voci, cataloghi delle fonti compresi
-- (in una colonna sola l'altezza bassa li toglieva).
function Home:build_library_wide(w, h, cont)
    local app, theme = self.app, self.app.theme
    local ctx = app.ctx
    local gap = C.px(16)
    local right_w = math.max(C.px(360), math.floor(w * 0.42))
    local left_w = w - right_w - gap
    local links = self:links()
    local head = C.section_title(theme, right_w, "Esplora")
    -- every link in the column height: rows a little lower when there are many sources
    local row_h = math.max(C.px(44), math.min(C.px(60), math.floor((h - head:getSize().h - C.px(12)) / #links) - 2))
    local rows = {}
    for _, l in ipairs(links) do
        local r = {}
        for k, v in pairs(l) do r[k] = v end
        r.height = row_h
        rows[#rows + 1] = C.row(theme, C.group_inner_w(right_w), r)
    end
    local right = C.vgroup({ head, C.group(theme, right_w, rows) })
    local title = C.section_title(theme, left_w, "Continua a leggere",
        #ctx.library:history(1) > 0 and "Cronologia" or nil,
        function() app:push(require("tascabile/ui/screens/history").new(app)) end)
    local list = {}
    for _, e in ipairs(cont) do list[#list + 1] = continue_item(e, ctx.library) end
    local grid = Grid.build(app, self, list, 1, left_w, h - title:getSize().h - C.px(8), 3, {
        rows = 1,
        progress = true,
        on_tap = function(item) self:resume(item.entry) end,
        on_hold = function(item) app:open_series(item.entry) end,
    })
    return C.hgroup({ C.vgroup({ title, grid }), C.hspace(gap), right }, "top")
end

function Home:build_library(w, h)
    local app, theme = self.app, self.app.theme
    local ctx = app.ctx
    local cont = ctx.library:continue_reading(3)
    local updated = self:updated()
    if w > h and #cont > 0 and #updated == 0 then return self:build_library_wide(w, h, cont) end

    -- bottom part first: its real height decides how large the covers can be
    local bottom = { C.vspace(C.px(4)) }
    -- Mela: the rows below the covers as one rounded group
    local mela = C.style.mela
    local row_w = mela and C.group_inner_w(w) or w
    local grouped = {}
    local function add_row(r)
        if mela then grouped[#grouped + 1] = r return end
        bottom[#bottom + 1] = r
        bottom[#bottom + 1] = C.separator(theme, w)
    end
    if #updated > 0 then
        bottom[#bottom + 1] = C.section_title(theme, w, "Novità nella tua libreria", "Tutte", function() self:open_updates() end)
        local thumb_w, thumb_h = C.px(44), C.px(66)
        for i = 1, math.min(3, #updated) do
            local e = updated[i]
            local path = app:cover_path(self, e.cover_url, Grid.referer_for(e.source), e.source)
            add_row(C.row(theme, row_w, {
                title = e.title, subtitle = source_name(ctx, e), right = new_label(e.new_chapters),
                height = C.px(80), leading = C.cover(theme, path, thumb_w, thumb_h, ""), leading_w = thumb_w + C.px(14),
                callback = function() app:open_series(e) end,
            }))
        end
    else
        bottom[#bottom + 1] = C.section_title(theme, w, "Esplora")
        local links = self:links()
        if #cont > 0 then
            -- with something to resume the covers come first: at most ~45% of the
            -- height for the links, keeping updates, downloads and sources (the
            -- source catalogues stay one tap away in the Esplora tab)
            local row_h = C.px(52) + math.max(1, C.px(1))
            local fit = math.max(3, math.floor((h * 0.45 - C.px(44)) / row_h))
            if #links > fit then
                -- all the catalogues or none: a single leftover source looked random
                local kept = {}
                for _, l in ipairs(links) do if not l.source then kept[#kept + 1] = l end end
                links = kept
            end
        end
        for _, l in ipairs(links) do add_row(C.row(theme, row_w, l)) end
    end
    if #grouped > 0 then bottom[#bottom + 1] = C.group(theme, w, grouped) end
    local bottom_group = C.vgroup(bottom)
    local title = C.section_title(theme, w, "Continua a leggere",
        #ctx.library:history(1) > 0 and "Cronologia" or nil,
        function() app:push(require("tascabile/ui/screens/history").new(app)) end)
    local grid_h = h - bottom_group:getSize().h - title:getSize().h - C.px(8)

    local middle
    if #cont == 0 then
        middle = C.center(w, math.min(grid_h, C.px(160)), C.textbox(theme,
            "Qui compariranno i capitoli che stai leggendo.\nCerca un titolo in Esplora o apri la Libreria.",
            w - C.px(64), 16, { align = "center", color = theme.text2 }))
    else
        local list = {}
        for _, e in ipairs(cont) do list[#list + 1] = continue_item(e, ctx.library) end
        middle = Grid.build(app, self, list, 1, w, grid_h, 3, {
            rows = 1,
            progress = true,
            on_tap = function(item) self:resume(item.entry) end,
            on_hold = function(item) app:open_series(item.entry) end,
        })
    end
    return C.vgroup({ title, middle, C.vspace(C.px(8)), bottom_group })
end

-- ------------------------------------------------------------ B · Scaffale --

--- Controllo a segmenti (schede) a tutta larghezza.
function Home:segments(w, items, active, on_select)
    local theme = self.app.theme
    local pad = C.px(16)
    local h = C.px(44)
    local seg_w = math.floor((w - pad * 2) / #items)
    local cells = { C.hspace(pad) }
    for _, it in ipairs(items) do
        local on = it.id == active
        local cell = FrameContainer:new({
            bordersize = math.max(1, C.px(1.5)), color = theme.text, padding = 0, margin = 0,
            radius = C.px(8), background = on and theme.text or theme.bg, width = seg_w, height = h,
            C.center(seg_w, h, C.text(theme, it.label, 15, { bold = true, color = on and theme.bg or theme.text, max_width = seg_w - C.px(8) })),
        })
        cells[#cells + 1] = C.tap(cell, function() on_select(it.id) end, nil, seg_w, h)
    end
    return C.hgroup(cells)
end

--- Voce della griglia con il solo numero di capitoli *nuovi* sull'angolo (i non
-- letti, es. 1201 per One Piece, coprivano la copertina senza dire niente di nuovo).
local function shelf_item(entry)
    local item = Grid.from_entry(entry)
    item.badge = (entry.new_chapters or 0) > 0 and tostring(entry.new_chapters) or nil
    return item
end

function Home:shelf_items()
    local ctx = self.app.ctx
    local list = {}
    if self.segment == "news" then
        for _, e in ipairs(self:updated()) do list[#list + 1] = shelf_item(e) end
    elseif self.segment == "all" then
        for _, e in ipairs(ctx.library:list("all", "last_read")) do list[#list + 1] = shelf_item(e) end
    else
        for _, e in ipairs(ctx.library:continue_reading(200)) do list[#list + 1] = shelf_item(e) end
    end
    return list
end

function Home:build_shelf(w, h)
    local app, theme = self.app, self.app.theme
    local news = #self:updated()
    local seg = self:segments(w, {
        { id = "reading", label = "In lettura" },
        { id = "news", label = news > 0 and ("Novità · " .. news) or "Novità" },
        { id = "all", label = "Tutte" },
    }, self.segment, function(id)
        self.segment, self.page = id, 1
        app:refresh("flip")
    end)
    local top = C.vgroup({ C.vspace(C.px(12)), seg, C.vspace(C.px(14)) })
    local body_h = h - top:getSize().h
    local list = self:shelf_items()
    if #list == 0 then
        local msg = self.segment == "news"
            and "Nessun nuovo capitolo.\nIn Libreria › Aggiornamenti puoi controllare le fonti."
            or "Qui compariranno le serie che leggi.\nCerca un titolo in Esplora."
        self.pages = 1
        return C.vgroup({ top, C.center(w, C.px(200), C.textbox(theme, msg, w - C.px(64), 16, { align = "center", color = theme.text2 })) })
    end
    local opts = {
        subtitle = false,
        on_tap = function(item)
            if self.segment == "reading" then self:resume(item.entry) else app:open_series(item.entry) end
        end,
        on_hold = function(item) app:open_series(item.entry) end,
    }
    local cols = Grid.columns(w, 4, body_h)
    local body = C.paged(theme, w, body_h, function(bh)
        local grid, L = Grid.build(app, self, list, self.page, w, bh, cols, opts)
        self.pages = math.max(1, math.ceil(#list / L.per_page))
        if self.page > self.pages then
            self.page = self.pages
            grid = Grid.build(app, self, list, self.page, w, bh, cols, opts)
        end
        return grid, self.pages
    end, function() return self.page end, function(p) self:on_page(p - self.page) end)
    return C.vgroup({ top, body })
end

-- -------------------------------------------------------------- C · Indice --

--- Riga dell'indice: numero a spaziatura fissa, titolo, valore a destra.
function Home:index_row(w, n, title, right, callback)
    local theme = self.app.theme
    local pad = C.px(20)
    local h = C.px(56)
    local num = C.text(theme, n or "", 16, { font = C.style.label_font })
    local num_w = C.px(40)
    local right_t = C.text(theme, right or "", 16, { font = C.style.label_font })
    local right_w = right_t:getSize().w + C.px(4)
    local title_w = w - pad * 2 - num_w - right_w - C.px(8)
    local row = C.hgroup({
        C.hspace(pad), C.left(num_w, h, num),
        C.left(title_w, h, C.text(theme, title or "", 19, { bold = true, max_width = title_w })),
        C.hspace(C.px(8)), C.right(right_w, h, right_t), C.hspace(pad),
    })
    return C.tap(row, callback, nil, w, h)
end

local function position(entry)
    local ch = entry.last_chapter
    if not ch then return "" end
    local label = (ch.label or ""):gsub("^Capitolo ", "cap. "):gsub("^Issue ", "numero ")
    -- N-13: the series advances by the chapters actually finished, not by the number
    -- of the last one («cap. 181 / 1203» read as 15% even with gaps or extras)
    if entry.chapter_count and entry.completed_count then
        label = label .. " · " .. entry.completed_count .. " di " .. entry.chapter_count .. " letti"
    end
    return label
end

function Home:build_index(w, h)
    local app, theme = self.app, self.app.theme
    local ctx = app.ctx
    local pad = C.px(20)
    local inner = w - pad * 2
    local cont = ctx.library:continue_reading(6)
    local items = {}
    local function add(widget) items[#items + 1] = widget end
    local function label(s) add(C.hgroup({ C.hspace(pad), C.label_text(theme, s, 14) })) end
    local function rule(thick) add(C.hgroup({ C.hspace(pad), C.separator(theme, inner, thick) })) end

    add(C.vspace(C.px(18)))
    local first = cont[1]
    if first then
        local info = Resume.for_series(ctx.library, first.key)
        local detail = info.short .. " · " .. source_name(ctx, first)
        label("Riprendi")
        add(C.vspace(C.px(6)))
        add(C.hgroup({ C.hspace(pad), C.title_text(theme, first.title or "", 36, { max_width = inner }) }))
        add(C.vspace(C.px(6)))
        add(C.hgroup({ C.hspace(pad), C.text(theme, detail, 16, { max_width = inner }) }))
        add(C.vspace(C.px(12)))
        add(C.hgroup({ C.hspace(pad), C.progress(theme, inner, C.px(6), info.action == "resume" and (info.percent or 0) / 100 or 0) }))
        add(C.vspace(C.px(14)))
        add(C.hgroup({ C.hspace(pad), C.button(theme, info.enabled and info.text or (info.text .. " · apri la scheda"), inner, function() self:resume(first) end,
            { height = C.px(54) }) }))
        add(C.vspace(C.px(18)))
        rule(1)
    else
        label("Riprendi")
        add(C.vspace(C.px(8)))
        add(C.hgroup({ C.hspace(pad), C.textbox(theme, "Qui comparirà il capitolo che stai leggendo. Cerca un titolo in Esplora.",
            inner, 17, { color = theme.text2 }) }))
        add(C.vspace(C.px(14)))
        rule(1)
    end

    local head = C.vgroup(items)
    local left = h - head:getSize().h
    local rows = {}
    local row_h = C.px(56) + math.max(1, C.px(1))
    local function section(title, list)
        if #list == 0 or left < C.px(44) + row_h then return end
        rows[#rows + 1] = C.vspace(C.px(14))
        rows[#rows + 1] = C.hgroup({ C.hspace(pad), C.label_text(theme, title, 14) })
        rows[#rows + 1] = C.vspace(C.px(4))
        left = left - C.px(40)
        for _, r in ipairs(list) do
            if left < row_h then break end
            rows[#rows + 1] = r
            rows[#rows + 1] = C.hgroup({ C.hspace(pad), C.separator(theme, inner) })
            left = left - row_h
        end
    end

    local reading = {}
    for i = 2, #cont do
        local e = cont[i]
        reading[#reading + 1] = self:index_row(w, string.format("%02d", i - 1), e.title, position(e), function() self:resume(e) end)
    end
    local news = {}
    for _, e in ipairs(self:updated()) do
        news[#news + 1] = self:index_row(w, "+" .. e.new_chapters, e.title, source_name(ctx, e), function() app:open_series(e) end)
    end
    section("In lettura", reading)
    section("Usciti da poco", news)
    -- the rest of the page: the shortcuts of the other styles' Home
    local links = {}
    for i, l in ipairs(self:links()) do
        links[#links + 1] = self:index_row(w, string.format("%02d", i), l.title, l.right or "", l.callback)
    end
    section("Esplora", links)
    return C.vgroup({ head, C.vgroup(rows) })
end

return Home
