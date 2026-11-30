--[[--
Componenti grafici di Tascabile, costruiti sui widget nativi di KOReader.

Principi E-Ink: niente animazioni, ombre o trasparenze; angoli leggermente
arrotondati (raggio piccolo e costante); separatori sottili; aree di tocco
ampie (almeno ~9 mm); testo sempre in grigi pieni.
]]

local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local ImageWidget = require("ui/widget/imagewidget")
local InputContainer = require("ui/widget/container/inputcontainer")
local LeftContainer = require("ui/widget/container/leftcontainer")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local OverlapGroup = require("ui/widget/overlapgroup")
local RightContainer = require("ui/widget/container/rightcontainer")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local textutil = require("tascabile/util/text")

local Screen = Device.screen

local C = {}

C.ICON_DIR = nil -- set by the app: <plugin>/icons

function C.px(n) return Screen:scaleBySize(n) end

C.RADIUS = 8
C.FONT = "cfont"
C.FONT_BOLD = "tfont"

function C.face(size, bold)
    return Font:getFace(bold and C.FONT_BOLD or C.FONT, size)
end

-- ------------------------------------------------------------- primitive --

--- Area di tocco: avvolge `child` e chiama `callback` (e `hold` con pressione lunga).
local Tap = InputContainer:extend({
    callback = nil,
    hold_callback = nil,
})

function Tap:init()
    local size = self[1]:getSize()
    self.dimen = Geom:new({ x = 0, y = 0, w = self.width or size.w, h = self.height or size.h })
    self.ges_events = {
        TapTascabile = { GestureRange:new({ ges = "tap", range = self.dimen }) },
        HoldTascabile = { GestureRange:new({ ges = "hold", range = self.dimen }) },
    }
end

function Tap:getSize()
    return self.dimen
end

function Tap:onTapTascabile()
    if self.callback then self.callback() end
    return true
end

function Tap:onHoldTascabile()
    if self.hold_callback then self.hold_callback() return true end
    if self.callback then self.callback() return true end
    return false
end

C.Tap = Tap

function C.tap(child, callback, hold_callback, w, h)
    return Tap:new({ child, callback = callback, hold_callback = hold_callback, width = w, height = h })
end

--- Rettangolo pieno (separatori, barre).
function C.box(w, h, color, radius)
    return FrameContainer:new({
        bordersize = 0, padding = 0, margin = 0,
        background = color, radius = radius,
        width = w, height = h,
        HorizontalSpan:new({ width = w }),
    })
end

function C.hspace(w) return HorizontalSpan:new({ width = w }) end
function C.vspace(h) return VerticalSpan:new({ width = h }) end

function C.separator(theme, w)
    return C.box(w, math.max(1, C.px(1)), theme.separator)
end

function C.text(theme, s, size, opts)
    opts = opts or {}
    return TextWidget:new({
        text = s or "",
        face = C.face(size or 20, opts.bold),
        bold = opts.bold,
        fgcolor = opts.color or theme.text,
        max_width = opts.max_width,
        padding = 0,
    })
end

function C.textbox(theme, s, width, size, opts)
    opts = opts or {}
    return TextBoxWidget:new({
        text = s or "",
        face = C.face(size or 18, opts.bold),
        bold = opts.bold,
        width = width,
        height = opts.height,
        height_overflow_show_ellipsis = opts.height ~= nil,
        fgcolor = opts.color or theme.text,
        bgcolor = opts.bg or theme.bg,
        alignment = opts.align or "left",
        line_height = opts.line_height or 0.25,
    })
end

function C.left(w, h, child)
    return LeftContainer:new({ dimen = Geom:new({ w = w, h = h }), child })
end

