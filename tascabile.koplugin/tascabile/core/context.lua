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

Context.VERSION = "0.51.0"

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

--- Percorso assoluto di una cartella. Sul Kindle la cartella impostazioni di KOReader è
-- relativa («./settings»): LibriMela usa solo copertine con un percorso assoluto dentro la
-- cartella del fornitore, e con un percorso relativo nella Home e nella Libreria le
-- copertine di Tascabile non si vedevano (0.44.1). `cwd` solo per i test.
function Context.absolute(dir, cwd)
    if type(dir) ~= "string" or dir:sub(1, 1) == "/" then return dir end
    if not cwd then
        local ok, util = pcall(require, "ffi/util")
        if ok and type(util) == "table" and type(util.realpath) == "function" then
            local okr, r = pcall(util.realpath, dir)
            if okr and type(r) == "string" and r:sub(1, 1) == "/" then return r end
        end
        cwd = fs.lfs and fs.lfs.currentdir and fs.lfs.currentdir() or os.getenv("PWD")
    end
    if type(cwd) ~= "string" or cwd:sub(1, 1) ~= "/" then return dir end
    local rel = dir:gsub("^%./+", "")
    if rel == "." or rel == "" then return (cwd:gsub("/+$", "")) end
    return cwd:gsub("/+$", "") .. "/" .. rel
end

--- @param opts { data_dir, download_dir, transport, clock, sleep } (facoltativi, usati dai test)
function Context.new(opts)
    opts = opts or {}
    local self = setmetatable({}, Context)
    -- the file KOReader is opening while the context is born (main.lua), or nil
    self.opening_file = opts.opening_file
    local data_dir = opts.data_dir
    if not data_dir then
        local DataStorage = require("datastorage")
        data_dir = DataStorage:getSettingsDir() .. "/tascabile"
    end
    fs.mkdirp(data_dir)
    data_dir = Context.absolute(data_dir)
    self.data_dir = data_dir
    fs.mkdirp(data_dir .. "/covers")
    fs.mkdirp(data_dir .. "/cache")
    self.settings = Settings.open(data_dir .. "/settings.lua")
    self.library = Library.open(data_dir .. "/library")
    -- 0.39.3: works linked before 0.39.2 with MangaDot as primary pass to a source that is there
    -- (not on a library written by a newer version: its index would not be saved, 0.39.4)
    if not self.library.store.read_only then
        local ok, err = pcall(self.library.settle_gone_works, self.library)
        if not ok then
            local has_logger, logger = pcall(require, "logger")
            if has_logger and logger and logger.warn then logger.warn("Tascabile: opere con MangaDot non sistemate:", tostring(err)) end
        end
    end
    self.http = Registry.http_client({
        transport = opts.transport, clock = opts.clock, sleep = opts.sleep,
        rate_limit_dir = data_dir .. "/cache",
    })
    self.sources = {}
    self:reload_gateway()
    self.download_override = opts.download_dir
    self.covers = require("tascabile/network/covers").new(self)
    self.queue = require("tascabile/downloads/queue").new(self, { schedule = opts.schedule })
    -- AniList: account and queue in their own files, outside the library and its backups
    self.tracker = require("tascabile/core/tracker").new({
        library = self.library, http = self.http, dir = data_dir,
        online = opts.online, client = opts.anilist_client, soon = opts.soon,
    })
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

--- Mappa «file della cache online → serie e capitolo» (0.37.3), aperta alla prima
-- richiesta. Fuori da `cache/`: deve restare anche quando la cache si svuota.
function Context:online_names()
    if not self._online_names then
        self._online_names = require("tascabile/storage/online_names").open(
            self.data_dir .. "/online_names.lua", { clock = self.clock })
    end
    return self._online_names
end

--- La fonte è stata tolta da Tascabile? { name } oppure nil.
function Context:gone(id)
    return Registry.gone(id)
end

