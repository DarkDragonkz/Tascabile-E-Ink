--[[--
Impostazioni di Tascabile con valori predefiniti e validazione.
]]

local Store = require("tascabile/storage/store")
local fs = require("tascabile/util/fs")
local serialize = require("tascabile/util/serialize")

local Settings = {}
Settings.__index = Settings

Settings.DEFAULTS = {
    -- theme e style: dalla 0.40.0 non si usano più (sempre Mela); i valori salvati
    -- restano nel file così com'erano, anche per chi torna a una versione precedente
    theme = "mela",               -- mela | paper | bianco | contrast | dark
    style = "libreria",           -- libreria («Mela») | scaffale | indice
    color_mode = "auto",          -- auto (colori se lo schermo li ha) | gray (sempre bianco e nero)
    library_view = "grid",        -- grid | list (Libreria di Tascabile, tolta nella 0.40.0)
    library_columns = 3,          -- 2 | 3 | 4: colonne delle griglie dei cataloghi (Altro › Aspetto)
    library_sort = "last_read",   -- title | last_read | updated | added | unread | source
    library_filter = "all",
    explore_source = nil,         -- la fonte scelta in Esplora (0.44.0); nil = la prima attiva
    chapter_order = "desc",       -- asc | desc
    download_dir = nil,           -- nil = <home>/Tascabile (calcolato all'avvio)
    online_cache_mb = 300,        -- capitoli letti online conservati temporaneamente
    prepare_next = true,          -- mentre si legge, scarica da solo il capitolo successivo nella cache (T-8)
    max_chapter_mb = 250,         -- limite di sicurezza per un singolo capitolo
    max_image_mb = 30,            -- limite di sicurezza per una singola immagine
    min_free_mb = 200,            -- spazio libero da lasciare sul dispositivo
    manga_rtl = true,             -- manga da destra verso sinistra
    full_refresh_every = 6,       -- refresh completo ogni N cambi di pagina della UI
    return_after_reading = true,  -- riapre Tascabile quando si chiude un capitolo
    keep_read_downloads = true,   -- conserva i CBZ dopo la lettura
    spreads = "split",            -- doppie pagine: split (dividi in due) | keep (lascia intere)
    chapter_end = "ask",          -- fine capitolo: ask (scelta di Tascabile) | koreader (azione di KOReader)
    reader_footer = "hide",       -- barra di stato nei capitoli di Tascabile: hide | show (com'è in KOReader)
    gateway_url = nil,            -- Network Gateway personale: https://host[:porta] (inserito dall'utente)
    gateway_token = nil,          -- token Bearer (64 caratteri esadecimali): mai nel codice né nei log
    update_check = true,          -- controllo automatico su GitHub Releases (una volta al giorno)
    update_last_check = 0,        -- ora dell'ultimo controllo (os.time)
    sources = { mangaworld = true, atsu = true, weebcentral = true, readcomicsonline = true, batcave = true },
}

local VALID = {
    theme = { mela = true, paper = true, bianco = true, contrast = true, dark = true },
    style = { libreria = true, scaffale = true, indice = true },
    color_mode = { auto = true, gray = true },
    library_view = { grid = true, list = true },
    library_columns = { [2] = true, [3] = true, [4] = true },
    library_sort = { title = true, last_read = true, updated = true, added = true, unread = true, source = true },
    chapter_order = { asc = true, desc = true },
    spreads = { split = true, keep = true },
    chapter_end = { ask = true, koreader = true },
    reader_footer = { hide = true, show = true },
    prepare_next = { [true] = true, [false] = true },
    update_check = { [true] = true, [false] = true },
}

function Settings.open(path)
    local self = setmetatable({}, Settings)
    self.store = Store.open({
        path = path,
        schema = 1,
        defaults = function() return {} end,
    })
    Settings._mela_once(self.store)
    Settings._no_adult(self.store)
    return self
end

--- 0.36.2: the 18+ option is gone (the user's decision): no source shows adult titles.
-- The old keys go away, so a switch left on is off; an older Tascabile reads them as
-- missing, that is off too.
function Settings._no_adult(store)
    local d = store.data
    if d.show_adult == nil and d.adult_sources == nil then return end
    d.show_adult, d.adult_sources = nil, nil
    store:mark_dirty()
end

--- v0.12.0: style A takes LibriMela's look. Once, whoever still has style A with the
-- old default theme (Paper) moves to the Mela palette; other choices stay as they are.
-- A flag instead of a schema step: an older Tascabile still opens these settings
-- (it ignores the flag and reads the unknown theme as its default).
function Settings._mela_once(store)
    local d = store.data
    if d.mela_v012 then return end
    if (d.style == nil or d.style == "libreria") and (d.theme == nil or d.theme == "paper") then
        d.theme = "mela"
    end
    d.mela_v012 = true
    store:mark_dirty()
end

function Settings:get(key)
    local v = self.store.data[key]
    if v == nil then
        local d = Settings.DEFAULTS[key]
        if type(d) == "table" then
            d = serialize.copy(d)
            self.store.data[key] = d
        end
        return d
    end
    if VALID[key] and not VALID[key][v] then return Settings.DEFAULTS[key] end
    return v
end

local function gateway_value(key, value)
    if key == "gateway_url" and value ~= nil then
        local parsed, why = require("tascabile/network/gateway").parse_origin(value)
        if not parsed then return nil, "Indirizzo del Network Gateway non valido (" .. why .. ")" end
        value = parsed.origin
    elseif key == "gateway_token" and value ~= nil then
        value = tostring(value):gsub("%s", ""):lower()
        if not require("tascabile/network/gateway").valid_token(value) then
            return nil, "Token del Network Gateway non valido (servono 64 caratteri esadecimali)"
        end
    end
    return value
end

function Settings:set(key, value)
    if VALID[key] and not VALID[key][value] then
        return nil, "valore non valido per " .. key
    end
    local normalized, err = gateway_value(key, value)
    if err then return nil, err end
    self.store.data[key] = normalized
    self.store:mark_dirty()
    return true
end

--- Convalida entrambi i valori e ripristina lo stato in memoria se il salvataggio fallisce.
function Settings:save_gateway(address, token)
    local origin, address_err = gateway_value("gateway_url", address)
    if address_err then return nil, address_err end
    local credential, token_err = gateway_value("gateway_token", token)
    if token_err then return nil, token_err end
    local store, data = self.store, self.store.data
    if store.read_only then return nil, "Impossibile salvare le impostazioni del Network Gateway: file di una versione più recente" end
    local old_address, old_token = data.gateway_url, data.gateway_token
    local old_day, old_dirty, old_pending = data._backup_day, store.dirty, store.backup_pending
    local backup = store.path .. ".bak"
    if (old_token and old_token ~= credential or not origin and not credential)
        and (fs.is_file(store.path) or fs.is_file(backup)) then
        -- Conserve a copy of the other preferences without retaining the retired token.
        local sanitized = serialize.copy(data)
        sanitized.gateway_url, sanitized.gateway_token = nil, nil
        sanitized._backup_day = os.date("%Y%m%d", store.clock())
        local success = fs.write_atomic(backup, serialize.encode(sanitized, false))
        if not success then return nil, "Impossibile ripulire il backup delle impostazioni del Network Gateway" end
        data._backup_day, store.backup_pending = sanitized._backup_day, false
    end
    data.gateway_url, data.gateway_token = origin, credential
    store:mark_dirty()
    local ok, warning = store:save()
    if not ok then
        data.gateway_url, data.gateway_token = old_address, old_token
        data._backup_day, store.dirty, store.backup_pending = old_day, old_dirty, old_pending
        return nil, "Impossibile salvare le impostazioni del Network Gateway"
    end
    -- A damaged copy set aside by Store:load can still hold the retired token in clear.
    local corrupt = store.path .. ".corrupt"
    if fs.is_file(corrupt) and (old_token and old_token ~= credential or not credential) then
        local text = fs.read(corrupt)
        -- the token being replaced, or (removing the gateway) any token at all, even an older one
        if text and (old_token and text:find(old_token, 1, true) or not credential and text:find("gateway_token", 1, true)) then
            os.remove(corrupt)
        end
    end
    return true, warning
end

--- Rimuove indirizzo e token del Network Gateway, anche dalla copia di sicurezza
-- giornaliera (`settings.lua.bak`), che altrimenti conserverebbe il token di ieri.
function Settings:clear_gateway()
    return self:save_gateway(nil, nil)
end

function Settings:source_enabled(id)
    local sources = self:get("sources")
    return sources[id] ~= false
end

function Settings:set_source_enabled(id, enabled)
    local sources = self:get("sources")
    sources[id] = enabled and true or false
    self.store:mark_dirty()
end

function Settings:save()
    return self.store:save()
end

return Settings
