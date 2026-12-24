--[[--
Stub dei moduli di KOReader per i test SIMULATI della UI.

Non riproducono il rendering: calcolano misure plausibili (testo ≈ 0,55 em per
carattere) e attraversano l'albero dei widget come farebbe `paintTo`, così si
verificano costruzione delle schermate, navigazione, callback e integrazione
con il lettore senza un dispositivo. Le misure reali vanno verificate sul Kindle.
]]

local S = { shown = {}, scheduled = {}, dirty = 0, opened = {}, docsettings = {}, purged = {} }

S.SCREEN_W, S.SCREEN_H = 1272, 1696 -- Kindle Colorsoft, as KOReader reports it

local function utf8len(s)
    local _, n = tostring(s or ""):gsub("[^\128-\191]", "")
    return n
end

-- ---------------------------------------------------------------- widget base
local Widget = {}
Widget.__index = Widget
function Widget:extend(o)
    o = o or {}
    o.__index = o
    return setmetatable(o, { __index = self })
end
function Widget:new(o)
    o = o or {}
    setmetatable(o, self)
    self.__index = self
    if o._init then o:_init() end
    if o.init then o:init() end
    return o
end
function Widget:getSize() return { w = 0, h = 0 } end
function Widget:paintTo(bb, x, y)
    S.painted = (S.painted or 0) + 1
    for _, child in ipairs(self) do
        if type(child) == "table" and child.paintTo then child:paintTo(bb, x, y) end
    end
end
function Widget:handleEvent(ev)
    local handler = self["on" .. ev.name]
    if handler then return handler(self, unpack(ev.args or {})) end
end
function Widget:free() end

local function size_of(w) return w and w.getSize and w:getSize() or { w = 0, h = 0 } end

local Geom = {}
Geom.__index = Geom
function Geom:new(o)
    o = o or {}
    o.x, o.y, o.w, o.h = o.x or 0, o.y or 0, o.w or 0, o.h or 0
    return setmetatable(o, Geom)
end
function Geom:copy() return Geom:new({ x = self.x, y = self.y, w = self.w, h = self.h }) end

local Screen = {}
function Screen:getWidth() return S.SCREEN_W end
function Screen:getHeight() return S.SCREEN_H end
function Screen:getSize() return Geom:new({ w = S.SCREEN_W, h = S.SCREEN_H }) end
function Screen:scaleBySize(px) return math.ceil(px * math.min(S.SCREEN_W, S.SCREEN_H) / 600) end
-- `S.COLOR = false` simula uno schermo in bianco e nero (Paperwhite, «Resa dei colori» spenta)
S.COLOR = true
function Screen:isColorEnabled() return S.COLOR end

local Device = {
    screen = Screen,
    home_dir = "/mnt/us/documents",
    input = { group = { Back = { "Back" }, PgFwd = { "RPgFwd" }, PgBack = { "RPgBack" } } },
}
function Device:hasKeys() return false end
function Device:isKindle() return false end
function Device:isTouchDevice() return true end

local Blitbuffer = {
    gray = function(level) return { kind = "gray", v = level } end,
    ColorRGB32 = function(r, g, b, a) return { kind = "rgb", r = r, g = g, b = b, a = a } end,
    COLOR_WHITE = { kind = "gray", v = 0 }, COLOR_BLACK = { kind = "gray", v = 1 },
    TYPE_BB8 = "bb8",
}
-- a buffer that paints nothing: Tint draws its mask on it (see S.render_painted)
function Blitbuffer.new(w, h, kind)
    local noop = function() end
    return setmetatable({ w = w, h = h, kind = kind }, { __index = function() return noop end })
end

local Font = {}
function Font:getFace(name, size) return { name = name, size = Screen:scaleBySize(size or 20) } end

-- ---------------------------------------------------------------- containers
local WidgetContainer = Widget:extend({})
function WidgetContainer:getSize()
    if self.dimen then return self.dimen end
    return size_of(self[1])
end
function WidgetContainer:propagateEvent(ev)
    for _, child in ipairs(self) do
        if type(child) == "table" and child.handleEvent and child:handleEvent(ev) then return true end
    end
    return false
