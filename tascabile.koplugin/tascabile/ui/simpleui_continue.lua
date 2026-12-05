--[[--
Modulo "Continua a leggere" per la Home di SimpleUI: libri di KOReader e serie di
Tascabile insieme, per ultima lettura.

- **Libri**: dalla cronologia di KOReader (`ReadHistory`), con la percentuale del
  documento letta dal suo file di impostazioni; i libri segnati come finiti e i file
  che non esistono più restano fuori.
- **Serie**: `Library:continue_reading()` (niente serie completate o abbandonate),
  una voce per serie con la regola unica di `Library:resume()` e i testi di
  `ui/resume.lua`: capitolo e percentuale *del capitolo*, mai della serie.
- **Niente doppioni**: un CBZ nella cronologia che è un capitolo di una serie in
  libreria (percorso registrato, `simpleui_library.owns`) non compare come libro: la
  sua serie lo rappresenta, con l'ora di lettura più recente fra i due.

Tocco: riprende la lettura (libro nel lettore; serie con il capitolo proposto, che si
apre senza rete se è scaricato). Una serie "in pari", completata o senza capitoli
apre la sua scheda. Pressione lunga: il menu del libro di SimpleUI, o le azioni
della serie.
]]

local logger = require("logger")

local M = {}

M.ID = "tascabile_continue"

local function file_exists(path)
    local ok, lfs = pcall(require, "libs/libkoreader-lfs")
    return ok and lfs.attributes(path, "mode") == "file"
end

--- Avanzamento e stato di un libro dal suo file di impostazioni (nil se mai aperto).
local function book_progress(path)
    local ok, result = pcall(function()
        local DocSettings = require("docsettings")
        if DocSettings.hasSidecarFile and not DocSettings:hasSidecarFile(path) then return nil end
        local ds = DocSettings:open(path)
        local summary = ds:readSetting("summary") or {}
        return { percent = ds:readSetting("percent_finished"), status = summary.status }
    end)
    return ok and result or nil
end

local function book_title(path)
    local ok, BookInfoManager = pcall(require, "bookinfomanager")
    if ok and BookInfoManager then
        local okb, info = pcall(BookInfoManager.getBookInfo, BookInfoManager, path, false)
        if okb and info and info.title and info.title ~= "" then return info.title, info.authors end
    end
    local name = path:match("([^/]+)$") or path
    return (name:gsub("%.[^.]+$", "")), nil
end

--- Elementi del modulo, al più `limit`, dal più recente.
-- `deps` (test): history = lista come ReadHistory.hist, progress(path), exists(path), title(path).
function M.items(tctx, limit, deps)
    deps = deps or {}
    local SUILibrary = require("tascabile/ui/simpleui_library")
    local exists = deps.exists or file_exists
    local progress = deps.progress or book_progress
    local title_of = deps.title or book_title
    local history = deps.history
    if not history then
        local ok, ReadHistory = pcall(require, "readhistory")
        history = ok and ReadHistory and ReadHistory.hist or {}
    end

    local out, series_at = {}, {}
    -- reading time of a series = its latest chapter read, in Tascabile or in KOReader
    for _, e in ipairs(tctx.library:continue_reading(limit)) do
        local item = { kind = "series", key = e.key, entry = e, time = e.last_read_at or 0 }
        out[#out + 1] = item
        series_at[e.key] = item
    end
    local books = 0
    for _, h in ipairs(history) do
        if books >= limit then break end
        local path = h.file
        if type(path) == "string" and not h.dim then
            if SUILibrary.owns(tctx, path) then
                local key = tctx.library:find_by_path(path)
                local item = series_at[key]
                if item and (h.time or 0) > item.time then item.time = h.time end
            elseif exists(path) then
                local p = progress(path)
                if not (p and p.status == "complete") then
                    local title, authors = title_of(path)
                    out[#out + 1] = { kind = "book", path = path, time = h.time or 0, title = title,
                                      authors = authors, percent = p and tonumber(p.percent) }
                    books = books + 1
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.time ~= b.time then return a.time > b.time end
        return (a.title or (a.entry and a.entry.title) or "") < (b.title or (b.entry and b.entry.title) or "")
    end)
    while #out > limit do table.remove(out) end
    return out
end

--- Didascalia di un libro: percentuale del documento.
function M.book_caption(item)
    local pct = item.percent and math.floor(item.percent * 100 + 0.5)
    if pct and pct > 0 then return math.min(pct, 99) .. "%" end
    return "Iniziato"
end

local function book_cover(path)
    local ok, BookInfoManager = pcall(require, "bookinfomanager")
    if not ok or not BookInfoManager then return nil end
    local okb, info = pcall(BookInfoManager.getBookInfo, BookInfoManager, path, true)
    if okb and info and info.has_cover and info.cover_bb then return { bb = info.cover_bb } end
    return nil
end

