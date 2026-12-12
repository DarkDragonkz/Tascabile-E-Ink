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

--- Il logo, quadrato di lato `size` (px logici).
function Logos.widget(theme, id, size, name)
    local info = Logos.info(id, name)
    local side = C.px(size or 22)
    local label = C.text(theme, info.initials, math.max(9, math.floor((size or 22) * 0.45)), { bold = true, color = theme.bg })
    local FrameContainer = require("ui/widget/container/framecontainer")
    local badge = FrameContainer:new({
        bordersize = 0, padding = 0, margin = 0,
        radius = math.floor(side / 4), background = theme.text,
        width = side, height = side,
        C.center(side, side, label),
    })
    return C.tint_hex(theme, badge, info.color)
end

--- Lingua in breve per le capsule: «IT», «EN».
function Logos.lang(lang)
    if not lang or lang == "" then return nil end
    return lang:upper()
end

return Logos
