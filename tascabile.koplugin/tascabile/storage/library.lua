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

--- Dati dei capitoli di una serie. `known`: ID già visti nella fonte (non si contano
-- due volte come nuovi); `new`: capitoli comparsi dopo il primo elenco e non ancora
-- aperti né segnati come visti (schema 2, v0.10.0).
local function chapter_defaults(key)
    return { key = key, chapters = {}, read = {}, progress = {}, downloads = {}, known = {}, new = {} }
end

local CHAPTER_MIGRATIONS = {
    [1] = function() end,
    -- schema 2: per-chapter "new" tracking. Every chapter already listed is known; the
    -- old series-level counter is turned into a set by Library:chapter_data().
    [2] = function(data)
        data.known = data.known or {}
        for _, ch in ipairs(data.chapters or {}) do data.known[ch.id] = true end
        data.new = data.new or {}
        data.new_from_count = true
    end,
}
Library.CHAPTER_SCHEMA = 2

function Library:_open_chapter_store(key, preserve_files)
    return Store.open({
        path = self:_chapter_path(key),
        schema = Library.CHAPTER_SCHEMA,
        migrations = CHAPTER_MIGRATIONS,
        clock = self.clock,
        preserve_files = preserve_files,
        defaults = function() return chapter_defaults(key) end,
    })
end

local function count(set)
    local n = 0
    for _ in pairs(set or {}) do n = n + 1 end
    return n
end

--- Dati dei capitoli di una serie (caricati alla prima richiesta).
function Library:chapter_data(key)
    local store = self.chapter_stores[key]
    if not store then
        store = self:_open_chapter_store(key)
        self.chapter_stores[key] = store
        local data = store.data
        data.known, data.new = data.known or {}, data.new or {}
        if data.new_from_count then
            -- migrated from v0.9.x: the series only had a number of new chapters;
            -- the newest unread ones (by source order) are the new ones
            data.new_from_count = nil
            local entry = self.data.series[key]
            local n = entry and tonumber(entry.new_chapters) or 0
            for i = #data.chapters, 1, -1 do
                if n <= 0 then break end
                local ch = data.chapters[i]
                if not data.read[ch.id] then data.new[ch.id] = true n = n - 1 end
            end
            if entry then entry.new_chapters = count(data.new) > 0 and count(data.new) or nil end
            store:mark_dirty()
        end
    end
    return store.data, store
end

--- Toglie dalle novità i capitoli indicati (aperti, letti o segnati come visti).
function Library:_clear_new(key, data, ids)
    local changed = false
    for _, id in ipairs(ids) do
        if data.new[id] then data.new[id] = nil changed = true end
    end
    if changed then
        local entry = self.data.series[key]
        if entry then
            local n = count(data.new)
            entry.new_chapters = n > 0 and n or nil
            self.store:mark_dirty()
        end
    end
    return changed
end

--- Capitolo nuovo? (comparso dopo il primo elenco, non ancora aperto né visto)
function Library:is_new(key, chapter_id)
    return self:chapter_data(key).new[chapter_id] == true
end

