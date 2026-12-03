--[[--
Divisione delle doppie pagine.

Alcune fonti pubblicano due tavole affiancate in un'unica immagine larga (scansioni
di volumi). Sullo schermo verticale del Kindle diventano piccole: qui ogni immagine
più larga che alta viene divisa in due pagine, nell'ordine di lettura
(per i manga prima la metà destra), come fa Kindle Comic Converter.

La decodifica e la scrittura delle immagini passano da un *backend*: sul
dispositivo `tascabile/downloads/image_koreader` (funzioni di KOReader), nei test
un backend finto. Il modulo non modifica mai il file originale.
]]

local Spread = {}
local fs = require("tascabile/util/fs")

--- Rapporto larghezza/altezza oltre il quale un'immagine è una doppia pagina.
Spread.RATIO = 1.1
--- Oltre questo numero di pixel non si decodifica (memoria del Kindle).
Spread.MAX_PIXELS = 40 * 1000 * 1000
Spread.QUALITY = 90

function Spread.is_spread(w, h)
    return type(w) == "number" and type(h) == "number" and h > 0 and w > h * Spread.RATIO
end

--- Le due metà in ordine di lettura.
function Spread.halves(w, h, rtl)
    local left_w = math.floor(w / 2)
    local left = { x = 0, y = 0, w = left_w, h = h }
    local right = { x = left_w, y = 0, w = w - left_w, h = h }
    if rtl then return { right, left } end
    return { left, right }
end

local function is_jpeg(path)
    local f = io.open(path, "rb")
    if not f then return false end
    local head = f:read(3)
    local size = f:seek("end")
    f:close()
    return head == "\255\216\255" and (size or 0) > 100
end
Spread.is_jpeg = is_jpeg

--- Divide `src` in `out1` e `out2` (JPEG). Restituisce true oppure nil, errore.
-- Se i due file esistono già e sono JPEG validi (download ripreso) non rifà nulla.
function Spread.split(src, out1, out2, rtl, backend, quality)
    if is_jpeg(out1) and is_jpeg(out2) then return true end
    local img, err = backend.load(src)
    if not img then return nil, err or "immagine non decodificabile" end
    local w, h = backend.size(img)
    if not Spread.is_spread(w, h) then
        backend.free(img)
        return nil, "non è una doppia pagina"
    end
    local parts = Spread.halves(w, h, rtl)
    local tmp1, tmp2 = out1 .. ".part", out2 .. ".part"
    local ok, werr = backend.write_rect(img, parts[1], tmp1, quality or Spread.QUALITY)
    if ok then ok, werr = backend.write_rect(img, parts[2], tmp2, quality or Spread.QUALITY) end
    backend.free(img)
    if ok and not (is_jpeg(tmp1) and is_jpeg(tmp2)) then
        ok, werr = false, "scrittura JPEG non riuscita"
    end
    if not ok then
        os.remove(tmp1)
        os.remove(tmp2)
        return nil, werr
    end
    local moved, move_err = fs.replace(tmp1, out1)
    if moved then moved, move_err = fs.replace(tmp2, out2) end
    if not moved then
        os.remove(tmp1)
        os.remove(tmp2)
        os.remove(out1)
        os.remove(out2)
        return nil, move_err
    end
    return true
end

return Spread