local function open_book(path)
    local ReaderUI = require("apps/reader/readerui")
    ReaderUI:showReader(path)
end

local function book_hold(path)
    local ok, Dialog = pcall(require, "features/library/sui_book_hold_dialog")
    if ok and type(Dialog) == "table" and type(Dialog.show) == "function" then
        local okd = pcall(Dialog.show, path, { refresh_fn = function() end, reveal_fn = function() end })
        if okd then return end
    end
    open_book(path)
end

-- aperta dalla Home: "indietro" e la barra di SimpleUI riportano alla Home
local HOME = { origin = "home" }

--- Azioni della serie (pressione lunga), nel foglio di SimpleUI se c'è.
local function series_hold(tctx, key, open)
    local Resume = require("tascabile/ui/resume")
    local SUILibrary = require("tascabile/ui/simpleui_library")
    local info, entry = Resume.for_series(tctx.library, key)
    local rows = {}
    if info.enabled then
        rows[#rows + 1] = { text = info.text, callback = function()
            SUILibrary.read(tctx, key, info.chapter.id, { origin = "home" })
        end }
    end
    rows[#rows + 1] = { text = "Apri la scheda della serie", callback = function() open(key, nil, HOME) end }
    if entry and (entry.new_chapters or 0) > 0 then
        rows[#rows + 1] = { text = "Mostra le novità (" .. entry.new_chapters .. ")", callback = function()
            open(key, nil, { origin = "home", chapter_filter = "new" })
        end }
    end
    local ok, ActionSheet = pcall(require, "engines/sui_action_sheet")
    if ok and type(ActionSheet) == "table" and ActionSheet.show and ActionSheet.list then
        local shown = pcall(ActionSheet.show, { name = "tascabile_series_actions", title = entry and entry.title or "",
            auto_close = true, sections = { ActionSheet.list(rows) } })
        if shown then return end
    end
    open(key, nil, HOME)
end

--- Il modulo. `layout(w)` e `with_style(fn, tctx)` vengono da `simpleui_modules`.
function M.module(get_ctx, open, layout, with_style, estimated_width)
    local mod = {
        id = M.ID,
        name = "Continua a leggere: libri, manga e comics",
        label = "Continua a leggere",
        category = "books",
        enabled_key = "tascabile_continue_enabled",
        default_on = false,
        has_covers = true,
    }
    function mod.getHeight(ctx) return layout(estimated_width(ctx)).h end
    -- rebuilt by SimpleUI each time its Home is shown (also back from the reader)
    function mod.build(w, ctx)
        local tctx = get_ctx()
        w = tonumber(w) or estimated_width(ctx)
        return with_style(function(C, theme)
            local L = layout(w)
            local items = M.items(tctx, L.cols)
            if #items == 0 then
                local msg = C.text(theme, "Niente in lettura", 16, { color = theme.text2 })
                return C.left(w, L.h, msg)
            end
            local Resume = require("tascabile/ui/resume")
            local SUILibrary = require("tascabile/ui/simpleui_library")
            local cells = {}
            for i, it in ipairs(items) do
                local cover, title, caption, tap, hold
                if it.kind == "book" then
                    cover = C.cover(theme, book_cover(it.path), L.cell_w, L.cover_h, it.title)
                    title, caption = it.title, M.book_caption(it)
                    tap = function() open_book(it.path) end
                    hold = function() book_hold(it.path) end
                else
                    local e = it.entry
                    local info = Resume.describe(tctx.library:resume(e.key), e)
                    local path = e.cover_url and tctx.covers:path(e.cover_url) or nil
                    cover = C.cover(theme, path, L.cell_w, L.cover_h, e.title)
                    title, caption = e.title or "", info.short ~= "" and info.short or "Apri la serie"
                    tap = function()
                        -- the same rule as the series page; nothing to resume: its page
                        if not info.enabled then return open(e.key, nil, HOME) end
                        SUILibrary.read(tctx, e.key, info.chapter.id, { origin = "home" })
                    end
                    hold = function() series_hold(tctx, e.key, open) end
                end
                local cell = C.vgroup({
                    cover,
                    C.vspace(C.px(8)),
                    C.center(L.cell_w, C.px(24), C.text(theme, title or "", L.title_size, { bold = true, max_width = L.cell_w })),
                    C.center(L.cell_w, C.px(20), C.text(theme, caption or "", 13, { color = theme.text2, max_width = L.cell_w })),
                })
                cells[#cells + 1] = C.tap(cell, function()
                    local ok, err = pcall(tap)
                    if not ok then logger.warn("Tascabile: Continua a leggere:", err) end
                end, hold, L.cell_w, L.h)
                if i < #items then cells[#cells + 1] = C.hspace(L.gap) end
            end
            return C.left(w, L.h, C.hgroup(cells, "top"))
        end, tctx)
    end
    return mod
end

return M
