--[[--
Hash non crittografici per nomi di file in cache (copertine, pagine).

Due FNV-1a a 32 bit con basi diverse → 16 cifre esadecimali. Non serve
resistenza alle collisioni volontarie: le chiavi sono URL scelti dalle fonti
supportate e i file in cache vengono comunque verificati.
Il CRC-32 è quello richiesto dal formato ZIP.
]]

local bit = require("bit")
local band, bxor, rshift, tobit = bit.band, bit.bxor, bit.rshift, bit.tobit

local M = {}

local function fnv1a(s, basis)
    local h = basis
    for i = 1, #s do
        h = bxor(h, s:byte(i))
        -- h * 16777619 (mod 2^32) without losing precision in doubles
        h = tobit(h * 403 + bit.lshift(h, 24))
    end
    return h
end

--- Hash stabile di 16 caratteri esadecimali.
function M.key(s)
    s = tostring(s or "")
    local a = fnv1a(s, tobit(0x811C9DC5))
    local b = fnv1a(s, tobit(0x01000193))
    return bit.tohex(a, 8) .. bit.tohex(b, 8)
end

local CRC_TABLE
local function crc_table()
    if CRC_TABLE then return CRC_TABLE end
    CRC_TABLE = {}
    for i = 0, 255 do
        local c = i
        for _ = 1, 8 do
            if band(c, 1) == 1 then
                c = bxor(rshift(c, 1), tobit(0xEDB88320))
            else
                c = rshift(c, 1)
            end
        end
        CRC_TABLE[i] = c
    end
    return CRC_TABLE
end

--- CRC-32 (IEEE) incrementale: passare il valore precedente per proseguire.
function M.crc32(data, crc)
    local t = crc_table()
    local c = bxor(crc or 0, -1)
    for i = 1, #data do
        c = bxor(rshift(c, 8), t[band(bxor(c, data:byte(i)), 0xFF)])
    end
    c = bxor(c, -1)
    if c < 0 then c = c + 4294967296 end
    return c
end

return M
