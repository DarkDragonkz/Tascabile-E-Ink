--[[--
Scrittura e verifica di archivi ZIP non compressi (metodo "stored"), il
formato dei CBZ.

Le tavole JPEG/PNG/WebP sono già compresse: comprimerle ancora non fa
risparmiare spazio e costa CPU sull'e-reader. Un solo percorso di codice,
in Lua puro, uguale sul Kindle e nei test; il CRC-32 usa l'FFI di LuaJIT
quando disponibile (molto più veloce del ciclo su `string.byte`).

Limiti: niente ZIP64 (massimo 65535 file e 4 GiB), più che sufficiente per un
capitolo; i nomi sono UTF-8 (bit 11).
]]

local bit = require("bit")
local fs = require("tascabile/util/fs")
local hash = require("tascabile/util/hash")

local M = {}
-- limit of the central directory read in memory (about 80.000 entries with long names)
M.MAX_CENTRAL_DIRECTORY = 8 * 1024 * 1024

local ok_ffi, ffi = pcall(require, "ffi")
local CRC_T
local function crc32_ffi(data, crc)
    if not CRC_T then
        CRC_T = ffi.new("uint32_t[256]")
        for i = 0, 255 do
            local c = i
            for _ = 1, 8 do
                if bit.band(c, 1) == 1 then c = bit.bxor(bit.rshift(c, 1), 0xEDB88320) else c = bit.rshift(c, 1) end
            end
            CRC_T[i] = c
        end
    end
    local p = ffi.cast("const uint8_t *", data)
    local c = bit.bnot(crc or 0)
    for i = 0, #data - 1 do
        c = bit.bxor(bit.rshift(c, 8), CRC_T[bit.band(bit.bxor(c, p[i]), 0xFF)])
    end
    c = bit.bnot(c)
    if c < 0 then c = c + 4294967296 end
    return c
end

function M.crc32(data, crc)
    if ok_ffi then return crc32_ffi(data, crc) end
    return hash.crc32(data, crc)
end

local function u16(n)
    return string.char(n % 256, math.floor(n / 256) % 256)
end

local function u32(n)
    return string.char(n % 256, math.floor(n / 256) % 256, math.floor(n / 65536) % 256, math.floor(n / 16777216) % 256)
end

local function read_u16(s, pos)
    local a, b = s:byte(pos, pos + 1)
    return a + b * 256
end

local function read_u32(s, pos)
    local a, b, c, d = s:byte(pos, pos + 3)
    return a + b * 256 + c * 65536 + d * 16777216
end

local function dos_time(t)
    local d = os.date("*t", t or os.time())
    local time = bit.bor(bit.lshift(d.hour, 11), bit.lshift(d.min, 5), math.floor(d.sec / 2))
    local date = bit.bor(bit.lshift(math.max(d.year - 1980, 0), 9), bit.lshift(d.month, 5), d.day)
    return time, date
end

