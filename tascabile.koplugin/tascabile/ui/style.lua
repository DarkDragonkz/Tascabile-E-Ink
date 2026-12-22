--[[--
Le due varianti dello stile Mela; i colori li decide il tema (ui/theme).

Dalla 0.40.0 (decisione dell'utente del 13/12/2026) Tascabile si usa dentro
LibriMela e c'è un solo stile, Mela: `libreria` senza LibriMela, `librimela`
dentro LibriMela (stesso disegno, con il carattere dei titoli dai suoi token e
la barra delle pagine completa). Gli stili Scaffale e Indice sono stati tolti:
uno stile salvato da una versione precedente resta nelle impostazioni e si
legge come Mela (Style.get).
]]

local Style = {}

-- KOReader font files (koreader/fonts): Noto Sans/Serif and Droid Sans Mono ship
-- with every build, Kindle included.
local SANS, SANS_BOLD = "cfont", "tfont"
local SERIF_BOLD = "NotoSerif-Bold.ttf"
local MONO = "DroidSansMono.ttf"

-- The shared design system of LibriMela 4 (docs/03-design-system.md of the LibriMela
-- repository): large serif titles, round icon buttons, grey segmented capsules,
-- grouped rows, covers with a thin grey border, with and without LibriMela.
Style.DEFS = {
    libreria = { id = "libreria", title_font = SERIF_BOLD },
    -- used automatically inside LibriMela 4 (ui/librimela.lua, its UI Integration
    -- API): the title font from its tokens (App), «first» and «last» in the pager
    librimela = { id = "librimela", title_font = SERIF_BOLD, pager = "full" },
}
Style.DEFAULT = "libreria"
Style.FONTS = { sans = SANS, sans_bold = SANS_BOLD, serif = "NotoSerif-Regular.ttf", serif_bold = SERIF_BOLD, mono = MONO }

function Style.get(id)
    return Style.DEFS[id] or Style.DEFS[Style.DEFAULT]
end

return Style
