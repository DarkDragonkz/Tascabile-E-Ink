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

Context.VERSION = "0.1.0"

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
        self.sources[id] = Registry.instance(id, self.http)
    end
    return self.sources[id]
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
