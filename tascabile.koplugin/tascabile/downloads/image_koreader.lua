--[[--
Backend immagini per `tascabile/downloads/spread` basato su KOReader.

- decodifica: `ui/renderimage` (TurboJPEG, libpng, libwebp, giflib, MuPDF);
- ritaglio: `Blitbuffer:viewport` (nessuna copia dei pixel);
- scrittura: `Blitbuffer:writeToFile(path, "jpg", qualità)` (TurboJPEG).

Nessun programma esterno. Se i moduli di KOReader non sono disponibili (test sul PC)
`available()` restituisce false e le doppie pagine restano intere.
]]

local B = {}

local ok_ri, RenderImage = pcall(require, "ui/renderimage")

function B.available()
    return ok_ri and RenderImage ~= nil
end

function B.load(path)
    local ok, bb = pcall(RenderImage.renderImageFile, RenderImage, path, false)
    if not ok then return nil, tostring(bb) end
    if not bb then return nil, "decodifica non riuscita" end
    return bb
end

function B.size(bb)
    return bb:getWidth(), bb:getHeight()
end

function B.write_rect(bb, r, out, quality)
    local ok, vp = pcall(bb.viewport, bb, r.x, r.y, r.w, r.h)
    if not ok then return false, tostring(vp) end
    local wok, err = vp:writeToFile(out, "jpg", quality)
    return wok, err
end

function B.free(bb)
    if bb and bb.free then bb:free() end
end

return B
