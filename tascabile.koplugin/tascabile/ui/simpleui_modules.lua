--[[--
Moduli di Tascabile per la Home di SimpleUI (contratto di `modules/moduleregistry`
di SimpleUI: id, name, label, category, enabled_key, default_on, build(w, ctx),
getHeight(ctx)). Si aggiungono da SimpleUI con "Aggiungi modulo"; sono spenti
finché l'utente non li sceglie.

- **Fumetti e manga** (`tascabile_reading`): le serie in lettura, con copertina,
  percentuale e capitolo. Tocco: riprende il capitolo; pressione lunga: apre la
  scheda della serie in Tascabile.
- **Tascabile** (`tascabile_actions`): Cerca, Libreria, Novità, Download.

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

--- Esegue `fn` con lo stile "simpleui" e un tema adatto alla Home di SimpleUI,
-- poi rimette lo stile che c'era (l'app di Tascabile può essere aperta).
local function with_style(fn)
    local C = require("tascabile/ui/components")
    local Theme = require("tascabile/ui/theme")
    local previous = C.style
    C.set_style("simpleui")
    local color = Screen.isColorEnabled and Screen:isColorEnabled() or false
    local theme = Theme.new("simpleui", color, Blitbuffer, Screen.night_mode and true or false)
    local ok, result = pcall(fn, C, theme)
    C.style = previous
    if not ok then
        logger.warn("Tascabile: modulo per SimpleUI:", result)
        return nil
    end
    return result
end

local COLS = 5 -- like SimpleUI's own cover rows (Recent Books shows 4 to 6)

local function layout(w)
    local C = require("tascabile/ui/components")
    local gap = C.px(18)
    local cell_w = math.floor((w - gap * (COLS - 1)) / COLS)
    local cover_h = math.floor(cell_w * 1.5)
    return { gap = gap, cell_w = cell_w, cover_h = cover_h,
             h = cover_h + C.px(8) + C.px(24) + C.px(20) + C.px(6) }
end

local function estimated_width()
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
    function mod.getHeight() return layout(estimated_width()).h end
    function mod.build(w)
        local tctx = get_ctx()
        return with_style(function(C, theme)
            local L = layout(w)
            local entries = tctx.library:continue_reading(COLS)
            if #entries == 0 then
                local msg = C.text(theme, "Nessun fumetto in lettura · apri Tascabile", 16, { color = theme.text2 })
                return C.tap(C.left(w, L.h, msg), function() open(nil, "library") end, nil, w, L.h)
            end
            local cells = {}
            for i, e in ipairs(entries) do
                local ch = e.last_chapter or {}
                local path = e.cover_url and tctx.covers:path(e.cover_url) or nil
                local cover = C.cover(theme, path, L.cell_w, L.cover_h, e.title)
                local pct = ch.percent and ch.percent > 0 and math.max(1, math.floor(ch.percent * 100))
                if pct then
                    local flag = C.flag(theme, pct .. "%")
                    cover = C.overlap(L.cell_w, L.cover_h, { cover,
                        C.hgroup({ C.hspace(L.cell_w - flag:getSize().w - C.px(10)), C.vgroup({ C.vspace(C.px(6)), flag }) }) })
                end
                local cell = C.vgroup({
                    cover,
                    C.vspace(C.px(8)),
                    C.center(L.cell_w, C.px(24), C.text(theme, e.title or "", 15, { bold = true, max_width = L.cell_w })),
                    C.center(L.cell_w, C.px(20), C.text(theme, ch.label or "", 13, { color = theme.text2, max_width = L.cell_w })),
                })
                cells[#cells + 1] = C.tap(cell, function()
                    local Bridge = require("tascabile/reader/bridge")
                    if not ch.id then return open(e.key) end
                    local ok, err = Bridge.read(tctx, e.key, ch.id, {})
                    if not ok and err then
                        local InfoMessage = require("ui/widget/infomessage")
                        require("ui/uimanager"):show(InfoMessage:new({ text = err }))
                    end
                end, function() open(e.key) end, L.cell_w, L.h)
                if i < #entries then cells[#cells + 1] = C.hspace(L.gap) end
            end
            return C.left(w, L.h, C.hgroup(cells, "top"))
        end)
    end
    return mod
end

--- Modulo "Tascabile": quattro azioni rapide nello stile di SimpleUI.
function M.actions_module(open)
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
    local function height()
        return Screen:scaleBySize(64) + Screen:scaleBySize(8) + Screen:scaleBySize(26)
    end
    function mod.getHeight() return height() end
    function mod.build(w)
        return with_style(function(C, theme)
            local FrameContainer = require("ui/widget/container/framecontainer")
            local cell_w = math.floor(w / #ACTIONS)
            local sq = C.px(64)
            local cells = {}
            for _, a in ipairs(ACTIONS) do
                local frame = FrameContainer:new({
                    bordersize = 0, padding = 0, margin = 0, radius = C.px(14),
                    background = theme.surface, width = sq, height = sq,
                    C.center(sq, sq, C.icon(theme, a.icon, C.px(30))),
                })
                local cell = C.vgroup({
                    C.center(cell_w, sq, frame),
                    C.vspace(C.px(8)),
                    C.center(cell_w, C.px(26), C.text(theme, a.label, 15)),
                })
                cells[#cells + 1] = C.tap(cell, function() open(nil, a.target) end, nil, cell_w, height())
            end
            return C.hgroup(cells)
        end)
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
        Registry.register(M.reading_module(get_ctx, open))
        Registry.register(M.actions_module(open))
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
