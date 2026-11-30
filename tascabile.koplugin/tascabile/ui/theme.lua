--[[--
Temi dell'interfaccia (mai applicati alle tavole: il lettore di KOReader
mostra le immagini con i colori originali).

Ogni tema definisce i colori in esadecimale. Su schermo a colori con il
rendering a colori attivo (`Screen:isColorEnabled()`) gli sfondi e l'accento
usano RGB; altrimenti ogni colore viene convertito nella sua luminanza
(scala di grigi a 8 bit), così gli stessi temi funzionano su e-reader in
bianco e nero. Il testo usa sempre grigi pieni: massima nitidezza su E-Ink.

Paper è la palette iniziale del progetto; Sepia e High Contrast seguono le
stesse regole. Dark è chiaro-su-scuro: utile con la luce frontale bassa, ma
sul Kaleido produce più ghosting, quindi non è predefinito.
]]

local Theme = {}

Theme.PALETTES = {
    paper = {
        name = "Paper",
        bg = "#EAE6DA", surface = "#DEDACF", text = "#272722", text2 = "#65635C",
        accent = "#737F65", on_accent = "#FFFFFF", separator = "#B9B6AD", card = "#F4F1E8",
        dark = false,
    },
    sepia = {
        name = "Sepia",
        bg = "#EFE3C8", surface = "#E3D4B4", text = "#3A2E1F", text2 = "#6E5D45",
        accent = "#8A6A3D", on_accent = "#FFFFFF", separator = "#C2AE8A", card = "#F7EEDA",
        dark = false,
    },
    bianco = {
        name = "Bianco",
        bg = "#FAFAF7", surface = "#ECECE6", text = "#111111", text2 = "#4D4D4D",
        accent = "#111111", on_accent = "#FAFAF7", separator = "#C8C8C1", card = "#FFFFFF",
        dark = false,
    },
    contrast = {
        name = "High Contrast",
        bg = "#FFFFFF", surface = "#EDEDED", text = "#000000", text2 = "#333333",
        accent = "#000000", on_accent = "#FFFFFF", separator = "#000000", card = "#FFFFFF",
        track = "#C4C4C4", -- the progress track must differ from the black fill
        dark = false,
    },
    dark = {
        name = "Scuro",
        bg = "#1E1E1C", surface = "#2C2C29", text = "#F2F0EA", text2 = "#B5B2A9",
        accent = "#A7B394", on_accent = "#1E1E1C", separator = "#55534D", card = "#2C2C29",
        dark = true,
    },
}
Theme.ORDER = { "paper", "sepia", "bianco", "contrast", "dark" }

local function hex_to_rgb(hex)
    hex = hex:gsub("#", "")
    return tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16)
end
Theme.hex_to_rgb = hex_to_rgb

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

--- Crea il tema attivo con colori pronti per i widget di KOReader.
-- @param name id del tema
-- @param color_enabled boolean rendering a colori attivo
-- @param Blitbuffer modulo ffi/blitbuffer (iniettato per i test)
--- Colore invertito ("#RRGGBB"), per disegnare sotto la modalità notte.
function Theme.invert_hex(hex)
    local r, g, b = hex_to_rgb(hex)
    return string.format("#%02X%02X%02X", 255 - r, 255 - g, 255 - b)
end

--- @param night boolean modalità notte di KOReader attiva: lo schermo inverte tutto
-- quello che si disegna. Si usa allora la palette Scuro con i colori già invertiti,
-- così sullo schermo appare esattamente il tema Scuro (né un tema chiaro invertito,
-- né il tema Scuro invertito due volte, che tornerebbe chiaro).
function Theme.new(name, color_enabled, Blitbuffer, night)
    if night then name = "dark" end
    local palette = Theme.PALETTES[name] or Theme.PALETTES.paper
    local t = { id = Theme.PALETTES[name] and name or "paper", palette = palette, dark = palette.dark,
                color = color_enabled, night = night and true or false }
    local function gray(hex)
        if night then hex = Theme.invert_hex(hex) end
        return Blitbuffer.gray(1 - Theme.luminance(hex) / 255)
    end
    local function rgb(hex)
        if night then hex = Theme.invert_hex(hex) end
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
    t.text = gray(palette.text)
    t.text2 = gray(palette.text2)
    t.on_accent = gray(palette.on_accent)
    t.accent_text = gray(palette.accent) -- accent as text: gray for crisp glyphs
    t.progress_track = rgb(palette.track or palette.separator)
    t.progress_fill = rgb(palette.accent)
    return t
end

return Theme
