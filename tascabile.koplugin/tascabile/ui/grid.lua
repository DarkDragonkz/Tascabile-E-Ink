--[[--
Griglia ed elenco paginati di serie (copertina, titolo, sottotitolo,
avanzamento o capitoli non letti). Usati da Home, Libreria, Esplora e ricerca.

Le dimensioni si calcolano dallo spazio disponibile: le copertine hanno sempre
proporzione 2:3 e il numero di righe per pagina è quello che entra senza
tagliare nulla. Si decodificano solo le copertine della pagina visibile.
]]

local C = require("tascabile/ui/components")
local Registry = require("tascabile/sources/registry")
local Resume = require("tascabile/ui/resume")
local text = require("tascabile/util/text")

local Grid = {}

local function referer_for(source_id)
    local def = Registry.definition(source_id or "")
    return def and (def.base_url .. "/") or nil
end
Grid.referer_for = referer_for

--- Colonne effettive: quelle scelte dall'utente, ridotte solo se lo spazio non basta
-- per copertine leggibili (larghezza minima della cella). La scelta salvata non cambia.
Grid.MIN_CELL = 100 -- dp: 4 columns still fit a 1264 px screen at 300 dpi
-- In orizzontale (spazio `w` × `h` più largo che alto) le colonne crescono con il
-- rapporto tra i lati dello schermo (3 → 4 sul Colorsoft): più serie per pagina,
-- copertine grandi come in verticale, titoli interi.
function Grid.columns(w, wanted, h)
    wanted = math.max(1, math.floor(tonumber(wanted) or 3))
    if h and h > 0 and w > h * 1.15 then
        local ok, Device = pcall(require, "device")
        local sw = ok and Device and Device.screen and Device.screen:getWidth() or w
        local sh = ok and Device and Device.screen and Device.screen:getHeight() or h
        local ratio = math.max(sw, sh) / math.max(1, math.min(sw, sh))
        wanted = math.ceil(wanted * ratio - 0.05)
    end
    -- 0.44.2: inside LibriMela the grid keeps to its page margin, as the title above
    local gap, side = C.px(14), C.page_pad(C.px(16))
    local fit = math.floor((w - side * 2 + gap) / (C.px(Grid.MIN_CELL) + gap))
    return math.max(1, math.min(wanted, fit))
end

--- «In Libreria» per un risultato di una fonte già nella Libreria, altrimenti nil.
function Grid.library_mark(ctx, item, source_id)
    local model = require("tascabile/core/model")
    local src = item.source or source_id
    local entry = src and item.id and ctx.library:get(model.series_key(src, item.id))
    return entry and entry.in_library and "In Libreria" or nil
end

--- Copie dei risultati con «In Libreria» nella didascalia (sotto il titolo).
function Grid.mark_library(ctx, items, source_id)
    local out = {}
    for i, item in ipairs(items) do
        local mark = Grid.library_mark(ctx, item, source_id)
        if mark then
            local copy = {}
            for k, v in pairs(item) do copy[k] = v end
            copy.subtitle = (item.subtitle and item.subtitle ~= "") and (mark .. " · " .. item.subtitle) or mark
            copy.in_library_mark = true
            item = copy
        end
        out[i] = item
    end
    return out
end

--- Calcola colonne, misure e elementi per pagina.
function Grid.layout(w, h, cols, opts)
    opts = opts or {}
    local gap = C.px(14)
    local side = C.page_pad(C.px(16))
    local caption_h = C.px(opts.subtitle == false and 30 or 50) + (opts.progress and C.px(10) or 0)
    local max_cell_w = math.floor((w - side * 2 - gap * (cols - 1)) / cols)
    local full_h = math.floor(max_cell_w * 1.5) + C.px(8) + caption_h
    -- rows: as many as fit with covers at >= 90% of the column width (at 75% the
    -- 4 columns got a third row of small covers and cut titles); a
    -- 2-column grid still shows two rows when there is room for readable covers
    local rows = opts.rows or math.max(1, math.floor(h / (full_h * 0.9)))
    if not opts.rows and cols == 2 and rows < 2 and h >= 2 * (caption_h + gap + C.px(150)) then rows = 2 end
    local cover_h = math.min(math.floor(max_cell_w * 1.5),
        math.floor((h - gap * rows) / rows) - C.px(8) - caption_h)
    cover_h = math.max(cover_h, C.px(60))
    local cell_w = math.min(max_cell_w, math.floor(cover_h / 1.5))
    local cell_h = cover_h + C.px(8) + caption_h
    -- spread the columns over the full width when covers got narrower
    local free = w - side * 2 - cell_w * cols
    local spacing = cols > 1 and math.floor(free / (cols - 1)) or 0
    return {
        cols = cols, rows = rows, per_page = cols * rows,
        cell_w = cell_w, cover_h = cover_h, cell_h = cell_h,
        gap = gap, hgap = spacing, side = cols > 1 and side or math.floor((w - cell_w) / 2),
    }
