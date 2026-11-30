--[[--
Dimensioni di un'immagine lette dall'intestazione, senza decodificarla.

Formati: JPEG (marcatori SOF), PNG (IHDR), GIF (schermo logico), WebP (VP8, VP8L,
VP8X). Funzioni pure: usate per decidere se una pagina è una doppia pagina prima
di caricarla in memoria.
]]

local ImageSize = {}

local function u16be(s, i) local a, b = s:byte(i, i + 1); return a * 256 + b end
local function u16le(s, i) local a, b = s:byte(i, i + 1); return b * 256 + a end
local function u24le(s, i) local a, b, c = s:byte(i, i + 2); return c * 65536 + b * 256 + a end
local function u32be(s, i) local a, b, c, d = s:byte(i, i + 3); return ((a * 256 + b) * 256 + c) * 256 + d end

-- marcatori SOF con le dimensioni (esclusi DHT C4, JPG C8, DAC CC)
local SOF = {}
for _, m in ipairs({ 0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF }) do SOF[m] = true end

local function jpeg(s)
    local i = 3
    local n = #s
    while i + 3 <= n do
        if s:byte(i) ~= 0xFF then return nil end
        local marker = s:byte(i + 1)
        if marker == 0xFF then
            i = i + 1 -- riempimento
        elseif marker == 0xD8 or marker == 0x01 or (marker >= 0xD0 and marker <= 0xD7) then
            i = i + 2
        elseif marker == 0xD9 or marker == 0xDA then
            return nil -- fine immagine o inizio dati prima di un SOF
        else
            local len = u16be(s, i + 2)
            if len < 2 then return nil end
            if SOF[marker] then
                if i + 8 > n then return nil end
                return u16be(s, i + 7), u16be(s, i + 5)
            end
            i = i + 2 + len
        end
    end
    return nil
end

local function webp(s)
    local chunk = s:sub(13, 16)
    if chunk == "VP8 " and #s >= 30 then
        return u16le(s, 27) % 16384, u16le(s, 29) % 16384
    elseif chunk == "VP8L" and #s >= 25 then
        local b0, b1, b2, b3 = s:byte(22, 25)
        local w = 1 + b0 + (b1 % 64) * 256
        local h = 1 + math.floor(b1 / 64) + b2 * 4 + (b3 % 16) * 1024
        return w, h
    elseif chunk == "VP8X" and #s >= 30 then
        return 1 + u24le(s, 25), 1 + u24le(s, 28)
    end
    return nil
end

--- Larghezza e altezza dai primi byte del file, oppure nil.
function ImageSize.from_bytes(s)
    if type(s) ~= "string" or #s < 10 then return nil end
    if s:sub(1, 3) == "\255\216\255" then
        return jpeg(s)
    elseif s:sub(1, 8) == "\137PNG\r\n\26\n" and #s >= 24 and s:sub(13, 16) == "IHDR" then
        return u32be(s, 17), u32be(s, 21)
    elseif s:sub(1, 6) == "GIF87a" or s:sub(1, 6) == "GIF89a" then
        return u16le(s, 7), u16le(s, 9)
    elseif s:sub(1, 4) == "RIFF" and s:sub(9, 12) == "WEBP" then
        return webp(s)
    end
    return nil
end

--- Come `from_bytes`, leggendo il file. I JPEG con dati EXIF lunghi richiedono più
-- byte: si legge a blocchi fino a `max_bytes` (predefinito 4 MB).
function ImageSize.from_file(path, max_bytes)
    local f = io.open(path, "rb")
    if not f then return nil end
    max_bytes = max_bytes or 4 * 1024 * 1024
    local data = f:read(65536) or ""
    local w, h = ImageSize.from_bytes(data)
    while not w and #data < max_bytes do
        local more = f:read(262144)
        if not more then break end
        data = data .. more
        w, h = ImageSize.from_bytes(data)
    end
    f:close()
    return w, h
end

return ImageSize
