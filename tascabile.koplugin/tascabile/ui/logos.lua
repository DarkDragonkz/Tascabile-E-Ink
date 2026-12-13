--[[--
Loghi delle fonti e di AniList (mockup approvato l'08/12/2026): un quadratino con
le iniziali, nel colore della fonte sul Colorsoft e in inchiostro sul Paperwhite,
così la fonte «salta all'occhio» nelle capsule, nella scheda delle fonti e nel
Tracking. Sono monogrammi disegnati da Tascabile, non i marchi dei siti.
]]

local C = require("tascabile/ui/components")

local Logos = {}

Logos.INFO = {
    mangaworld = { initials = "MW", color = "#B45309", name = "MangaWorld" },
    weebcentral = { initials = "WC", color = "#1E3A8A", name = "WeebCentral" },
    mangadot = { initials = "MD", color = "#0F766E", name = "MangaDot" },
    atsu = { initials = "AT", color = "#9D174D", name = "Atsumaru" },
    batcave = { initials = "BC", color = "#374151", name = "BatCave" },
    readcomicsonline = { initials = "RC", color = "#7C2D12", name = "ReadComicsOnline" },
    anilist = { initials = "AL", color = "#1F2937", name = "AniList" },
}

--- Iniziali, colore e nome (anche per una fonte senza logo: due lettere, grigio).
function Logos.info(id, name)
    local info = Logos.INFO[id]
    if info then return info end
    local label = (name or id or "?"):gsub("[^%w]", "")
    return { initials = label:sub(1, 2):upper(), color = "#4B5563", name = name or id }
end

--- Colori che si dipingono per il quadratino e per le iniziali, a colori (nil senza
-- colori: inchiostro, che in notte lo schermo inverte tutto insieme). Di giorno le
-- iniziali sono buchi nel quadratino colorato e mostrano lo sfondo chiaro; in notte
-- (0.40.1) si dipingono sopra nel nero del testo, che lo schermo mostra bianco: come
-- buchi mostravano lo sfondo, dipinto chiaro e quindi visto nero, e su un quadratino
-- scuro (AniList, BatCave…) non si leggevano.
function Logos.paint_colors(theme, id, name)
    if not (theme and theme.color) then return nil end
    local palette = theme.palette or {}
    local letters = C.inverted(theme) and (palette.text or "#000000") or (palette.bg or "#FFFFFF")
    return C.paint_hex(theme, Logos.info(id, name).color), letters
end

--- Il logo, quadrato di lato `size` (px logici).
function Logos.widget(theme, id, size, name)
    local info = Logos.info(id, name)
    local side = C.px(size or 22)
    local text_size = math.max(9, math.floor((size or 22) * 0.45))
    local on_top = theme and theme.color and C.inverted(theme)
    local label = C.text(theme, info.initials, text_size, { bold = true, color = theme.bg })
    local FrameContainer = require("ui/widget/container/framecontainer")
    local badge = FrameContainer:new({
        bordersize = 0, padding = 0, margin = 0,
        radius = math.floor(side / 4), background = theme.text,
        width = side, height = side,
        -- the content gives the size: KOReader's FrameContainer:getSize ignores width and
        -- height, and Tint does not paint a widget of zero size (0.40.1: white squares)
        C.center(side, side, on_top and C.hspace(1) or label),
    })
    local tinted = C.tint_hex(theme, badge, info.color)
    if not on_top then return tinted end
    -- night with colours: the initials over the colour, in ink the screen shows white
    return C.overlap(side, side, { tinted,
        C.center(side, side, C.text(theme, info.initials, text_size, { bold = true, color = theme.text })) })
end

--- Lingua in breve per le capsule: «IT», «EN».
function Logos.lang(lang)
    if not lang or lang == "" then return nil end
    return lang:upper()
end

return Logos
