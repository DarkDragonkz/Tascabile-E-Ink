--[[--
Libreria personale: serie, stati di lettura, preferiti, raccolte, capitoli
letti, progressi, cronologia e download.

File:
- `library.lua`            indice delle serie (piccolo, letto all'avvio)
- `chapters/<hash>.lua`    capitoli, letti, progressi e download di una serie
                           (caricato solo quando serve)

I progressi restano nella libreria anche quando un CBZ viene eliminato.
]]

local Store = require("tascabile/storage/store")
local fs = require("tascabile/util/fs")
local hash = require("tascabile/util/hash")
local model = require("tascabile/core/model")
local text = require("tascabile/util/text")
local Backup = require("tascabile/storage/backup")
local serialize = require("tascabile/util/serialize")

local Library = {}
Library.__index = Library

local HISTORY_MAX = 200

Library.STATUSES = { "reading", "plan", "completed", "dropped" }
Library.STATUS_LABELS = {
    reading = "In lettura", plan = "Da leggere", completed = "Completati", dropped = "Abbandonati",
}

local MIGRATIONS = {
    -- schema 1: initial layout (kept as an explicit step for future migrations)
    [1] = function(data)
        data.series = data.series or {}
        data.collections = data.collections or {}
        data.history = data.history or {}
        data.paths = data.paths or {}
    end,
}

function Library.open(dir, opts)
    opts = opts or {}
    local self = setmetatable({
        dir = dir,
        clock = opts.clock or os.time,
        chapter_stores = {},
    }, Library)
    fs.mkdirp(dir)
    fs.mkdirp(dir .. "/chapters")
    self.store = Store.open({
        path = dir .. "/library.lua",
        schema = 1,
        migrations = MIGRATIONS,
        clock = self.clock,
        defaults = function() return { _schema = 0 } end,
    })
    self.data = self.store.data
    return self
end

-- ---------------------------------------------------------------- serie --

function Library:get(key)
    return self.data.series[key]
end

local META_FIELDS = {
    "source", "id", "title", "alt_titles", "author", "artist", "description", "genres",
    "status", "lang", "kind", "cover_url", "url", "adult", "chapter_count",
}

--- Inserisce o aggiorna i metadati di una serie senza toccare i dati utente.
function Library:upsert(meta)
    local key = meta.key or model.series_key(meta.source, meta.id)
    local entry = self.data.series[key]
    if not entry then
        entry = { key = key, in_library = false, created_at = self.clock(), collections = {} }
        self.data.series[key] = entry
    end
    for _, f in ipairs(META_FIELDS) do
        if meta[f] ~= nil then entry[f] = meta[f] end
    end
    if meta.updated_at and (not entry.updated_at or meta.updated_at > entry.updated_at) then
        entry.updated_at = meta.updated_at
    end
    self.store:mark_dirty()
    return entry
end

function Library:add(key)
    local entry = self.data.series[key]
    if not entry then return nil, "serie sconosciuta" end
    if not entry.in_library then
        entry.in_library = true
        entry.added_at = self.clock()
        entry.reading_status = entry.reading_status or "plan"
        self.store:mark_dirty()
    end
    return entry
end

--- Toglie la serie dalla libreria. Progressi e capitoli letti restano salvati.
function Library:remove(key)
    local entry = self.data.series[key]
    if not entry then return end
    entry.in_library = false
    entry.favorite = false
    self.store:mark_dirty()
end

function Library:set_status(key, status)
    local entry = self.data.series[key]
    if not entry then return nil end
    if status ~= nil and not Library.STATUS_LABELS[status] then return nil, "stato non valido" end
    entry.reading_status = status
    if status and not entry.in_library then self:add(key) end
    self.store:mark_dirty()
    return entry
end

function Library:set_favorite(key, value)
    local entry = self.data.series[key]
    if not entry then return nil end
    entry.favorite = value and true or false
    if value and not entry.in_library then self:add(key) end
    self.store:mark_dirty()
    return entry
end

-- ------------------------------------------------------------- raccolte --

function Library:collections()
    return self.data.collections
end

function Library:create_collection(name)
    name = text.trim(name)
    if name == "" or #name > 60 then return nil, "nome non valido" end
    for _, existing in ipairs(self.data.collections) do
        if existing == name then return nil, "esiste già" end
    end
    table.insert(self.data.collections, name)
    self.store:mark_dirty()
    return true
end

function Library:delete_collection(name)
    for i, existing in ipairs(self.data.collections) do
        if existing == name then
            table.remove(self.data.collections, i)
            for _, entry in pairs(self.data.series) do
                if entry.collections then entry.collections[name] = nil end
            end
            self.store:mark_dirty()
            return true
        end
    end
end

function Library:set_in_collection(key, name, value)
    local entry = self.data.series[key]
    if not entry then return nil end
    entry.collections = entry.collections or {}
    entry.collections[name] = value and true or nil
    if value and not entry.in_library then self:add(key) end
    self.store:mark_dirty()
    return true
end

-- ------------------------------------------------------------- capitoli --

function Library:_chapter_path(key)
    return self.dir .. "/chapters/" .. hash.key(key) .. ".lua"
end

local function chapter_defaults(key)
    return { key = key, chapters = {}, read = {}, progress = {}, downloads = {} }
end

function Library:_open_chapter_store(key, preserve_files)
    return Store.open({
        path = self:_chapter_path(key),
        schema = 1,
        clock = self.clock,
        preserve_files = preserve_files,
        defaults = function() return chapter_defaults(key) end,
    })
end

--- Dati dei capitoli di una serie (caricati alla prima richiesta).
function Library:chapter_data(key)
    local store = self.chapter_stores[key]
    if not store then
        store = self:_open_chapter_store(key)
        self.chapter_stores[key] = store
    end
    return store.data, store
end

--- Aggiorna l'elenco dei capitoli (già normalizzato, in ordine crescente).
function Library:set_chapters(key, chapters)
    local data, store = self:chapter_data(key)
    local previous, previous_count = {}, 0
    for _, ch in ipairs(data.chapters) do
        previous[ch.id] = true
        previous_count = previous_count + 1
    end
    local new_count = 0
    for _, ch in ipairs(chapters) do
        if not previous[ch.id] then new_count = new_count + 1 end
    end
    data.chapters = chapters
    data.fetched_at = self.clock()
    store:mark_dirty()
    local entry = self.data.series[key]
    if entry then
        entry.chapter_count = #chapters
        local latest = 0
        for _, ch in ipairs(chapters) do
            if ch.date and ch.date > latest then latest = ch.date end
        end
        if latest > 0 then entry.updated_at = math.max(entry.updated_at or 0, latest) end
        if new_count > 0 and previous_count > 0 then entry.new_chapters = (entry.new_chapters or 0) + new_count end
        self:_refresh_counts(key)
    end
    return new_count
end

function Library:find_chapter(key, chapter_id)
    local data = self:chapter_data(key)
    for i, ch in ipairs(data.chapters) do
        if ch.id == chapter_id then return ch, i end
    end
    return nil
end

--- Capitolo successivo (o precedente con `step = -1`) nell'ordine di lettura.
function Library:adjacent_chapter(key, chapter_id, step)
    local data = self:chapter_data(key)
    local _, index = self:find_chapter(key, chapter_id)
    if not index then return nil end
    return data.chapters[index + (step or 1)]
end

function Library:_refresh_counts(key)
    local entry = self.data.series[key]
    if not entry then return end
    local data = self:chapter_data(key)
    local unread, downloaded = 0, 0
    for _, ch in ipairs(data.chapters) do
        if not data.read[ch.id] then unread = unread + 1 end
        local info = data.downloads[ch.id]
        local ref = info and info.path and self.data.paths[info.path]
        if ref and ref.key == key and ref.chapter == ch.id then downloaded = downloaded + 1 end
    end
    entry.unread_count = unread
    entry.downloaded_count = downloaded
    self.store:mark_dirty()
end

function Library:is_read(key, chapter_id)
    return self:chapter_data(key).read[chapter_id] == true
end

function Library:set_read(key, chapter_id, value)
    local data, store = self:chapter_data(key)
    data.read[chapter_id] = value and true or nil
    if not value then data.progress[chapter_id] = nil end
    store:mark_dirty()
    self:_refresh_counts(key)
end

--- Segna come letti (o non letti) tutti i capitoli fino a `upto_order` incluso.
function Library:set_read_upto(key, upto_order, value)
    local data, store = self:chapter_data(key)
    for _, ch in ipairs(data.chapters) do
        if not upto_order or ch.order <= upto_order then
            data.read[ch.id] = value and true or nil
        end
    end
    store:mark_dirty()
    self:_refresh_counts(key)
end

function Library:progress(key, chapter_id)
    return self:chapter_data(key).progress[chapter_id]
end

--- Registra l'avanzamento in un capitolo. A fine capitolo lo segna come letto.
function Library:set_progress(key, chapter_id, page, pages)
    local entry = self.data.series[key]
    if not entry then return nil, "serie sconosciuta" end
    local data, store = self:chapter_data(key)
    local now = self.clock()
    page, pages = tonumber(page) or 1, tonumber(pages)
    local percent = (pages and pages > 0) and math.min(1, page / pages) or 0
    data.progress[chapter_id] = { page = page, pages = pages, percent = percent, at = now }
    if pages and page >= pages then data.read[chapter_id] = true end
    store:mark_dirty()

    local chapter = self:find_chapter(key, chapter_id)
    entry.last_read_at = now
    entry.last_chapter = {
        id = chapter_id,
        label = chapter and chapter.label or entry.last_chapter and entry.last_chapter.label,
        page = page, pages = pages, percent = percent,
    }
    if entry.in_library and (entry.reading_status == nil or entry.reading_status == "plan") then
        entry.reading_status = "reading"
    end
    entry.new_chapters = nil

    local history = self.data.history
    if history[1] and history[1].key == key and history[1].chapter == chapter_id then
        history[1].at = now
    else
        table.insert(history, 1, { key = key, chapter = chapter_id, at = now })
        while #history > HISTORY_MAX do table.remove(history) end
    end
    self:_refresh_counts(key)
    return entry
end

-- ------------------------------------------------------------- download --

function Library:set_download(key, chapter_id, info)
    if not self.data.series[key] then return nil, "serie sconosciuta" end
    if info then
        local ref = self.data.paths[info.path]
        if ref and (ref.key ~= key or ref.chapter ~= chapter_id) then
            return nil, "il file è già associato a un altro capitolo"
        end
    end
    local data, store = self:chapter_data(key)
    local old = data.downloads[chapter_id]
    local old_ref = old and old.path and self.data.paths[old.path]
    if old_ref and old_ref.key == key and old_ref.chapter == chapter_id then
        self.data.paths[old.path] = nil
    end
    data.downloads[chapter_id] = info
    if info and info.path then
        self.data.paths[info.path] = { key = key, chapter = chapter_id }
    end
    store:mark_dirty()
    self.store:mark_dirty()
    self:_refresh_counts(key)
    return true
end

function Library:download(key, chapter_id)
    local info = self:chapter_data(key).downloads[chapter_id]
    local ref = info and info.path and self.data.paths[info.path]
    if ref and ref.key == key and ref.chapter == chapter_id and fs.is_file(info.path) then return info end
    return nil
end

--- Serie e capitolo che corrispondono a un file aperto nel lettore.
function Library:find_by_path(path)
    local ref = self.data.paths[path]
    if ref then return ref.key, ref.chapter end
    return nil
end

-- --------------------------------------------------------------- elenchi --

--- Serie con una lettura in corso, dalla più recente.
function Library:continue_reading(limit)
    local list = {}
    for _, entry in pairs(self.data.series) do
        if entry.last_read_at and entry.last_chapter and entry.reading_status ~= "dropped" then
            list[#list + 1] = entry
        end
    end
    table.sort(list, function(a, b) return a.last_read_at > b.last_read_at end)
    if limit then
        for i = #list, limit + 1, -1 do list[i] = nil end
    end
    return list
end

local SORTERS = {
    title = function(a, b) return text.sort_key(a.title) < text.sort_key(b.title) end,
    last_read = function(a, b)
        if (a.last_read_at or 0) ~= (b.last_read_at or 0) then return (a.last_read_at or 0) > (b.last_read_at or 0) end
        return text.sort_key(a.title) < text.sort_key(b.title)
    end,
    updated = function(a, b)
        if (a.updated_at or 0) ~= (b.updated_at or 0) then return (a.updated_at or 0) > (b.updated_at or 0) end
        return text.sort_key(a.title) < text.sort_key(b.title)
    end,
    added = function(a, b) return (a.added_at or 0) > (b.added_at or 0) end,
    unread = function(a, b)
        if (a.unread_count or 0) ~= (b.unread_count or 0) then return (a.unread_count or 0) > (b.unread_count or 0) end
        return text.sort_key(a.title) < text.sort_key(b.title)
    end,
    source = function(a, b)
        if a.source ~= b.source then return a.source < b.source end
        return text.sort_key(a.title) < text.sort_key(b.title)
    end,
}
Library.SORT_LABELS = {
    title = "Titolo", last_read = "Ultima lettura", updated = "Ultimo aggiornamento",
    added = "Data di aggiunta", unread = "Capitoli non letti", source = "Fonte",
}
Library.SORT_ORDER = { "last_read", "title", "updated", "added", "unread", "source" }

--- Filtri: all, favorites, reading, plan, completed, dropped, manga, comic,
-- downloaded, collection:<nome>, source:<id>
function Library:list(filter, sort)
    filter = filter or "all"
    local list = {}
    for _, entry in pairs(self.data.series) do
        if entry.in_library then
            local ok
            if filter == "all" then ok = true
            elseif filter == "favorites" then ok = entry.favorite
            elseif Library.STATUS_LABELS[filter] then ok = entry.reading_status == filter
            elseif filter == "manga" or filter == "comic" then ok = entry.kind == filter
            elseif filter == "downloaded" then ok = (entry.downloaded_count or 0) > 0
            elseif filter:match("^collection:") then ok = entry.collections and entry.collections[filter:sub(12)]
            elseif filter:match("^source:") then ok = entry.source == filter:sub(8)
            end
            if ok then list[#list + 1] = entry end
        end
    end
    table.sort(list, SORTERS[sort] or SORTERS.last_read)
    return list
end

function Library:history(limit)
    local out = {}
    for i, item in ipairs(self.data.history) do
        if limit and i > limit then break end
        out[#out + 1] = item
    end
    return out
end

-- -------------------------------------------------------------- salvataggio --

function Library:save()
    local ok, message = self.store:save()
    for _, store in pairs(self.chapter_stores) do
        local saved, err = store:save()
        if ok and (not saved or message == nil) then ok, message = saved, err end
    end
    return ok, message
end

function Library:_snapshot()
    local bundle = { kind = "tascabile-backup", version = 1, created_at = self.clock(), library = self.data, chapters = {} }
    local series = type(self.data.series) == "table" and self.data.series or {}
    for key in pairs(series) do
        local store = self.chapter_stores[key] or self:_open_chapter_store(key, true)
        bundle.chapters[key] = store.data
    end
    return bundle
end

--- Backup completo ripristinabile: indice e capitoli in un unico file.
function Library:backup_to(path)
    local snapshot = self:_snapshot()
    local valid, why = Backup.validate(snapshot)
    if not valid then return nil, why end
    local encoded, contents = pcall(serialize.encode, snapshot, true)
    if not encoded then return nil, contents end
    return fs.write_atomic(path, contents)
end

function Library:restore_from(path)
    local textdata, err = fs.read(path)
    if not textdata then return nil, err end
    local bundle, derr = serialize.decode(textdata)
    if derr then return nil, derr end
    local valid, why = Backup.validate(bundle)
    if not valid then return nil, why end
    if self.store.read_only then return nil, "libreria creata da una versione più recente di Tascabile" end

    local files = { { path = self.dir .. "/before-restore.lua", data = self:_snapshot(), pretty = true } }
    local stores = {}
    for key, cdata in pairs(bundle.chapters) do
        local store = self:_open_chapter_store(key, true)
        local current = self.chapter_stores[key]
        if store.read_only or (current and current.read_only) then
            return nil, "capitoli creati da una versione più recente di Tascabile"
        end
        cdata._backup_day = nil
        store.data, store.dirty, store.recovered, store.load_error = cdata, false, false, nil
        stores[key] = store
        files[#files + 1] = { path = store.path, data = cdata }
    end
    for key in pairs(files[1].data.chapters) do
        if not stores[key] then
            local store = self.chapter_stores[key] or self:_open_chapter_store(key, true)
            if store.read_only then return nil, "capitoli creati da una versione più recente di Tascabile" end
            local empty = chapter_defaults(key)
            empty._schema = store.schema
            files[#files + 1] = { path = store.path, data = empty }
        end
    end
    bundle.library._backup_day = nil
    files[#files + 1] = { path = self.store.path, data = bundle.library }
    local ok, save_error = Backup.install(files)
    if not ok then return nil, save_error end

    self.data, self.store.data, self.chapter_stores = bundle.library, bundle.library, stores
    self.store.dirty, self.store.backup_pending = false, false
    self.store.recovered, self.store.load_error = false, nil
    return true
end

--- Esportazione leggibile da altri programmi (JSON).
function Library:export_json(path)
    local json = require("tascabile/util/json")
    local out = { exported_at = os.date("!%Y-%m-%dT%H:%M:%SZ", self.clock()), series = {} }
    for key, entry in pairs(self.data.series) do
        if entry.in_library or entry.last_read_at then
            local cdata = self:chapter_data(key)
            local read = {}
            for id in pairs(cdata.read) do read[#read + 1] = id end
            table.sort(read)
            out.series[#out.series + 1] = {
                key = key, title = entry.title, source = entry.source, url = entry.url,
                in_library = entry.in_library, status = entry.reading_status,
                favorite = entry.favorite or false, last_chapter = entry.last_chapter,
                read_chapters = read, progress = cdata.progress,
            }
        end
    end
    table.sort(out.series, function(a, b) return a.key < b.key end)
    return fs.write_atomic(path, json.encode(out))
end

return Library
