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

Library.STATUSES = { "reading", "plan", "paused", "completed", "dropped" }
Library.STATUS_LABELS = {
    reading = "In lettura", plan = "Da leggere", paused = "In pausa", completed = "Completata", dropped = "Abbandonata",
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

Library.RESTORE_JOURNAL = "restore-journal.lua"

function Library.open(dir, opts)
    opts = opts or {}
    local self = setmetatable({
        dir = dir,
        clock = opts.clock or os.time,
        chapter_stores = {},
    }, Library)
    fs.mkdirp(dir)
    fs.mkdirp(dir .. "/chapters")
    -- T-08: a restore interrupted halfway is undone before anything is read
    self.interrupted_restore, self.interrupted_restore_error = Backup.recover(dir .. "/" .. Library.RESTORE_JOURNAL)
    self.store = Store.open({
        path = dir .. "/library.lua",
        schema = 1,
        migrations = MIGRATIONS,
        clock = self.clock,
        defaults = function() return { _schema = 0 } end,
    })
    self.data = self.store.data
    if type(self.data.works) ~= "table" then self.data.works = {} end
    return self
end

-- ---------------------------------------------------------------- serie --

function Library:get(key)
    return self.data.series[key]
end

local META_FIELDS = {
    "source", "id", "title", "alt_titles", "author", "artist", "description", "genres",
    "status", "lang", "kind", "cover_url", "url", "adult", "chapter_count", "anilist_id",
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
    -- same AniList id as a series in the Library: the two sources become one work
    if meta.anilist_id then self:_auto_link(key) end
    return entry
end

-- Presenza in Libreria, stato, preferito e raccolte sono dell'opera: con più fonti
-- (storage/works.lua) valgono per la principale e si copiano nelle altre.

function Library:add(key)
    key = self:primary_key(key)
    local entry = self.data.series[key]
    if not entry then return nil, "serie sconosciuta" end
    if not entry.in_library then
        entry.in_library = true
        entry.added_at = self.clock()
        entry.reading_status = entry.reading_status or "plan"
        self.store:mark_dirty()
        self:_mirror(key)
        self:_auto_link(key)
    end
    return entry
end

--- Toglie la serie dalla libreria. Progressi e capitoli letti restano salvati.
function Library:remove(key)
    key = self:primary_key(key)
    local entry = self.data.series[key]
    if not entry then return end
    entry.in_library = false
    entry.favorite = false
    self.store:mark_dirty()
    self:_mirror(key)
end

function Library:set_status(key, status)
    key = self:primary_key(key)
    local entry = self.data.series[key]
    if not entry then return nil end
    if status ~= nil and not Library.STATUS_LABELS[status] then return nil, "stato non valido" end
    local before = entry.reading_status
    entry.reading_status = status
    if status and not entry.in_library then self:add(key) end
    self.store:mark_dirty()
    self:_mirror(key)
    if before ~= status then self:_emit("status", key, { before = before, value = status }) end
    return entry
end

function Library:set_favorite(key, value)
    key = self:primary_key(key)
    local entry = self.data.series[key]
    if not entry then return nil end
    entry.favorite = value and true or false
    if value and not entry.in_library then self:add(key) end
    self.store:mark_dirty()
    self:_mirror(key)
    return entry
end

-- ------------------------------------------------------------- raccolte --

function Library:collections()
    return self.data.collections
end

--- Nome di una raccolta: non vuoto, al massimo 60 caratteri (0.40.4: caratteri, non
-- byte, così 50 lettere accentate passano). nil e il motivo se non va.
Library.COLLECTION_MAX = 60
local function collection_name_error(name)
    if name == "" then return "nome non valido" end
    if text.char_count(name) > Library.COLLECTION_MAX then
        return "nome troppo lungo (max " .. Library.COLLECTION_MAX .. " caratteri)"
    end
end

function Library:create_collection(name)
    name = text.trim(name)
    local bad = collection_name_error(name)
    if bad then return nil, bad end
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
            self:_emit("collections", nil, { name = name })
            return true
        end
    end
end

--- Rinomina una raccolta, anche nelle serie che ne fanno parte (0.40.1: la gestione
-- delle raccolte è in Altro, la Libreria di Tascabile non c'è più).
function Library:rename_collection(old, new)
    new = text.trim(new or "")
    local bad = collection_name_error(new)
    if bad then return nil, bad end
    if new == old then return true end
    local at
    for i, existing in ipairs(self.data.collections) do
        if existing == new then return nil, "esiste già" end
        if existing == old then at = i end
    end
    if not at then return nil, "raccolta non trovata" end
    self.data.collections[at] = new
    for _, entry in pairs(self.data.series) do
        if entry.collections and entry.collections[old] then
            entry.collections[old] = nil
            entry.collections[new] = true
        end
    end
    self.store:mark_dirty()
    self:_emit("collections", nil, { name = new, old = old })
    return true
end

function Library:set_in_collection(key, name, value)
    key = self:primary_key(key)
    local entry = self.data.series[key]
    if not entry then return nil end
    entry.collections = entry.collections or {}
    entry.collections[name] = value and true or nil
    if value and not entry.in_library then self:add(key) end
    self.store:mark_dirty()
    self:_mirror(key)
    -- LibriMela (Content API MINOR 5) reads the collections of the series again
    self:_emit("collections", key, { name = name, value = value and true or false })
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

--- T-06: file dei capitoli ripresi dal backup, illeggibili o in sola lettura,
-- per chiave della serie (si aprono quando servono, quindi si scoprono man mano).
function Library:chapter_problems()
    return self.chapter_problems_found or {}
end

function Library:_open_chapter_store(key, preserve_files)
    local store = self:_open_chapter_store_raw(key, preserve_files)
    local kind = store:problem()
    if kind then
        self.chapter_problems_found = self.chapter_problems_found or {}
        self.chapter_problems_found[key] = self.chapter_problems_found[key] or kind
    end
    return store
end

function Library:_open_chapter_store_raw(key, preserve_files)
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

--- Dati dei capitoli solo da leggere (T-19): quelli già aperti, altrimenti letti dal
-- file senza tenerli in memoria e senza toccare il disco (`preserve_files`). Mai da
-- modificare: per cambiare qualcosa serve `chapter_data`.
function Library:peek_chapter_data(key)
    local store = self.chapter_stores[key]
    if store then return store.data end
    store = self:_open_chapter_store_raw(key, true)
    -- 0.40.0: a damaged file (taken from the backup or unreadable) is opened for real,
    -- once: `chapter_data` repairs it and notes the problem, instead of finding it again
    -- (and warning again) at every opening
    if store:problem() then return self:chapter_data(key) end
    local data = store.data
    data.read, data.chapters = data.read or {}, data.chapters or {}
    return data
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

-- Same values, nested tables included (chapter lists from the sources are plain data).
local function same_value(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for k, v in pairs(a) do
        if not same_value(v, b[k]) then return false end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end

--- Aggiorna l'elenco dei capitoli (già normalizzato, in ordine crescente).
-- Un elenco vuoto non sostituisce uno salvato: restituisce `0, "empty"` (T-10).
function Library:set_chapters(key, chapters)
    local data, store = self:chapter_data(key)
    local previous_count = #data.chapters
    -- revisione della 0.34.0: after «Aggiorna» most series have no new chapters;
    -- rewriting (and fsyncing) their file for the check time alone made the save
    -- after the update take seconds on the Kindle. The time stays in memory.
    local unchanged = previous_count > 0 and same_value(data.chapters, chapters)
    if #chapters == 0 and previous_count > 0 then return 0, "empty" end
    -- New = never listed before (known set, so a chapter that disappears and comes
    -- back, or a repeated update, is not counted twice), not on the very first list,
    -- and not already read (e.g. imported progress).
    local first_list = previous_count == 0 and next(data.known) == nil
    local listed, new_count = {}, 0
    for _, ch in ipairs(chapters) do
        listed[ch.id] = true
        if not data.known[ch.id] then
            unchanged = false
            data.known[ch.id] = true
            if not first_list and not data.read[ch.id] then
                data.new[ch.id] = true
                new_count = new_count + 1
            end
        end
    end
    -- chapters removed from the source are no longer "new"
    for id in pairs(data.new) do
        if not listed[id] then
            unchanged = false
            data.new[id] = nil
        end
    end
    data.chapters = chapters
    data.fetched_at = self.clock()
    if not unchanged then store:mark_dirty() end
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
        -- another source of the same work: the chapters read there are read here too
        self:_absorb_reads(key)
        self:_emit("chapters", key)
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

--- Dove stava un capitolo che la fonte ha tolto o rinumerato (`last`: numero o ordine
-- salvati leggendolo): la posizione dell'ultimo capitolo fino a lì, 0 se viene prima di
-- tutti; poi true se quello è lo stesso numero (la fonte ha solo cambiato l'id).
-- By its number when there is one, else by its old position (`order` is an index, so the
-- chapters after it moved up by one: the one now in its place comes next).
-- Numbers that start again (a new season): the place nearest to the old position.
local function place_dropped(chapters, last)
    local index = 0
    local runs, previous = {}, nil -- per run of growing numbers, the place in it
    for i, c in ipairs(chapters) do
        local n = tonumber(c.number)
        if last.number and n then
            if not previous or n < previous then runs[#runs + 1] = i - 1 end
            if n <= last.number then runs[#runs] = i end
            previous = n
        end
        local before
        if last.number and tonumber(c.number) then
            before = tonumber(c.number) <= last.number
        else
            before = (tonumber(c.order) or i) < (last.order or 0)
        end
        if before then index = i end
    end
    if #runs > 1 and last.order then
        local best
        for _, place in ipairs(runs) do
            local d = math.abs(place - (last.order - 1))
            if not best or d < best then best, index = d, place end
        end
    end
    local at = chapters[index]
    return index, at ~= nil and last.number ~= nil and tonumber(at.number) == last.number
end

--- Capitolo successivo (o precedente con `step = -1`) nell'ordine di lettura. Anche per
-- il capitolo in corso che la fonte non elenca più (T-7 della revisione della 0.50.0).
function Library:adjacent_chapter(key, chapter_id, step)
    step = step or 1
    local chapters = self:chapter_data(key).chapters
    local _, index = self:find_chapter(key, chapter_id)
    if not index then
        local entry = self.data.series[key]
        local last = entry and entry.last_chapter
        if not (last and last.id == chapter_id and (last.number or last.order)) then return nil end
        local same
        index, same = place_dropped(chapters, last)
        if step < 0 and not same then index = index + 1 end
    end
    return chapters[index + step]
end

--- Conteggi della serie (N-04/N-05/N-13): non letti, completati e, per i file sul
-- dispositivo, una cifra per tipo, contando solo i file che ci sono davvero:
-- - `downloaded_count`: scaricati esplicitamente (gestiti dal downloader);
-- - `imported_count`: file importati da una cartella (mai cancellati da Tascabile);
-- - `cached_count`: copie temporanee della lettura online;
-- - `missing_count`: riferimenti a file spariti;
-- - `offline_count`: capitoli leggibili senza rete (le tre cifre insieme).
-- I file contano anche se la fonte non elenca più il loro capitolo: sono sul dispositivo.
function Library:_refresh_counts(key)
    if self._batch then self._batch[key] = true return end
    local entry = self.data.series[key]
    if not entry then return end
    local data = self:chapter_data(key)
    local unread, completed = 0, 0
    local downloaded, imported, cached, missing = 0, 0, 0, 0
    for _, ch in ipairs(data.chapters) do
        if data.read[ch.id] then completed = completed + 1 else unread = unread + 1 end
    end
    for id, info in pairs(data.downloads) do
        local ref = info.path and self.data.paths[info.path]
        if ref and ref.key == key and ref.chapter == id then
            if not fs.is_file(info.path) then missing = missing + 1
            elseif info.local_file or entry.source == "local" then imported = imported + 1
            elseif info.temporary then cached = cached + 1
            else downloaded = downloaded + 1 end
        end
    end
    entry.unread_count = unread
    entry.completed_count = completed
    entry.downloaded_count = downloaded
    entry.imported_count = imported > 0 and imported or nil
    entry.cached_count = cached > 0 and cached or nil
    entry.missing_count = missing > 0 and missing or nil
    entry.offline_count = downloaded + imported + cached
    self.store:mark_dirty()
end

--- Molti cambi di fila (eliminare o importare tanti file): dentro `fn` i conteggi non si
-- rifanno a ogni file, ma una volta per serie alla fine. Restituisce ciò che dà `fn`.
function Library:batch(fn)
    if self._batch then return fn() end
    self._batch = {}
    local ok, a, b = pcall(fn)
    local keys = self._batch
    self._batch = nil
    for key in pairs(keys) do self:_refresh_counts(key) end
    if not ok then error(a, 0) end
    return a, b
end

--- Ricontrolla sul disco i file di tutte le serie che ne hanno (un file cancellato
-- fuori da Tascabile, una scheda SD tolta): i conteggi tornano veri. Restituisce
-- il numero di serie i cui conteggi sono cambiati.
function Library:verify_files()
    -- C4: the index says which files there should be; the chapters of a series are read
    -- only if what is on the disk does not match its counts
    local present, missing = {}, {}
    for path, ref in pairs(self.data.paths) do
        local n = fs.is_file(path) and present or missing
        n[ref.key] = (n[ref.key] or 0) + 1
        present[ref.key] = present[ref.key] or 0
    end
    local changed = 0
    for key, n in pairs(present) do
        local entry = self.data.series[key]
        if entry and (entry.offline_count ~= n or (entry.missing_count or 0) ~= (missing[key] or 0)) then
            local before = table.concat({ entry.downloaded_count or 0, entry.imported_count or 0,
                entry.cached_count or 0, entry.missing_count or 0 }, ",")
            self:_refresh_counts(key)
            local after = table.concat({ entry.downloaded_count or 0, entry.imported_count or 0,
                entry.cached_count or 0, entry.missing_count or 0 }, ",")
            if before ~= after then changed = changed + 1 end
        end
    end
    return changed
end

-- --------------------------------------------------------- stato dei file --

local ZIP_FORMATS = { cbz = true, zip = true, epub = true }
local file_checks = {} -- path -> { sig, result, reason }

--- Il file si può aprire? "ok", "missing" oppure "damaged" (+ il motivo).
-- Un archivio ZIP (CBZ) troncato o non valido non ha la directory centrale:
-- la si legge (dalla fine del file, poche decine di KB) e il risultato resta in
-- memoria finché dimensione e data del file non cambiano.
function Library.check_file(path)
    if not path or not fs.is_file(path) then return "missing" end
    local size = fs.size(path) or 0
    if size == 0 then return "damaged", "file vuoto" end
    local ext = (path:match("%.([%w]+)$") or ""):lower()
    if not ZIP_FORMATS[ext] then return "ok" end
    local sig = size .. ":" .. tostring(fs.mtime(path))
    local memo = file_checks[path]
    if memo and memo.sig == sig then return memo.result, memo.reason end
    local entries, err = require("tascabile/downloads/zip").list(path)
    local result, reason = "ok", nil
    if not entries then result, reason = "damaged", err
    elseif #entries == 0 then result, reason = "damaged", "archivio vuoto" end
    file_checks[path] = { sig = sig, result = result, reason = reason }
    return result, reason
end

--- Stato del file di un capitolo: "online" (nessun file), "cached", "downloaded",
-- "imported", "missing", "damaged"; poi le informazioni del download e, per un
-- file danneggiato, il motivo (N-04/N-05/N-06). La coda aggiunge i suoi stati (in coda,
-- in download, in pausa, non riuscito): vedi ui/chapter_status.lua.
function Library:file_state(key, chapter_id, opts)
    local data = self:chapter_data(key)
    local info = data.downloads[chapter_id]
    if not (info and info.path) then return "online" end
    local ref = self.data.paths[info.path]
    if not (ref and ref.key == key and ref.chapter == chapter_id) then return "missing", info end
    local entry = self.data.series[key]
    local check, reason
    if opts and opts.quick then
        check = fs.is_file(info.path) and "ok" or "missing"
    else
        check, reason = Library.check_file(info.path)
    end
    if check ~= "ok" then return check, info, reason end
    if info.local_file or (entry and entry.source == "local") then return "imported", info end
    if info.temporary then return "cached", info end
    return "downloaded", info
end

--- Dimenticare il file di un capitolo (riferimento non valido): il file, se c'è,
-- non viene toccato; letture e progressi restano.
function Library:forget_file(key, chapter_id)
    local ok, err = self:set_download(key, chapter_id, nil)
    if not ok then return nil, err end
    return self:save()
end

function Library:is_read(key, chapter_id)
    return self:chapter_data(key).read[chapter_id] == true
end

--- Il capitolo in corso torna «non letto»: se era letto fino in fondo riparte
-- dall'inizio, così la didascalia non dice più «Cap. N · letto». Un capitolo letto a metà
-- tiene il segno (`force` lo azzera comunque: è set_read, che toglie anche l'avanzamento).
function Library:_unread_last(key, data, chapter_ids, force)
    local entry = self.data.series[key]
    local last = entry and entry.last_chapter
    if not (last and last.id and chapter_ids[last.id]) then return end
    if not force and (tonumber(last.percent) or 0) < 1 then return end
    last.page, last.percent = nil, 0
    data.progress[last.id] = nil
end

function Library:set_read(key, chapter_id, value)
    self:set_read_many(key, { chapter_id }, value)
end

--- Come `set_read` per più capitoli scelti: conteggi, altre fonti e AniList una volta sola.
function Library:set_read_many(key, chapter_ids, value)
    value = value and true or false
    local data, store = self:chapter_data(key)
    local changed, unread = {}, {}
    for _, id in ipairs(chapter_ids) do
        if (data.read[id] == true) ~= value then changed[#changed + 1] = id end
        data.read[id] = value or nil
        if not value then
            data.progress[id] = nil
            unread[id] = true
        end
    end
    if value then self:_clear_new(key, data, chapter_ids) else self:_unread_last(key, data, unread, true) end
    store:mark_dirty()
    self:_refresh_counts(key)
    if #changed > 0 then
        self:_propagate(key, changed, value)
        self:_emit("read", key, { value = value, ids = changed })
    end
end

--- Segna come letti (o non letti) tutti i capitoli fino a `upto_order` incluso.
function Library:set_read_upto(key, upto_order, value)
    local data, store = self:chapter_data(key)
    local seen, unread, changed = {}, {}, {}
    for _, ch in ipairs(data.chapters) do
        if not upto_order or ch.order <= upto_order then
            if (data.read[ch.id] == true) ~= (value and true or false) then changed[#changed + 1] = ch.id end
            data.read[ch.id] = value and true or nil
            if value then seen[#seen + 1] = ch.id else unread[ch.id] = true end
            -- read to the end and now unread: back to the first page, or reopening it at
            -- the last page would mark it read again (and push AniList, T-16)
            local p = not value and data.progress[ch.id]
            if p and (tonumber(p.percent) or 0) >= 1 then data.progress[ch.id] = nil end
        end
    end
    if not value then self:_unread_last(key, data, unread) end
    self:_clear_new(key, data, seen)
    store:mark_dirty()
    self:_refresh_counts(key)
    if #changed > 0 then
        self:_propagate(key, changed, value and true or false)
        self:_emit("read", key, { value = value and true or false, ids = changed })
    end
end

--- A-8: copia di ciò che un cambio di letture in blocco tocca, su tutte le fonti
-- dell'opera: capitoli letti, avanzamento, novità e l'ultimo capitolo aperto.
-- `restore_reads` la rimette com'era, senza eventi (AniList: `Tracker:restore`).
function Library:reads_snapshot(key)
    local copy = require("tascabile/util/serialize").copy
    local snap = { key = key, series = {} }
    for _, k in ipairs(self:members(key)) do
        local entry = self.data.series[k]
        if entry then
            local data = self:chapter_data(k)
            snap.series[k] = { read = copy(data.read), progress = copy(data.progress), new = copy(data.new),
                last_chapter = copy(entry.last_chapter) }
        end
    end
    return snap
end

function Library:restore_reads(snap)
    local copy = require("tascabile/util/serialize").copy
    for k, saved in pairs(snap and snap.series or {}) do
        local entry = self.data.series[k]
        if entry then
            local data, store = self:chapter_data(k)
            -- 0.46.1 (revisione, problema 2): a chapter marked new after the snapshot (the
            -- Novità check during the 8 s of the notice) keeps its mark
            local arrived = {}
            for id, v in pairs(data.new or {}) do
                if not (saved.new and saved.new[id] ~= nil) then arrived[id] = v end
            end
            data.read, data.progress, data.new = copy(saved.read) or {}, copy(saved.progress) or {}, copy(saved.new) or {}
            for id, v in pairs(arrived) do data.new[id] = v end
            entry.last_chapter = copy(saved.last_chapter)
            local n = count(data.new)
            entry.new_chapters = n > 0 and n or nil
            store:mark_dirty()
            self:_refresh_counts(k)
        end
    end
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
    local finished = pages and page >= pages and not data.read[chapter_id]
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
    local owner = self.data.series[self:primary_key(key)] or entry
    if owner.in_library and (owner.reading_status == nil or owner.reading_status == "plan") then
        self:set_status(owner.key, "reading")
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
    if finished then
        -- end of the chapter: read on every source of the work, and on AniList
        self:_propagate(key, { chapter_id }, true)
        self:_emit("read", key, { value = true, ids = { chapter_id }, finished = true })
    end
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

--- Dove riprendere una serie, con la stessa regola ovunque (Home,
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
            index = place_dropped(chapters, last)
        end
        if index and #chapters > 0 then return next_after(index) end
    end
    -- no usable last chapter: after the furthest chapter marked as read
    local furthest = 0
    for i, c in ipairs(chapters) do
        if data.read[c.id] then furthest = i end
    end
    if furthest > 0 then
        local r = next_after(furthest)
        if r.action == "caught_up" then
            -- only marks, no reading: the last chapter marked as read does not mean
            -- caught up while earlier ones are still unread (the first of them)
            for _, c in ipairs(chapters) do
                if not data.read[c.id] then return { action = "unread", chapter = c } end
            end
        end
        return r
    end
    if chapters[1] then return { action = "start", chapter = chapters[1] } end
    return nil
end

--- Serie con una lettura in corso, dalla più recente. Le serie segnate come
-- completate o abbandonate restano nella cronologia ma non qui.
function Library:continue_reading(limit)
    local list = {}
    -- a work with more sources counts once: a source Tascabile still has (0.39.2: not a
    -- MangaDot entry, which cannot open what is not downloaded), then the one read last
    local best = {}
    local Registry = require("tascabile/sources/registry")
    local function better(e, b)
        local gone_e, gone_b = Registry.retired(e.source), Registry.retired(b.source)
        if gone_e ~= gone_b then return gone_b end
        return e.last_read_at > b.last_read_at
    end
    for _, entry in pairs(self.data.series) do
        if entry.last_read_at and entry.last_chapter
            and entry.reading_status ~= "dropped" and entry.reading_status ~= "completed" then
            local work = self:work(entry.key) and entry.work
            if not work then
                -- moved to another source by the 0.31–0.38 move from MangaDot: the new entry
                -- stands for it (the field stays in libraries moved back then)
                if not (entry.moved_to and self.data.series[entry.moved_to]) then list[#list + 1] = entry end
            elseif not best[work] or better(entry, best[work]) then
                best[work] = entry
            end
        end
    end
    -- 0.39.3: in a work whose primary is a source Tascabile has, a MangaDot entry is never
    -- shown: the primary stands for it (its page resumes from the chapter read furthest)
    local at = {}
    for work, entry in pairs(best) do
        local w = self:_works()[work]
        local primary = w and self.data.series[w.primary]
        if Registry.retired(entry.source) and primary and primary ~= entry and not Registry.retired(primary.source) then
            at[primary] = math.max(primary.last_read_at or 0, entry.last_read_at)
            entry = primary
        end
        list[#list + 1] = entry
    end
    local function when(e) return at[e] or e.last_read_at end
    table.sort(list, function(a, b) return when(a) > when(b) end)
    if limit then
        for i = #list, limit + 1, -1 do list[i] = nil end
    end
    return list
end

-- Chiave di ordinamento di un titolo, calcolata una volta: ordinare 300 serie la
-- chiedeva a ogni confronto (migliaia di normalizzazioni per elenco).
local title_keys, title_keys_n = {}, 0
local function title_key(title)
    title = title or ""
    local k = title_keys[title]
    if k then return k end
    if title_keys_n > 5000 then title_keys, title_keys_n = {}, 0 end
    k = text.sort_key(title)
    title_keys[title], title_keys_n = k, title_keys_n + 1
    return k
end

local SORTERS = {
    title = function(a, b) return title_key(a.title) < title_key(b.title) end,
    last_read = function(a, b)
        if (a.last_read_at or 0) ~= (b.last_read_at or 0) then return (a.last_read_at or 0) > (b.last_read_at or 0) end
        return title_key(a.title) < title_key(b.title)
    end,
    updated = function(a, b)
        if (a.updated_at or 0) ~= (b.updated_at or 0) then return (a.updated_at or 0) > (b.updated_at or 0) end
        return title_key(a.title) < title_key(b.title)
    end,
    added = function(a, b) return (a.added_at or 0) > (b.added_at or 0) end,
    unread = function(a, b)
        if (a.unread_count or 0) ~= (b.unread_count or 0) then return (a.unread_count or 0) > (b.unread_count or 0) end
        return title_key(a.title) < title_key(b.title)
    end,
    source = function(a, b)
        if a.source ~= b.source then return a.source < b.source end
        return title_key(a.title) < title_key(b.title)
    end,
}

--- Filtri: all, favorites, reading, plan, completed, dropped, manga, comic,
-- downloaded, collection:<nome>, source:<id>
function Library:list(filter, sort)
    filter = filter or "all"
    local list = {}
    for _, entry in pairs(self.data.series) do
        -- the other sources of a work are in the Library through its main source
        if entry.in_library and not self:is_secondary(entry.key) then
            local ok
            if filter == "all" then ok = true
            elseif filter == "favorites" then ok = entry.favorite
            elseif Library.STATUS_LABELS[filter] then ok = entry.reading_status == filter
            elseif filter == "manga" or filter == "comic" then ok = entry.kind == filter
            elseif filter == "downloaded" then ok = Library.on_device(entry) > 0
            elseif filter:match("^collection:") then ok = entry.collections and entry.collections[filter:sub(12)]
            elseif filter:match("^source:") then ok = entry.source == filter:sub(8)
            end
            if ok then list[#list + 1] = entry end
        end
    end
    table.sort(list, SORTERS[sort] or SORTERS.last_read)
    return list
end

--- Capitoli della serie conservati sul dispositivo (scaricati o importati; la
-- cache della lettura online no: si svuota da sola).
function Library.on_device(entry)
    return (entry.downloaded_count or 0) + (entry.imported_count or 0)
end

--- Capitoli leggibili senza rete (anche quelli nella cache). Prima della 0.15.0
-- `offline_count` non c'era: vale `downloaded_count`.
function Library.offline_chapters(entry)
    return entry.offline_count or entry.downloaded_count or 0
end

--- Tipo di presenza di una serie sul dispositivo (N-09): "library" (salvata in
-- Libreria), "imported" (cartella importata), "downloaded" (capitoli scaricati
-- ma non in Libreria), "cached" (solo copie temporanee), nil (niente).
function Library.device_kind(entry)
    if entry.source == "local" and (entry.imported_count or entry.downloaded_count or 0) > 0 then return "imported" end
    if Library.on_device(entry) > 0 then return entry.in_library and "library" or "downloaded" end
    if (entry.cached_count or 0) > 0 then return "cached" end
    return nil
end

--- Serie con capitoli sul dispositivo, anche se non sono in libreria (un download
-- dalla scheda di una serie non la aggiunge): per la schermata Download.
-- `opts.cached`: anche le serie che hanno soltanto copie nella cache.
function Library:with_downloads(sort, opts)
    local list = {}
    for _, entry in pairs(self.data.series) do
        local kind = Library.device_kind(entry)
        if kind and (kind ~= "cached" or (opts and opts.cached)) then list[#list + 1] = entry end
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
    -- revisione della 0.34.0: after «Aggiorna» every series is saved; one fdatasync
    -- per file before its rename stays, the folders are made durable once at the end
    local dirs = {}
    local ok, message = self.store:save(nil, { dirs = dirs })
    for _, store in pairs(self.chapter_stores) do
        local saved, err = store:save(nil, { dirs = dirs })
        if ok and (not saved or message == nil) then ok, message = saved, err end
    end
    fs.sync_dirs(dirs)
    return ok, message
end

--- Copia per il backup. L'indice dei file (`paths`) e i download dei capitoli stanno
-- in file diversi: se il dispositivo si spegne tra un salvataggio e l'altro restano
-- riferimenti senza download, o download senza riferimento. Per la libreria valgono
-- già come file mancanti; nel backup si tralasciano, così il backup non fallisce.
function Library:_snapshot()
    local data = self.data
    local library = {}
    for k, v in pairs(data) do library[k] = v end
    local bundle = { kind = "tascabile-backup", version = 1, created_at = self.clock(), library = library, chapters = {} }
    local series = type(data.series) == "table" and data.series or {}
    local paths = type(data.paths) == "table" and data.paths or {}
    local kept, dropped = {}, 0
    for key in pairs(series) do
        local store = self.chapter_stores[key] or self:_open_chapter_store(key, true)
        local cdata = store.data
        if type(cdata) == "table" and type(cdata.downloads) == "table" then
            local copy, downloads = {}, {}
            for k, v in pairs(cdata) do copy[k] = v end
            for chapter, info in pairs(cdata.downloads) do
                local ref = type(info) == "table" and info.path and paths[info.path]
                if ref and ref.key == key and ref.chapter == chapter then
                    downloads[chapter] = info
                    kept[info.path] = ref
                else
                    dropped = dropped + 1
                end
            end
            copy.downloads = downloads
            cdata = copy
        end
        bundle.chapters[key] = cdata
    end
    for path in pairs(paths) do
        if not kept[path] then dropped = dropped + 1 end
    end
    library.paths = kept
    local has_logger, logger = pcall(require, "logger")
    if dropped > 0 and has_logger then logger.warn("Tascabile: backup senza", dropped, "riferimenti a file non coerenti") end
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
    local restored = {}
    for key, cdata in pairs(bundle.chapters) do
        local store = self:_open_chapter_store(key, true)
        local current = self.chapter_stores[key]
        if store.read_only or (current and current.read_only) then
            return nil, "capitoli creati da una versione più recente di Tascabile"
        end
        cdata._backup_day = nil
        restored[key] = true
        files[#files + 1] = { path = store.path, data = cdata }
    end
    for key in pairs(files[1].data.chapters) do
        if not restored[key] then
            local store = self.chapter_stores[key] or self:_open_chapter_store(key, true)
            if store.read_only then return nil, "capitoli creati da una versione più recente di Tascabile" end
            local empty = chapter_defaults(key)
            empty._schema = store.schema
            files[#files + 1] = { path = store.path, data = empty }
        end
    end
    bundle.library._backup_day = nil
    files[#files + 1] = { path = self.store.path, data = bundle.library }
    local ok, save_error = Backup.install(files, { journal = self.dir .. "/" .. Library.RESTORE_JOURNAL })
    if not ok then return nil, save_error end

    -- chapters are reopened from the installed files, so an older backup goes through
    -- the chapter migrations (schema 1 -> 2) like any other file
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

require("tascabile/storage/works").install(Library)

return Library
