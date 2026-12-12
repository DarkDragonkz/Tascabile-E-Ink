--[[--
Temi dell'interfaccia (mai applicati alle tavole: il lettore di KOReader
mostra le immagini con i colori originali).

Ogni tema definisce i colori in esadecimale. Su schermo a colori con il
rendering a colori attivo (`Screen:isColorEnabled()`) gli sfondi e l'accento
usano RGB; altrimenti ogni colore viene convertito nella sua luminanza
(scala di grigi a 8 bit), così gli stessi temi funzionano su e-reader in
bianco e nero. Il testo usa sempre grigi pieni: massima nitidezza su E-Ink.

Paper è la palette iniziale del progetto; Bianco e High Contrast seguono le
stesse regole. Dark è chiaro-su-scuro: utile con la luce frontale bassa, ma
sul Kaleido produce più ghosting, quindi non è predefinito.

Dalla v0.8.2 (richiesta dell'utente, 04/12/2026) niente tinte calde: il tema
Sepia è stato tolto e sfondi, superfici, testi e separatori sono grigi neutri
(R = G = B). Resta colorato solo l'accento verde di Paper e Scuro.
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
    paper = {
        name = "Paper",
        bg = "#EDEDED", surface = "#E0E0E0", text = "#262626", text2 = "#5C5C5C",
        accent = "#6F7B62", on_accent = "#FFFFFF", separator = "#BDBDBD", card = "#F7F7F7",
        dark = false,
    },
    bianco = {
        name = "Bianco",
        bg = "#FAFAFA", surface = "#ECECEC", text = "#111111", text2 = "#4D4D4D",
        accent = "#111111", on_accent = "#FAFAFA", separator = "#C8C8C8", card = "#FFFFFF",
        dark = false,
    },
    contrast = {
        name = "High Contrast",
        bg = "#FFFFFF", surface = "#EDEDED", text = "#000000", text2 = "#333333",
        accent = "#000000", on_accent = "#FFFFFF", separator = "#000000", card = "#FFFFFF",
        track = "#C4C4C4", -- the progress track must differ from the black fill
        dark = false,
    },
    -- Not in ORDER: the palette of the SimpleUI integration (white like SimpleUI's
    -- screens; its accent colour, when set, colours the progress bars).
    simpleui = {
        name = "SimpleUI",
        bg = "#FFFFFF", surface = "#E8E8E8", text = "#000000", text2 = "#555555",
        accent = "#000000", on_accent = "#FFFFFF", separator = "#D7D7D7", card = "#FFFFFF",
        track = "#D7D7D7",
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
    dark = {
        name = "Scuro",
        bg = "#1E1E1E", surface = "#2C2C2C", text = "#F2F2F2", text2 = "#B5B5B5",
        accent = "#A7B394", on_accent = "#1E1E1E", separator = "#555555", card = "#2C2C2C",
        dark = true,
    },
}
Theme.ORDER = { "mela", "paper", "bianco", "contrast", "dark" }

--- Colore di richiamo del mockup Colorsoft (nuovi capitoli, percentuali, link):
-- lo stesso arancione di LibriMela (UI.ACCENT), solo con il rendering a colori;
-- in bianco e nero resta l'inchiostro (grassetto). Paper e Scuro usano il loro
-- verde; High Contrast e SimpleUI (che ha un suo accento) niente.
Theme.HIGHLIGHT = "#E8590C"
Theme.HIGHLIGHTS = { mela = Theme.HIGHLIGHT, bianco = Theme.HIGHLIGHT, librimela = Theme.HIGHLIGHT,
    paper = "#6F7B62", dark = "#A7B394" }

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
    local chosen = name -- night mode keeps the chosen theme's highlight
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
    t.border = rgb(palette.border or palette.separator) -- rings of round buttons, cover lines
    t.text = gray(palette.text)
    t.text2 = gray(palette.text2)
    t.on_accent = gray(palette.on_accent)
    t.accent_text = gray(palette.accent) -- accent as text: gray for crisp glyphs
    t.progress_track = rgb(palette.track or palette.separator)
    t.progress_fill = rgb(palette.accent)
    -- night: the palette is already Scuro's, inverted (Theme.new above), but the
    -- accent stays the chosen theme's, none for High Contrast and SimpleUI (TS-UI-04)
    t.highlight = Theme.highlight_color(Theme.PALETTES[chosen] and chosen or "paper", color_enabled, Blitbuffer, night)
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
