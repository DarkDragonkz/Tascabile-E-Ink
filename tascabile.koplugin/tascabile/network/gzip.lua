--[[--
Risposte compresse (A3): elenchi, schede e capitoli dei siti sono testi di centinaia di KB
che, compressi, pesano molto meno. Usa la libz di KOReader; se non c'è, o le manca qualcosa,
`available` è false e si chiede il testo com'è, come prima della 0.50.0.

I dati vengono dalla rete: si aprono a pezzi e ci si ferma al limite (`max`), così una
risposta piccola che ne nasconde una enorme non riempie la memoria.
]]

local Gzip = {}

local ffi, z

-- names of our own (asm), so another plugin's declarations of the same functions do not clash
local CDEF = [[
typedef struct {
    const uint8_t *next_in; unsigned avail_in; unsigned long total_in;
    uint8_t *next_out; unsigned avail_out; unsigned long total_out;
    const char *msg; void *state; void *zalloc; void *zfree; void *opaque;
    int data_type; unsigned long adler; unsigned long reserved;
} tascabile_z_stream;
const char *tascabile_zlibVersion(void) __asm__("zlibVersion");
int tascabile_inflateInit2(tascabile_z_stream *, int, const char *, int) __asm__("inflateInit2_");
int tascabile_inflate(tascabile_z_stream *, int) __asm__("inflate");
int tascabile_inflateEnd(tascabile_z_stream *) __asm__("inflateEnd");
]]

local function open_library()
    ffi = require("ffi")
    local tries = {
        function() require("ffi/loadlib") return ffi.loadlib("z", 1) end, -- KOReader's own
        function() return ffi.load("libz.so.1") end,
        function() return ffi.load("z") end,
    }
    if not pcall(ffi.typeof, "tascabile_z_stream") then ffi.cdef(CDEF) end
    for _, try in ipairs(tries) do
        local ok, lib = pcall(try)
        -- a library without these functions fails here, not in the middle of a request
        if ok and lib and pcall(function()
            return lib.tascabile_zlibVersion, lib.tascabile_inflateInit2, lib.tascabile_inflate, lib.tascabile_inflateEnd
        end) then
            return lib
        end
    end
end

function Gzip.available()
    if z == nil then
        local ok, lib = pcall(open_library)
        z = ok and lib or false
        if z and Gzip.inflate(Gzip.SAMPLE, 16) ~= "ok" then z = false end
    end
    return z ~= false
end

-- «ok» compresso: la prova che questa libz funziona davvero
Gzip.SAMPLE = "\31\139\8\0\0\0\0\0\2\3\203\207\6\0\71\221\220\121\2\0\0\0"

local CHUNK = 32768

--- Il testo di una risposta gzip. nil e "too_large" oltre `max` byte, nil e "dati" se è
-- rovinata o interrotta (la fine di gzip porta lunghezza e controllo: qui si verificano).
function Gzip.inflate(data, max)
    if not z or type(data) ~= "string" or #data == 0 then return nil, "dati" end
    local s = ffi.new("tascabile_z_stream")
    -- 15 + 16: only gzip, with the largest window
    if z.tascabile_inflateInit2(s, 31, z.tascabile_zlibVersion(), ffi.sizeof(s)) ~= 0 then return nil, "dati" end
    local out = ffi.new("uint8_t[?]", CHUNK)
    s.next_in, s.avail_in = ffi.cast("const uint8_t *", data), #data
    local parts, total, err, result = {}, 0
    repeat
        s.next_out, s.avail_out = out, CHUNK
        result = z.tascabile_inflate(s, 0)
        local got = CHUNK - tonumber(s.avail_out)
        total = total + got
        if result ~= 0 and result ~= 1 then
            err = "dati"
        elseif total > max then
            err = "too_large"
        elseif got > 0 then
            parts[#parts + 1] = ffi.string(out, got)
        elseif result == 0 then
            err = "dati" -- no progress: the answer was cut
        end
    until err or result == 1
    z.tascabile_inflateEnd(s)
    if err then return nil, err end
    return table.concat(parts)
end

return Gzip
