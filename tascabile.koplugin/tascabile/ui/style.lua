--[[--
Stili dell'interfaccia (scelti dall'utente in Altro › Aspetto › Stile).

Lo stile decide la *forma* (caratteri dei titoli, pulsanti, barra in basso,
copertine, impaginazione di Home e scheda della serie); il tema decide i
*colori*. Le tre direzioni vengono dai mockup del 30/11/2026:

- `libreria` (A): copertine grandi, titoli con grazie, pulsanti arrotondati,
  vicino ad Apple Books. È l'evoluzione dell'interfaccia di prima.
- `scaffale` (B): griglia densa a 4 colonne con il numero di capitoli nuovi
  sull'angolo, filtri a pillola, scheda compatta (come Paperback e Mihon).
- `indice` (C): tipografico, bianco e nero pieno, righe nere sottili, numeri a
  spaziatura fissa e copertine piccole: pensato per il Paperwhite.

Ogni stile propone un tema e una vista della libreria quando lo si sceglie;
l'utente può poi cambiarli liberamente. Su schermo in bianco e nero (o con
"Colori: bianco e nero") tutti gli stili usano solo grigi.
]]

local Style = {}

-- KOReader font files (koreader/fonts): Noto Sans/Serif and Droid Sans Mono ship
-- with every build, Kindle included.
local SANS, SANS_BOLD = "cfont", "tfont"
local SERIF_BOLD = "NotoSerif-Bold.ttf"
local MONO = "DroidSansMono.ttf"

-- `mela = true`: the shared design system of LibriMela 4 (docs/03-design-system.md of
-- the LibriMela repository): large serif titles, round icon buttons with a thin grey
-- ring, grey segmented capsules, grouped rows, covers with a thin grey border. The
-- standalone style A uses it too, so Tascabile looks the same with or without LibriMela.
Style.DEFS = {
    libreria = {
        id = "libreria", name = "Mela", letter = "A", mela = true,
        hint = "Come LibriMela e Apple Books: titoli con grazie, copertine protagoniste",
        title_font = SERIF_BOLD, label_font = SANS_BOLD, label_caps = false,
        button_radius = "pill", button_border = 0, primary_fill = "text", secondary = "fill",
        nav = "icons", titlebar = "large", top_rule = false,
        cover_radius = 6, cover_border = 1, cover_line = "border",
        rule = "separator", rule_px = 1,
        badge = "sui", grid_cols = 3, row_dense = false,
        preset = { theme = "mela", library_view = "grid", library_columns = 3 },
    },
    scaffale = {
        id = "scaffale", name = "Scaffale", letter = "B",
        hint = "Griglia densa con i capitoli nuovi in evidenza",
        title_font = SANS_BOLD, label_font = SANS_BOLD, label_caps = false,
        button_radius = 8, button_border = 0, primary_fill = "text",
        nav = "pill", cover_radius = 6, cover_border = 1,
        rule = "separator", rule_px = 1,
        badge = "corner", grid_cols = 4, row_dense = true,
        preset = { theme = "bianco", library_view = "grid", library_columns = 4 },
    },
    indice = {
        id = "indice", name = "Indice", letter = "C",
        hint = "Tipografico, bianco e nero pieno: il più leggibile sul Paperwhite",
        title_font = SERIF_BOLD, label_font = MONO, label_caps = true,
        button_radius = 0, button_border = 2, primary_fill = "text",
        nav = "text", cover_radius = 0, cover_border = 2,
        rule = "text", rule_px = 1,
        badge = "corner", grid_cols = 3, row_dense = false,
        preset = { theme = "contrast", library_view = "list", library_columns = 3 },
    },
    -- Not selectable: used automatically when Tascabile runs inside SimpleUI's bars
    -- (ui/simpleui.lua), so it looks like SimpleUI's own screens: Inter (SimpleUI
    -- remaps KOReader's fonts), sections as title-bar tabs, covers with a black
    -- border and an offset shadow, round badges, black/grey rounded buttons.
    simpleui = {
        id = "simpleui", name = "SimpleUI", letter = "S", internal = true, integrated = true,
        hint = "Dentro SimpleUI: stesso aspetto delle sue schermate",
        title_font = SANS_BOLD, label_font = SANS_BOLD, label_caps = false,
        button_radius = 10, button_border = 0, primary_fill = "text", secondary = "fill",
        nav = "none", titlebar = "tabs", top_rule = false,
        cover_radius = 0, cover_border = 2, cover_shadow = true,
        rule = "separator", rule_px = 1,
        badge = "sui", grid_cols = 3, row_dense = true, pager = "sui",
        preset = {},
    },
    -- Not selectable: used automatically inside LibriMela 4 (ui/librimela.lua, its UI
    -- Integration API): LibriMela's bars around Tascabile, its serif titles (font file
    -- from its tokens), sections as title-bar tabs, thin borders and no shadows (E-Ink).
    librimela = {
        id = "librimela", name = "LibriMela", letter = "L", internal = true, integrated = true, mela = true,
        hint = "Dentro LibriMela: stesso aspetto delle sue schermate",
        title_font = SERIF_BOLD, label_font = SANS_BOLD, label_caps = false,
        button_radius = "pill", button_border = 0, primary_fill = "text", secondary = "fill",
        nav = "none", titlebar = "large", top_rule = false,
        cover_radius = 6, cover_border = 1, cover_shadow = false, cover_line = "border",
        rule = "separator", rule_px = 1,
        badge = "sui", grid_cols = 3, row_dense = true, pager = "sui",
        preset = {},
    },
}
Style.ORDER = { "libreria", "scaffale", "indice" }
Style.DEFAULT = "libreria"
Style.FONTS = { sans = SANS, sans_bold = SANS_BOLD, serif_bold = SERIF_BOLD, mono = MONO }

function Style.get(id)
    return Style.DEFS[id] or Style.DEFS[Style.DEFAULT]
end

--- Etichetta di sezione nello stile (maiuscole spaziate per Indice).
function Style.label(style, s)
    if style.label_caps then return (s or ""):upper() end
    return s or ""
end

--- Applica le impostazioni proposte dallo stile (tema e libreria).
function Style.apply_preset(settings, id)
    local def = Style.get(id)
    for k, v in pairs(def.preset) do settings:set(k, v) end
end

return Style