--- Area w×h con il contenuto in alto a sinistra (LeftContainer lo centra in verticale:
-- nell'emulatore le schermate più corte avevano un vuoto sopra il contenuto).
function C.top(w, h, child)
    return WidgetContainer:new({ dimen = Geom:new({ w = w, h = h }), child })
end

function C.right(w, h, child)
    return RightContainer:new({ dimen = Geom:new({ w = w, h = h }), child })
end

function C.center(w, h, child)
    return CenterContainer:new({ dimen = Geom:new({ w = w, h = h }), child })
end

function C.hgroup(items, align)
    local g = HorizontalGroup:new({ align = align or "center" })
    for _, it in ipairs(items) do g[#g + 1] = it end
    return g
end

function C.vgroup(items, align)
    local g = VerticalGroup:new({ align = align or "left" })
    for _, it in ipairs(items) do g[#g + 1] = it end
    return g
end

function C.overlap(w, h, items)
    local g = OverlapGroup:new({ dimen = Geom:new({ w = w, h = h }) })
    for _, it in ipairs(items) do g[#g + 1] = it end
    return g
end

--- Icona SVG del plugin (invertita nel tema scuro).
-- In modalità notte l'icona resta scura e la inverte lo schermo, come lo sfondo:
-- con `original_in_nightmode` KOReader re-invertirebbe tutto il riquadro e intorno
-- all'icona comparirebbe un quadrato chiaro.
function C.icon(theme, name, size)
    return ImageWidget:new({
        file = C.ICON_DIR .. "/" .. name .. ".svg",
        width = size, height = size,
        alpha = true,
        invert = (theme.dark and not theme.night) or nil,
        original_in_nightmode = not theme.night,
    })
end

-- -------------------------------------------------------------- elementi --

--- Copertina proporzionata (mai deformata) con segnaposto finché manca.
function C.cover(theme, path, w, h, title)
    local inner
    if path then
        inner = ImageWidget:new({
            file = path,
            width = w, height = h,
            scale_factor = 0, -- fit inside, keep the aspect ratio
            file_do_cache = false,
        })
    else
        inner = C.center(w, h, C.textbox(theme, textutil.truncate(title or "", 40), w - C.px(16), 14,
            { align = "center", color = theme.text2, bg = theme.surface }))
    end
    return FrameContainer:new({
        bordersize = 0, padding = 0, margin = 0,
        radius = C.RADIUS,
        background = theme.surface,
        width = w, height = h,
        C.center(w, h, inner),
    })
end

--- Barra di avanzamento.
function C.progress(theme, w, h, fraction)
    fraction = math.max(0, math.min(1, fraction or 0))
    local filled = math.floor(w * fraction + 0.5)
    local items = {}
    if filled > 0 then items[#items + 1] = C.box(filled, h, theme.progress_fill) end
    if w - filled > 0 then items[#items + 1] = C.box(w - filled, h, theme.progress_track) end
    return C.hgroup(items)
end

--- Pulsante: `primary` usa l'accento, altrimenti la superficie secondaria.
function C.button(theme, label, w, callback, opts)
    opts = opts or {}
    local h = opts.height or C.px(44)
    local bg = opts.primary and theme.accent or theme.surface
    local fg = opts.primary and theme.on_accent or theme.text
    local content = C.center(w, h, C.text(theme, label, opts.size or 17, { bold = true, color = fg, max_width = w - C.px(12) }))
    local frame = FrameContainer:new({
        bordersize = opts.border and C.px(1) or 0, color = theme.separator,
        padding = 0, margin = 0, radius = C.RADIUS,
        background = bg, width = w, height = h,
        content,
    })
    if opts.disabled then return frame end
    return C.tap(frame, callback, opts.hold, w, h)
end

--- Etichetta compatta (generi, stato, fonte).
function C.chip(theme, label, opts)
    opts = opts or {}
    local t = C.text(theme, label, opts.size or 14, { color = opts.active and theme.on_accent or theme.text2, bold = opts.active })
    local frame = FrameContainer:new({
        bordersize = opts.active and 0 or C.px(1), color = theme.separator,
        padding = 0, padding_left = C.px(10), padding_right = C.px(10),
        padding_top = C.px(4), padding_bottom = C.px(4),
        radius = C.px(12), background = opts.active and theme.accent or theme.bg,
        t,
    })
    if opts.callback then return C.tap(frame, opts.callback) end
    return frame
end

--- Riga di elenco con titolo, sottotitolo e testo/freccia a destra.
function C.row(theme, w, opts)
    local pad = C.px(16)
    local h = opts.height or C.px(opts.subtitle and 64 or 52)
    local right_w = C.px(28)
    if opts.right then
        -- as wide as the label needs (at most 40% of the row): "MangaWorld" was cut to
        -- "MangaWor…" with a fixed width (seen in the emulator on both screens)
        local natural = C.text(theme, opts.right, 15):getSize().w + C.px(4)
        right_w = math.max(C.px(90), math.min(natural, math.floor(w * 0.4)))
    end
    local text_w = w - pad * 2 - right_w - (opts.leading and (opts.leading_w or C.px(36)) or 0)
    local lines = { C.text(theme, opts.title, opts.size or 19, { bold = opts.bold, max_width = text_w }) }
    if opts.subtitle then
        lines[#lines + 1] = C.vspace(C.px(2))
        lines[#lines + 1] = C.text(theme, opts.subtitle, 15, { color = theme.text2, max_width = text_w })
    end
    local right
    if opts.right then
        right = C.right(right_w, h, C.text(theme, opts.right, 15, { color = theme.text2, max_width = right_w }))
    elseif opts.chevron ~= false then
        right = C.right(right_w, h, C.text(theme, "›", 26, { color = theme.text2 }))
    else
        right = C.hspace(right_w)
    end
    local items = { C.hspace(pad) }
    if opts.leading then
        items[#items + 1] = C.left(opts.leading_w or C.px(36), h, opts.leading)
    end
    items[#items + 1] = C.left(text_w, h, C.vgroup(lines))
    items[#items + 1] = right
    items[#items + 1] = C.hspace(pad)
    local row = C.hgroup(items)
    if opts.callback or opts.hold then
        return C.tap(row, opts.callback, opts.hold, w, h)
    end
    return row
end

--- Titolo di sezione con collegamento facoltativo a destra.
function C.section_title(theme, w, title, link_label, link_cb)
    local pad = C.px(16)
    local h = C.px(40)
    local items = { C.hspace(pad), C.left(w - pad * 2 - C.px(140), h, C.text(theme, title, 22, { bold = true })) }
    if link_label then
        local link = C.right(C.px(140), h, C.text(theme, link_label .. " ›", 16, { color = theme.text2 }))
        items[#items + 1] = link_cb and C.tap(link, link_cb, nil, C.px(140), h) or link
    else
        items[#items + 1] = C.hspace(C.px(140))
    end
    items[#items + 1] = C.hspace(pad)
    return C.hgroup(items)
end

--- Barra superiore: indietro (se serve), titolo, azioni.
function C.top_bar(theme, w, opts)
    local h = opts.height or C.px(64)
    local pad = C.px(12)
    local icon = C.px(30)
    local slot = C.px(52)
    local left_items = { C.hspace(pad) }
    local used = pad * 2
    if opts.back or opts.close then
        left_items[#left_items + 1] = C.tap(C.center(slot, h, C.icon(theme, opts.back and "back" or "close", icon)),
            opts.back or opts.close, nil, slot, h)
        used = used + slot
    end
    local actions = {}
    for _, a in ipairs(opts.actions or {}) do
        actions[#actions + 1] = C.tap(C.center(slot, h, C.icon(theme, a.icon, icon)), a.callback, a.hold, slot, h)
        used = used + slot
    end
    local title_w = w - used
    left_items[#left_items + 1] = C.left(title_w, h, C.text(theme, opts.title or "", opts.title_size or 26, { bold = true, max_width = title_w }))
    for _, a in ipairs(actions) do left_items[#left_items + 1] = a end
    left_items[#left_items + 1] = C.hspace(pad)
    return C.vgroup({ C.hgroup(left_items), C.separator(theme, w) })
end

C.NAV_ITEMS = {
    { id = "home", label = "Home", icon = "home" },
    { id = "library", label = "Libreria", icon = "library" },
    { id = "explore", label = "Esplora", icon = "explore" },
    { id = "more", label = "Altro", icon = "more" },
}

--- Barra di navigazione inferiore a quattro sezioni.
function C.bottom_nav(theme, w, active, on_select, h)
    h = h or C.px(72)
    local item_w = math.floor(w / #C.NAV_ITEMS)
    local items = {}
    for _, item in ipairs(C.NAV_ITEMS) do
        local is_active = item.id == active
        local cell = C.vgroup({
            C.vspace(C.px(8)),
            C.center(item_w, C.px(32), C.icon(theme, is_active and (item.icon .. ".active") or item.icon, C.px(30))),
            C.vspace(C.px(2)),
            C.center(item_w, C.px(20), C.text(theme, item.label, 14, { bold = is_active, color = is_active and theme.text or theme.text2 })),
            C.vspace(C.px(4)),
            C.center(item_w, C.px(4), is_active and C.box(C.px(28), C.px(3), theme.accent, C.px(2)) or C.hspace(1)),
        }, "center")
        items[#items + 1] = C.tap(cell, function() on_select(item.id) end, nil, item_w, h)
    end
    return C.vgroup({ C.separator(theme, w), C.hgroup(items) })
end

--- Controllo di pagina: "‹  2 / 7  ›".
--- Richiesta di un testo o numero in un dialogo (aperto dopo il tocco, vedi ui/present).
-- `opts.number`: tastiera numerica.
function C.ask(title, hint, ok_text, on_ok, opts)
    opts = opts or {}
    local InputDialog = require("ui/widget/inputdialog")
    local UIManager = require("ui/uimanager")
    local dialog
    dialog = InputDialog:new({
        title = title,
        input = opts.value or "",
        input_hint = hint,
        input_type = opts.number and "number" or nil,
        text_type = opts.password and "password" or nil,
        buttons = { {
            { text = "Annulla", id = "close", callback = function() UIManager:close(dialog) end },
            { text = ok_text or "OK", is_enter_default = true, callback = function()
                local value = dialog:getInputText()
                UIManager:close(dialog)
                on_ok(value)
            end },
        } },
    })
    return require("tascabile/ui/present").show(dialog, function(d) d:onShowKeyboard() end)
end

--- Barra delle pagine: ‹ e › cambiano pagina (pressione lunga: prima e ultima);
-- un tocco sul numero chiede la pagina a cui andare.
function C.pager(theme, w, page, pages, on_change)
    local h = C.px(48)
    if pages <= 1 then return C.vspace(h) end
    local side = C.px(80)
    local prev = C.tap(C.center(side, h, C.text(theme, "‹", 30, { color = page > 1 and theme.text or theme.text2 })),
        function() if page > 1 then on_change(page - 1) end end,
        function() if page > 1 then on_change(1) end end, side, h)
    local nxt = C.tap(C.center(side, h, C.text(theme, "›", 30, { color = page < pages and theme.text or theme.text2 })),
        function() if page < pages then on_change(page + 1) end end,
        function() if page < pages then on_change(pages) end end, side, h)
    local label = C.tap(C.center(w - side * 2, h, C.text(theme, string.format("%d / %d", page, pages), 16, { color = theme.text2 })),
        function()
            C.ask("Vai alla pagina", string.format("1–%d", pages), "Vai", function(value)
                local n = tonumber(value)
                if n then on_change(math.max(1, math.min(pages, math.floor(n)))) end
            end, { number = true })
        end, nil, w - side * 2, h)
    return C.hgroup({ prev, label, nxt })
end

--- Messaggio centrato per stati vuoti o di errore, con azione facoltativa.
function C.empty_state(theme, w, h, title, message, action_label, action_cb)
    local items = {
        C.center(w, C.px(36), C.text(theme, title, 22, { bold = true })),
        C.vspace(C.px(8)),
        C.center(w, C.px(10), C.hspace(1)),
    }
    if message and message ~= "" then
        items[#items + 1] = C.center(w, C.px(110), C.textbox(theme, message, math.min(w - C.px(48), C.px(520)), 17, { align = "center", color = theme.text2 }))
    end
    if action_label then
        items[#items + 1] = C.vspace(C.px(16))
        items[#items + 1] = C.center(w, C.px(48), C.button(theme, action_label, C.px(240), action_cb, { primary = true }))
    end
    return C.center(w, h, C.vgroup(items, "center"))
end

return C
