--[[--
Contesto dell'applicazione: percorsi, impostazioni, libreria, fonti, rete,
copertine e download. Creato una volta sola e condiviso da UI e lettore.

Percorsi:
- dati:      <cartella impostazioni KOReader>/tascabile/   (libreria, impostazioni, cache)
- download:  impostazione `download_dir`, predefinita:
             Kindle → /mnt/us/Tascabile (fuori da /documents, così l'indicizzatore
             del Kindle non tocca i CBZ); altri dispositivi → <home>/Tascabile
]]

local Library = require("tascabile/storage/library")
local Registry = require("tascabile/sources/registry")
local Settings = require("tascabile/storage/settings")
local fs = require("tascabile/util/fs")

local Context = {}
Context.__index = Context

Context.VERSION = "0.7.0"

local function default_download_dir()
    local ok_dev, Device = pcall(require, "device")
    if ok_dev and Device and Device.isKindle and Device:isKindle() then
        return "/mnt/us/Tascabile"
    end
    local home
    if G_reader_settings and G_reader_settings.readSetting then
        home = G_reader_settings:readSetting("home_dir")
    end
    if not home and ok_dev and Device then home = Device.home_dir end
    if not home then
        local ok_ds, DataStorage = pcall(require, "datastorage")
        home = ok_ds and DataStorage:getDataDir() or "."
    end
    return home:gsub("/+$", "") .. "/Tascabile"
end

--- @param opts { data_dir, download_dir, transport } (tutti facoltativi; usati dai test)
function Context.new(opts)
    opts = opts or {}
    local self = setmetatable({}, Context)
    local data_dir = opts.data_dir
    if not data_dir then
        local DataStorage = require("datastorage")
        data_dir = DataStorage:getSettingsDir() .. "/tascabile"
    end
    self.data_dir = data_dir
    fs.mkdirp(data_dir)
    fs.mkdirp(data_dir .. "/covers")
    fs.mkdirp(data_dir .. "/cache")
    self.settings = Settings.open(data_dir .. "/settings.lua")
    self.library = Library.open(data_dir .. "/library")
    self.http = Registry.http_client({ transport = opts.transport })
    self.sources = {}
    self:reload_gateway()
    self.download_override = opts.download_dir
    self.covers = require("tascabile/network/covers").new(self)
    self.queue = require("tascabile/downloads/queue").new(self, { schedule = opts.schedule })
    return self
end

function Context:download_dir()
    return self.download_override or self.settings:get("download_dir") or default_download_dir()
end

function Context:work_dir()
    return self.data_dir .. "/cache/lavoro"
end

function Context:online_dir()
    return self.data_dir .. "/cache/online"
end

--- Istanza (memorizzata) di una fonte.
function Context:source(id)
    if not self.sources[id] then
        self.sources[id] = Registry.instance(id, self.http, self.gateway)
    end
    return self.sources[id]
end

--- Fonte che scarica dal Network Gateway le immagini dell'host di `image_url`
-- (es. le copertine di BatCave), oppure nil: allora l'immagine si scarica direttamente.
function Context:image_source(image_url)
    if not self.gateway or type(image_url) ~= "string" then return nil end
    local host = image_url:match("^https://([^/:?#]+)")
    if not host then return nil end
    host = host:lower()
    for _, def in ipairs(Registry.definitions()) do
        if def.gateway_id and def.gateway_images then
            for _, h in ipairs(def.image_hosts or {}) do
                if h == host then return self:source(def.id) end
            end
        end
    end
    return nil
end

--- Importazione una tantum di indirizzo e token del Network Gateway da un file
-- preparato sul PC: `koreader/settings/tascabile/gateway.txt`, con le righe
-- `indirizzo = https://…` e `token = …` (accettati anche `url` / `address`).
-- Il file viene **sempre eliminato** dopo la lettura, riuscita o no, perché contiene
-- il token in chiaro. Restituisce un messaggio per l'utente, oppure nil se il file
-- non c'è. Il messaggio non contiene mai il token.
function Context:import_gateway_file()
    local path = self.data_dir .. "/gateway.txt"
    if not fs.is_file(path) then return nil end
    local text = fs.read(path) or ""
    os.remove(path)
    local values = {}
    for line in (text:gsub("^\239\187\191", "") .. "\n"):gmatch("([^\r\n]*)\r?\n") do
        local key, value = line:match("^%s*([%a_]+)%s*[=:]%s*(.-)%s*$")
        if key and not line:match("^%s*#") then values[key:lower()] = value end
    end
    local address = values.indirizzo or values.url or values.address
    local token = values.token
    if not address or address == "" or not token or token == "" then
        return "Il file gateway.txt non conteneva indirizzo e token: non è stato importato ed è stato eliminato."
    end
    local ok, err = self.settings:set("gateway_url", address)
    if not ok then return "Indirizzo del Network Gateway non valido (" .. tostring(err) .. "): file eliminato, nulla importato." end
    ok = self.settings:set("gateway_token", token)
    if not ok then
        self.settings:clear_gateway()
        return "Token del Network Gateway non valido (servono 64 caratteri esadecimali): file eliminato, nulla importato."
    end
    self.settings:save()
    self:reload_gateway()
    return "Network Gateway importato da gateway.txt (il file è stato eliminato).\n\nProva in Altro → Network Gateway → Verifica connessione."
end

--- (Ri)crea il client del Network Gateway dalle impostazioni e lo collega alle fonti.
function Context:reload_gateway()
    self.gateway = require("tascabile/network/gateway").from_settings(self.settings, self.http)
    -- update the source objects already handed out: screens keep references to them,
    -- and a fresh instance would leave those screens on the direct network (seen in
    -- the emulator on 30/11/2026: BatCave lists went direct right after the import)
    for _, source in pairs(self.sources) do
        source.gateway = source.gateway_id and self.gateway or nil
    end
end

--- Fonti abilitate nelle impostazioni, nell'ordine del registro.
function Context:enabled_sources()
    local list = {}
    for _, def in ipairs(Registry.definitions()) do
        if self.settings:source_enabled(def.id) then list[#list + 1] = self:source(def.id) end
    end
    return list
end

function Context:all_sources()
    local list = {}
    for _, def in ipairs(Registry.definitions()) do list[#list + 1] = self:source(def.id) end
    return list
end

function Context:save()
    local ok1, e1 = self.library:save()
    local ok2, e2 = self.settings:save()
    if not ok1 then return nil, e1 end
    if not ok2 then return nil, e2 end
    return true
end

return Context