end
function WidgetContainer:handleEvent(ev)
    if self:propagateEvent(ev) then return true end
    return Widget.handleEvent(self, ev)
end

-- like KOReader (widgetcontainer.lua): free goes down to every child
function WidgetContainer:free(full)
    for _, child in ipairs(self) do
        if type(child) == "table" and child.free then child:free(full) end
    end
end
local InputContainer = WidgetContainer:extend({})
function InputContainer:_init()
    self.ges_events = self.ges_events or {}
    self.key_events = self.key_events or {}
end
function InputContainer:paintTo(bb, x, y)
    if self.dimen then self.dimen.x, self.dimen.y = x, y end
    WidgetContainer.paintTo(self, bb, x, y)
end

local function dimen_container() return WidgetContainer:extend({ getSize = function(self) return self.dimen end }) end
local CenterContainer = dimen_container()
local LeftContainer = dimen_container()
local RightContainer = dimen_container()
local OverlapGroup = dimen_container()

local FrameContainer = WidgetContainer:extend({ padding = 5, bordersize = 2, margin = 0 })
function FrameContainer:getSize()
    local c = size_of(self[1])
    local pad = self.padding or 0
    local b = (self.bordersize or 0) + (self.margin or 0)
    -- as KOReader (frontend/ui/widget/container/framecontainer.lua): width and height
    -- only matter when painting; the size comes from the content
    local w = c.w + (self.padding_left or pad) + (self.padding_right or pad) + 2 * b
    local h = c.h + (self.padding_top or pad) + (self.padding_bottom or pad) + 2 * b
    return Geom:new({ w = w, h = h })
end

local HorizontalGroup = WidgetContainer:extend({})
function HorizontalGroup:getSize()
    local w, h = 0, 0
    for _, c in ipairs(self) do
        local s = size_of(c)
        w = w + s.w
        if s.h > h then h = s.h end
    end
    return Geom:new({ w = w, h = h })
end
local VerticalGroup = WidgetContainer:extend({})
function VerticalGroup:getSize()
    local w, h = 0, 0
    for _, c in ipairs(self) do
        local s = size_of(c)
        h = h + s.h
        if s.w > w then w = s.w end
    end
    return Geom:new({ w = w, h = h })
end
local HorizontalSpan = Widget:extend({ width = 0 })
function HorizontalSpan:getSize() return Geom:new({ w = self.width, h = 0 }) end
local VerticalSpan = Widget:extend({ width = 0 })
function VerticalSpan:getSize() return Geom:new({ w = 0, h = self.width }) end

local TextWidget = Widget:extend({})
function TextWidget:getSize()
    local size = self.face and self.face.size or 20
    local w = utf8len(self.text) * size * 0.55
    if self.max_width and w > self.max_width then w = self.max_width end
    return Geom:new({ w = math.floor(w), h = math.floor(size * 1.3) })