end

--- Cella: copertina + didascalia.
function Grid.cell(app, screen, item, L, opts)
    local theme = app.theme
    local cover_path = app:cover_path(screen, item.cover_url, referer_for(item.source), item.source)
    local cover = C.cover(theme, cover_path, L.cell_w, L.cover_h, item.title)
    -- Cover mark only for news (top-right); the reading position is written in the
    -- caption (0.40.4: the offline mark went with Tascabile's Libreria)
    local badge
    local marks = { cover }
    -- Mela: round count badge top-right (new chapters)
    local new = item.badge and item.badge:match("^%+(%d+)$")
    if new then
        local mark = C.round_badge(theme, new)
        local mw = mark:getSize().w
        marks[#marks + 1] = C.hgroup({ C.hspace(L.cell_w - mw - C.px(10)), C.vgroup({ C.vspace(C.px(6)), mark }) })
    end
    if #marks > 1 then badge = C.overlap(L.cell_w, L.cover_h, marks) end
    -- X-4: «⋯» for what the long press does, on the line under the title as in LibriMela's
    -- Libreria (the title keeps the whole width); beside the title when it is alone
    local has_sub = opts.subtitle ~= false and item.subtitle and item.subtitle ~= ""
    local more_w = opts.on_hold and C.px(22) or 0
    -- captions aligned on the left, like LibriMela and Apple Books
    local function caption(widget) return widget end
    local lines = {
        badge or cover,
        C.vspace(C.px(6)),
        caption(C.text(theme, item.title or "", 15, { bold = true, max_width = L.cell_w - (has_sub and 0 or more_w) })),
    }
    if has_sub then
        local words, room = item.subtitle, L.cell_w - more_w
        if item.in_library_mark and C.text(theme, "In Libreria", 13):getSize().w > room then
            words = "Libreria" -- a narrow cell (the search's strips): whole, not «In Libre…»
        end
        lines[#lines + 1] = caption(C.text(theme, words, 13, { color = theme.text2, max_width = room }))
    end
    local last_h = lines[#lines]:getSize().h
    local cell = C.vgroup(lines)
    local face = C.left(L.cell_w, L.cell_h, cell)
    if opts.on_hold then
        local area = C.px(44)
        local ch = cell:getSize().h
        local mid = math.floor((L.cell_h - ch) / 2) + ch - math.floor(last_h / 2)
        local y = math.max(0, math.min(mid - math.floor(area / 2), L.cell_h - area))
        -- first in the group: its touch comes before the cell's
        face = C.overlap(L.cell_w, L.cell_h, {
            C.vgroup({ C.vspace(y), C.hgroup({ C.hspace(L.cell_w - area),
                C.more_tap(theme, area, area, function() opts.on_hold(item) end, mid - y - math.floor(area / 2)) }) }, "left"),
            face,
        })
    end
    return C.tap(face, function() opts.on_tap(item) end,
        opts.on_hold and function() opts.on_hold(item) end or nil, L.cell_w, L.cell_h)
end

--- B-9 (0.46.0): tocco lungo su una copertina di un catalogo o di una ricerca: aggiungere
-- alla Libreria con uno stato (o cambiarlo) senza aprire la scheda, che carica dalla rete.
function Grid.hold_menu(app, item)
    local lib = app.ctx.library
    local Library = require("tascabile/storage/library")
    local key = item.key or (item.source and item.id and require("tascabile/core/model").series_key(item.source, item.id))
    if not key then return end
    local entry = lib:get(key)
    local inside = entry and lib:get(lib:primary_key(key)).in_library
    local items = { { text = "Apri la scheda della serie", callback = function() app:open_series(item) end } }
    for _, status in ipairs(Library.STATUSES) do
        local current = inside and lib:get(lib:primary_key(key)).reading_status == status
        items[#items + 1] = { text = (current and "✓ " or "") .. Library.STATUS_LABELS[status], callback = function()
            if not lib:get(key) then
                lib:upsert({ key = key, source = item.source, id = item.id, title = item.title,
                    cover_url = item.cover_url, kind = item.kind, lang = item.lang, adult = item.adult })
            end
            local adding = not lib:get(lib:primary_key(key)).in_library
            lib:set_status(key, status)
            if app:save_data(lib) then
                app:notice((adding and "Aggiunta alla Libreria · " or "Stato di lettura · ") .. Library.STATUS_LABELS[status])
            end
            app:refresh()
        end }
    end
    app:menu(inside and "Stato di lettura" or "Aggiungi alla Libreria come…", items)
end

--- Pagina di griglia. `page` parte da 1.
function Grid.build(app, screen, items, page, w, h, cols, opts)
    opts = opts or {}
    local L = Grid.layout(w, h, cols, opts)
    local first = (page - 1) * L.per_page + 1
    local rows = {}
    for r = 0, L.rows - 1 do
        local cells = { C.hspace(L.side) }
        local any = false
        for c = 0, L.cols - 1 do
            local item = items[first + r * L.cols + c]
            if c > 0 then cells[#cells + 1] = C.hspace(L.hgap) end
            if item then
                any = true
                cells[#cells + 1] = Grid.cell(app, screen, item, L, opts)
            else
                cells[#cells + 1] = C.hspace(L.cell_w)
            end
        end
        if not any then break end
        rows[#rows + 1] = C.hgroup(cells, "top")
        rows[#rows + 1] = C.vspace(L.gap)
    end
    return C.vgroup(rows), L
end

--- Elenco con miniatura: più titoli per pagina, utile per raccolte lunghe.
function Grid.list_layout(h)
    local row_h = C.px(96)
    return { row_h = row_h, per_page = math.max(1, math.floor(h / (row_h + C.px(1)))) }
end

function Grid.build_list(app, screen, items, page, w, h, opts)
    opts = opts or {}
    local theme = app.theme
    local L = Grid.list_layout(h)
    local first = (page - 1) * L.per_page + 1
    local rows = {}
    for i = first, math.min(#items, first + L.per_page - 1) do
        local item = items[i]
        local thumb_w, thumb_h = C.px(56), C.px(84)
        local path = app:cover_path(screen, item.cover_url, referer_for(item.source), item.source)
        -- what is on the device is in the subtitle (Device.describe)
        rows[#rows + 1] = C.row(theme, w, {
            title = item.title,
            subtitle = item.subtitle,
            height = L.row_h,
            leading = C.cover(theme, path, thumb_w, thumb_h, ""),
            leading_w = thumb_w + C.px(14),
            callback = function() opts.on_tap(item) end,
            hold = opts.on_hold and function() opts.on_hold(item) end or nil,
        })
        rows[#rows + 1] = C.separator(theme, w)
    end
    return C.vgroup(rows), L
end

--- Riassunto da una voce di libreria (per griglie ed elenchi).
function Grid.from_entry(entry)
    -- caption: the chapter being read and how far into *that chapter*
    -- ("Cap. 181 · 10%"), never shown as a progress bar of the whole series
    local subtitle
    local last = entry.last_chapter
    if last and (last.label or last.id) then
        local cap = Resume.short_label(last.label or last.id)
        local pct = (tonumber(last.percent) or 0) < 1 and Resume.percent(last)
        if pct then
            subtitle = cap .. " · " .. pct .. "%"
        elseif (tonumber(last.percent) or 0) >= 1 then
            subtitle = cap .. " · letto"
        else
            subtitle = cap
        end
    elseif entry.chapter_count then
        subtitle = entry.chapter_count .. " " .. text.units(entry.kind, entry.chapter_count)
    end
    return {
        key = entry.key, source = entry.source, id = entry.id, title = entry.title,
        cover_url = entry.cover_url, kind = entry.kind,
        subtitle = subtitle and text.truncate(subtitle, 40) or nil,
        badge = (entry.new_chapters or 0) > 0 and ("+" .. entry.new_chapters) or nil,
        entry = entry,
    }
end

return Grid