--- Istanza (memorizzata) di una fonte.
function Context:source(id)
    if not self.sources[id] then
        self.sources[id] = Registry.instance(id, self.http, self.gateway)
    end
    return self.sources[id]
end

--- Fonte del Network Gateway a cui appartiene l'host di `image_url` (copertine e
-- tavole di BatCave, Read Comics Online…), che le scarichi dal gateway o no.
function Context:gateway_image_owner(image_url)
    if not self.gateway or type(image_url) ~= "string" then return nil end
    local host = image_url:match("^https://([^/:?#]+)")
    if not host then return nil end
    host = host:lower()
    for _, def in ipairs(Registry.definitions()) do
        if def.gateway_id then
            for _, h in ipairs(def.image_hosts or {}) do
                if h == host then return self:source(def.id) end
            end
        end
    end
    return nil
end

--- Ricorda lo stato di /v1/status (rotta immagini per fonte) nel client del gateway
-- e nelle impostazioni, per i prossimi avvii.
-- `from`: the gateway the status was read from. A check that started before the
-- address or token changed describes another configuration and is ignored (§9).
function Context:remember_gateway_status(status, now, from)
    if not self.gateway or type(status) ~= "table" then return false end
    if from ~= nil and from ~= self.gateway then return false end
    local map = self.gateway:set_images(status.sources, now or os.time())
    self.settings:set("gateway_images", { origin = self.gateway.origin, checked = self.gateway.images_checked, sources = map })
    self.settings:save()
    return true
end

--- Importazione una tantum di indirizzo e token del Network Gateway da un file
-- preparato sul PC: `koreader/settings/tascabile/gateway.txt`, con le righe
-- `indirizzo = https://…` e `token = …` (accettati anche `url` / `address`).
-- Rimuove il file prima di applicare le impostazioni perché contiene il token in chiaro.
-- Restituisce un messaggio per l'utente, oppure nil se il file non c'è.
-- `settings_root`: il nome della pagina delle impostazioni in uso («Impostazioni
-- Tascabile» dentro LibriMela, predefinito; «Altro» da solo).
function Context:import_gateway_file(settings_root)
    local path = self.data_dir .. "/gateway.txt"
    if not fs.is_file(path) then return nil end
    local text = fs.read(path)
    if not fs.remove(path) then
        return "Impossibile eliminare gateway.txt. Il file contiene il token in chiaro. Nessuna impostazione importata."
    end
    if not text then return "Impossibile leggere gateway.txt. Il file è stato eliminato." end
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
    local ok, warning = self.settings:save_gateway(address, token)
    if not ok then return warning .. ". File eliminato, nessuna impostazione importata." end
    self:reload_gateway()
    local message = "Network Gateway importato da gateway.txt (il file è stato eliminato)."
    if warning then message = message .. "\n" .. warning end
    return message .. "\n\nProvalo in " .. (settings_root or "Impostazioni Tascabile")
        .. " › Network Gateway › Verifica il Network Gateway."
end

--- Importazione una tantum del token AniList da `anilist.txt` (stessa cartella di
-- gateway.txt): il file si elimina prima di salvare il token. Messaggio o nil.
function Context:import_anilist_file()
    local AniList = require("tascabile/network/anilist")
    local message = self.tracker.account:import_file(self.data_dir, AniList.valid_token)
    if message and self.tracker:logged_in() then self.tracker.data.pulled_at = nil end
    return message
end

--- anilist.txt copied while Tascabile was already open (inside LibriMela the window can
-- stay open for days): checked again on the AniList screens and after USB/resume.
-- Shows the message in `app` and reads the list at once. True if a file was found.
function Context:check_anilist_file(app)
    local ok, message = pcall(self.import_anilist_file, self)
    if not ok or not message then return false end
    if app and app.alert then app:alert(message, "AniList") end
    if self.tracker:logged_in() then pcall(self.tracker.pull, self.tracker, { force = true }) end
    if app and app.refresh then pcall(app.refresh, app) end
    return true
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
    if self.queue and self.queue.gateway_changed then self.queue:gateway_changed() end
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

