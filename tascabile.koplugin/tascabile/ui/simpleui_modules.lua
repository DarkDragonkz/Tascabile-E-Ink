--[[--
Moduli di Tascabile per la Home di SimpleUI (contratto di `modules/moduleregistry`
di SimpleUI: id, name, label, category, enabled_key, default_on, build(w, ctx),
getHeight(ctx)). Si aggiungono da SimpleUI con "Aggiungi modulo"; sono spenti
finché l'utente non li sceglie.

- **Fumetti e manga** (`tascabile_reading`): le serie in lettura, con copertina,
  percentuale e capitolo. Tocco: riprende il capitolo; pressione lunga: apre la
  scheda della serie in Tascabile.
- **Tascabile** (`tascabile_actions`): Cerca, Libreria, Novità, Download.
- **Continua a leggere** (`tascabile_continue`, `ui/simpleui_continue.lua`): libri di
  KOReader e serie di Tascabile insieme, per ultima lettura.

Disegnati con i componenti di Tascabile nello stile interno "simpleui", lo stesso
di Tascabile dentro le barre di SimpleUI.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local logger = require("logger")

local Screen = Device.screen

local M = {}

M.READING_ID = "tascabile_reading"
M.ACTIONS_ID = "tascabile_actions"

--- Colori come nell'app: a colori solo se lo schermo li ha e l'utente non ha scelto
-- "Bianco e nero" in Tascabile; la modalità notte di KOReader vale anche qui.
function M.color_enabled(tctx)
    local color = Screen.isColorEnabled and Screen:isColorEnabled() or false
    if tctx and tctx.settings and tctx.settings:get("color_mode") == "gray" then color = false end
    return color
end

--- Esegue `fn` con lo stile "simpleui" e un tema adatto alla Home di SimpleUI,
-- poi rimette lo stile che c'era (l'app di Tascabile può essere aperta).
local function with_style(fn, tctx)
    local C = require("tascabile/ui/components")
    local Theme = require("tascabile/ui/theme")
    local previous = C.style
    C.set_style("simpleui")
    local theme = Theme.new("simpleui", M.color_enabled(tctx), Blitbuffer, Screen.night_mode and true or false)
    local ok, result = pcall(fn, C, theme)
    C.style = previous
    if not ok then
        logger.warn("Tascabile: modulo per SimpleUI:", result)
        return nil
    end
    return result
end

M.MAX_COLS = 5      -- like SimpleUI's own cover rows (Recent Books shows 4 to 6)
M.MIN_CELL = 80     -- narrowest readable cover (dp, ~15 mm at 300 dpi), title and chapter under it
M.MAX_CELL = 170    -- in a wide column with few covers they do not grow past this

--- Misure del modulo "Fumetti e manga" dalla larghezza assegnata da SimpleUI
-- (tutta la riga, metà o meno): quante copertine, quanto larghe, altezza totale.
function M.layout(w)
    local C = require("tascabile/ui/components")
    local gap = w < C.px(500) and C.px(10) or C.px(18)
    local cols = math.floor((w + gap) / (C.px(M.MIN_CELL) + gap))
    cols = math.max(1, math.min(M.MAX_COLS, cols))
    local cell_w = math.min(C.px(M.MAX_CELL), math.floor((w - gap * (cols - 1)) / cols))
    local cover_h = math.floor(cell_w * 1.5)
    local title = cell_w < C.px(130) and 13 or 15
    return { cols = cols, gap = gap, cell_w = cell_w, cover_h = cover_h, title_size = title,
             h = cover_h + C.px(8) + C.px(24) + C.px(20) + C.px(6) }
end
local layout = M.layout

local function estimated_width(ctx)
    if ctx and tonumber(ctx.col_w) then return ctx.col_w end
    -- SimpleUI lays modules out in a column with side margins
    return Screen:getWidth() - Screen:scaleBySize(48)
end

--- Modulo "Fumetti e manga".
function M.reading_module(get_ctx, open)
    local mod = {
        id = M.READING_ID,
        name = "Tascabile: fumetti e manga in lettura",
        label = "Fumetti e manga",
        category = "books",
        enabled_key = "tascabile_reading_enabled",
        default_on = false,
        has_covers = true,
    }
    function mod.label_right_func() return "Tascabile" end
    function mod.getHeight(ctx) return layout(estimated_width(ctx)).h end
    -- SimpleUI rebuilds its Home modules on show (also back from the reader): the
    -- percentage, chapter and order are read again here, no listener needed
    function mod.build(w, ctx)
        local tctx = get_ctx()
        w = tonumber(w) or estimated_width(ctx)
        return with_style(function(C, theme)
            local L = layout(w)
            local entries = tctx.library:continue_reading(L.cols)
            if #entries == 0 then
                local msg = C.text(theme, "Nessun fumetto in lettura · apri Tascabile", 16, { color = theme.text2 })
                return C.tap(C.left(w, L.h, msg), function() open(nil, "library") end, nil, w, L.h)
            end
            local cells = {}
            local Resume = require("tascabile/ui/resume")
            for i, e in ipairs(entries) do
                local info = Resume.describe(tctx.library:resume(e.key), e)
                local path = e.cover_url and tctx.covers:path(e.cover_url) or nil
                local cover = C.cover(theme, path, L.cell_w, L.cover_h, e.title)
                local pct = info.action == "resume" and info.percent
                if pct then
                    local flag = C.flag(theme, pct .. "%")
                    cover = C.overlap(L.cell_w, L.cover_h, { cover,
                        C.hgroup({ C.hspace(L.cell_w - flag:getSize().w - C.px(10)), C.vgroup({ C.vspace(C.px(6)), flag }) }) })
                end
                local cell = C.vgroup({
                    cover,
                    C.vspace(C.px(8)),
                    C.center(L.cell_w, C.px(24), C.text(theme, e.title or "", L.title_size, { bold = true, max_width = L.cell_w })),
                    C.center(L.cell_w, C.px(20), C.text(theme, info.short, 13, { color = theme.text2, max_width = L.cell_w })),
                })
                cells[#cells + 1] = C.tap(cell, function()
                    local Bridge = require("tascabile/reader/bridge")
                    -- same rule as Tascabile's series page; caught up: open the series
                    if not info.enabled then return open(e.key) end
                    local ok, err = Bridge.read(tctx, e.key, info.chapter.id, {})
                    if not ok and err then
                        local InfoMessage = require("ui/widget/infomessage")
                        require("ui/uimanager"):show(InfoMessage:new({ text = err }))
                    end
                end, function() open(e.key) end, L.cell_w, L.h)
                if i < #entries then cells[#cells + 1] = C.hspace(L.gap) end
            end
            return C.left(w, L.h, C.hgroup(cells, "top"))
        end, tctx)
    end
    return mod
end

--- Misure delle azioni rapide: quattro in fila se c'è posto, altrimenti su due
-- righe (2 + 2) o una per riga; l'altezza segue il numero di righe.
function M.actions_layout(w)
    local C = require("tascabile/ui/components")
    local n = 4
    local min_cell = C.px(88)
    local per_row = math.max(1, math.min(n, math.floor(w / min_cell)))
    if per_row == 3 then per_row = 2 end -- 2 + 2 rather than 3 + 1
    local rows = math.ceil(n / per_row)
    local cell_w = math.floor(w / per_row)
    local sq = math.min(C.px(64), cell_w - C.px(16))
    local cell_h = sq + C.px(8) + C.px(26)
    local row_gap = C.px(12)
    return { per_row = per_row, rows = rows, cell_w = cell_w, sq = sq, cell_h = cell_h, row_gap = row_gap,
             h = rows * cell_h + (rows - 1) * row_gap }
end

--- Modulo "Tascabile": quattro azioni rapide nello stile di SimpleUI.
function M.actions_module(open, get_ctx)
    local mod = {
        id = M.ACTIONS_ID,
        name = "Tascabile: azioni rapide",
        label = "Tascabile",
        category = "shortcuts",
        enabled_key = "tascabile_actions_enabled",
        default_on = false,
    }
    local ACTIONS = {
        { icon = "search", label = "Cerca", target = "search" },
        { icon = "library", label = "Libreria", target = "library" },
        { icon = "refresh", label = "Novità", target = "updates" },
        { icon = "download", label = "Download", target = "downloads" },
    }
    M.ACTIONS = ACTIONS
    function mod.getHeight(ctx) return M.actions_layout(estimated_width(ctx)).h end
    function mod.build(w, ctx)
        w = tonumber(w) or estimated_width(ctx)
        local tctx = get_ctx and get_ctx() or nil
        return with_style(function(C, theme)
            local FrameContainer = require("ui/widget/container/framecontainer")
            local L = M.actions_layout(w)
            local rows, cells = {}, {}
            for i, a in ipairs(ACTIONS) do
                local frame = FrameContainer:new({
                    bordersize = 0, padding = 0, margin = 0, radius = C.px(14),
                    background = theme.surface, width = L.sq, height = L.sq,
                    C.center(L.sq, L.sq, C.icon(theme, a.icon, math.floor(L.sq * 0.47))),
                })
                local cell = C.vgroup({
                    C.center(L.cell_w, L.sq, frame),
                    C.vspace(C.px(8)),
                    C.center(L.cell_w, C.px(26), C.text(theme, a.label, 15, { max_width = L.cell_w })),
                })
                cells[#cells + 1] = C.tap(cell, function() open(nil, a.target) end, nil, L.cell_w, L.cell_h)
                if #cells == L.per_row or i == #ACTIONS then
                    if #rows > 0 then rows[#rows + 1] = C.vspace(L.row_gap) end
                    rows[#rows + 1] = C.hgroup(cells)
                    cells = {}
                end
            end
            return C.vgroup(rows)
        end, tctx)
    end
    return mod
end

local registered = false

--- Registra i due moduli presso SimpleUI (una volta per sessione).
-- `get_ctx()` restituisce il contesto di Tascabile; `open(series_key, target)` lo apre.
function M.register(get_ctx, open)
    if registered then return true end
    local SUI = require("tascabile/ui/simpleui")
    if not SUI.available() then return false end
    local Registry = SUI.module_registry()
    if not Registry then return false end
    local ok, err = pcall(function()
        -- books and comics together (the first two stay available as alternatives)
        Registry.register(require("tascabile/ui/simpleui_continue").module(get_ctx, open, layout, with_style, estimated_width))
        Registry.register(M.reading_module(get_ctx, open))
        Registry.register(M.actions_module(open, get_ctx))
    end)
    if not ok then
        logger.warn("Tascabile: moduli per SimpleUI non registrati:", err)
        return false
    end
    registered = true
    return true
end

function M._reset() registered = false end

return M