end
function TextWidget:paintTo()
    S.texts[#S.texts + 1] = self.text
end
local TextBoxWidget = Widget:extend({})
function TextBoxWidget:getSize()
    local size = self.face and self.face.size or 20
    local per_line = math.max(1, math.floor(self.width / (size * 0.55)))
    local lines = 0
    for line in (tostring(self.text) .. "\n"):gmatch("([^\n]*)\n") do
        lines = lines + math.max(1, math.ceil(utf8len(line) / per_line))
    end
    return Geom:new({ w = self.width, h = self.height or math.floor(lines * size * 1.35) })
end
function TextBoxWidget:paintTo()
    S.texts[#S.texts + 1] = self.text
end
-- testo scorrevole: alto quanto gli si chiede, il testo resta tutto
local ScrollTextWidget = Widget:extend({})
function ScrollTextWidget:init() self.text_widget = TextBoxWidget:new({ text = self.text, face = self.face, width = self.width }) end
function ScrollTextWidget:getSize() return Geom:new({ w = self.width, h = self.height }) end
function ScrollTextWidget:paintTo()
    S.texts[#S.texts + 1] = self.text
end
local ImageWidget = Widget:extend({})
function ImageWidget:paintTo()
    if S.images then S.images[#S.images + 1] = self.file end
end
function ImageWidget:getSize() return Geom:new({ w = self.width or 10, h = self.height or 10 }) end
-- like KOReader (imagewidget.lua): the image is freed only when the widget owns it
function ImageWidget:free()
    if self._freed then return end
    self._freed = true
    if self.image_disposable and type(self.image) == "table" and self.image.free then self.image:free() end
end

-- ------------------------------------------------------------------- dialogs
local function dialog_class(kind)
    local cls = InputContainer:extend({ kind = kind })
    function cls:getSize() return Geom:new({ w = 100, h = 100 }) end
    return cls
end
local InfoMessage = dialog_class("info")
function InfoMessage:onCloseWidget()
    if self.dismiss_callback then
        self.dismiss_callback()
        self.dismiss_callback = nil
    end
end
local ConfirmBox = dialog_class("confirm")
local ButtonDialog = dialog_class("buttons")
local InputDialog = dialog_class("input")
function InputDialog:getInputText() return S.next_input or self.input end
function InputDialog:onShowKeyboard() end
local PathChooser = dialog_class("path")
local TextViewer = dialog_class("text")
local QRMessage = dialog_class("qr")

-- ------------------------------------------------------------------ UIManager
local UIManager = {}
function UIManager:show(w) S.shown[#S.shown + 1] = w end
function UIManager:close(w)
    w:handleEvent({ name = "CloseWidget" })
    for i = #S.shown, 1, -1 do
        if S.shown[i] == w then table.remove(S.shown, i) end
    end
end
function UIManager:setDirty() S.dirty = S.dirty + 1 end
function UIManager:scheduleIn(_, fn) S.scheduled[#S.scheduled + 1] = fn end
function UIManager:nextTick(fn) S.scheduled[#S.scheduled + 1] = fn end
function UIManager:tickAfterNext(fn) self:nextTick(function() self:nextTick(fn) end) end
function UIManager:unschedule(fn)
    for i = #S.scheduled, 1, -1 do
        if S.scheduled[i] == fn then table.remove(S.scheduled, i) end
    end
end
function UIManager:forceRePaint() end
function UIManager:getTopmostVisibleWidget() return S.shown[#S.shown] end

--- Esegue i callback pianificati (come farebbe il ciclo di UIManager).
function S.flush(limit)
    for _ = 1, limit or 50 do
        if #S.scheduled == 0 then return end
        local batch = S.scheduled
        S.scheduled = {}
        for _, fn in ipairs(batch) do fn() end
    end
end

--- Ultimo widget mostrato di un certo tipo (dialoghi).
function S.last(kind)
    -- dialogs open on the next UIManager tick (tascabile/ui/present): run it first
    S.flush()
    for i = #S.shown, 1, -1 do
        if S.shown[i].kind == kind then return S.shown[i] end
    end
end

--- "Disegna" un widget e restituisce i testi visibili.
function S.render(widget)
    S.texts, S.images = {}, {}
    widget:paintTo(nil, 0, 0)
    return table.concat(S.texts, "\n")
end

--- Come S.render, ma con un buffer: i widget che dipingono a colori (Tint di
-- components.lua) vanno per la loro strada vera. In `S.blits` ogni colorblitFromRGB32
-- con colore e misura: un widget di misura zero sotto Tint non ne fa (0.40.1).
function S.render_painted(widget)
    S.texts, S.images, S.blits = {}, {}, {}
    local bb = setmetatable({
        colorblitFromRGB32 = function(_, _, x, y, _, _, w, h, color)
            S.blits[#S.blits + 1] = { x = x, y = y, w = w, h = h, color = color }
        end,
    }, { __index = function() return function() end end })
    widget:paintTo(bb, 0, 0)
    return table.concat(S.texts, "\n")
end

--- Tutte le aree di tocco (Tap di Tascabile) contenenti un testo.
function S.find_taps(widget, needle, out)
    out = out or {}
    if type(widget) ~= "table" then return out end
    if widget.onTapTascabile then
        -- text and icon file names, so icon-only buttons can be tapped by "close.svg"
        local saved, saved_images = S.texts, S.images
        S.texts, S.images = {}, {}
        widget:paintTo(nil, 0, 0)
        local txt = table.concat(S.texts, "\n") .. "\n" .. table.concat(S.images, "\n")
        S.texts, S.images = saved, saved_images
        if txt:find(needle, 1, true) then out[#out + 1] = widget end
    end
    for _, child in ipairs(widget) do S.find_taps(child, needle, out) end
    return out
end

function S.tap(widget, needle)
    S.texts = {}
    local taps = S.find_taps(widget, needle)
    assert(#taps > 0, "nessuna area di tocco con il testo: " .. needle)
    -- innermost match wins, like KOReader's event propagation
    taps[#taps]:onTapTascabile()
end

-- ---------------------------------------------------------- registrazione
local modules = {
    ["device"] = Device,
    ["ffi/blitbuffer"] = Blitbuffer,
    ["ui/font"] = Font,
    ["ui/geometry"] = Geom,
    ["ui/gesturerange"] = { new = function(_, o) return o end },
    ["ui/size"] = { padding = { default = 5, small = 2 }, border = { window = 2, button = 2 } },
    ["ui/uimanager"] = UIManager,
    ["ui/event"] = { new = function(_, name, ...) return { name = name, args = { ... } } end },
    ["ui/widget/widget"] = Widget,
    ["ui/widget/container/widgetcontainer"] = WidgetContainer,
    ["ui/widget/container/inputcontainer"] = InputContainer,
    ["ui/widget/container/centercontainer"] = CenterContainer,
    ["ui/widget/container/leftcontainer"] = LeftContainer,
    ["ui/widget/container/rightcontainer"] = RightContainer,
    ["ui/widget/container/framecontainer"] = FrameContainer,
    ["ui/widget/overlapgroup"] = OverlapGroup,
    ["ui/widget/horizontalgroup"] = HorizontalGroup,
    ["ui/widget/verticalgroup"] = VerticalGroup,
    ["ui/widget/horizontalspan"] = HorizontalSpan,
    ["ui/widget/verticalspan"] = VerticalSpan,
    ["ui/widget/textwidget"] = TextWidget,
    ["ui/widget/textboxwidget"] = TextBoxWidget,
    ["ui/widget/scrolltextwidget"] = ScrollTextWidget,
    ["ui/widget/imagewidget"] = ImageWidget,
    ["ui/widget/infomessage"] = InfoMessage,
    ["ui/widget/confirmbox"] = ConfirmBox,
    ["ui/widget/buttondialog"] = ButtonDialog,
    ["ui/widget/inputdialog"] = InputDialog,
    ["ui/widget/pathchooser"] = PathChooser,
    ["ui/widget/textviewer"] = TextViewer,
    ["ui/widget/qrmessage"] = QRMessage,
    ["ui/widget/qrwidget"] = Widget:extend({ getSize = function(self) return { w = self.width or 0, h = self.height or 0 } end }),
    ["ui/network/manager"] = { runWhenOnline = function(_, fn) fn() end },
    ["dispatcher"] = { registerAction = function() end },
    ["logger"] = { info = function() end, warn = function() end, err = function(...) print("logger.err", ...) end, dbg = function() end },
    ["docsettings"] = {
        open = function(_, path)
            local store = S.docsettings[path] or {}
            S.docsettings[path] = store
            return {
                readSetting = function(_, k) return store[k] end,
                saveSetting = function(_, k, v) store[k] = v end,
                flush = function() store._flushed = true end,
                purge = function() S.docsettings[path] = nil S.purged[#S.purged + 1] = path end,
            }
        end,
    },
    ["apps/reader/readerui"] = { showReader = function(_, path) S.opened[#S.opened + 1] = path end },
}

function S.install(data_dir)
    modules["datastorage"] = {
        getSettingsDir = function() return data_dir end,
        getDataDir = function() return data_dir end,
    }
    for name, mod in pairs(modules) do
        package.loaded[name] = mod
    end
    return S
end

return S
