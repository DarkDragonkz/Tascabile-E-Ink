--[[--
Copertine già pronte (B2): i pixel di una copertina decodificata e ridotta alla misura
dello schermo, su disco. Riaprire Esplora o una serie le rilegge invece di decodificare
di nuovo il file del sito (sul PC, copertine vere: 24 ms l'una contro 0,03).

- Solo per i file di `<dati>/covers`; stanno in `<dati>/thumbs`, un file per copertina e
  misura: `<nome della copertina>-<misura>.raw`.
- Prima riga: formato, tipo di pixel, larghezza, altezza, byte, somma di controllo.
  Seconda: chiave (percorso, data e dimensione della copertina, misura, colori). Se
  qualcosa non torna il file non vale e la copertina si decodifica come sempre.
- Si scrivono dopo, una alla volta, quando la schermata è già comparsa; perderle non
  costa niente. Niente attesa del disco (fsync): la somma riconosce un file rovinato.
- Entro `MAX_MB`: oltre si tolgono le più vecchie, e quelle di copertine cancellate
  (`Context:trim_covers`).
]]

local fs = require("tascabile/util/fs")
local hash = require("tascabile/util/hash")

local Thumbs = {}

Thumbs.MAX_MB = 30
-- pixels waiting to be written: a colour cover is about 150 KB
Thumbs.MAX_PENDING = 40
local MAGIC = "TSCB1"
local MAX_SIDE = 4096

local pending, scheduled = {}, false

local function place(path, w, h, mode)
    local data, name = path:match("^(.*)/covers/([^/]+)$")
    if not data then return nil end
    local dir = data .. "/thumbs"
    return dir .. "/" .. (name:match("^([^%.]+)") or name) .. "-" .. hash.key(w .. "x" .. h .. mode):sub(1, 16) .. ".raw", dir
end

local function key_of(path, stamp, w, h, mode)
    return (table.concat({ path, tostring(stamp), tostring(fs.size(path)), w, h, mode }, "|"):gsub("[\r\n]", " "))
end

-- Sum of the 32-bit words (exact in a double up to 8 million of them).
local function checksum(ffi, data, len)
    local words, sum = ffi.cast("const uint32_t *", data), 0
    local n = math.floor(len / 4)
    for i = 0, n - 1 do sum = sum + words[i] end
    local bytes = ffi.cast("const uint8_t *", data)
    for i = n * 4, len - 1 do sum = sum + bytes[i] end
    return string.format("%.0f", sum)
end

--- La copertina pronta, o nil. Il Blitbuffer è di chi lo chiede.
function Thumbs.load(path, stamp, w, h, mode)
    local file = place(path, w, h, mode)
    if not file then return nil end
    local fh = io.open(file, "rb")
    if not fh then return nil end
    local head, key, data = fh:read("*l"), fh:read("*l"), nil
    if head and key == key_of(path, stamp, w, h, mode) then data = fh:read("*a") end
    fh:close()
    if not data then return nil end
    local kind, bw, bh, len, sum = head:match("^" .. MAGIC .. " (%d+) (%d+) (%d+) (%d+) (%d+)$")
    kind, bw, bh, len = tonumber(kind), tonumber(bw), tonumber(bh), tonumber(len)
    if not len or #data ~= len or bw < 1 or bh < 1 or bw > MAX_SIDE or bh > MAX_SIDE then return nil end
    local ffi = require("ffi")
    if checksum(ffi, data, len) ~= sum then return nil end
    local ok, bb = pcall(require("ffi/blitbuffer").new, bw, bh, kind)
    if not ok or not bb then return nil end
    if tonumber(bb.stride) * bh ~= len then bb:free() return nil end
    ffi.copy(bb.data, data, len)
    return bb
end

local function write(job)
    if not fs.is_file(job.path) then return end
    fs.mkdirp(job.dir)
    local part = job.file .. ".part"
    local fh = io.open(part, "wb")
    if not fh then return end
    local ok = fh:write(job.head, "\n", job.key, "\n", job.data)
    ok = fh:close() and ok
    if not (ok and os.rename(part, job.file)) then os.remove(part) end
end

local function pump()
    scheduled = false
    local job = table.remove(pending, 1)
    if not job then return end
    pcall(write, job)
    if pending[1] then
        scheduled = true
        require("ui/uimanager"):scheduleIn(0.2, pump)
    end
end

--- Tiene pronta `bb` (copiata subito: chi la mostra può liberarla quando vuole).
function Thumbs.keep(path, stamp, w, h, mode, bb)
    local file, dir = place(path, w, h, mode)
    if not file or #pending >= Thumbs.MAX_PENDING then return end
    local bw, bh, stride = bb:getWidth(), bb:getHeight(), tonumber(bb.stride)
    -- only plain buffers: not rotated, not inverted
    if not stride or bb:getRotation() ~= 0 or bb:getInverse() ~= 0 then return end
    local ffi = require("ffi")
    local len = stride * bh
    local data = ffi.string(bb.data, len)
    pending[#pending + 1] = {
        path = path, file = file, dir = dir, data = data, key = key_of(path, stamp, w, h, mode),
        head = table.concat({ MAGIC, bb:getType(), bw, bh, len, checksum(ffi, data, len) }, " "),
    }
    if not scheduled then
        scheduled = true
        require("ui/uimanager"):scheduleIn(1.5, pump)
    end
end

--- Toglie quelle di copertine che non ci sono più, poi le più vecchie oltre `max_mb`.
function Thumbs.trim(data_dir, max_mb)
    local dir = data_dir .. "/thumbs"
    if not fs.is_dir(dir) then return 0 end
    local covers = {}
    for _, name in ipairs(fs.list(data_dir .. "/covers")) do covers[name:match("^([^%.]+)") or name] = true end
    local files, total, removed = {}, 0, 0
    for _, name in ipairs(fs.list(dir)) do
        local p = dir .. "/" .. name
        if not name:match("%.raw$") or not covers[name:match("^(.*)%-[^%-]*$")] then
            os.remove(p)
            removed = removed + 1
        else
            local size = fs.size(p) or 0
            total = total + size
            files[#files + 1] = { path = p, size = size, mtime = fs.mtime(p) or 0 }
        end
    end
    local limit = (max_mb or Thumbs.MAX_MB) * 1024 * 1024
    table.sort(files, function(a, b) return a.mtime < b.mtime end)
    for _, f in ipairs(files) do
        if total <= limit then break end
        os.remove(f.path)
        total, removed = total - f.size, removed + 1
    end
    return removed
end

return Thumbs
