--[[--
Impostazioni di Tascabile con valori predefiniti e validazione.
]]

local Store = require("tascabile/storage/store")

local Settings = {}
Settings.__index = Settings

Settings.DEFAULTS = {
    theme = "paper",              -- paper | sepia | contrast | dark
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
    sources = { mangaworld = true, weebcentral = true, readcomicsonline = true },
}

local VALID = {
    theme = { paper = true, sepia = true, contrast = true, dark = true },
    library_view = { grid = true, list = true },
    library_columns = { [2] = true, [3] = true },
    library_sort = { title = true, last_read = true, updated = true, added = true, unread = true, source = true },
    chapter_order = { asc = true, desc = true },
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
    self.store.data[key] = value
    self.store:mark_dirty()
    return true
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
