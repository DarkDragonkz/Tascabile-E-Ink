--[[--
Mappa persistente «file della cache online → serie e capitolo» (0.37.3).

I capitoli letti online si salvano nella cache con un nome a hash
(`downloads/queue.lua`). Quando la cache li cancella, il percorso non è più
registrato nella libreria, ma LibriMela li tiene nella sua Cronologia e chiede
`describe(path)` a ogni ridisegno: questa mappa risponde «di chi era».

È un dato che si può ricostruire o perdere senza danni: un file solo, scritto in
modo atomico ma senza fsync, con al massimo `MAX` voci (si tolgono le più vecchie).
Un file illeggibile non è un errore: la mappa riparte vuota.
]]

local fs = require("tascabile/util/fs")
local hash = require("tascabile/util/hash")
local serialize = require("tascabile/util/serialize")

local OnlineNames = {}
OnlineNames.__index = OnlineNames
OnlineNames.MAX = 500

--- Nome del file di un capitolo letto online, nella cache: un posto solo per la coda
-- (`downloads/queue.lua`) e per `describe` (`ui/librimela_library.lua`).
function OnlineNames.file_name(key, chapter)
    return hash.key(tostring(key) .. "\0" .. tostring(chapter)) .. ".cbz"
end

--- Il nome che avevano fino alla 0.8.0 (separatore "/"), per ritrovare le letture di allora.
function OnlineNames.old_file_name(key, chapter)
    return hash.key(tostring(key) .. "/" .. tostring(chapter)) .. ".cbz"
end

--- «0123456789abcdef.cbz» o «0123456789abcdef (2).cbz» → «0123456789abcdef»; nil per altri nomi.
function OnlineNames.id_of(name)
    name = tostring(name or ""):match("([^/]+)$") or ""
    return name:match("^(%x+)%.cbz$") or name:match("^(%x+) %(%d+%)%.cbz$")
end

--- @param opts { max = numero di voci (predefinito MAX), clock = function }
function OnlineNames.open(path, opts)
    opts = opts or {}
    local self = setmetatable({ path = path, max = opts.max or OnlineNames.MAX,
        clock = opts.clock or os.time, names = {} }, OnlineNames)
    local text = fs.is_file(path) and fs.read(path)
    local data = text and select(1, serialize.decode(text))
    if type(data) == "table" and type(data.names) == "table" then
        for id, v in pairs(data.names) do
            if type(id) == "string" and type(v) == "table" and type(v[1]) == "string" and v[2] ~= nil then
                self.names[id] = { v[1], tostring(v[2]), tonumber(v[3]) or 0,
                    type(v[4]) == "string" and v[4] or nil }
            end
        end
    end
    return self
end

function OnlineNames:count()
    local n = 0
    for _ in pairs(self.names) do n = n + 1 end
    return n
end

--- Serie, capitolo e nome del capitolo (se noto) del file `name` (anche un percorso), oppure nil.
function OnlineNames:find(name)
    local id = OnlineNames.id_of(name)
    local v = id and self.names[id]
    if not v then return nil end
    return v[1], v[2], v[4]
end

function OnlineNames:_trim()
    local list = {}
    for id, v in pairs(self.names) do list[#list + 1] = { id, v[3] } end
    if #list <= self.max then return end
    table.sort(list, function(a, b)
        if a[2] ~= b[2] then return a[2] < b[2] end
        return a[1] < b[1]
    end)
    for i = 1, #list - self.max do self.names[list[i][1]] = nil end
end

function OnlineNames:save()
    local ok, encoded = pcall(serialize.encode, { _schema = 1, names = self.names }, false)
    if not ok then return nil, tostring(encoded) end
    local dir = self.path:match("^(.*)/[^/]+$")
    if dir then fs.mkdirp(dir) end
    return fs.write_atomic(self.path, encoded, { sync = false })
end

--- Ricorda che il file `name` è il capitolo `chapter` della serie `key` (`label`: il nome
-- del capitolo da mostrare, così `describe` non carica l'archivio dei capitoli), e salva.
function OnlineNames:remember(name, key, chapter, at, label)
    local id = OnlineNames.id_of(name)
    if not id or type(key) ~= "string" or chapter == nil then return nil, "nome non valido" end
    self.names[id] = { key, tostring(chapter), tonumber(at) or self.clock(),
        type(label) == "string" and label ~= "" and label or nil }
    self:_trim()
    return self:save()
end

return OnlineNames