--- Cache delle copertine entro il limite, senza toccare quelle delle serie in Libreria,
-- in «Continua a leggere» o con capitoli sul dispositivo (Download e LibriMela le
-- mostrano anche fuori dalla Libreria, e senza rete la copertina non tornerebbe).
-- Da chiamare in un momento tranquillo (avvio con ritardo, fine di un giro di
-- aggiornamenti), non a ogni copertina.
function Context:trim_covers(max_mb)
    local keep = {}
    for _, entry in pairs(self.library.data.series or {}) do
        local kind = Library.device_kind(entry)
        if entry.cover_url and (entry.in_library or entry.last_chapter or (kind and kind ~= "cached")) then
            keep[entry.cover_url] = true
        end
    end
    local removed = self.covers:trim(max_mb, keep)
    if self.data_dir then require("tascabile/ui/thumbs").trim(self.data_dir) end -- the ready-made ones follow
    return removed
end

function Context:save()
    self:_save_done()
    local ok1, e1 = self.library:save()
    local ok2, e2 = self.settings:save()
    local ok3, e3 = self.queue:save()
    -- the online-cache map learnt by describe (a loss costs only a reload of an archive)
    if self._online_names then
        local okN, eN = self._online_names:save_if_dirty()
        if not okN then require("tascabile/util/log").warn("mappa della cache online non salvata:", tostring(eN)) end
    end
    -- T-18: the AniList queue too, its result no longer dropped
    local ok4, e4 = true, nil
    if self.tracker then
        ok4, e4 = self.tracker.store:save()
        if not ok4 then require("tascabile/util/log").warn("AniList: coda non salvata:", tostring(e4)) end
    end
    if not ok1 then return nil, e1 end
    if not ok2 then return nil, e2 end
    if not ok3 then return nil, e3 end
    if not ok4 then return nil, e4 end
    return true, e1 or e2 or e3 or e4
end

-- KOReader still has a screen of its own to come back to. Without one it is closing: it
-- drops the timers, so nothing may be put off.
local function host_alive()
    for _, name in ipairs({ "apps/filemanager/filemanager", "apps/reader/readerui" }) do
        local host = package.loaded[name]
        local instance = type(host) == "table" and host.instance
        if instance and not instance.tearing_down then return true end
    end
    return false
end

--- Salva tra poco, dopo che la schermata nuova è comparsa: scrivere libreria e capitoli
-- (circa 200 KB, con l'attesa del disco) prima la faceva aspettare. Più richieste vicine
-- fanno un salvataggio solo. `seconds` 1 se omesso; `report(ok, err)` riceve l'esito.
-- Se KOReader sta chiudendo salva subito, tranne con `opening`: un capitolo si sta aprendo
-- (tra una schermata e l'altra KOReader non ne dichiara nessuna). `save_pending` (sospensione, FlushSettings,
-- ogni `save`) non aspetta il timer.
function Context:save_later(seconds, report, opening)
    self._save_wanted = true
    self._save_report = report or self._save_report
    if not (opening or host_alive()) then return self:save_pending() end
    local UIManager = require("ui/uimanager")
    if self._save_task then UIManager:unschedule(self._save_task) end
    self._save_task = function()
        self._save_task = nil
        self:save_pending()
    end
    UIManager:scheduleIn(seconds or 1, self._save_task)
    return true
end

function Context:_save_done()
    self._save_wanted, self._save_report = nil, nil
    if self._save_task then
        require("ui/uimanager"):unschedule(self._save_task)
        self._save_task = nil
    end
end

--- Il salvataggio rimandato, se c'è, adesso.
function Context:save_pending()
    if not self._save_wanted then return true end
    local report = self._save_report
    self._save_report = nil
    local ok, err = self:save()
    if report then
        report(ok, err)
    elseif err then
        require("tascabile/util/log").warn(ok and "salvataggio:" or "salvataggio non riuscito:", tostring(err))
    end
    return ok, err
end

return Context
