--[[--
Impostazioni di Tascabile con valori predefiniti e validazione.
]]

local Store = require("tascabile/storage/store")

local Settings = {}
Settings.__index = Settings

Settings.DEFAULTS = {
    theme = "paper",              -- paper | sepia | bianco | contrast | dark
    style = "libreria",           -- forma dell'interfaccia: libreria (A) | scaffale (B) | indice (C)
    color_mode = "auto",          -- auto (colori se lo schermo li ha) | gray (sempre bianco e nero)
    library_view = "grid",        -- grid | list
    library_columns = 3,          -- 2 | 3
    library_sort = "last_read",   -- title | last_read | updated | added | unread | source
    library_filter = "all",
    chapter_order = "desc",       -- asc | desc
    download_dir = nil,           -- nil = <home>/Tascabile (calcolato all'avvio)
    online_cache_mb = 300,        -- capitoli letti online conservati temporaneamente
    max_chapter_mb = 250,         -- limite di sicurezza per un singolo capitolo
    max_image_mb = 30,            -- limite di sicurezza per una singola immagine
    min_free_mb = 200,            -- spazio libero da lasciare sul dispositivo
    manga_rtl = true,             -- manga da destra verso sinistra
    full_refresh_every = 6,       -- refresh completo ogni N cambi di pagina della UI
    return_after_reading = true,  -- riapre Tascabile quando si chiude un capitolo
    show_adult = false,           -- mostra i titoli segnalati come 18+ dalle fonti
    keep_read_downloads = true,   -- conserva i CBZ dopo la lettura
    spreads = "split",            -- doppie pagine: split (dividi in due) | keep (lascia intere)
    chapter_end = "ask",          -- fine capitolo: ask (scelta di Tascabile) | koreader (azione di KOReader)
    reader_footer = "hide",       -- barra di stato nei capitoli di Tascabile: hide | show (com'è in KOReader)
    gateway_url = nil,            -- Network Gateway personale: https://host[:porta] (inserito dall'utente)
    gateway_token = nil,          -- token Bearer (64 caratteri esadecimali): mai nel codice né nei log
    update_check = true,          -- controllo automatico su GitHub Releases (una volta al giorno)
    update_last_check = 0,        -- ora dell'ultimo controllo (os.time)
    sources = { mangaworld = true, weebcentral = true, readcomicsonline = true, batcave = true },
}

local VALID = {
    theme = { paper = true, sepia = true, bianco = true, contrast = true, dark = true },
    style = { libreria = true, scaffale = true, indice = true },
    color_mode = { auto = true, gray = true },
    library_view = { grid = true, list = true },
    library_columns = { [2] = true, [3] = true, [4] = true },
    library_sort = { title = true, last_read = true, updated = true, added = true, unread = true, source = true },
    chapter_order = { asc = true, desc = true },
    spreads = { split = true, keep = true },
    chapter_end = { ask = true, koreader = true },
    reader_footer = { hide = true, show = true },
    update_check = { [true] = true, [false] = true },
}

function Settings.open(path)
    local self = setmetatable({}, Settings)
    self.store = Store.open({
        path = path,
        schema = 1,
        defaults = function() return {} end,
    })
    return self
end

function Settings:get(key)
    local v = self.store.data[key]
    if v == nil then
        local d = Settings.DEFAULTS[key]
        if type(d) == "table" then
            d = require("tascabile/util/serialize").copy(d)
            self.store.data[key] = d
        end
        return d
    end
    if VALID[key] and not VALID[key][v] then return Settings.DEFAULTS[key] end
    return v
end

function Settings:set(key, value)
    if VALID[key] and not VALID[key][value] then
        return nil, "valore non valido per " .. key
    end
    if key == "gateway_url" and value ~= nil then
        local parsed, why = require("tascabile/network/gateway").parse_origin(value)
        if not parsed then return nil, why end
        value = parsed.origin
    elseif key == "gateway_token" and value ~= nil then
        value = tostring(value):gsub("%s", ""):lower()
        if not require("tascabile/network/gateway").valid_token(value) then
            return nil, "Il token deve avere 64 caratteri esadecimali"
        end
    end
    self.store.data[key] = value
    self.store:mark_dirty()
    return true
end

--- Rimuove indirizzo e token del Network Gateway, anche dalla copia di sicurezza
-- giornaliera (`settings.lua.bak`), che altrimenti conserverebbe il token di ieri.
function Settings:clear_gateway()
    self.store.data.gateway_url = nil
    self.store.data.gateway_token = nil
    self.store:mark_dirty()
    local ok, err = self.store:save()
    if ok then
        local fs = require("tascabile/util/fs")
        local bak = self.store.path .. ".bak"
        if fs.is_file(bak) then fs.copy(self.store.path, bak) end
    end
    return ok, err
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
