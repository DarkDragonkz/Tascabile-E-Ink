--[[--
Mappa persistente «file della cache online → serie e capitolo» (0.37.3).

I capitoli letti online si salvano nella cache con un nome a hash
(`downloads/queue.lua`). Quando la cache li cancella, il percorso non è più
registrato nella libreria, ma LibriMela chiede `describe(path)` anche per quei file
(statistiche, `Data.scanHistory`): questa mappa risponde «di chi era».

Ogni voce: chiave della serie, id del capitolo, data (`at`) e, se noto, il nome del
capitolo da mostrare, così `describe` non apre l'archivio dei capitoli (0.37.5). La
coda scrive la voce quando scarica il capitolo; `describe` ricorda il nome delle voci
vecchie che non lo avevano (`learn`, salvato poco dopo o con `Context:save`).

È un dato che si può ricostruire o perdere senza danni: un file solo, scritto in
modo atomico ma senza fsync, con al massimo `MAX` voci. Si tolgono le più vecchie per
data di download (o di quando `describe` ha imparato il nome): rileggere un capitolo
ancora in cache non la aggiorna. Un file illeggibile non è un errore: la mappa riparte
vuota; una voce non valida si scarta da sola.
]]

local fs = require("tascabile/util/fs")
local hash = require("tascabile/util/hash")
local serialize = require("tascabile/util/serialize")

local OnlineNames = {}
OnlineNames.__index = OnlineNames
OnlineNames.MAX = 500
OnlineNames.SAVE_DELAY = 5

--- Codice di un capitolo (serie, capitolo): il nome dei file online e dei file di
-- avanzamento della coda. Un posto solo per la formula.
function OnlineNames.chapter_code(key, chapter)
    return hash.key(tostring(key) .. "\0" .. tostring(chapter))
end

--- Nome del file di un capitolo letto online, nella cache: un posto solo per la coda
-- (`downloads/queue.lua`) e per `describe` (`ui/librimela_library.lua`).
function OnlineNames.file_name(key, chapter)
    return OnlineNames.chapter_code(key, chapter) .. ".cbz"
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

local function chapter_text(chapter)
    if type(chapter) == "string" and chapter ~= "" then return chapter end
    if type(chapter) == "number" then return tostring(chapter) end
    return nil
end

local function label_text(label)
    return type(label) == "string" and label ~= "" and label or nil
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
            -- every entry checked on its own: a bad one is dropped, the others stay
            local chapter = type(v) == "table" and chapter_text(v[2])
            if type(id) == "string" and id:match("^%x+$") and chapter and type(v[1]) == "string" and v[1] ~= "" then
                self.names[id] = { v[1], chapter, tonumber(v[3]) or 0, label_text(v[4]) }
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
    local saved, err = fs.write_atomic(self.path, encoded, { sync = false })
    if saved then self.dirty = nil end
    return saved, err
end

--- Salva solo se qualcosa è cambiato da `learn` (Context:save, salvataggio rimandato).
function OnlineNames:save_if_dirty()
    if not self.dirty then return true end
    return self:save()
end

-- Sets an entry in memory. true when it is in the map; false, "invalid" for a bad entry;
-- false, "older" when the map is full of newer entries (it would go out at once).
function OnlineNames:_set(name, key, chapter, at, label)
    local id = OnlineNames.id_of(name)
    chapter = chapter_text(chapter)
    if not id or type(key) ~= "string" or key == "" or not chapter then return false, "invalid" end
    local before = self.names[id]
    -- 0.38.3: a date in the future (a wrong Kindle clock) counts as now, so the entry
    -- does not stay on top of the map for ever
    local now = self.clock()
    at = tonumber(at)
    if not at or at > now then at = now end
    self.names[id] = { key, chapter, at, label_text(label) }
    self:_trim()
    if not self.names[id] then
        self.names[id] = before -- what was there stays as it was
        if before then self:_trim() end
        return false, "older"
    end
    return true
end

--- Ricorda che il file `name` è il capitolo `chapter` della serie `key` (`label`: il nome
-- del capitolo da mostrare, così `describe` non carica l'archivio dei capitoli), e salva.
function OnlineNames:remember(name, key, chapter, at, label)
    local ok, why = self:_set(name, key, chapter, at, label)
    if not ok then
        -- older than the 500 kept: nothing to write, and not an error for the queue
        if why == "older" then return true end
        return nil, "nome non valido"
    end
    return self:save()
end

--- Come `remember`, ma senza scrivere subito: lo usa `describe`, che LibriMela chiama per
-- tutta la cronologia. Il file si scrive una volta, poco dopo (o con `Context:save`).
function OnlineNames:learn(name, key, chapter, at, label)
    if not self:_set(name, key, chapter, at, label) then return false end
    self.dirty = true
    if not self.save_scheduled then
        local ok, UIManager = pcall(require, "ui/uimanager")
        if ok and type(UIManager) == "table" and UIManager.scheduleIn then
            self.save_scheduled = true
            UIManager:scheduleIn(OnlineNames.SAVE_DELAY, function()
                self.save_scheduled = nil
                local saved, err = self:save_if_dirty()
                if not saved then require("tascabile/util/log").warn("mappa della cache online non salvata:", tostring(err)) end
            end)
        end
    end
    return true
end

return OnlineNames