-- le due intestazioni di una voce "stored": locale e directory centrale
local function records(name, crc, size, offset, time, date)
    return "PK\3\4" .. u16(20) .. u16(0x0800) .. u16(0) .. u16(time) .. u16(date)
            .. u32(crc) .. u32(size) .. u32(size) .. u16(#name) .. u16(0) .. name,
        "PK\1\2" .. u16(20) .. u16(20) .. u16(0x0800) .. u16(0) .. u16(time) .. u16(date)
            .. u32(crc) .. u32(size) .. u32(size) .. u16(#name) .. u16(0) .. u16(0) .. u16(0) .. u16(0)
            .. u32(0) .. u32(offset) .. name
end

local function end_record(count, cd_size, offset)
    return "PK\5\6" .. u16(0) .. u16(0) .. u16(count) .. u16(count) .. u32(cd_size) .. u32(offset) .. u16(0)
end

--- Archivio che cresce (T-7): le voci nuove si aggiungono in coda e `finish` scrive una
-- nuova directory centrale dopo di esse. I dati già scritti non si spostano: chi ha già
-- aperto l'archivio continua a leggerlo. Il file resta aperto su quello creato qui, anche
-- se il suo percorso viene poi sostituito da un altro file.
local Growing = {}
Growing.__index = Growing

function M.grow(path)
    local file, err = io.open(path, "w+b")
    if not file then return nil, err end
    local time, date = dos_time()
    return setmetatable({ file = file, offset = 0, entries = {}, time = time, date = date }, Growing)
end

--- Scrittura a metà: quello che segue va dopo, così l'indice resta in fondo al file.
function Growing:_failed(err)
    self.offset = math.max(self.offset, self.file:seek("end") or 0)
    return nil, err
end

function Growing:add(name, data, crc)
    crc = crc or M.crc32(data)
    local head, central = records(name, crc, #data, self.offset, self.time, self.date)
    if not self.file:seek("set", self.offset) then return nil, "posizione non valida" end
    local ok, err = self.file:write(head)
    if ok then ok, err = self.file:write(data) end
    if not ok then return self:_failed(err) end
    self.offset = self.offset + #head + #data
    self.entries[name] = central
    return true
end

function Growing:remove(name) self.entries[name] = nil end

function Growing:finish()
    local names, central = {}, {}
    for name in pairs(self.entries) do names[#names + 1] = name end
    table.sort(names)
    for i, name in ipairs(names) do central[i] = self.entries[name] end
    local cd = table.concat(central)
    if not self.file:seek("set", self.offset) then return nil, "posizione non valida" end
    local ok, err = self.file:write(cd .. end_record(#names, #cd, self.offset))
    if ok then ok, err = self.file:flush() end
    if not ok then return self:_failed(err) end
    -- the next pages go after this directory: never written over
    self.offset = self.offset + #cd + 22
    return true
end

function Growing:close()
    if self.file then self.file:close() end
    self.file = nil
end

--- Scrive un archivio. `entries` = lista di `{ name = "001.jpg", path = "…" }`
-- oppure `{ name = …, data = "…" }`. Il file viene creato in `dest`.
-- @return true oppure nil, errore
function M.write(dest, entries, mtime)
    local out, err = io.open(dest, "wb")
    if not out then return nil, err end
    if out.setvbuf then out:setvbuf("full", 65536) end -- the Kindle's user partition is slow with small writes
    local time, date = dos_time(mtime)
    local central, offset = {}, 0
    local seen = {}
    for _, entry in ipairs(entries) do
        local name = entry.name
        if type(name) ~= "string" or name == "" or name:find("..", 1, true) or name:find("^/") or name:find("\\", 1, true) then
            out:close() os.remove(dest)
            return nil, "nome di file non valido nell'archivio: " .. tostring(name)
        end
        if seen[name] then
            out:close() os.remove(dest)
            return nil, "nome duplicato nell'archivio: " .. name
        end
        seen[name] = true
        local data = entry.data
        if not data then
            local read_err
            data, read_err = fs.read(entry.path)
            if not data then out:close() os.remove(dest) return nil, read_err end
        end
        -- known since the page arrived: `verify` checks the archive against it
        local crc = entry.crc or M.crc32(data)
        local size = #data
        local header, central_record = records(name, crc, size, offset, time, date)
        local ok, werr = out:write(header)
        if ok then ok, werr = out:write(data) end
        if not ok then out:close() os.remove(dest) return nil, werr end
        central[#central + 1] = central_record
        offset = offset + #header + size
        if offset >= 4294967295 then out:close() os.remove(dest) return nil, "archivio troppo grande" end
        data = nil -- luacheck: ignore
    end
    local cd = table.concat(central)
    local eocd = end_record(#entries, #cd, offset)
    local ok, werr = out:write(cd .. eocd)
    if ok then ok, werr = out:flush() end
    local closed, close_err = out:close()
    if not ok or not closed then os.remove(dest) return nil, werr or close_err end
    return true
end

--- Elenco delle voci dalla directory centrale: { name, size, crc, offset }.
function M.list(path)
    local f, err = io.open(path, "rb")
    if not f then return nil, err end
    local size = f:seek("end")
    if not size or size < 22 then f:close() return nil, "file troppo piccolo" end
    local tail_len = math.min(size, 65557)
    f:seek("set", size - tail_len)
    local tail = f:read(tail_len)
    if not tail or #tail ~= tail_len then f:close() return nil, "fine archivio troncata" end
    local eocd
    for i = #tail - 21, 1, -1 do
        if tail:sub(i, i + 3) == "PK\5\6" then eocd = i break end
    end
    if not eocd then f:close() return nil, "fine archivio non trovata" end
    local count = read_u16(tail, eocd + 10)
    local cd_size = read_u32(tail, eocd + 12)
    local cd_offset = read_u32(tail, eocd + 16)
    local eocd_offset = size - tail_len + eocd - 1
    if cd_offset + cd_size > eocd_offset then f:close() return nil, "directory centrale non valida" end
    -- a real CBZ has a central directory of a few kB per thousand pages: a huge
    -- one would be read whole into memory (SEC-003)
    if cd_size > M.MAX_CENTRAL_DIRECTORY then f:close() return nil, "directory centrale troppo grande" end
    f:seek("set", cd_offset)
    local cd = f:read(cd_size)
    f:close()
    if not cd or #cd ~= cd_size then return nil, "directory centrale troncata" end
    local entries, pos = {}, 1
    for _ = 1, count do
        if pos + 45 > #cd or cd:sub(pos, pos + 3) ~= "PK\1\2" then
            return nil, "voce della directory centrale non valida"
        end
        local method = read_u16(cd, pos + 10)
        local crc = read_u32(cd, pos + 16)
        local csize = read_u32(cd, pos + 20)
        local usize = read_u32(cd, pos + 24)
        local nlen = read_u16(cd, pos + 28)
        local xlen = read_u16(cd, pos + 30)
        local clen = read_u16(cd, pos + 32)
        local offset = read_u32(cd, pos + 42)
        if pos + 45 + nlen + xlen + clen > #cd or offset + 30 + csize > cd_offset
                or (method == 0 and csize ~= usize) then
            return nil, "dimensioni della voce ZIP non valide"
        end
        entries[#entries + 1] = {
            name = cd:sub(pos + 46, pos + 45 + nlen), method = method, crc = crc,
            compressed = csize, size = usize, offset = offset, data_end = cd_offset,
        }
        pos = pos + 46 + nlen + xlen + clen
    end
    return entries
end

local function seek_to_data(f, e)
    if not f:seek("set", e.offset) then return nil end
    local lh = f:read(30)
    if not lh or #lh ~= 30 or lh:sub(1, 4) ~= "PK\3\4" then return nil end
    local start = e.offset + 30 + read_u16(lh, 27) + read_u16(lh, 29)
    if start + e.compressed > e.data_end then return nil end
    return f:seek("set", start)
end

--- Verifica completa: struttura, nomi sicuri e CRC di ogni voce "stored".
-- @return numero di voci oppure nil, errore
function M.verify(path)
    local entries, err = M.list(path)
    if not entries then return nil, err end
    if #entries == 0 then return nil, "archivio vuoto" end
    local f = io.open(path, "rb")
    if not f then return nil, "impossibile aprire l'archivio" end
    for _, e in ipairs(entries) do
        if e.name:find("..", 1, true) or e.name:sub(1, 1) == "/" then
            f:close() return nil, "percorso non sicuro nell'archivio: " .. e.name
        end
        if not seek_to_data(f, e) then f:close() return nil, "intestazione locale non valida: " .. e.name end
        if e.method == 0 then
            local data = f:read(e.size) or ""
            if #data ~= e.size or M.crc32(data) ~= e.crc then
                f:close() return nil, "dati danneggiati: " .. e.name
            end
        end
    end
    f:close()
    return #entries
end

--- Contenuto di una voce "stored" (da `M.list`), con controllo del CRC.
-- @return dati oppure nil, errore
function M.read(path, e)
    if e.method ~= 0 then return nil, "voce compressa non supportata: " .. e.name end
    local f = io.open(path, "rb")
    if not f then return nil, "impossibile aprire l'archivio" end
    if not seek_to_data(f, e) then f:close() return nil, "intestazione locale non valida: " .. e.name end
    local data = e.size > 0 and f:read(e.size) or ""
    f:close()
    if not data or #data ~= e.size or M.crc32(data) ~= e.crc then return nil, "dati danneggiati: " .. e.name end
    return data
end

return M
