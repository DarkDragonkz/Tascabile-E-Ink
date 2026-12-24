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
local Style = require("tascabile/ui/style")
local Thumbs = require("tascabile/ui/thumbs")
local textutil = require("tascabile/util/text")

local Screen = Device.screen

local C = {}

C.ICON_DIR = nil -- set by the app: <plugin>/icons

function C.px(n) return Screen:scaleBySize(n) end

C.RADIUS = 8
C.FONT = "cfont"
C.FONT_BOLD = "tfont"

--- Stile attivo (forma dell'interfaccia, vedi ui/style): lo imposta l'app.
C.style = Style.get(Style.DEFAULT)
function C.set_style(id) C.style = Style.get(id) end

--- `font`: un nome della fontmap di KOReader o un file in koreader/fonts.
function C.face(size, bold, font)
    return Font:getFace(font or (bold and C.FONT_BOLD or C.FONT), size)
end

--- Colore delle righe: grigio chiaro.
function C.rule_color(theme)
    return theme.separator
end

--- Raggio degli angoli di un elemento alto `h`: a capsula.
function C.radius_for(h)
    return math.floor(h / 2)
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

-- KOReader hands the gesture of an outer area to its children first, wherever the finger
-- was (InputContainer:onGesture → handleEvent): an area inside another one («⋯» on a
-- cover, 0.48.0) answers only when the touch is really on it.
function Tap:touched(ges)
    local p = ges and ges.pos
    if not p or not p.x then return true end
    local d = self.dimen
    return p.x >= d.x and p.x < d.x + d.w and p.y >= d.y and p.y < d.y + d.h
end

function Tap:onTapTascabile(_, ges)
    if not self:touched(ges) then return false end
    if self.callback then self.callback() end
    return true
end

function Tap:onHoldTascabile(_, ges)
    if not self:touched(ges) then return false end
    if self.hold_callback then self.hold_callback() return true end
    if self.callback then self.callback() return true end
    return false
end

C.Tap = Tap

function C.tap(child, callback, hold_callback, w, h)
    return Tap:new({ child, callback = callback, hold_callback = hold_callback, width = w, height = h })
end

--- X-4 (0.48.0): il piccolo «⋯» di un elemento con un tocco lungo: le stesse azioni.
-- Area `w` x `h` (almeno 44); `oy` sposta l'icona dal centro (in giù se positivo).
function C.more_tap(theme, w, h, callback, oy)
    local size = C.px(18)
    return C.tap(C.vgroup({ C.vspace(math.max(0, math.floor((h - size) / 2) + (oy or 0))),
        C.hgroup({ C.hspace(math.max(0, w - size)), C.icon(theme, "more", size) }) }, "left"),
        callback, callback, w, h)
end

--- Rettangolo pieno (separatori, barre).
function C.box(w, h, color, radius)
    return FrameContainer:new({
        bordersize = 0, padding = 0, margin = 0,
        background = color, radius = radius,
        width = w, height = h,
        -- full size: FrameContainer measures its content (a bare span was 0 px
        -- high, so separators and bars took no room in the measured layouts)
        CenterContainer:new({ dimen = Geom:new({ w = w, h = h }), HorizontalSpan:new({ width = 1 }) }),
    })
end

function C.hspace(w) return HorizontalSpan:new({ width = w }) end
function C.vspace(h) return VerticalSpan:new({ width = h }) end

function C.separator(theme, w, thick)
    return C.box(w, math.max(1, C.px(thick or 1)), C.rule_color(theme))
end

function C.text(theme, s, size, opts)
    opts = opts or {}
    return TextWidget:new({
        text = s or "",
        face = C.face(size or 20, opts.bold, opts.font),
        bold = opts.bold and not opts.font,
        fgcolor = opts.color or theme.text,
        max_width = opts.max_width,
        padding = 0,
    })
end

--- Titolo nel carattere dello stile (con grazie).
function C.title_text(theme, s, size, opts)
    opts = opts or {}
    opts.font = C.style.title_font
    return C.text(theme, s, size, opts)
end

--- Etichetta di sezione nel carattere delle etichette.
function C.label_text(theme, s, size, opts)
    opts = opts or {}
    opts.font = Style.FONTS.sans_bold
    return C.text(theme, s or "", size, opts)
end

function C.textbox(theme, s, width, size, opts)
    opts = opts or {}
    return TextBoxWidget:new({
        text = s or "",
        face = C.face(size or 18, opts.bold, opts.font),
        bold = opts.bold and not opts.font,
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

--- Icona SVG del plugin.
-- In modalità notte l'icona resta scura e la inverte lo schermo, come lo sfondo:
-- con `original_in_nightmode` KOReader re-invertirebbe tutto il riquadro e intorno
-- all'icona comparirebbe un quadrato chiaro. `screen_inverted`: tema chiaro che lo
-- schermo inverte (dentro LibriMela), stessa regola.
function C.icon(theme, name, size)
    local inverted = theme.screen_inverted
    -- inside LibriMela 4.10.1+: its download glyph, the same as its own buttons
    local file = C.style.id == "librimela" and require("tascabile/ui/librimela").LATER_ICONS[name]
        and require("tascabile/ui/librimela").icon_file(name)
    return ImageWidget:new({
        file = file or (C.ICON_DIR .. "/" .. name .. ".svg"),
        width = size, height = size,
        alpha = true,
        original_in_nightmode = not inverted,
    })
end

-- -------------------------------------------------------------- elementi --

--- Immagine in toni di grigio per i temi in bianco e nero ("Colori: bianco e nero"
-- o schermo senza colori). Se KOReader la decodifica già in grigio (Paperwhite)
-- la si usa così com'è. nil se non si riesce: allora l'ImageWidget la carica da sé.
local function gray_image(path)
    local ok, RenderImage = pcall(require, "ui/renderimage")
    if not ok then return nil end
    local Blitbuffer = require("ffi/blitbuffer")
    local okr, bb = pcall(RenderImage.renderImageFile, RenderImage, path, false)
    if not okr or not bb then return nil end
    if bb:getType() == Blitbuffer.TYPE_BB8 then return bb end
    local g = Blitbuffer.new(bb:getWidth(), bb:getHeight(), Blitbuffer.TYPE_BB8)
    g:blitFrom(bb, 0, 0, 0, 0, bb:getWidth(), bb:getHeight())
    bb:free()
    return g
end
C._gray_image = gray_image

-- TS-UI-10: while App rebuilds a screen (C.covers_begin … C.covers_end) every cover
-- is decoded and scaled once and kept, already at its size, in the window's cache
-- while it stays on screen. Rebuilds (a cover arriving every 0.8 s, a filter) reuse
-- it; C.covers_end frees the ones the new screen no longer shows. Outside a rebuild
-- (a live card) each cover is an ImageWidget of its own, as before.
local cover_cache      -- the rebuilding window's cache: key -> scaled image (owned there, never by the ImageWidget)
local covers_used      -- keys used by the rebuild in progress; nil outside a rebuild
local covers_depth = 0 -- a rebuild inside a rebuild keeps the outer one's covers
local cover_fix        -- 0.38.0: LibriMela's «Correzione colori» for this rebuild: { level, saturate }
C.images_drawn = false -- a cover (real image) in the last rebuild (TS-UI-02)

--- `fix` (0.38.0): { level = "off"|"light"|"medium"|"strong", saturate = function(bb) }.
-- The level is part of the cache key: a new level decodes and saturates again, the
-- covers of the old one are freed by C.covers_end.
function C.covers_begin(cache, fix)
    covers_depth = covers_depth + 1
    if covers_depth > 1 then return end
    cover_cache, covers_used = cache, {}
    cover_fix = type(fix) == "table" and fix or nil
    C.images_drawn = false
end

local function sweep(cache, used)
    for key, bb in pairs(cache) do
        if not used[key] then
            cache[key] = nil
            if bb.free then pcall(bb.free, bb) end
        end
    end
end

--- Frees the cached covers the screen just built does not show.
function C.covers_end()
    if covers_depth > 1 then covers_depth = covers_depth - 1 return end
    covers_depth = 0
    local cache, used = cover_cache, covers_used or {}
    cover_cache, covers_used, cover_fix = nil, nil, nil
    if cache then sweep(cache, used) end
end

--- Frees every cover of a window's cache (the window is closing).
function C.covers_free(cache)
    if cache == cover_cache then cover_cache, covers_used, covers_depth, cover_fix = nil, nil, 0, nil end
    sweep(cache, {})
end

local function to_gray(bb)
    local Blitbuffer = require("ffi/blitbuffer")
    if bb:getType() == Blitbuffer.TYPE_BB8 then return bb end
    local g = Blitbuffer.new(bb:getWidth(), bb:getHeight(), Blitbuffer.TYPE_BB8)
    g:blitFrom(bb, 0, 0, 0, 0, bb:getWidth(), bb:getHeight())
    bb:free()
    return g
end

--- The cover at `path` fitted inside w x h (aspect ratio kept), gray if asked; nil
-- outside a rebuild or if it cannot be decoded (the ImageWidget then loads it itself).
local function cached_cover(path, w, h, gray)
    if not (covers_used and cover_cache) then return nil end
    local fs = require("tascabile/util/fs")
    local stamp = fs.mtime(path) or fs.size(path)
    if not stamp then return nil end
    local level = cover_fix and cover_fix.level or "off" -- gray covers: key "g", never saturated
    local mode = gray and "g" or ("c:" .. level)
    local key = table.concat({ path, tostring(stamp), w, h, mode }, "|")
    local bb = cover_cache[key]
    if not bb then
        -- B2: ready from an earlier time
        local okt, ready = pcall(Thumbs.load, path, stamp, w, h, mode)
        bb = okt and ready or nil
        cover_cache[key] = bb
    end
    if not bb then
        local ok, RenderImage = pcall(require, "ui/renderimage")
        if not ok then return nil end
        local okr, full = pcall(RenderImage.renderImageFile, RenderImage, path, false)
        if not okr or not full then return nil end
        local bw, bh = full:getWidth(), full:getHeight()
        if bw < 1 or bh < 1 then pcall(full.free, full) return nil end
        local sf = math.min(w / bw, h / bh)
        local oks, scaled = pcall(RenderImage.scaleBlitBuffer, RenderImage, full,
            math.max(1, math.floor(bw * sf)), math.max(1, math.floor(bh * sf)))
        if not oks or not scaled then pcall(full.free, full) return nil end
        if gray then
            local okg, g = pcall(to_gray, scaled)
            if not okg or not g then pcall(scaled.free, scaled) return nil end
            scaled = g
        elseif level ~= "off" and cover_fix.saturate then
            -- 0.38.0: LibriMela's saturation, once, on Tascabile's own scaled copy
            pcall(cover_fix.saturate, scaled)
        end
        bb = scaled
        cover_cache[key] = bb
        pcall(Thumbs.keep, path, stamp, w, h, mode, bb)
    end
    covers_used[key] = true
    return bb
end

--- Copertina proporzionata (mai deformata) con segnaposto finché manca.
function C.cover(theme, path, w, h, title)
    local inner
    if path then C.images_drawn = true end
    local border = C.px(1)
    local iw, ih = w - border * 2, h - border * 2
    if type(path) == "string" and cached_cover(path, iw, ih, not theme.color) then
        -- already fitted: drawn as it is (scale 1) and centred by the frame; the
        -- image belongs to the cache, the widget must not free it
        local bb = cached_cover(path, iw, ih, not theme.color) -- the same entry
        inner = ImageWidget:new({
            image = bb, image_disposable = false,
            width = bb:getWidth(), height = bb:getHeight(), scale_factor = 1,
        })
    elseif path then
        -- gray theme: gray cover too (a BB8 image from a gray screen is used as it is)
        local gray = (not theme.color) and gray_image(path)
        inner = ImageWidget:new({
            file = (not gray) and path or nil,
            image = gray or nil,
            image_disposable = gray and true or nil,
            width = iw, height = ih,
            scale_factor = 0, -- fit inside, keep the aspect ratio
            file_do_cache = false,
        })
    else
        -- V-10: the title in the style's title font (serif like LibriMela's
        -- placeholders in the Mela and Libro styles)
        inner = C.center(w, h, C.textbox(theme, textutil.truncate(title or "", 40), w - C.px(16), 14,
            { align = "center", color = theme.text2, bg = theme.surface, font = C.style.title_font }))
    end
    return FrameContainer:new({
        bordersize = border, padding = 0, margin = 0,
        -- Mela: a thin grey line like LibriMela's covers; the other styles draw it in ink
        color = theme.border or theme.separator,
        radius = C.px(6),
        background = theme.surface,
        width = w, height = h,
        C.center(iw, ih, inner),
    })
end

--- 0.45.0: logo di una fonte (l'icona che il sito pubblica per i telefoni), adattato
-- a un quadrato `size` su fondo chiaro; in grigio senza colori. nil senza `path`.
function C.logo(theme, path, size)
    if type(path) ~= "string" then return nil end
    C.images_drawn = true
    local gray = not theme.color
    local bb = cached_cover(path, size, size, gray)
    local inner
    if bb then
        inner = ImageWidget:new({ image = bb, image_disposable = false,
            width = bb:getWidth(), height = bb:getHeight(), scale_factor = 1 })
    else
        local g = gray and gray_image(path)
        inner = ImageWidget:new({ file = (not g) and path or nil, image = g or nil,
            image_disposable = g and true or nil, width = size, height = size,
            scale_factor = 0, file_do_cache = false })
    end
    return FrameContainer:new({
        bordersize = 0, padding = 0, margin = 0, radius = C.px(9),
        background = theme.bg, width = size, height = size,
        C.center(size, size, inner),
    })
end

--- Badge rotondo nero con un numero (capitoli nuovi), stile Mela.
function C.round_badge(theme, label, size)
    local t = C.text(theme, label, size or 14, { bold = true, color = theme.bg })
    local h = math.max(C.px(size and 22 or 26), t:getSize().h + C.px(4))
    local w = math.max(h, t:getSize().w + C.px(size and 8 or 10))
    return FrameContainer:new({
        bordersize = 0, padding = 0, margin = 0, radius = math.floor(h / 2),
        background = theme.text, width = w, height = h,
        C.center(w, h, t),
    })
end

--- Bandierina nera con la percentuale letta.
function C.flag(theme, label)
    local t = C.text(theme, label, 13, { bold = true, color = theme.bg })
    local fw = t:getSize().w + C.px(12)
    local fh = C.px(26)
    return FrameContainer:new({
        bordersize = 0, padding = 0, margin = 0,
        background = theme.text, width = fw, height = fh,
        C.center(fw, fh, t),
    })
end

--- Colore di richiamo (mockup Colorsoft: nuovi capitoli, percentuali, link) su
-- un widget disegnato in inchiostro: il widget fa da maschera e si dipinge con
-- colorblitFromRGB32, come UI.Tint di LibriMela (paintRect e gli sfondi dei
-- FrameContainer riducono ogni colore al suo grigio). Senza colori (Paperwhite,
-- «bianco e nero», High Contrast) il widget resta com'è, in inchiostro.
local Tint = WidgetContainer:extend({})

function Tint:getSize()
    return self[1]:getSize()
end

function Tint:paintTo(bb, x, y)
    local child = self[1]
    local s = child:getSize()
    self.dimen = Geom:new({ x = x, y = y, w = s.w, h = s.h })
    if not bb or type(bb.colorblitFromRGB32) ~= "function" or s.w <= 0 or s.h <= 0 then
        return child:paintTo(bb, x, y)
    end
    local Blitbuffer = require("ffi/blitbuffer")
    local mask = Blitbuffer.new(s.w, s.h, Blitbuffer.TYPE_BB8)
    -- the mask is the ink: dark ink on white, inverted to alpha
    mask:fill(Blitbuffer.COLOR_WHITE)
    child:paintTo(mask, 0, 0)
    mask:invertRect(0, 0, s.w, s.h)
    bb:colorblitFromRGB32(mask, x, y, 0, 0, s.w, s.h, self.color)
    mask:free()
end

function C.tint(theme, child)
    if not (theme and theme.highlight) then return child end
    return Tint:new({ child, color = theme.highlight })
end

--- Lo schermo inverte i colori (modalità notte): quello che si dipinge appare invertito.
function C.inverted(theme)
    return theme and theme.screen_inverted and true or false
end

--- Colore da dipingere perché lo schermo mostri `hex`: in notte, invertito.
function C.paint_hex(theme, hex)
    if C.inverted(theme) then return require("tascabile/ui/theme").invert_hex(hex) end
    return hex
end

--- Come C.tint, con un colore scelto ("#RRGGBB"): i loghi delle fonti e di AniList.
-- Senza colori (Paperwhite, «bianco e nero») il widget resta in inchiostro.
function C.tint_hex(theme, child, hex)
    if not (theme and theme.color and hex) then return child end
    local ok, Blitbuffer = pcall(require, "ffi/blitbuffer")
    if not ok or not Blitbuffer.ColorRGB32 then return child end
    local Theme = require("tascabile/ui/theme")
    -- under the night mode the screen inverts it: painted inverted, it shows as itself
    hex = C.paint_hex(theme, hex)
    local r, g, b = Theme.hex_to_rgb(hex)
    return Tint:new({ child, color = Blitbuffer.ColorRGB32(r, g, b, 0xFF) })
end

--- Testo nel colore di richiamo; in bianco e nero in grassetto (l'enfasi resta).
function C.highlight_text(theme, s, size, opts)
    opts = opts or {}
    return C.tint(theme, C.text(theme, s, size, { bold = true, max_width = opts.max_width }))
end

--- Barra di avanzamento.
function C.progress(theme, w, h, fraction)
    fraction = math.max(0, math.min(1, fraction or 0))
    local lm = C.lm13("progressBar")
    local bar = lm and lm.progressBar({ width = w, value = fraction, height = h })
    if bar then return bar end
    -- a rounded grey track with a black fill on top, as LibriMela's
    local r = math.floor(h / 2)
    local filled = math.floor(w * fraction + 0.5)
    local track = C.box(w, h, theme.progress_track, r)
    if filled <= 0 then return track end
    -- the fill in the highlight colour (orange on the Colorsoft, as LibriMela's bars)
    local fill = theme.highlight and C.tint(theme, C.box(math.max(h, filled), h, theme.text, r))
        or C.box(math.max(h, filled), h, theme.progress_fill, r)
    return C.overlap(w, h, { track, fill })
end

--- Segno grafico dello stato di un capitolo, leggibile in bianco e nero (la forma
-- cambia, non solo il colore; a destra della riga resta anche la parola):
-- "read" spunta grigia · "started" cerchio con un punto · "new" pallino nero pieno ·
-- "unread" cerchio vuoto · "selected"/"unselected" casella (selezione multipla) ·
-- "current" ▶ (capitolo trovato con «Vai al capitolo») · per i download "running",
-- "paused", "error" (cerchio con «!»).
function C.state_mark(theme, kind, size)
    local d = size or C.px(18)
    local line = math.max(1, C.px(1.5))
    -- the content has the full size: FrameContainer:getSize ignores width/height,
    -- and an empty circle measured 0 px high (drawn below the row's centre, and
    -- C.tint skipped it)
    local function circle(fill, border, inner)
        local b = border and line or 0
        return FrameContainer:new({
            bordersize = b, color = theme.text, padding = 0, margin = 0,
            radius = math.floor(d / 2), background = fill or theme.bg, width = d, height = d,
            C.center(d - b * 2, d - b * 2, inner or C.hspace(1)),
        })
    end
    if kind == "read" then
        return C.icon(theme, "check", math.floor(d * 1.2))
    elseif kind == "started" then
        local dot = math.max(C.px(6), math.floor(d * 0.42))
        return circle(nil, true, C.box(dot, dot, theme.text, math.floor(dot / 2)))
    elseif kind == "new" then
        return circle(theme.text, false)
    elseif kind == "selected" or kind == "unselected" then
        local box = FrameContainer:new({
            bordersize = line, color = theme.text, padding = 0, margin = 0, radius = C.px(4),
            background = theme.bg, width = d + C.px(2), height = d + C.px(2),
            C.center(d - line * 2 + C.px(2), d - line * 2 + C.px(2),
                kind == "selected" and C.icon(theme, "check", d) or C.hspace(1)),
        })
        return box
    elseif kind == "current" then
        return C.text(theme, "▶", 18, { bold = true })
    elseif kind == "error" then
        return circle(nil, true, C.text(theme, "!", 13, { bold = true }))
    elseif kind == "running" then
        return C.icon(theme, "download", math.floor(d * 1.25))
    elseif kind == "paused" then
        return C.icon(theme, "pause", math.floor(d * 1.25))
    end
    return circle(nil, true)
end

-- `dropdown`: apre una scelta; un'icona a freccia dopo il testo (V-01: prima «▾»
-- scritto nel testo). Solo sulle capsule non attive, dove l'icona è scura.
local function with_dropdown(theme, t, opts, size)
    if not opts.dropdown or opts.active then return t end
    local ih = math.floor(C.px(size) * 1.0)
    return C.hgroup({ t, C.hspace(C.px(4)), C.icon(theme, "down", ih) }, "center")
end

--- Pulsante: `primary` pieno (colore del testo, come nei mockup), altrimenti
-- contornato. Forma degli angoli secondo lo stile.
function C.button(theme, label, w, callback, opts)
    opts = opts or {}
    local h = opts.height or C.px(44)
    -- black primary, light grey secondary, no outline
    local bg = opts.primary and theme.text or (opts.outline and theme.bg) or theme.surface
    local fg = opts.primary and theme.bg or theme.text
    -- `outline`: white with a grey ring, for a button on a grey card (Download, 0.45.0)
    local border = (opts.outline and not opts.primary) and math.max(1, C.px(1.5)) or 0
    local label_w = w - C.px(16) - ((opts.dropdown and not opts.primary) and C.px((opts.size or 17) + 4) or 0)
    local t
    if opts.icon and not opts.primary then
        -- §23: an icon of the design system instead of a text symbol («↓», «✓»)
        t = C.icon(theme, opts.icon, math.floor(math.min(h, w) * 0.5))
    else
        t = C.text(theme, label, opts.size or 17, { bold = true, color = fg, max_width = label_w })
    end
    local content = C.center(w - border * 2, h - border * 2, with_dropdown(theme, t, { dropdown = opts.dropdown, active = opts.primary }, opts.size or 17))
    local frame = FrameContainer:new({
        bordersize = border, color = opts.outline and (theme.border or theme.separator) or theme.text,
        padding = 0, margin = 0, radius = C.radius_for(h),
        background = bg, width = w, height = h,
        content,
    })
    if opts.disabled then return frame end
    return C.tap(frame, callback, opts.hold, w, h)
end

--- Etichetta compatta (generi, stato, fonte).
function C.chip(theme, label, opts)
    opts = opts or {}
    -- LibriMela: grey capsule, black when chosen
    local t = C.text(theme, label, opts.size or 15, { bold = true, color = opts.active and theme.on_accent or theme.text })
    t = with_dropdown(theme, t, opts, opts.size or 15)
    local frame = FrameContainer:new({
        bordersize = 0, padding = 0, padding_left = C.px(14), padding_right = C.px(14),
        padding_top = C.px(6), padding_bottom = C.px(6),
        radius = C.px(16), background = opts.active and theme.text or theme.surface,
        t,
    })
    if opts.callback then return C.tap(frame, opts.callback) end
    return frame
end

--- Interruttore (UI.switch di LibriMela, come iOS): capsula nera con il pomello a
-- destra se acceso, grigia con il pomello a sinistra se spento. Con la parola per
-- chi legge in bianco e nero: `label` facoltativa a sinistra.
-- Painted directly (capsule and round knob): nested FrameContainers placed the
-- knob off-centre and clipped it (seen in the emulator on 07/12/2026).
local Switch = WidgetContainer:extend({})

function Switch:getSize()
    return Geom:new({ w = self.w, h = self.h })
end

function Switch:paintTo(bb, x, y)
    self.dimen = Geom:new({ x = x, y = y, w = self.w, h = self.h })
    if not bb then return end
    local w, h, inset, bw = self.w, self.h, self.inset, self.bw
    local r = math.floor(h / 2)
    local k = h - inset * 2
    local kx = self.on and (x + w - inset - k) or (x + inset)
    local ky = y + inset
    if self.on then
        bb:paintRoundedRect(x, y, w, h, self.fill, r)
    else
        bb:paintRoundedRect(x, y, w, h, self.track, r)
        bb:paintBorder(x, y, w, h, bw, self.border, r)
    end
    bb:paintRoundedRect(kx, ky, k, k, self.knob, math.floor(k / 2))
    if not self.on then bb:paintBorder(kx, ky, k, k, bw, self.border, math.floor(k / 2)) end
end

-- `on_change(nuovo)`: inside LibriMela 1.3 its switch, which calls it on tap
-- (the row around it calls the same function); elsewhere the switch is drawn here
-- and the row handles the tap.
function C.switch(theme, on, on_change)
    local lm = on_change and C.lm13("switch")
    local own = lm and lm.switch({ on = on and true or false, on_change = on_change })
    if own then return own end
    return Switch:new({
        on = on and true or false,
        w = C.px(52), h = C.px(30), inset = C.px(3), bw = math.max(1, C.px(1)),
        fill = theme.text, track = theme.surface or theme.bg, knob = theme.bg,
        border = theme.border or theme.separator,
    })
end

--- Riga di elenco con titolo, sottotitolo e testo/freccia a destra
-- (`trailing`: un widget al posto del testo, es. C.switch).
function C.row(theme, w, opts)
    local pad = C.px(16)
    local h = opts.height or C.px(opts.subtitle and 64 or 52)
    local right_w = C.px(28)
    -- X-4: a row with a long press shows it: «⋯» instead of the arrow (a row with its own
    -- buttons on the right already has them in sight)
    local more_w = opts.hold and not opts.trailing and C.px(44) or 0
    if more_w > 0 then
        right_w = more_w
        if opts.right then
            right_w = more_w + math.min(C.text(theme, opts.right, 15):getSize().w + C.px(4), math.floor(w * 0.4))
        end
    elseif opts.trailing then
        right_w = opts.trailing:getSize().w + C.px(4)
    elseif opts.right then
        -- as wide as the label needs (at most 40% of the row): "MangaWorld" was cut to
        -- "MangaWor…" with a fixed width (seen in the emulator on both screens)
        local natural = C.text(theme, opts.right, 15):getSize().w + C.px(4)
        right_w = math.max(C.px(90), math.min(natural, math.floor(w * 0.4)))
    end
    local text_w = w - pad * 2 - right_w - (opts.leading and (opts.leading_w or C.px(36)) or 0)
    local lines = { C.text(theme, opts.title, opts.size or 18, { bold = opts.bold, color = opts.title_color, max_width = text_w }) }
    if opts.subtitle then
        lines[#lines + 1] = C.vspace(C.px(3))
        local size = 14
        if (opts.subtitle_lines or 1) > 1 then
            -- V-05: messages (errors, checks) on up to N lines instead of cut on one
            local line_h = C.text(theme, "Ag", size):getSize().h
            local box = C.textbox(theme, opts.subtitle, text_w, size, { color = theme.text2, line_height = 0.1 })
            if box:getSize().h > line_h * opts.subtitle_lines * 1.25 then
                box = C.textbox(theme, opts.subtitle, text_w, size,
                    { color = theme.text2, line_height = 0.1, height = math.floor(line_h * opts.subtitle_lines * 1.15) })
            end
            lines[#lines + 1] = box
            if not opts.height then
                local need = C.px(20)
                for _, l in ipairs(lines) do need = need + l:getSize().h end
                h = math.max(h, need)
            end
        else
            lines[#lines + 1] = C.text(theme, opts.subtitle, size, { color = theme.text2, max_width = text_w })
        end
    end
    local right
    if more_w > 0 then
        right = C.hgroup({ opts.right and C.right(right_w - more_w, h, C.text(theme, opts.right, 15,
            { color = theme.text2, max_width = right_w - more_w })) or C.hspace(0),
            C.more_tap(theme, more_w, h, opts.hold) })
    elseif opts.trailing then
        right = C.right(right_w, h, opts.trailing)
    elseif opts.right then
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

--- Etichetta di sezione «Mela × giornale» (Esplora D2, 0.45.0 su tutte le schermate):
-- quadratino nel colore di richiamo, maiuscoletto, riga nera sotto; a destra un
-- collegamento facoltativo (`right` testo con `right_cb`, oppure un widget già fatto).
-- `h`: altezza della riga (30; 44 quando a destra ci sono aree da toccare).
C.LABEL_H = 30
-- `opts.no_rule` (0.46.0): no line under it, for a label right above a group that draws
-- its own top line (Trama e dettagli › Dettagli: two lines one under the other).
function C.section_label(theme, w, label, right, right_cb, h, opts)
    h = h or C.px(C.LABEL_H)
    local sq = C.px(theme.highlight and 12 or 9) -- X-3: bigger where it is orange
    local mark = C.tint(theme, C.box(sq, sq, theme.text))
    local rw = 0
    local link
    if type(right) == "string" then
        local r = C.text(theme, right, 13, { bold = true, color = theme.text, max_width = math.floor(w * 0.55) })
        rw = r:getSize().w + C.px(4)
        link = C.right(rw, h, r)
        if right_cb then link = C.tap(link, right_cb, nil, rw, h) end
    elseif right then
        rw = right:getSize().w
        link = C.right(rw, h, right)
    end
    local l = C.label_text(theme, C.upper(label), 13, { color = theme.text, max_width = math.max(C.px(40), w - rw - sq - C.px(12)) })
    local line = { C.left(math.max(0, w - rw), h, C.hgroup({ mark, C.hspace(C.px(8)), l }, "center")) }
    if link then line[#line + 1] = link end
    if opts and opts.no_rule then return C.hgroup(line, "center") end
    return C.vgroup({ C.hgroup(line, "center"), C.box(w, math.max(1, C.px(1.5)), theme.text) }, "left")
end

--- Altezza di C.section_label (riga compresa).
function C.section_label_h(h)
    return (h or C.px(C.LABEL_H)) + math.max(1, C.px(1.5))
end

--- Numero grande con le grazie e la sua etichetta in maiuscoletto sotto (scheda della
-- serie, Novità): `opts.highlight` nel colore di richiamo, `opts.small` un seguito più
-- piccolo («/42»), `opts.size` (30), `opts.align` "left" | "right".
function C.stat(theme, value, label, opts)
    opts = opts or {}
    local size = opts.size or 30
    local num = C.title_text(theme, tostring(value), size)
    if opts.small then
        local tail = C.title_text(theme, opts.small, math.floor(size * 0.6))
        num = C.hgroup({ num, tail }, "bottom")
    end
    if opts.highlight then num = C.tint(theme, num) end
    local lab = C.label_text(theme, C.upper(label or ""), 11, { color = theme.text })
    local w = math.max(num:getSize().w, lab:getSize().w)
    local place = opts.align == "right" and C.right or C.left
    return C.vgroup({ place(w, num:getSize().h, num), C.vspace(C.px(2)), place(w, lab:getSize().h, lab) }, opts.align or "left")
end

--- Bollino nero con il testo in maiuscoletto bianco («PRINCIPALE»).
function C.tag(theme, label, size)
    local t = C.label_text(theme, C.upper(label), size or 12, { color = theme.bg })
    local pw, ph = C.px(8), C.px(5)
    local w, h = t:getSize().w + pw * 2, t:getSize().h + ph * 2
    return FrameContainer:new({
        bordersize = 0, padding = 0, margin = 0, background = theme.text, width = w, height = h,
        C.center(w, h, t),
    })
end

--- Titolo di sezione con collegamento facoltativo a destra.
function C.section_title(theme, w, title, link_label, link_cb)
    local pad = C.px(16)
    local h = C.px(40)
    local label = C.title_text(theme, title, 22, { max_width = w - pad * 2 - C.px(140) })
    local items = { C.hspace(pad), C.left(w - pad * 2 - C.px(140), h, label) }
    if link_label then
        local link = C.right(C.px(140), h, C.text(theme, link_label .. " ›", 16, { color = theme.text2 }))
        items[#items + 1] = link_cb and C.tap(link, link_cb, nil, C.px(140), h) or link
    else
        items[#items + 1] = C.hspace(C.px(140))
    end
    items[#items + 1] = C.hspace(pad)
    return C.hgroup(items)
end

-- ------------------------------------------------- design system «Mela» --
-- The pieces of LibriMela 4's screens (librimela/ui.lua: UI.round, UI.segmented,
-- UI.group, UI.row), rebuilt here with KOReader widgets: LibriMela's UI Integration
-- API 1.0/1.1 shares tokens and the action sheet, not widgets. Same sizes and greys,
-- so a Tascabile screen and a LibriMela screen look alike with or without LibriMela.
-- Inside LibriMela 4.0.0-alpha.13 or later (UI API 1.2) the title, segments, search
-- field and round buttons are LibriMela's own «building blocks» (`C.lm_blocks`); any
-- block that returns nil falls back to the widget built here.

C.ROUND = 48 -- diameter of a round button (logical px, like LibriMela's)

--- LibriMela's building blocks (UI API 1.2), only inside LibriMela; nil otherwise.
function C.lm_blocks()
    if C.style.id ~= "librimela" then return nil end
    return require("tascabile/ui/librimela").blocks()
end

--- A MINOR 3 block of LibriMela (4.1.0), only inside LibriMela; nil otherwise.
function C.lm13(name)
    if C.style.id ~= "librimela" then return nil end
    return require("tascabile/ui/librimela").v13(name)
end

--- Pulsante tondo con icona: fondo grigio chiaro e anello grigio; `active` = nero
-- (interruttore acceso, come UI.round di LibriMela). `count`: numero in un badge.
function C.round_button(theme, icon, callback, opts)
    opts = opts or {}
    -- with a count Tascabile draws its own button: LibriMela's badge (UI API 1.3)
    -- wrote «294» over the download icon (V-08, seen with 4.4 and 4.7)
    local counted = (tonumber(opts.count) or 0) > 0
    local LMod = require("tascabile/ui/librimela")
    -- UI API 1.5 (request 11): LibriMela's badge can sit outside the icon
    local lm = callback and not (opts.active or opts.hold or opts.size)
        and (not counted or LMod.v15()) and LMod.has_icon(icon) and C.lm_blocks()
    local own = lm and lm.roundButton({ icon = icon, on_tap = callback, size = opts.diameter or C.ROUND,
        count = counted and math.floor(tonumber(opts.count)) or nil, badge_outside = counted or nil })
    if own then return own end
    local d = opts.size or C.px(opts.diameter or C.ROUND)
    local face = C.icon(theme, opts.active and (icon .. ".active") or icon, opts.icon_size or math.floor(d * 0.52))
    local rb = math.max(1, C.px(1))
    local ring = FrameContainer:new({
        bordersize = rb, color = theme.border or theme.separator,
        padding = 0, margin = 0, radius = math.floor(d / 2),
        -- grey fill and grey ring, as UI.round of LibriMela (fill #EFEFEF, ring #BDBDBD)
        background = opts.active and theme.text or (theme.surface or theme.bg), width = d, height = d,
        C.center(d - rb * 2, d - rb * 2, face), -- the frame measures its content: d in all
    })
    local widget = ring
    if counted then
        -- small badge on the top-right edge, clear of the icon (V-08): its left side
        -- starts where the icon ends, at most «99+»
        local n = math.floor(tonumber(opts.count))
        local b = C.round_badge(theme, n > 99 and "99+" or tostring(n), 12)
        local bs = b:getSize()
        local tw = math.max(d, math.floor(d * 0.74) + bs.w)
        local lift = math.floor(bs.h / 2)
        widget = C.overlap(tw, d + lift, {
            C.vgroup({ C.vspace(lift), ring }),
            C.hgroup({ C.hspace(tw - bs.w), b }),
        })
    end
    if not callback then return widget end
    local sz = widget:getSize()
    return C.tap(widget, callback, opts.hold, sz.w, sz.h)
end

--- Controllo segmentato: capsula grigia, la scelta su una pillola bianca (UI.segmented).
-- items = { { id, label } … }
function C.segmented(theme, w, items, active, on_select, opts)
    opts = opts or {}
    local lm = not opts.height and C.lm_blocks()
    local own = lm and lm.segmented({ width = w, items = items, selected = active,
        on_select = function(id) if id ~= active then on_select(id) end end })
    if own then return own end
    local h = opts.height or C.px(46)
    local inset = C.px(4)
    local n = math.max(1, #items)
    local cell_w = math.floor((w - inset * 2) / n)
    local cells = { C.hspace(inset) }
    for _, it in ipairs(items) do
        local on = it.id == active
        local label = C.text(theme, it.label, opts.size or 16, { bold = true, color = theme.text, max_width = cell_w - C.px(8) })
        local inner = on and FrameContainer:new({
            bordersize = 0, padding = 0, margin = 0, radius = math.floor((h - inset * 2) / 2),
            background = theme.bg, width = cell_w, height = h - inset * 2,
            C.center(cell_w, h - inset * 2, label),
        }) or C.center(cell_w, h - inset * 2, label)
        cells[#cells + 1] = C.tap(inner, function() if not on then on_select(it.id) end end, nil, cell_w, h - inset * 2)
    end
    return FrameContainer:new({
        bordersize = 0, padding = 0, margin = 0, radius = math.floor(h / 2),
        background = theme.surface, width = w, height = h,
        C.center(w, h, C.hgroup(cells)),
    })
end

local ACCENT_UPPER = { ["à"] = "À", ["è"] = "È", ["é"] = "É", ["ì"] = "Ì", ["ò"] = "Ò", ["ù"] = "Ù" }

--- Maiuscolo che tiene conto delle vocali accentate italiane (string.upper no).
function C.upper(s)
    return ((s or ""):upper():gsub("\195[\160-\191]", function(ch) return ACCENT_UPPER[ch] end))
end

--- 0.44.2 (giro delle schermate sulla copia del Kindle, 16/12/2026): dentro LibriMela
-- 4.11+ (UI API MINOR 9, aspetto «Mela × giornale») i gruppi di righe sono le liste di
-- LibriMela, come in «Altro»: niente scheda arrotondata, riga nera sopra, filo grigio
-- sotto ogni riga, margine della pagina di LibriMela, didascalia di LibriMela.
-- nil fuori da LibriMela o con LibriMela più vecchio: restano le schede.
function C.flat_groups()
    if C.style.id ~= "librimela" then return nil end
    local api = require("tascabile/ui/librimela").v19("groupCaption")
    if not api then return nil end
    local ok, t = pcall(api.tokens)
    local m = ok and type(t) == "table" and type(t.lengths) == "table" and tonumber(t.lengths.margin)
    return { api = api, margin = m or C.px(28), rule = C.px(2) }
end

--- Margine del testo della pagina: quello di LibriMela con i gruppi piatti (allineato al
-- titolo e alle liste), altrimenti `default` (0.44.2).
function C.page_pad(default)
    local flat = C.flat_groups()
    return flat and flat.margin or default
end

--- Intestazione di un gruppo di impostazioni: maiuscolo piccolo e grigio, come iOS.
-- `right`: testo facoltativo allineato a destra (es. «Spazio occupato: 1,2 GB»).
function C.group_header(theme, w, label, right)
    local flat = C.flat_groups()
    if flat then
        local m = flat.margin
        local r = right and right ~= "" and C.text(theme, right, 13, { color = theme.text2, max_width = math.floor((w - m * 2) * 0.55) })
        local rw = r and (r:getSize().w + C.px(8)) or 0
        local cap = flat.api.groupCaption(label or "", w - m * 2 - rw)
        if cap then
            local row = { C.hspace(m), cap }
            if r then
                row[#row + 1] = C.right(w - m * 2 - cap:getSize().w, cap:getSize().h, r)
            end
            return C.vgroup({ C.vspace(C.px(14)), C.hgroup(row, "top") })
        end
    end
    local pad = C.px(20)
    local line
    if right and right ~= "" then
        local r = C.text(theme, right, 13, { color = theme.text2, max_width = math.floor((w - pad * 2) * 0.55) })
        local lw = w - pad * 2 - r:getSize().w - C.px(8)
        local l = C.text(theme, C.upper(label), 13, { bold = true, color = theme.text2, max_width = lw })
        line = C.hgroup({ C.hspace(pad), C.left(lw + C.px(8), l:getSize().h, l), r })
    else
        line = C.hgroup({ C.hspace(pad), C.text(theme, C.upper(label), 13, { bold = true, color = theme.text2, max_width = w - pad * 2 }) })
    end
    return C.vgroup({ C.vspace(C.px(14)), line, C.vspace(C.px(6)) })
end

--- Contenitore aggiornabile da solo: `build()` restituisce il contenuto; `update()`
-- lo ricostruisce senza ridisegnare il resto della schermata (App:refresh_region),
-- per l'avanzamento dei download (§27). Altezza fissa: il primo contenuto la decide.
local Live = WidgetContainer:extend({})

function Live:getSize()
    return Geom:new({ w = self.w, h = self.h })
end

function Live:paintTo(bb, x, y)
    self.dimen = Geom:new({ x = x, y = y, w = self.w, h = self.h })
    if self[1] then self[1]:paintTo(bb, x, y) end
end

--- Ricostruisce il contenuto; false se la nuova altezza non coincide (serve allora
-- un ridisegno completo).
function Live:update()
    local child = self.build()
    if child:getSize().h ~= self.h then return false end
    if self[1] and self[1].free then pcall(self[1].free, self[1]) end
    self[1] = child
    return true
end

function C.live(w, build)
    local child = build()
    return Live:new({ w = w, h = child:getSize().h, build = build, child })
end

--- Gruppo di righe: scheda bianca dagli angoli arrotondati, filo grigio, righe
-- separate da un filo rientrato (UI.group). `rows` sono widget larghi `w - 2*margin`.
function C.group(theme, w, rows, opts)
    opts = opts or {}
    local flat = C.flat_groups()
    if flat then
        -- the same height as the card: its 2 borders = the black rule, its inset rules
        -- between rows + 1 = the grey rule under each row (pages count the rows so)
        local margin = opts.margin or flat.margin
        local inner_w = w - margin * 2
        local border = math.max(1, C.px(1))
        -- `no_top`: right under the page's title, whose black rule is enough
        local items = { opts.no_top and C.vspace(2 * border) or C.box(inner_w, 2 * border, theme.text) }
        for _, r in ipairs(rows) do
            items[#items + 1] = r
            items[#items + 1] = C.box(inner_w, 1, theme.separator)
        end
        return C.hgroup({ C.hspace(margin), C.vgroup(items) })
    end
    local margin = opts.margin or C.px(16)
    local inner_w = w - margin * 2
    local items = {}
    for i, r in ipairs(rows) do
        if i > 1 then
            items[#items + 1] = C.hgroup({ C.hspace(C.px(16)), C.box(inner_w - C.px(16) - 2, 1, theme.separator) })
        end
        items[#items + 1] = r
    end
    local frame = FrameContainer:new({
        bordersize = math.max(1, C.px(1)), color = theme.separator,
        padding = 0, margin = 0, radius = theme.card_radius or C.px(12), background = theme.card or theme.bg,
        C.vgroup(items),
    })
    return C.hgroup({ C.hspace(margin), frame })
end

--- Larghezza interna di una riga dentro `C.group`.
function C.group_inner_w(w, margin)
    local flat = C.flat_groups()
    if flat then return w - (margin or flat.margin) * 2 end
    return w - (margin or C.px(16)) * 2 - 2 * math.max(1, C.px(1))
end

--- Avviso di una fonte: testo a capo, con l'icona di avvertimento davanti se
-- l'accesso è limitato (§23: l'icona del design system, non «⚠» nel testo).
function C.notice(theme, w, text, limited, size, color)
    if not limited then
        return C.textbox(theme, text, w, size or 14, { color = color })
    end
    local ic = C.px(18)
    return C.hgroup({ C.icon(theme, "warning", ic), C.hspace(C.px(8)),
        C.textbox(theme, text, w - ic - C.px(8), size or 14, { color = color }) }, "top")
end

--- Campo di ricerca: capsula grigia con la lente (un tocco apre la tastiera).
function C.search_field(theme, w, placeholder, callback, opts)
    opts = opts or {}
    local lm = not opts.height and C.lm_blocks()
    local own = lm and lm.searchField({ width = w, placeholder = placeholder, text = opts.value, on_tap = callback })
    if own then return own end
    local h = opts.height or C.px(46)
    local icon = C.icon(theme, "search", C.px(22))
    local label = C.text(theme, opts.value or placeholder or "Cerca", 17,
        { color = opts.value and theme.text or theme.text2, max_width = w - C.px(64) })
    local frame = FrameContainer:new({
        bordersize = 0, padding = 0, margin = 0, radius = math.floor(h / 2),
        background = theme.surface, width = w, height = h,
        C.left(w, h, C.hgroup({ C.hspace(C.px(14)), icon, C.hspace(C.px(10)), label })),
    })
    return C.tap(frame, callback, nil, w, h)
end

--- Intestazione grande delle schermate «Mela»: titolo serif a sinistra, pulsanti
-- tondi a destra; sotto, facoltativi, un controllo segmentato (`segments`) e una
-- riga di testo grigio (`subtitle`). Come «Libreria» e «Home» di LibriMela.
--- Pulsante tondo di una testata; con `a.label` il nome sotto, parte del pulsante (S-14).
--- 0.47.0 (L-1, LibriMela 4.16, UI API MINOR 12): LibriMela's head is lower; its
-- round buttons are `lengths.head_button` across (30) and fit the title row. nil with
-- an older LibriMela: the buttons of a head stay C.ROUND, the names under them.
function C.lm_head_button()
    local api = require("tascabile/ui/librimela").minor_api(12)
    local lengths = api and type(api.LENGTHS) == "table" and api.LENGTHS or {}
    local d = tonumber(lengths.head_button)
    return d and d > 0 and d or nil
end

--- A button of a LibriMela head: with `diameter` (C.lm_head_button) the round button
-- that size and its name beside it, tappable too, on the row; without, action_button.
function C.head_action(theme, a, diameter)
    if not diameter then return C.action_button(theme, a) end
    local b = C.round_button(theme, a.icon, a.callback, { count = a.count, hold = a.hold, diameter = diameter })
    if not a.label then return b end
    local name = C.text(theme, a.label, 14, { color = theme.text2 })
    local bh = b:getSize().h
    local nw = name:getSize().w + C.px(6)
    return C.hgroup({ C.tap(C.right(nw, bh, name), a.callback, a.hold, nw, bh), C.hspace(C.px(2)), b }, "center")
end

function C.action_button(theme, a)
    local b = C.round_button(theme, a.icon, a.callback, { count = a.count, hold = a.hold })
    if a.label then
        -- S-14: the name under the button («Download», «Impostazioni»), part of it
        local name = C.text(theme, a.label, 13, { color = theme.text2 })
        local cw = math.max(b:getSize().w, name:getSize().w)
        local nh = name:getSize().h
        b = C.vgroup({ C.center(cw, b:getSize().h, b),
            C.tap(C.center(cw, nh, name), a.callback, a.hold, cw, nh) })
    end
    return b
end

function C.large_header(theme, w, opts)
    local head = C.lm_back_head(theme, w, opts) or C.lm_grow_head(theme, w, opts)
    if head then return head end
    -- root screen inside LibriMela (Esplora): its page margin (`lengths.margin`), like
    -- its own titles (§1.2); pages with a back button keep Tascabile's, as their content
    local pad = (not opts.back and theme.margin) or C.page_pad(C.px(18))
    -- no title (a series page: its title is in the page): just the round buttons
    -- `keep_height`: the same height with and without a title (series page: the
    -- title appears from page 2, and a different height changed the rows per page,
    -- N-01/N-02 of the visual audit)
    local h = C.px(((opts.title or "") == "" and not opts.keep_height) and 58 or 68)
    local gap = C.px(10)
    local rounds = {}
    local rw = 0
    if opts.back then
        -- back: LibriMela 1.3's chevron inside LibriMela, else a round button on the
        -- left, before the title (as in iOS)
        local lm = C.lm13("backButton")
        rounds.lead = lm and lm.backButton({ on_tap = opts.back }) or C.round_button(theme, "back", opts.back)
    end
    local list = {}
    for _, a in ipairs(opts.actions or {}) do list[#list + 1] = a end
    -- close (root screens without LibriMela): last round button on the right
    if opts.close and not opts.back then list[#list + 1] = { icon = "close", callback = opts.close } end
    local actions = {}
    for _, a in ipairs(list) do
        local b = C.action_button(theme, a)
        actions[#actions + 1] = b
        rw = rw + b:getSize().w + gap
        h = math.max(h, b:getSize().h)
    end
    local lead_w = rounds.lead and (rounds.lead:getSize().w + C.px(14)) or 0
    -- 0.43.5: room between the title (and its black rule inside LibriMela) and the
    -- buttons: the rule under «Esplora» touched «Download»
    local apart = (#actions > 0 and not opts.trailing) and C.px(16) or 0
    local title_w = math.max(C.px(80), w - pad * 2 - rw - lead_w - apart)
    local size = opts.title_size or (opts.back and 26 or 34)
    -- a long title gets smaller down to `min_title_size`, then ends with «…» (series page)
    if opts.min_title_size and not opts.trailing then
        while size > opts.min_title_size and C.title_text(theme, opts.title or "", size):getSize().w > title_w do
            size = math.max(opts.min_title_size, size - 2)
        end
    end
    -- root screens inside LibriMela 1.2: its own large title (same font and size as
    -- «Altro» and «Cerca»); pages with a back button keep the smaller title
    local lm = not opts.back and (opts.title or "") ~= "" and C.lm_blocks()
    -- `trailing`: grey text after the title (Download: «3 elementi»)
    local trailing = opts.trailing and C.text(theme, opts.trailing, 15, { color = theme.text2, max_width = math.floor(title_w * 0.4) })
    if trailing then title_w = title_w - trailing:getSize().w - C.px(10) end
    local title = lm and lm.largeTitle(opts.title, title_w)
        or C.title_text(theme, opts.title or "", size, { max_width = title_w })
    h = math.max(h, title:getSize().h)
    local row = { C.hspace(pad) }
    if rounds.lead then
        row[#row + 1] = C.center(rounds.lead:getSize().w, h, rounds.lead)
        row[#row + 1] = C.hspace(C.px(14))
    end
    row[#row + 1] = C.left(title_w, h, title)
    if apart > 0 then row[#row + 1] = C.hspace(apart) end
    if trailing then
        row[#row + 1] = C.right(trailing:getSize().w + C.px(10), h, trailing)
        if #actions > 0 then row[#row + 1] = C.hspace(gap) end
    end
    for i, b in ipairs(actions) do
        row[#row + 1] = C.center(b:getSize().w, h, b)
        if i < #actions then row[#row + 1] = C.hspace(gap) end
    end
    row[#row + 1] = C.hspace(pad)
    local lines = { C.vspace(C.px(6)), C.hgroup(row) }
    if opts.subtitle then
        lines[#lines + 1] = C.hgroup({ C.hspace(pad), C.text(theme, opts.subtitle, 15, { color = theme.text2, max_width = w - pad * 2 }) })
        lines[#lines + 1] = C.vspace(C.px(6))
    end
    if opts.segments then
        lines[#lines + 1] = C.vspace(C.px(4))
        lines[#lines + 1] = C.hgroup({ C.hspace(pad), C.segmented(theme, w - pad * 2, opts.segments, opts.active, opts.on_tab) })
        lines[#lines + 1] = C.vspace(C.px(10))
    else
        lines[#lines + 1] = C.vspace(C.px(6))
    end
    return C.vgroup(lines)
end

--- 0.44.2 (giro delle schermate, 16/12/2026): dentro LibriMela 4.11+ una pagina con
-- «indietro» e un titolo ha la testata delle schermate di LibriMela («‹ Statistiche»):
-- titolo con le grazie che fa da indietro, riga nera spessa, i pulsanti tondi a destra.
-- nil (testata di Tascabile) fuori da LibriMela, senza titolo o per la pagina di una
-- serie (`keep_height`: la sua altezza non deve cambiare tra le pagine).
function C.lm_back_head(theme, w, opts)
    if not opts.back or (opts.title or "") == "" then return nil end
    local api = C.style.id == "librimela" and require("tascabile/ui/librimela").v19("screenHead")
    if not api then return nil end
    if opts.keep_height then return C.lm_series_head(theme, w, opts, api) end
    local m = theme.margin or C.px(28)
    local inner = w - m * 2
    local right
    local actions = {}
    -- B-4 (0.46.0): a button with a name (Download: «Libera spazio») has it beside the
    -- icon, tappable too (under it the head would be taller than LibriMela's row of 50);
    -- without room, the round button alone (`named = false`)
    local named = opts.named ~= false
    local any_label = false
    local hd = C.lm_head_button() -- 0.47.0 (L-1): smaller, in a lower head
    for _, a in ipairs(opts.actions or {}) do
        if #actions > 0 then actions[#actions + 1] = C.hspace(C.px(10)) end
        local round = C.round_button(theme, a.icon, a.callback, { count = a.count, hold = a.hold, diameter = hd })
        if named and a.label then
            any_label = true
            local name = C.text(theme, a.label, 15, { bold = true, color = theme.text })
            local nh = round:getSize().h
            actions[#actions + 1] = C.hgroup({ C.tap(C.right(name:getSize().w + C.px(8), nh, name), a.callback, nil,
                name:getSize().w + C.px(8), nh), C.hspace(C.px(4)), round }, "center")
        else
            actions[#actions + 1] = round
        end
    end
    local plain = {}
    for k, v in pairs(opts) do plain[k] = v end
    plain.named = false
    -- 0.44.5: grey text and buttons together, as in the Tascabile header
    -- (Download «3 elementi», the source name in a catalog search)
    if #actions > 0 and opts.trailing then
        local parts = { C.text(theme, opts.trailing, 15, { color = theme.text2 }), C.hspace(C.px(14)) }
        for _, a in ipairs(actions) do parts[#parts + 1] = a end
        right = C.hgroup(parts)
    elseif #actions > 0 then
        right = C.hgroup(actions)
    elseif opts.trailing then
        right = opts.trailing
    end
    if right and type(right) ~= "string" and right:getSize().w > math.floor(inner * 0.4) then
        if any_label then return C.lm_back_head(theme, w, plain) end
        return nil
    end
    local ok, head = pcall(api.screenHead, opts.title, inner, { back = opts.back, right = right })
    if not ok or not head then
        if any_label then return C.lm_back_head(theme, w, plain) end
        return nil
    end
    local lines = { C.hgroup({ C.hspace(m), head }) }
    if opts.subtitle then
        lines[#lines + 1] = C.hgroup({ C.hspace(m), C.text(theme, opts.subtitle, 15, { color = theme.text2, max_width = inner }) })
        lines[#lines + 1] = C.vspace(C.px(6))
    end
    if opts.segments then
        lines[#lines + 1] = C.hgroup({ C.hspace(m), C.segmented(theme, inner, opts.segments, opts.active, opts.on_tab) })
        lines[#lines + 1] = C.vspace(C.px(10))
    end
    return C.vgroup(lines)
end

--- G-5 (0.46.0): la testata di Esplora dentro LibriMela 4.15+ (UI API MINOR 11): la
-- screenHead di LibriMela con `grow`, la riga nera sotto titolo e pulsanti insieme (prima
-- si fermava prima di Download e Impostazioni). `opts.grow`: chi la chiede (Esplora);
-- solo una pagina senza «indietro». nil con un LibriMela più vecchio o se la screenHead
-- non riesce: allora la testata di prima.
function C.lm_grow_head(theme, w, opts)
    if not opts.grow or opts.back or (opts.title or "") == "" then return nil end
    local api = require("tascabile/ui/librimela").minor_api(11, "screenHead")
    if not api then return nil end
    local m = theme.margin or C.px(28)
    local parts = {}
    local hd = C.lm_head_button() -- 0.47.0 (L-1): names beside the buttons, on the title row
    for _, a in ipairs(opts.actions or {}) do
        if #parts > 0 then parts[#parts + 1] = C.hspace(C.px(hd and 18 or 10)) end
        parts[#parts + 1] = C.head_action(theme, a, hd)
    end
    local right = #parts > 0 and C.hgroup(parts, "bottom") or nil
    local ok, head = pcall(api.screenHead, opts.title, w - m * 2, { right = right, grow = true })
    if not (ok and head) then return nil end
    return C.hgroup({ C.hspace(m), head })
end

--- G-2 (0.46.0): la scheda della serie dentro LibriMela 4.11+ ha la testata delle altre
-- pagine di Tascabile: «‹» attaccato al titolo grande con le grazie (title_large, 42) e
-- la riga nera spessa. Alta sempre quanto una screenHead (`keep_height`: le righe di
-- riquadri non cambiano tra le pagine né in selezione, N-01/N-02):
-- - il titolo entra: la screenHead di LibriMela;
-- - non entra: la stessa forma costruita qui, col titolo che scende fino a 30 e poi si
--   tronca (la screenHead lo troncherebbe a 42);
-- - parte destra larga (la selezione, coi nomi sotto i pulsanti): la stessa forma, senza
--   lo spazio sopra la riga nera.
-- nil se LibriMela non dà una screenHead.
C.SERIES_TITLE_MIN = 30
function C.lm_series_head(theme, w, opts, api)
    local m = theme.margin or C.px(28)
    local inner = w - m * 2
    local probe_ok, probe = pcall(api.screenHead, "", inner, { back = opts.back })
    if not (probe_ok and probe) then return nil end
    local H = probe:getSize().h
    if probe.free then probe:free() end
    local labelled = false
    local actions = {}
    local hd = C.lm_head_button() -- 0.47.0 (L-1): smaller, names beside them
    for _, a in ipairs(opts.actions or {}) do
        if #actions > 0 then actions[#actions + 1] = C.hspace(C.px(hd and 14 or 10)) end
        actions[#actions + 1] = a.label and C.head_action(theme, a, hd)
            or C.round_button(theme, a.icon, a.callback, { count = a.count, hold = a.hold, diameter = hd })
        -- names beside the buttons keep the row as low as the title (not «labelled»)
        labelled = labelled or (a.label ~= nil and not hd)
    end
    local right = #actions > 0 and C.hgroup(actions, "bottom") or nil
    local right_w = right and right:getSize().w or 0
    local sizes = type(api.FONT_SIZES) == "table" and api.FONT_SIZES or {}
    local L = tonumber(sizes.title_large) or 42
    local chev = C.title_text(theme, "‹", L, { color = theme.text2 })
    local gap = C.px(10)
    local room = inner - chev:getSize().w - gap - (right and (right_w + C.px(16)) or 0)
    local wide = right_w > math.floor(inner * 0.4)
    if not wide and not labelled and C.title_text(theme, opts.title, L):getSize().w <= room - C.px(4) then
        local ok, head = pcall(api.screenHead, opts.title, inner, { back = opts.back, right = right })
        if ok and head then return C.hgroup({ C.hspace(m), head }) end
    end
    -- the title from 42 down to 30 (then cut with «…»), chevron as large as LibriMela's;
    -- 0.47.0 (L-1): from LibriMela's smaller title (26) down to 3/4 of it
    local size = L
    local min = math.min(C.SERIES_TITLE_MIN, math.floor(L * 0.75))
    while size > min and C.title_text(theme, opts.title, size):getSize().w > room do
        size = math.max(min, size - 2)
    end
    local title = C.title_text(theme, opts.title, size, { max_width = math.max(C.px(80), room) })
    local lengths = type(api.LENGTHS) == "table" and api.LENGTHS or {}
    local rule_h = math.max(1, C.px(tonumber(lengths.rule_heavy) or 3))
    -- 0.47.0 (L-1): with LibriMela's lower head its row (`head_row`) and gap (6)
    local head_row = tonumber(lengths.head_row)
    local below = (wide or labelled) and 0 or C.px(head_row and 6 or 8)
    local row_h = head_row and C.px(head_row) or math.max(C.px(30), H - rule_h - below - C.px(11))
    if wide or labelled then row_h = H - rule_h - C.px(2) end
    local lead = C.hgroup({ chev, C.hspace(gap), title }, "bottom")
    local lead_w = lead:getSize().w
    local cells = { C.tap(C.left(lead_w, row_h, C.vgroup({ C.vspace(math.max(0, row_h - lead:getSize().h)), lead })),
        opts.back, nil, lead_w, row_h) }
    if right then
        cells[#cells + 1] = C.hspace(math.max(0, inner - lead_w - right_w))
        cells[#cells + 1] = C.vgroup({ C.vspace(math.max(0, row_h - right:getSize().h - C.px(2))), right })
    end
    local head = C.vgroup({ C.top(inner, row_h, C.hgroup(cells, "top")), C.vspace(below),
        C.box(inner, rule_h, theme.text) })
    return C.top(w, H, C.hgroup({ C.hspace(m), head }, "top"))
end

--- Barra superiore: indietro (se serve), titolo, azioni.
function C.top_bar(theme, w, opts)
    local head = C.large_header(theme, w, opts)
    if not (opts.crumb and opts.back) then return head end
    local h = head:getSize().h
    if head.free then head:free() end
    return C.crumb_head(theme, w, opts, h)
end

--- T-3 (0.48.0): la barra della pagina d'apertura di una serie, alta `h` come la testata
-- delle altre sue pagine: «‹ Esplora» (da dove si è arrivati, `crumb.back`), il nome della
-- fonte in maiuscoletto (`crumb.tag`: testo e, se apre qualcosa, il tocco) e i pulsanti.
function C.crumb_head(theme, w, opts, h)
    local m = C.page_pad(C.px(18))
    local inner = w - m * 2
    local acts, aw = {}, 0
    for _, a in ipairs(opts.actions or {}) do
        local b = C.round_button(theme, a.icon, a.callback, { hold = a.hold, diameter = C.lm_head_button() })
        acts[#acts + 1] = C.hspace(C.px(8))
        acts[#acts + 1] = b
        aw = aw + b:getSize().w + C.px(8)
    end
    local room = inner - aw
    local back = C.hgroup({ C.title_text(theme, "‹", 20), C.hspace(C.px(6)),
        C.text(theme, opts.crumb.back, 15, { bold = true, max_width = math.floor(room * 0.5) }) }, "center")
    local bw = back:getSize().w + C.px(16)
    local cells = { C.tap(C.left(bw, h, back), opts.back, nil, bw, h) }
    local tag = opts.crumb.tag
    local t = C.label_text(theme, C.upper(tag.text), 12, { color = theme.text2, max_width = math.max(C.px(40), room - bw - C.px(20)) })
    if tag.callback then t = C.hgroup({ t, C.hspace(C.px(3)), C.icon(theme, "down", C.px(12)) }, "center") end
    local tw = room - bw
    local right = C.right(tw, h, t)
    cells[#cells + 1] = tag.callback and C.tap(right, tag.callback, nil, tw, h) or right
    for _, a in ipairs(acts) do cells[#cells + 1] = a end
    return C.top(w, h, C.hgroup({ C.hspace(m), C.hgroup(cells, "center") }))
end

-- 0.40.0: without LibriMela only Esplora and Altro (Home, Libreria and Cronologia are
-- LibriMela's); inside LibriMela its own bar is the navigation
C.NAV_ITEMS = {
    { id = "explore", label = "Esplora", icon = "explore" },
    { id = "more", label = "Altro", icon = "more" },
}

--- Barra di navigazione inferiore (senza LibriMela), come quella di LibriMela.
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
            -- like LibriMela's bar, the active tab is only bold (no underline)
            C.center(item_w, C.px(4), C.hspace(1)),
        }, "center")
        items[#items + 1] = C.tap(cell, function() on_select(item.id) end, nil, item_w, h)
    end
    return C.vgroup({ C.separator(theme, w, 1), C.hgroup(items) })
end

--- Richiesta di un testo o numero in un dialogo (aperto dopo il tocco, vedi ui/present).
-- `opts.number`: tastiera numerica.
function C.ask(title, hint, ok_text, on_ok, opts)
    opts = opts or {}
    return require("tascabile/ui/sheet").input(title, ok_text, on_ok,
        { value = opts.value, hint = hint, number = opts.number, password = opts.password })
end

--- Barra delle pagine, con icone in ogni stile: indietro e avanti (pressione lunga:
-- prima e ultima pagina), dentro LibriMela anche «prima» e «ultima»; un tocco sul
-- numero chiede la pagina. Le frecce che non portano da nessuna parte non compaiono
-- (il loro posto resta). S-16: il numero a sinistra e tutte le frecce a destra, ognuna
-- sempre nello stesso posto (prima «indietro» stava a sinistra e da pagina 1 a pagina 2
-- le frecce cambiavano posto). Mela: pulsanti tondi grigi.
C.SWIPE_HINT = "scorri col dito"
function C.pager(theme, w, page, pages, on_change, opts)
    local h = C.px(48)
    local full = C.style.pager == "full"
    if pages <= 1 and not full then return C.vspace(h) end
    local side = full and C.px(64) or C.px(80)
    local function arrow(icon, enabled, target, hold_target)
        if not enabled then return C.hspace(side) end
        local face = C.round_button(theme, icon, nil, { size = C.px(40), icon_size = C.px(22) })
        return C.tap(C.center(side, h, face), function() on_change(target) end,
            hold_target and function() on_change(hold_target) end or nil, side, h)
    end
    -- G-4 (0.46.0): inside LibriMela the content is indented by its margin (page_pad): the
    -- last round button ends on the content's edge (it stuck out by ~16 px), not the screen's
    local trail = math.max(0, C.page_pad(0) - math.floor((side - C.px(40)) / 2))
    local mid = w - side * (full and 4 or 2) - trail
    -- in words as in the mockup
    -- `opts.label` (0.48.0): what the page shows («Capitoli 12–16 di 403»)
    local label_text = opts and opts.label or string.format("Pagina %d di %d", page, math.max(1, pages))
    local label_color = (full and pages > 1) and theme.text or theme.text2
    -- X-6 (0.48.0): the finger turns the page on every paged screen (App:turn_page), and
    -- the bar says so: on the same line where it fits, else under the number
    local words = C.text(theme, pages > 1 and (label_text .. " · " .. C.SWIPE_HINT) or label_text, 16, { color = label_color })
    if words:getSize().w > mid - 2 * C.page_pad(C.px(8)) then
        words:free()
        words = C.vgroup({ C.text(theme, label_text, 16, { color = label_color, max_width = mid }),
            C.text(theme, C.SWIPE_HINT, 12, { color = theme.text2, max_width = mid }) }, "center")
    end
    local label = C.tap(C.center(mid, h, words), function()
        if pages <= 1 then return end
        C.ask("Vai alla pagina", string.format("1–%d", pages), "Vai", function(value)
            local n = tonumber(value)
            n = n and math.max(1, math.min(pages, math.floor(n)))
            -- 0.38.3: the page already shown is not a page change (no redraw, no flash)
            if n and n ~= page then on_change(n) end
        end, { number = true })
    end, nil, mid, h)
    if full then
        return C.hgroup({ label, arrow("first", page > 1, 1), arrow("back", page > 1, page - 1),
            arrow("next", page < pages, page + 1), arrow("last", page < pages, pages), C.hspace(trail) })
    end
    return C.hgroup({ label, arrow("back", page > 1, page - 1, 1), arrow("next", page < pages, page + 1, pages),
        C.hspace(trail) })
end

--- Corpo paginato: la barra delle pagine c'è solo con più di una pagina; con una
-- pagina sola il suo spazio va al contenuto. `build(body_h)` restituisce il corpo e
-- il numero di pagine con quell'altezza (e può correggere la pagina corrente);
-- `get_page()` la pagina da mostrare; `on_change(page)` cambia pagina.
function C.paged(theme, w, h, build, get_page, on_change)
    local body, pages = build(h)
    if (pages or 1) <= 1 then return C.top(w, h, body), 1 end
    local ph = C.px(48)
    body, pages = build(h - ph)
    if (pages or 1) <= 1 then return C.top(w, h, body), 1 end
    return C.vgroup({ C.top(w, h - ph, body), C.pager(theme, w, get_page(), pages, on_change) }), pages
end

--- Blocchi (sezioni intere) distribuiti su pagine con il pager in fondo: nessun
-- blocco si spezza. `screen.page` è la pagina mostrata; `screen.pages` diventa il
-- numero di pagine.
function C.block_pages(theme, w, h, blocks, screen, on_change)
    local function paginate(avail)
        local pages, cur, used = {}, {}, 0
        for _, b in ipairs(blocks) do
            local bh = b:getSize().h
            if #cur > 0 and used + bh > avail then pages[#pages + 1] = cur cur, used = {}, 0 end
            cur[#cur + 1] = b
            used = used + bh
        end
        if #cur > 0 then pages[#pages + 1] = cur end
        if #pages == 0 then pages[1] = {} end
        return pages
    end
    local pages = paginate(h)
    local ph = C.px(48)
    if #pages > 1 then pages = paginate(h - ph) end
    screen.pages = #pages
    screen.page = math.max(1, math.min(screen.page or 1, screen.pages))
    local body = C.top(w, #pages > 1 and h - ph or h, C.vgroup(pages[screen.page]))
    if #pages == 1 then return body end
    return C.vgroup({ body, C.pager(theme, w, screen.page, screen.pages, on_change) })
end

--- Elenco a pagine sotto un'intestazione (Esplora: ricerca e «Cerca in», poi le
-- fonti). `head`: widget in cima alla prima pagina, o nil; `chunk(i, j)`: il widget
-- con le voci da i a j (didascalia compresa, ripetuta su ogni pagina). Ogni pagina
-- prende tutte le voci che ci stanno, almeno una; la barra delle pagine solo se serve.
-- `screen.page` è la pagina mostrata; `screen.pages` diventa il numero di pagine.
function C.chunk_pages(theme, w, h, head, n, chunk, screen, on_change)
    local function paginate(avail)
        local pages, i = {}, 1
        repeat
            local items, used = {}, 0
            if #pages == 0 and head then items[1] = head used = head:getSize().h end
            local best, j = nil, i - 1
            while j < n do
                local cand = chunk(i, j + 1)
                -- the first entry of a page goes in anyway (nothing smaller to show)
                if used + cand:getSize().h > avail and (best or #items > 0) then break end
                best, j = cand, j + 1
            end
            if best then items[#items + 1] = best end
            pages[#pages + 1] = items
            i = j + 1
        until i > n
        return pages
    end
    local pages = paginate(h)
    local ph = C.px(48)
    if #pages > 1 then pages = paginate(h - ph) end
    screen.pages = #pages
    screen.page = math.max(1, math.min(screen.page or 1, screen.pages))
    local body = C.top(w, #pages > 1 and h - ph or h, C.vgroup(pages[screen.page]))
    if #pages == 1 then return body end
    return C.vgroup({ body, C.pager(theme, w, screen.page, screen.pages, on_change) })
end

--- Nota in grigio a tutta larghezza (spiegazioni sotto una sezione).
function C.note(theme, w, s)
    local pad = C.page_pad(C.px(20))
    return C.vgroup({ C.vspace(C.px(10)), C.hgroup({ C.hspace(pad),
        C.textbox(theme, s, w - pad * 2, 14, { color = theme.text2 }) }), C.vspace(C.px(6)) })
end

-- ------------------------------------------------------------ attese (X-2) --
-- 0.48.0 (intervista UX): un'attesa di rete dice che cosa si carica, quanto manca quando
-- si sa (una barra) o da quanto si aspetta, e ha sempre «Annulla».

--- «da 12 s», «da 1 min 5 s»; vuoto nei primi secondi (puro).
C.WAIT_SHOWN_AFTER = 5
function C.elapsed_label(seconds)
    seconds = math.floor(tonumber(seconds) or 0)
    if seconds < C.WAIT_SHOWN_AFTER then return "" end
    if seconds < 60 then return "da " .. seconds .. " s" end
    local rest = seconds % 60
    return "da " .. math.floor(seconds / 60) .. " min" .. (rest > 0 and (" " .. rest .. " s") or "")
end

-- The line «In attesa della rete… da 12 s»: its text is read again at every paint, so
-- App:tick_wait refreshes this small area only, without building the screen again.
local WaitText = WidgetContainer:extend({})
function WaitText:label()
    local e = C.elapsed_label(os.time() - (self.since or os.time()))
    return self.text .. (e ~= "" and (" " .. e) or "")
end
function WaitText:make()
    local label = self:label()
    if self[1] and self.shown == label then return end
    if self[1] and self[1].free then self[1]:free() end
    self.shown = label
    self[1] = C.text(self.theme, label, 14, { color = self.theme.text2, max_width = self.width })
end
function WaitText:getSize() return Geom:new({ w = self.width, h = self.height }) end
function WaitText:paintTo(bb, x, y)
    self:make()
    self.dimen = Geom:new({ x = x, y = y, w = self.width, h = self.height })
    self[1]:paintTo(bb, x, y + math.floor((self.height - self[1]:getSize().h) / 2))
end

--- Testo d'attesa: `since` = quando è partita (os.time). L'ultimo costruito è quello che
-- App:tick_wait aggiorna (C.wait_live, azzerato a ogni App:rebuild).
function C.wait_text(theme, w, h, text, since)
    local t = WaitText:new({ theme = theme, width = w, height = h, text = text, since = since })
    t:make()
    C.wait_live = t
    return t
end

--- Pulsante «Annulla» di un'attesa: capsula bianca col bordo nero, tocco alto 44.
function C.cancel_pill(theme, on_cancel)
    local t = C.text(theme, "Annulla", 15, { bold = true })
    local line, ph, h = math.max(1, C.px(1)), C.px(36), C.px(44)
    local w = t:getSize().w + C.px(32)
    return C.tap(C.center(w, h, FrameContainer:new({ bordersize = line, color = theme.text, padding = 0, margin = 0,
        radius = math.floor(ph / 2), background = theme.bg, width = w, height = ph,
        C.center(w - line * 2, ph - line * 2, t) })), on_cancel, nil, w, h)
end

--- Scheda d'attesa al centro di w x h (tavola «Attesa»): o = { title, text, fraction
-- (0..1, solo se il totale è noto), since, on_cancel }.
function C.wait_state(theme, w, h, o)
    local card_w = math.min(w - C.px(40), C.px(400))
    local border, pad = math.max(2, C.px(2)), C.px(18)
    local inner = card_w - 2 * (border + pad)
    local rows = { C.title_text(theme, o.title, 20, { max_width = inner }) }
    if o.text and o.text ~= "" then
        rows[#rows + 1] = C.vspace(C.px(4))
        rows[#rows + 1] = C.text(theme, o.text, 14, { color = theme.text2, max_width = inner })
    end
    if o.fraction then
        rows[#rows + 1] = C.vspace(C.px(12))
        rows[#rows + 1] = C.progress(theme, inner, C.px(10), o.fraction)
    end
    rows[#rows + 1] = C.vspace(C.px(10))
    local pill = C.cancel_pill(theme, o.on_cancel)
    local pw, ph = pill:getSize().w, pill:getSize().h
    local lw = math.max(C.px(40), inner - pw - C.px(8))
    local state = o.fraction
        and C.left(lw, ph, C.text(theme, "circa " .. math.floor(o.fraction * 100 + 0.5) .. "%", 14, { color = theme.text2, max_width = lw }))
        or C.wait_text(theme, lw, ph, "In attesa della rete…", o.since)
    rows[#rows + 1] = C.hgroup({ state, C.hspace(math.max(0, inner - lw - pw)), pill }, "center")
    return C.center(w, h, FrameContainer:new({ bordersize = border, color = theme.text, padding = pad, margin = 0,
        radius = C.px(12), background = theme.bg, C.vgroup(rows, "left") }))
end

--- Attesa su una riga, sopra un contenuto che arriva a pezzi («Cerco… 2 di 5 fonti»):
-- testo, «Annulla» e sotto la barra. o come C.wait_state, con `text` solo.
function C.wait_line(theme, w, o)
    local pad = C.page_pad(C.px(16))
    local inner = w - pad * 2
    local pill = C.cancel_pill(theme, o.on_cancel)
    local pw, ph = pill:getSize().w, pill:getSize().h
    local lw = inner - pw - C.px(8)
    local rows = { C.hgroup({ C.hspace(pad), C.left(lw, ph, C.text(theme, o.text, 15, { bold = true, max_width = lw })),
        C.hspace(C.px(8)), pill }, "center") }
    if o.fraction then
        rows[#rows + 1] = C.vspace(C.px(4))
        rows[#rows + 1] = C.hgroup({ C.hspace(pad), C.progress(theme, inner, C.px(theme.highlight and 8 or 6), o.fraction) })
    end
    rows[#rows + 1] = C.vspace(C.px(6))
    return C.vgroup(rows, "left")
end

--- L'errore di un'attesa fermata con «Annulla» (C.error_state ne fa «Riprova»).
function C.cancelled(message) return { kind = "cancelled", message = message or "Tocca «Riprova» per caricare di nuovo." } end

--- Messaggio centrato per stati vuoti o di errore, con azione facoltativa.
-- `opts`: icon (nome in icons/), secondary_label/secondary_cb (seconda azione,
-- come pulsante semplice sotto la principale).
function C.empty_state(theme, w, h, title, message, action_label, action_cb, opts)
    opts = opts or {}
    -- inside LibriMela 1.3: its empty / error state (one action only: with a second
    -- action Tascabile keeps its own, same layout)
    local fn = opts.error and "errorState" or "emptyState"
    local lm = not opts.secondary_label and C.lm13(fn)
    if lm then
        local icon = opts.icon and (opts.icon == "offline" and "wifi" or opts.icon) or nil
        local own = lm[fn]({ width = w, height = h, icon = icon, title = title, text = message,
            action_label = action_cb and action_label or nil, on_action = action_cb })
        if own then return own end
    end
    local heading = C.title_text(theme, title, 24, { max_width = w - C.px(32) })
    local items = {}
    if opts.icon and h >= C.px(360) then
        items[#items + 1] = C.center(w, C.px(64), C.icon(theme, opts.icon, C.px(52)))
        items[#items + 1] = C.vspace(C.px(12))
    end
    items[#items + 1] = C.center(w, C.px(40), heading)
    items[#items + 1] = C.vspace(C.px(8))
    items[#items + 1] = C.center(w, C.px(10), C.hspace(1))
    if message and message ~= "" then
        items[#items + 1] = C.center(w, C.px(110), C.textbox(theme, message, math.min(w - C.px(48), C.px(520)), 17, { align = "center", color = theme.text2 }))
    end
    if action_label then
        items[#items + 1] = C.vspace(C.px(16))
        items[#items + 1] = C.center(w, C.px(48), C.button(theme, action_label, C.px(240), action_cb, { primary = true }))
    end
    if opts.secondary_label then
        items[#items + 1] = C.vspace(C.px(12))
        items[#items + 1] = C.center(w, C.px(48), C.button(theme, opts.secondary_label, C.px(240), opts.secondary_cb))
    end
    return C.center(w, h, C.vgroup(items, "center"))
end

-- Titoli brevi per tipo di errore (rete, fonte, gateway, interno): gli stessi
-- in tutte le schermate, al posto del messaggio tecnico.
local ERROR_TITLES = {
    offline = "Sei offline",
    network = "Connessione non riuscita",
    timeout = "La fonte non risponde",
    cloudflare = "Verifica anti-bot richiesta",
    rate_limited = "Troppe richieste",
    not_found = "Contenuto non trovato",
    server = "Fonte non disponibile",
    gateway = "Network Gateway non disponibile",
    local_io = "Spazio non disponibile",
    parse = "Pagina della fonte cambiata",
    crash = "Errore interno",
    cancelled = "Caricamento annullato", -- X-2: «Annulla» during a wait
}

--- Titolo breve di un errore (`{ kind, message }` o testo).
function C.error_title(err, fallback)
    -- the gateway answers but cannot reach the source: it is the source that is down
    if type(err) == "table" and err.kind == "gateway" and err.code == "UPSTREAM_UNAVAILABLE" then
        return "Fonte non raggiungibile"
    end
    return type(err) == "table" and ERROR_TITLES[err.kind] or fallback or "Impossibile caricare"
end

--- Vero se l'errore dipende dalla connessione del dispositivo.
function C.is_offline_error(err)
    return type(err) == "table" and (err.kind == "offline" or err.kind == "network")
end

--- Stato di errore a tutta pagina: titolo per tipo, messaggio, «Riprova» e,
-- per gli errori di rete, un rimando ai capitoli già scaricati.
-- `opts`: retry (funzione), downloaded (funzione per «Capitoli scaricati»: la pagina
-- Download; 0.40.0, prima «Apri la Libreria»), title.
function C.error_state(theme, w, h, err, opts)
    opts = opts or {}
    local message = type(err) == "table" and err.message or (err and tostring(err)) or nil
    local offline = C.is_offline_error(err)
    if offline and opts.downloaded then
        message = (message and (message .. " ") or "") .. "I capitoli scaricati restano leggibili."
    end
    return C.empty_state(theme, w, h, opts.title or C.error_title(err), message,
        opts.retry and "Riprova" or nil, opts.retry, {
            icon = offline and "offline" or "warning", error = true,
            secondary_label = offline and opts.downloaded and "Capitoli scaricati" or nil,
            secondary_cb = opts.downloaded,
        })
end

return C