--- Segna come viste tutte le novità della serie (i capitoli restano non letti).
function Library:mark_new_seen(key)
    local data, store = self:chapter_data(key)
    local ids = {}
    for id in pairs(data.new) do ids[#ids + 1] = id end
    if self:_clear_new(key, data, ids) then store:mark_dirty() end
end

--- Aggiorna l'elenco dei capitoli (già normalizzato, in ordine crescente).
function Library:set_chapters(key, chapters)
    local data, store = self:chapter_data(key)
    local previous_count = #data.chapters
    -- New = never listed before (known set, so a chapter that disappears and comes
    -- back, or a repeated update, is not counted twice), not on the very first list,
    -- and not already read (e.g. imported progress).
    local first_list = previous_count == 0 and next(data.known) == nil
    local listed, new_count = {}, 0
    for _, ch in ipairs(chapters) do
        listed[ch.id] = true
        if not data.known[ch.id] then
            data.known[ch.id] = true
            if not first_list and not data.read[ch.id] then
                data.new[ch.id] = true
                new_count = new_count + 1
            end
        end
    end
    -- chapters removed from the source are no longer "new"
    for id in pairs(data.new) do
        if not listed[id] then data.new[id] = nil end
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
        local n = count(data.new)
        entry.new_chapters = n > 0 and n or nil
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
    if value then self:_clear_new(key, data, { chapter_id }) end
    store:mark_dirty()
    self:_refresh_counts(key)
end

--- Segna come letti (o non letti) tutti i capitoli fino a `upto_order` incluso.
function Library:set_read_upto(key, upto_order, value)
    local data, store = self:chapter_data(key)
    local seen = {}
    for _, ch in ipairs(data.chapters) do
        if not upto_order or ch.order <= upto_order then
            data.read[ch.id] = value and true or nil
            if value then seen[#seen + 1] = ch.id end
        end
    end
    self:_clear_new(key, data, seen)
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
    local previous = entry.last_chapter
    local same = previous and previous.id == chapter_id
    entry.last_read_at = now
    entry.last_chapter = {
        id = chapter_id,
        label = chapter and chapter.label or (same and previous.label) or nil,
        -- position in the source order: lets resume() place a chapter the source dropped
        order = chapter and chapter.order or (same and previous.order) or nil,
        number = chapter and tonumber(chapter.number) or (same and previous.number) or nil,
        page = page, pages = pages, percent = percent,
    }
    if entry.in_library and (entry.reading_status == nil or entry.reading_status == "plan") then
        entry.reading_status = "reading"
    end
    -- only this chapter stops being new: reading an old chapter keeps the news
    self:_clear_new(key, data, { chapter_id })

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

--- Dove riprendere una serie, con la stessa regola ovunque (Home, moduli di SimpleUI,
-- scheda della serie). Restituisce { action, chapter, progress } oppure nil:
-- - "resume": capitolo iniziato e non finito;
-- - "next": l'ultimo capitolo aperto è finito, il successivo non letto nell'ordine
--   della fonte (mai un capitolo precedente: chi parte dal 181 non torna all'1);
-- - "start": nessuna lettura, il primo capitolo;
-- - "caught_up": letto l'ultimo disponibile (non vuol dire serie conclusa).
-- Non segna nulla come letto.
function Library:resume(key)
    local entry = self.data.series[key]
    if not entry then return nil end
    local data = self:chapter_data(key)
    local chapters = data.chapters
    local function finished(id)
        if data.read[id] then return true end
        local p = data.progress[id]
        return p ~= nil and (p.percent or 0) >= 1
    end
    local function next_after(index)
        for i = index + 1, #chapters do
            if not data.read[chapters[i].id] then return { action = "next", chapter = chapters[i] } end
        end
        return { action = "caught_up", chapter = chapters[index] or chapters[#chapters] }
    end
    local last = entry.last_chapter
    if last and last.id then
        local ch, index = self:find_chapter(key, last.id)
        if not finished(last.id) and (ch or self:download(key, last.id)) then
            return { action = "resume", chapter = ch or { id = last.id, label = last.label, order = last.order },
                     progress = data.progress[last.id] }
        end
        if not index and (last.number or last.order) then
            -- the source dropped the chapter: place it by its number when there is
            -- one, else by its old position (`order` is an index, so the chapters
            -- after it moved up by one: the one now in its place comes next)
            index = 0
            for i, c in ipairs(chapters) do
                local before
                if last.number and tonumber(c.number) then
                    before = tonumber(c.number) <= last.number
                else
                    before = (tonumber(c.order) or i) < (last.order or 0)
                end
                if before then index = i end
            end
        end
        if index and #chapters > 0 then return next_after(index) end
    end
    -- no usable last chapter: after the furthest chapter marked as read
    local furthest = 0
    for i, c in ipairs(chapters) do
        if data.read[c.id] then furthest = i end
    end
    if furthest > 0 then return next_after(furthest) end
    if chapters[1] then return { action = "start", chapter = chapters[1] } end
    return nil
end

--- Serie con una lettura in corso, dalla più recente. Le serie segnate come
-- completate o abbandonate restano nella cronologia ma non qui.
function Library:continue_reading(limit)
    local list = {}
    for _, entry in pairs(self.data.series) do
        if entry.last_read_at and entry.last_chapter
            and entry.reading_status ~= "dropped" and entry.reading_status ~= "completed" then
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

--- Serie con capitoli scaricati, anche se non sono in libreria (un download dalla
-- scheda di una serie non la aggiunge): per la schermata Download.
function Library:with_downloads(sort)
    local list = {}
    for _, entry in pairs(self.data.series) do
        if (entry.downloaded_count or 0) > 0 then list[#list + 1] = entry end
    end
    table.sort(list, SORTERS[sort] or SORTERS.title)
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

    -- chapters are reopened from the installed files, so an older backup goes through
    -- the chapter migrations (schema 1 -> 2) like any other file
    local _ = stores
    self.data, self.store.data, self.chapter_stores = bundle.library, bundle.library, {}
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
