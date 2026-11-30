--[[--
Coda dei download (processo principale).

- un capitolo alla volta, ciascuno in un sottoprocesso (`Worker.download`);
- la coda è salvata su disco e riprende dopo un riavvio di KOReader;
- pausa (interrompe il capitolo in corso: le pagine già scaricate restano e
  il download riprende da lì), ripresa, annullamento, nuovo tentativo;
- errori che riguardano tutta la coda (spazio insufficiente, verifica
  anti-bot) mettono in pausa invece di far fallire un capitolo dopo l'altro;
- i capitoli "online" (lettura senza download permanente) vanno nella cache
  interna e i più vecchi vengono rimossi oltre il limite impostato.
]]

local Async = require("tascabile/network/async")
local Store = require("tascabile/storage/store")
local Worker = require("tascabile/downloads/worker")
local fs = require("tascabile/util/fs")
local hash = require("tascabile/util/hash")
local serialize = require("tascabile/util/serialize")

local Queue = {}
Queue.__index = Queue

local PAUSING_ERRORS = { space = true, cloudflare = true }

function Queue.new(ctx, opts)
    opts = opts or {}
    local self = setmetatable({
        ctx = ctx,
        listeners = {},
        current = nil,
        paused = false,
        clock = opts.clock or os.time,
        schedule = opts.schedule,
        image_backend = opts.image_backend, -- tests only; nil = KOReader's
    }, Queue)
    self.store = Store.open({
        path = ctx.data_dir .. "/queue.lua",
        schema = 1,
        defaults = function() return { jobs = {} } end,
    })
    -- a job "running" when KOReader closed is simply queued again
    for _, job in ipairs(self.store.data.jobs) do
        if job.state == "running" then job.state = "queued" end
    end
    self.paused = self.store.data.paused or false
    return self
end

function Queue:jobs()
    return self.store.data.jobs
end

