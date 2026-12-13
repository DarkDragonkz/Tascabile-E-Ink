--[[--
Temi dell'interfaccia (mai applicati alle tavole: il lettore di KOReader
mostra le immagini con i colori originali).

I colori sono quelli di LibriMela 4 (palette `mela`; `librimela` dentro LibriMela,
aggiornata dai suoi token), in esadecimale. Su schermo a colori con il rendering a
colori attivo (`Screen:isColorEnabled()`) gli sfondi e l'accento usano RGB;
altrimenti ogni colore viene convertito nella sua luminanza (scala di grigi a 8
bit). Il testo usa sempre grigi pieni: massima nitidezza su E-Ink.

Dalla 0.40.0 (decisione dell'utente del 13/12/2026) Tascabile si usa dentro
LibriMela: niente temi propri (Paper, Bianco, Alto contrasto e Scuro sono stati
tolti). Un tema salvato da una versione precedente resta nelle impostazioni e si
legge come Mela. La modalità notte è l'inversione di KOReader, come in LibriMela.
]]

local Theme = {}

Theme.PALETTES = {
    -- LibriMela 4's interface colours (UI.COLOR): white, black ink, #555555 secondary
    -- text, #EFEFEF fills, #BDBDBD rings, #E2E2E2 rules. Default from v0.12.0.
    mela = {
        name = "Mela",
        bg = "#FFFFFF", surface = "#EFEFEF", text = "#000000", text2 = "#555555",
        accent = "#000000", on_accent = "#FFFFFF", separator = "#E2E2E2", card = "#FFFFFF",
        border = "#BDBDBD", track = "#E2E2E2",
        dark = false,
    },
    -- Not in ORDER: inside LibriMela (ui/librimela.lua), refreshed from its colour
    -- tokens; night mode stays KOReader's inversion, as in LibriMela's screens.
    librimela = {
        name = "LibriMela",
        bg = "#FFFFFF", surface = "#EFEFEF", text = "#000000", text2 = "#555555",
        accent = "#000000", on_accent = "#FFFFFF", separator = "#E2E2E2", card = "#FFFFFF",
        border = "#BDBDBD", track = "#E2E2E2",
        dark = false,
    },
}
Theme.ORDER = { "mela" }

--- Colore di richiamo del mockup Colorsoft (nuovi capitoli, percentuali, link):
-- lo stesso arancione di LibriMela (UI.ACCENT), solo con il rendering a colori;
-- in bianco e nero resta l'inchiostro (grassetto).
Theme.HIGHLIGHT = "#E8590C"
Theme.HIGHLIGHTS = { mela = Theme.HIGHLIGHT, librimela = Theme.HIGHLIGHT }

local function hex_to_rgb(hex)
    hex = hex:gsub("#", "")
    return tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16)
end
Theme.hex_to_rgb = hex_to_rgb

--- Colore di richiamo da dipingere (Blitbuffer.ColorRGB32) oppure nil (bianco e
-- nero: si usa l'inchiostro). `inverted`: lo schermo inverte quello che si
-- disegna (modalità notte), così un colore si dipinge già invertito e appare se
-- stesso (l'arancione non diventa blu, come in LibriMela).
function Theme.highlight_color(id, color_enabled, Blitbuffer, inverted)
    local hex = Theme.HIGHLIGHTS[id]
    if not (hex and color_enabled and Blitbuffer and Blitbuffer.ColorRGB32) then return nil end
    if inverted then hex = Theme.invert_hex(hex) end
    local r, g, b = hex_to_rgb(hex)
    return Blitbuffer.ColorRGB32(r, g, b, 0xFF)
end

--- Luminanza percepita (0–255), ITU-R BT.601 come la conversione di KOReader.
function Theme.luminance(hex)
    local r, g, b = hex_to_rgb(hex)
    return math.floor(0.299 * r + 0.587 * g + 0.114 * b + 0.5)
end

--- Contrasto WCAG tra due colori (1–21).
function Theme.contrast_ratio(a, b)
    local function rel(hex)
        local r, g, bl = hex_to_rgb(hex)
        local function ch(c)
            c = c / 255
            return c <= 0.03928 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4
        end
        return 0.2126 * ch(r) + 0.7152 * ch(g) + 0.0722 * ch(bl)
    end
    local la, lb = rel(a), rel(b)
    if la < lb then la, lb = lb, la end
    return (la + 0.05) / (lb + 0.05)
end

--- Colore invertito ("#RRGGBB"), per disegnare sotto la modalità notte.
function Theme.invert_hex(hex)
    local r, g, b = hex_to_rgb(hex)
    return string.format("#%02X%02X%02X", 255 - r, 255 - g, 255 - b)
end

--- Crea il tema attivo con colori pronti per i widget di KOReader.
-- @param name id della palette ("mela", "librimela"; un id sconosciuto vale Mela)
-- @param color_enabled boolean rendering a colori attivo
-- @param Blitbuffer modulo ffi/blitbuffer (iniettato per i test)
-- @param inverted boolean modalità notte di KOReader: lo schermo inverte tutto quello
-- che si disegna. La palette resta chiara (lo schermo la mostra scura, come le
-- schermate di LibriMela); solo il colore di richiamo si dipinge già invertito, così
-- appare se stesso (l'arancione non diventa blu).
function Theme.new(name, color_enabled, Blitbuffer, inverted)
    local id = Theme.PALETTES[name] and name or "mela"
    local palette = Theme.PALETTES[id]
    local t = { id = id, palette = palette, dark = false, color = color_enabled, night = false,
                screen_inverted = inverted and true or false }
    local function gray(hex)
        return Blitbuffer.gray(1 - Theme.luminance(hex) / 255)
    end
    local function rgb(hex)
        if color_enabled and Blitbuffer.ColorRGB32 then
            local r, g, b = hex_to_rgb(hex)
            return Blitbuffer.ColorRGB32(r, g, b, 0xFF)
        end
        return gray(hex)
    end
    t.bg = rgb(palette.bg)
    t.surface = rgb(palette.surface)
    t.card = rgb(palette.card)
    t.accent = rgb(palette.accent)
    t.separator = rgb(palette.separator)
    t.border = rgb(palette.border or palette.separator) -- rings of round buttons, cover lines
    t.text = gray(palette.text)
    t.text2 = gray(palette.text2)
    t.on_accent = gray(palette.on_accent)
    t.accent_text = gray(palette.accent) -- accent as text: gray for crisp glyphs
    t.progress_track = rgb(palette.track or palette.separator)
    t.progress_fill = rgb(palette.accent)
    t.highlight = Theme.highlight_color(id, color_enabled, Blitbuffer, t.screen_inverted)
    return t
end

--- true se lo schermo disegna a colori: `Screen:isColorEnabled()` di KOReader, falso sul
-- Paperwhite e con «Resa dei colori» spenta. Unico punto del riconoscimento del bianco e
-- nero: accento e palette seguono questo, mai `isColorScreen()`.
function Theme.screen_color()
    local ok, Device = pcall(require, "device")
    local Screen = ok and type(Device) == "table" and Device.screen or nil
    return (Screen and Screen.isColorEnabled ~= nil and Screen:isColorEnabled()) and true or false
end

--- Colori nell'interfaccia: schermo a colori e l'utente non ha scelto «Colori: bianco e
-- nero» (`color_mode = "gray"`, che forza i grigi anche sul Colorsoft).
function Theme.use_color(settings)
    if settings and settings:get("color_mode") == "gray" then return false end
    return Theme.screen_color()
end

return Theme