function Queue:on_change(fn)
    self.listeners[#self.listeners + 1] = fn
    return fn
end

function Queue:off_change(fn)
    for i, l in ipairs(self.listeners) do
        if l == fn then table.remove(self.listeners, i) return end
    end
end

function Queue:_notify(event)
    self.store:mark_dirty()
    self.store:save()
    for _, fn in ipairs(self.listeners) do pcall(fn, event) end
end

function Queue:find(key, chapter_id)
    for i, job in ipairs(self.store.data.jobs) do
        if job.key == key and job.chapter == chapter_id then return job, i end
    end
    return nil
end

--- Stato di un capitolo nella coda: "queued" | "running" | "failed" | "paused" | nil
function Queue:state(key, chapter_id)
    local job = self:find(key, chapter_id)
    return job and job.state or nil
end

--- Aggiunge capitoli alla coda (quelli già scaricati vengono saltati).
-- @param opts { temporary = bool, on_done = function(info, err) solo per l'ultimo }
function Queue:enqueue(key, chapter_ids, opts)
    opts = opts or {}
    local added = 0
    for _, chapter_id in ipairs(chapter_ids) do
        local existing = self:find(key, chapter_id)
        local downloaded = self.ctx.library:download(key, chapter_id)
        if downloaded and not opts.temporary and downloaded.temporary then
            -- promote an online-cache copy to a permanent download
            self:_promote(key, chapter_id, downloaded)
        elseif not downloaded then
            if existing then
                if existing.state == "failed" then existing.state = "queued" existing.error = nil end
                if not opts.temporary then existing.temporary = nil end
            else
                table.insert(self.store.data.jobs, opts.front and 1 or #self.store.data.jobs + 1,
                    { key = key, chapter = chapter_id, state = "queued", temporary = opts.temporary or nil, added_at = self.clock() })
                added = added + 1
            end
        end
    end
    if opts.on_done then
        self.callbacks = self.callbacks or {}
        self.callbacks[key .. "\0" .. chapter_ids[#chapter_ids]] = opts.on_done
    end
    self:_notify({ type = "enqueue" })
    self:start()
    return added
end

function Queue:_promote(key, chapter_id, info)
    local entry = self.ctx.library:get(key)
    local chapter = self.ctx.library:find_chapter(key, chapter_id)
    if not entry or not chapter then return end
    local dest = Worker.chapter_path(self.ctx:download_dir(), entry, chapter)
    if not dest then return end
    fs.mkdirp(dest:match("^(.*)/[^/]+$"))
    local ok = os.rename(info.path, dest)
    if not ok then
        ok = fs.copy(info.path, dest)
        if ok then os.remove(info.path) end
    end
    if ok then
        self.ctx.library:set_download(key, chapter_id, { path = dest, size = info.size, pages = info.pages, at = self.clock() })
        self.ctx.library:save()
    end
end

function Queue:_next_job()
    for _, job in ipairs(self.store.data.jobs) do
        if job.state == "queued" then return job end
    end
    return nil
end

function Queue:progress()
    if not self.current then return nil end
    local data = fs.read(self.current.progress_path)
    return data and serialize.decode(data) or nil
end

function Queue:start()
    if self.paused or self.current then return end
    local job = self:_next_job()
    if not job then return end
    local ctx = self.ctx
    local entry = ctx.library:get(job.key)
    local chapter = entry and ctx.library:find_chapter(job.key, job.chapter)
    if not entry or not chapter then
        job.state = "failed"
        job.error = "Capitolo non più disponibile nella libreria."
        self:_notify({ type = "failed", job = job })
        return self:start()
    end
    local source = ctx:source(entry.source)
    if not source then
        job.state = "failed"
        job.error = "Fonte non disponibile."
        self:_notify({ type = "failed", job = job })
        return self:start()
    end
    job.state = "running"
    job.error = nil
    local progress_path = ctx.data_dir .. "/cache/progress-" .. hash.key(job.key .. job.chapter) .. ".lua"
    local root = job.temporary and ctx:online_dir() or ctx:download_dir()
    local dest
    if job.temporary then
        dest = ctx:online_dir() .. "/" .. hash.key(job.key .. "/" .. job.chapter) .. ".cbz"
    end
    local series = {
        key = entry.key, id = entry.id, title = entry.title, kind = entry.kind, lang = entry.lang,
        author = entry.author, url = entry.url,
    }
    local settings = ctx.settings
    local worker_job = {
        root = root, work_root = ctx:work_dir(), dest = dest,
        series = series, chapter = chapter, source = source,
        settings = {
            max_chapter_mb = settings:get("max_chapter_mb"),
            max_image_mb = settings:get("max_image_mb"),
            min_free_mb = settings:get("min_free_mb"),
        },
        progress_path = progress_path,
        rtl = source.reading_direction == "rtl" and settings:get("manga_rtl"),
        -- the order of split halves follows the content (manga: right page first),
        -- not the page-turn preference
        spreads = settings:get("spreads"),
        spread_rtl = source.reading_direction == "rtl",
        image_backend = self.image_backend,
    }
    self.current = { job = job, progress_path = progress_path }
    self:_notify({ type = "start", job = job })
    self.current.handle = Async.run(function()
        return Worker.download(worker_job)
    end, function(info, err)
        os.remove(progress_path)
        self.current = nil
        local cb_key = job.key .. "\0" .. job.chapter
        local cb = self.callbacks and self.callbacks[cb_key]
        if self.callbacks then self.callbacks[cb_key] = nil end
        if info then
            info.at = self.clock()
            info.temporary = job.temporary or nil
            -- a new file: KOReader settings left from an older file at the same path
            -- (zoom, crop, continuous mode, page count) no longer apply
            require("tascabile/reader/bridge").purge_doc_settings(info.path)
            ctx.library:set_download(job.key, job.chapter, info)
            ctx.library:save()
            local _, index = self:find(job.key, job.chapter)
            if index then table.remove(self.store.data.jobs, index) end
            if job.temporary then self:evict_online() end
            self:_notify({ type = "done", job = job, info = info })
        else
            job.state = "failed"
            job.error = err and err.message or "Errore sconosciuto"
            job.error_kind = err and err.kind
            if err and PAUSING_ERRORS[err.kind] then
                self.paused = true
                self.store.data.paused = true
            end
            self:_notify({ type = "failed", job = job, err = err })
        end
        if cb then pcall(cb, info, err) end
        self:_continue()
    end)
end

function Queue:_continue()
    if self.paused then return end
    local ok, UIManager = pcall(require, "ui/uimanager")
    if self.schedule then
        self.schedule(function() self:start() end)
    elseif ok and UIManager and UIManager.scheduleIn then
        -- breathe between chapters: the sources ask for spaced requests
        UIManager:scheduleIn(2, function() self:start() end)
    else
        self:start()
    end
end

function Queue:pause()
    self.paused = true
    self.store.data.paused = true
    if self.current then
        local job = self.current.job
        if self.current.handle then self.current.handle:cancel() end
        os.remove(self.current.progress_path)
        self.current = nil
        job.state = "queued"
    end
    self:_notify({ type = "pause" })
end

function Queue:resume()
    self.paused = false
    self.store.data.paused = false
    for _, job in ipairs(self.store.data.jobs) do
        if job.state == "failed" and PAUSING_ERRORS[job.error_kind or ""] then job.state = "queued" end
    end
    self:_notify({ type = "resume" })
    self:start()
end

function Queue:retry_failed()
    for _, job in ipairs(self.store.data.jobs) do
        if job.state == "failed" then job.state = "queued" job.error = nil end
    end
    self:_notify({ type = "retry" })
    self:start()
end

--- Rimuove un capitolo dalla coda e cancella i file parziali.
function Queue:cancel(key, chapter_id)
    local job, index = self:find(key, chapter_id)
    if not job then return end
    if self.current and self.current.job == job then
        if self.current.handle then self.current.handle:cancel() end
        os.remove(self.current.progress_path)
        self.current = nil
    end
    table.remove(self.store.data.jobs, index)
    local work = self.ctx:work_dir() .. "/" .. hash.key(key .. "/" .. chapter_id)
    if fs.is_dir(work) then fs.remove_tree(work, self.ctx:work_dir()) end
    self:_notify({ type = "cancel" })
    self:_continue()
end

function Queue:clear_finished()
    local jobs = self.store.data.jobs
    for i = #jobs, 1, -1 do
        if jobs[i].state == "failed" then table.remove(jobs, i) end
    end
    self:_notify({ type = "clear" })
end

--- Elimina un capitolo scaricato (i progressi di lettura restano).
function Queue:delete_download(key, chapter_id)
    local info = self.ctx.library:download(key, chapter_id)
    if info and info.path then
        local root = info.temporary and self.ctx:online_dir() or self.ctx:download_dir()
        if require("tascabile/util/text").is_inside(root, info.path) then
            require("tascabile/reader/bridge").purge_doc_settings(info.path)
            os.remove(info.path)
            -- remove the series folder when it becomes empty
            local dir = info.path:match("^(.*)/[^/]+$")
            if dir and #fs.list(dir) == 0 and fs.lfs then fs.lfs.rmdir(dir) end
        end
    end
    self.ctx.library:set_download(key, chapter_id, nil)
    self.ctx.library:save()
    self:_notify({ type = "delete" })
end

--- Elimina più CBZ scaricati (non quelli della cache online) di una serie, o di
-- tutte le serie con `key = nil`. `filter(key, chapter_id)` sceglie quali; senza
-- filtro tutti. I progressi di lettura restano. Restituisce il numero di file eliminati.
function Queue:delete_downloads(key, filter)
    local lib = self.ctx.library
    local keys = {}
    if key then
        keys[1] = key
    else
        local seen = {}
        for _, ref in pairs(lib.data.paths) do
            if not seen[ref.key] then seen[ref.key] = true keys[#keys + 1] = ref.key end
        end
    end
    local targets = {}
    for _, k in ipairs(keys) do
        for chapter_id, info in pairs(lib:chapter_data(k).downloads) do
            if not info.temporary and (not filter or filter(k, chapter_id)) then
                targets[#targets + 1] = { k, chapter_id }
            end
        end
    end
    for _, t in ipairs(targets) do self:delete_download(t[1], t[2]) end
    return #targets
end

--- Quanti CBZ permanenti corrispondono a `filter` (stessa logica di `delete_downloads`).
function Queue:count_downloads(key, filter)
    local lib = self.ctx.library
    local n = 0
    local keys = {}
    if key then
        keys[key] = true
    else
        for _, ref in pairs(lib.data.paths) do keys[ref.key] = true end
    end
    for k in pairs(keys) do
        for chapter_id, info in pairs(lib:chapter_data(k).downloads) do
            if not info.temporary and (not filter or filter(k, chapter_id)) then n = n + 1 end
        end
    end
    return n
end

--- Cache "online": tiene i capitoli temporanei entro il limite (MB).
function Queue:evict_online(limit_mb)
    limit_mb = limit_mb or self.ctx.settings:get("online_cache_mb")
    local lib = self.ctx.library
    local items, total = {}, 0
    local keys = {}
    for _, ref in pairs(lib.data.paths) do keys[ref.key] = true end
    for key in pairs(keys) do
        local cdata = lib:chapter_data(key)
        for chapter_id, info in pairs(cdata.downloads) do
            if info.temporary then
                items[#items + 1] = { key = key, chapter = chapter_id, size = info.size or 0, at = info.at or 0 }
                total = total + (info.size or 0)
            end
        end
    end
    table.sort(items, function(a, b) return a.at < b.at end)
    local limit = limit_mb * 1024 * 1024
    local removed = 0
    for _, item in ipairs(items) do
        if total <= limit then break end
        self:delete_download(item.key, item.chapter)
        total = total - item.size
        removed = removed + 1
    end
    return removed
end

return Queue
