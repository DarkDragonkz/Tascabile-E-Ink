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

Macchina a stati (N-07 dell'audit visivo):
- coda: `attiva` ⇄ `in pausa` (`paused`, salvato su disco: dopo un riavvio la
  pausa resta). Solo `pause`/`resume` (comandi dell'utente) e gli errori che
  riguardano tutta la coda (spazio, verifica anti-bot → pausa) la cambiano.
- capitolo: `queued` → `running` → (rimosso: scaricato) | `failed`; `cancel` lo
  toglie. Con la coda in pausa nessun capitolo di sottofondo parte.
- lettura (`interactive`): il capitolo chiesto per leggerlo subito passa davanti
  e si scarica anche con la coda in pausa, **senza riprendere la coda**; finito
  lui, la coda in pausa resta ferma. Il segno `interactive` sparisce quando la
  lettura viene annullata e a ogni riavvio (non è un download di sottofondo).
- attesa della rete (`waiting`, non salvato): se la rete cade (sospensione, Wi-Fi
  spento) o il Network Gateway non risponde, il capitolo di sottofondo non diventa
  «non riuscito» ma torna in coda con le pagine già scaricate, e la coda aspetta:
  riparte quando la rete torna (risveglio, Wi-Fi) o con un nuovo tentativo dopo
  1, 2, 5 e poi ogni 10 minuti. Prima si consumava tutta la coda in errori. Con il
  dispositivo in rete l'attesa vale al più `WAIT_LIMIT_ONLINE` volte di fila: poi il
  capitolo fallisce e la coda prosegue (fonte o gateway giù a lungo).
]]

local Async = require("tascabile/network/async")
local Store = require("tascabile/storage/store")
local Worker = require("tascabile/downloads/worker")
local fs = require("tascabile/util/fs")
local hash = require("tascabile/util/hash")
local serialize = require("tascabile/util/serialize")
local text = require("tascabile/util/text")

local Queue = {}
Queue.__index = Queue

local PAUSING_ERRORS = { space = true, cloudflare = true }

-- seconds before a new attempt while waiting for the network or the gateway
Queue.WAIT_RETRY = { 60, 120, 300, 600 }
-- with the device online, a source or gateway that stays unreachable for this many
-- attempts in a row fails the chapter, so it does not hold up the rest of the queue
Queue.WAIT_LIMIT_ONLINE = 4

--- La rete o il gateway mancano: colpa della connessione, non del capitolo.
function Queue.waits_for_network(err)
    if type(err) ~= "table" then return false end
    if err.kind == "network" or err.kind == "timeout" or err.kind == "offline" then return true end
    return err.kind == "gateway" and (err.code == "NETWORK" or err.code == "TIMEOUT"
        or err.status == 502 or err.status == 503 or err.status == 504)
end

function Queue.new(ctx, opts)
    opts = opts or {}
    local self = setmetatable({
        ctx = ctx,
        listeners = {},
        current = nil,
        paused = false,
        callbacks = {},
        pins = {},
        discard_after_use = {},
        promoted_cache = {},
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
    -- a request to read right away does not survive a restart (N-07)
    for _, job in ipairs(self.store.data.jobs) do
        if job.state == "running" then job.state = "queued" end
        job.interactive = nil
    end
    self.paused = self.store.data.paused or false
    return self
end

function Queue:pin_file(path)
    if not path then return false end
    self.pins[path] = (self.pins[path] or 0) + 1
    return true
end

function Queue:unpin_file(path)
    local pins = self.pins[path]
    if not pins then return end
    self.pins[path] = pins > 1 and pins - 1 or nil
    if not self.pins[path] and text.is_inside(self.ctx:online_dir(), path) then
        self:evict_online()
    end
end

local function callback_key(key, chapter_id)
    return key .. "\0" .. chapter_id
end

function Queue:_take_callback(job)
    local key = callback_key(job.key, job.chapter)
    local cb = self.callbacks[key]
    self.callbacks[key] = nil
    return cb
end

function Queue:jobs()
    return self.store.data.jobs
end

--- Capitoli ancora da scaricare (in coda o in corso; non quelli con errore).
function Queue:pending_count()
    local n = 0
    for _, job in ipairs(self.store.data.jobs) do
        if job.state ~= "failed" then n = n + 1 end
    end
    return n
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

function Queue:save()
    return self.store:save()
end

function Queue:_notify(event)
    self.store:mark_dirty()
    local ok, message = self:save()
    if not ok or message then
        local has_logger, logger = pcall(require, "logger")
        if has_logger then logger.warn("Tascabile: salvataggio della coda:", message) end
    end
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
-- @param opts { temporary = bool, front = bool, interactive = bool (lettura subito:
--   si scarica anche con la coda in pausa, senza riprenderla),
--   on_done = function(info, err) solo per l'ultimo }
function Queue:enqueue(key, chapter_ids, opts)
    opts = opts or {}
    local last = chapter_ids[#chapter_ids]
    local added, promotion_err, last_err, ready = 0
    for _, chapter_id in ipairs(chapter_ids) do
        local existing = self:find(key, chapter_id)
        local downloaded = self.ctx.library:download(key, chapter_id)
        local err
        if existing then
            if existing.state == "failed" then existing.state = "queued" existing.error = nil end
            if not opts.temporary then existing.temporary = nil end
            if opts.interactive then existing.interactive = true end
            downloaded = nil
        elseif downloaded and not opts.temporary and downloaded.temporary then
            -- promote an online-cache copy to a permanent download
            downloaded, err = self:_promote(key, chapter_id, downloaded)
            promotion_err = promotion_err or err
        elseif not downloaded then
            table.insert(self.store.data.jobs, opts.front and 1 or #self.store.data.jobs + 1,
                { key = key, chapter = chapter_id, state = "queued", temporary = opts.temporary or nil,
                  interactive = opts.interactive or nil, added_at = self.clock() })
            added = added + 1
        end
        if chapter_id == last then ready, last_err = downloaded, err end
    end
    if last and opts.on_done and not ready and not last_err then
        self.callbacks[callback_key(key, last)] = opts.on_done
    end
    if ready then self:pin_file(ready.path) end
    self:_notify({ type = "enqueue" })
    if last and opts.on_done and (ready or last_err) then
        pcall(opts.on_done, ready, last_err and { kind = "fs", message = last_err })
    end
    if ready then self:unpin_file(ready.path) end
    self:start()
    return added, promotion_err
end

function Queue:_available_path(path)
    return Worker.available_path(path, function(candidate)
        return self.ctx.library.data.paths[candidate] ~= nil
    end)
end

function Queue:_promote(key, chapter_id, info)
    local lib = self.ctx.library
    local entry = lib:get(key)
    local chapter = lib:find_chapter(key, chapter_id)
    if not entry or not chapter then return nil, "Capitolo non più disponibile nella libreria." end
    local dest = self:_available_path(Worker.chapter_path(self.ctx:download_dir(), entry, chapter))
    if not dest then return nil, "Percorso di destinazione non disponibile." end
    local created, mkdir_err = fs.mkdirp(dest:match("^(.*)/[^/]+$"))
    if not created then return nil, tostring(mkdir_err) end
    -- Il lettore potrebbe avere ancora aperto il CBZ temporaneo.
    local copied, copy_err = fs.copy(info.path, dest)
    if not copied then return nil, tostring(copy_err) end
    local promoted = {}
    for k, v in pairs(info) do promoted[k] = v end
    promoted.path, promoted.temporary, promoted.at = dest, nil, self.clock()
    local registered, register_err = lib:set_download(key, chapter_id, promoted)
    if not registered then
        os.remove(dest)
        return nil, register_err
    end
    local saved, save_err = lib:save()
    if not saved then
        lib:set_download(key, chapter_id, info)
        return nil, save_err
    end
    self.promoted_cache[info.path] = true
    if not self.pins[info.path] and os.remove(info.path) then self.promoted_cache[info.path] = nil end
    return promoted
end

--- Prossimo capitolo da scaricare: prima le letture richieste adesso; con la coda
-- in pausa soltanto quelle.
function Queue:_next_job()
    for _, job in ipairs(self.store.data.jobs) do
        if job.state == "queued" and job.interactive then return job end
    end
    if self.paused or self.waiting then return nil end
    for _, job in ipairs(self.store.data.jobs) do
        if job.state == "queued" then return job end
    end
    return nil
end

--- Toglie il segno di lettura immediata (lettura annullata): il capitolo resta in
-- coda come download normale, quindi fermo se la coda è in pausa.
function Queue:drop_interactive(key, chapter_id)
    local job = self:find(key, chapter_id)
    if job and job.interactive then
        job.interactive = nil
        self:_notify({ type = "change", job = job })
    end
end

function Queue:progress()
    if not self.current then return nil end
    local data = fs.read(self.current.progress_path)
    return data and serialize.decode(data) or nil
end

--- Pagine già scaricate secondo il file di avanzamento (`{ done, total }`), o nil.
function Queue:_partial(path)
    local data = fs.read(path)
    local p = data and serialize.decode(data)
    if type(p) == "table" and tonumber(p.done) and tonumber(p.total) and p.total > 0 and p.done > 0 then
        return { done = math.floor(p.done), total = math.floor(p.total) }
    end
    return nil
end

--- Capitolo da mostrare in cima alla schermata Download: quello in corso, oppure il
-- primo interrotto con pagine già scaricate. Restituisce job, { done, total } o nil
-- (nessun numero inventato: senza file di avanzamento solo il capitolo).
function Queue:focus()
    if self.current then
        local p = self:progress()
        local ok = type(p) == "table" and tonumber(p.total) and p.total > 0 and tonumber(p.done)
        return self.current.job, ok and { done = p.done, total = p.total } or self.current.job.partial
    end
    for _, job in ipairs(self.store.data.jobs) do
        if job.state == "queued" and job.partial then return job, job.partial end
    end
    return nil
end

function Queue:_fail(job, err, cb)
    job.state = "failed"
    -- the reading request ended (with an error): a later «Riprova» is a normal download
    job.interactive = nil
    job.error = err and err.message or "Errore sconosciuto"
    job.error_kind = err and err.kind
    if err and PAUSING_ERRORS[err.kind] then
        self.paused = true
        self.store.data.paused = true
    end
    self:_notify({ type = "failed", job = job, err = err })
    if cb then pcall(cb, nil, err) end
    self:_continue()
end

function Queue:_complete(job, info, cb)
    local saved, err = self.ctx.library:save()
    if not saved then return self:_fail(job, { kind = "fs", message = err }, cb) end
    if info.temporary and not job.temporary then
        info, err = self:_promote(job.key, job.chapter, info)
        if not info then return self:_fail(job, { kind = "fs", message = err }, cb) end
    end
    local _, index = self:find(job.key, job.chapter)
    if index then table.remove(self.store.data.jobs, index) end
    self.last_wait, self.online_waits = nil, nil
    if cb then self:pin_file(info.path) end
    self:_notify({ type = "done", job = job, info = info })
    if cb then
        pcall(cb, info)
        self:unpin_file(info.path)
    end
    if info.temporary and (not cb or self.pins[info.path]) then self:evict_online() end
    self:_continue()
end

function Queue:start()
    -- paused: _next_job only returns a chapter asked for reading (N-07)
    if self.current or self.ctx.update_installing then return end
    local job = self:_next_job()
    if not job then return end
    local ctx = self.ctx
    local entry = ctx.library:get(job.key)
    local chapter = entry and ctx.library:find_chapter(job.key, job.chapter)
    if not entry or not chapter then
        return self:_fail(job, { message = "Capitolo non più disponibile nella libreria." }, self:_take_callback(job))
    end
    -- Un salvataggio o una promozione fallita non richiedono un secondo CBZ.
    local downloaded = ctx.library:download(job.key, job.chapter)
    if downloaded then return self:_complete(job, downloaded, self:_take_callback(job)) end
    local source = ctx:source(entry.source)
    if not source then
        return self:_fail(job, { message = "Fonte non disponibile." }, self:_take_callback(job))
    end
    job.state = "running"
    job.error = nil
    local progress_path = ctx.data_dir .. "/cache/progress-" .. hash.key(job.key .. "\0" .. job.chapter) .. ".lua"
    local temporary = job.temporary
    local root = temporary and ctx:online_dir() or ctx:download_dir()
    local dest
    if temporary then
        dest = root .. "/" .. hash.key(job.key .. "\0" .. job.chapter) .. ".cbz"
    else
        dest = Worker.chapter_path(root, entry, chapter)
    end
    dest = self:_available_path(dest)
    if not dest then
        return self:_fail(job, { kind = "path", message = "Percorso di destinazione non disponibile." }, self:_take_callback(job))
    end
    local series = {
        key = entry.key, id = entry.id, title = entry.title, kind = entry.kind, lang = entry.lang,
        author = entry.author, url = entry.url,
    }
    local settings = ctx.settings
    local worker_job = {
        root = root, work_root = ctx:work_dir(), dest = dest, protect_dest = true,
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
    local current = { job = job, progress_path = progress_path }
    self.current = current
    self:_notify({ type = "start", job = job })
    if self.current ~= current then return end
    current.handle = Async.run(function()
        return Worker.download(worker_job)
    end, function(info, err)
        -- /v1/status read again by the worker: remembered here, not in the chapter data
        local gateway_status = (type(info) == "table" and info.gateway_status) or (type(err) == "table" and err.gateway_status)
        if type(info) == "table" then info.gateway_status = nil end
        if type(err) == "table" then err.gateway_status = nil end
        if gateway_status and ctx.remember_gateway_status then pcall(ctx.remember_gateway_status, ctx, gateway_status) end
        if self.current ~= current then return end
        local partial = not info and self:_partial(progress_path)
        os.remove(progress_path)
        self.current = nil
        local cb = self:_take_callback(job)
        if not info then
            job.partial = partial or job.partial
            if not cb and not job.interactive and Queue.waits_for_network(err) and self:_may_wait() then
                return self:_wait(job, err)
            end
            self.online_waits = nil
            return self:_fail(job, err, cb)
        end
        info.at, info.temporary = self.clock(), temporary or nil
        local registered, register_err = ctx.library:set_download(job.key, job.chapter, info)
        if not registered then return self:_fail(job, { kind = "fs", message = register_err }, cb) end
        self:_complete(job, info, cb)
    end)
end

--- Si può aspettare? Senza rete sempre; con il dispositivo in rete al più
-- WAIT_LIMIT_ONLINE volte di fila (fonte o gateway giù a lungo: il capitolo fallisce).
function Queue:_may_wait()
    local offline = self.offline or require("tascabile/network/status").offline
    if offline() then return true end
    self.online_waits = (self.online_waits or 0) + 1
    return self.online_waits <= Queue.WAIT_LIMIT_ONLINE
end

--- Rete o gateway assenti: il capitolo torna in coda (con le pagine già scaricate)
-- e la coda aspetta la rete o il prossimo tentativo.
function Queue:_wait(job, err)
    job.state = "queued"
    job.error, job.error_kind = nil, nil
    local attempts = (self.last_wait and self.last_wait.attempts or 0) + 1
    local delay = Queue.WAIT_RETRY[math.min(attempts, #Queue.WAIT_RETRY)]
    self.waiting = {
        gateway = err.kind == "gateway", message = err.message, attempts = attempts,
        retry_at = self.clock() + delay,
    }
    self.last_wait = self.waiting
    self:_notify({ type = "waiting", job = job, err = err })
    local waiting = self.waiting
    local ok, UIManager = pcall(require, "ui/uimanager")
    if not self.schedule and ok and UIManager and UIManager.scheduleIn then
        UIManager:scheduleIn(delay, function()
            if self.waiting == waiting then self:network_back() end
        end)
    end
end

--- La rete è tornata (risveglio, Wi-Fi), è l'ora del nuovo tentativo o l'utente ha
-- scelto «Riprova ora»: la coda in attesa riparte. false se non era in attesa.
function Queue:network_back()
    if not self.waiting then return false end
    self.waiting = nil
    self:_notify({ type = "change" })
    self:start()
    return true
end

function Queue:_continue()
    if not self:_next_job() then return end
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
    self.waiting, self.last_wait, self.online_waits = nil, nil, nil
    self.paused = true
    self.store.data.paused = true
    -- a chapter being prepared for reading goes on: only background downloads stop
    if self.current and not self.current.job.interactive then
        local job = self.current.job
        if self.current.handle then self.current.handle:cancel() end
        -- the pages already fetched stay in the work folder and are reused on resume
        -- (Worker.download): remember how far it got, for the Download screen (§27)
        job.partial = self:_partial(self.current.progress_path) or job.partial
        os.remove(self.current.progress_path)
        self.current = nil
        job.state = "queued"
    end
    self:_notify({ type = "pause" })
end

function Queue:resume()
    self.waiting, self.last_wait, self.online_waits = nil, nil, nil
    self.paused = false
    self.store.data.paused = false
    for _, job in ipairs(self.store.data.jobs) do
        if job.state == "failed" and PAUSING_ERRORS[job.error_kind or ""] then job.state = "queued" end
    end
    self:_notify({ type = "resume" })
    self:start()
end

function Queue:retry_failed()
    self.waiting = nil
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
    self:_take_callback(job)
    local work = Worker.work_path(self.ctx:work_dir(), key, chapter_id)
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
    local lib = self.ctx.library
    local entry = lib:get(key)
    local info = lib:chapter_data(key).downloads[chapter_id]
    if not info or not entry then return nil, "Download non disponibile." end
    if info.local_file or entry.source == "local" then return nil, "Il file fa parte di una cartella importata." end
    if self.pins[info.path] then return nil, "Il capitolo è in uso." end
    if info.path and fs.exists(info.path) then
        local owner, chapter = lib:find_by_path(info.path)
        if owner == key and chapter == chapter_id then
            local root = info.temporary and self.ctx:online_dir() or self.ctx:download_dir()
            if not text.is_inside(root, info.path) then return nil, "Il file è fuori dalla cartella attuale dei download." end
            local removed, err = os.remove(info.path)
            if not removed then return nil, tostring(err) end
        end
    end
    local removed, err = lib:set_download(key, chapter_id, nil)
    if not removed then return nil, err end
    local saved, save_err = lib:save()
    if not saved then return nil, save_err end
    self:_notify({ type = "delete" })
    return true
end

local function permanent_downloads(self, key, filter)
    local lib = self.ctx.library
    local keys = {}
    if key then
        keys[key] = true
    else
        for _, ref in pairs(lib.data.paths) do keys[ref.key] = true end
    end
    local targets = {}
    for k in pairs(keys) do
        local entry = lib:get(k)
        if entry and entry.source ~= "local" then
            for chapter_id, info in pairs(lib:chapter_data(k).downloads) do
                if not info.local_file and not info.temporary and (not filter or filter(k, chapter_id)) then
                    targets[#targets + 1] = { k, chapter_id }
                end
            end
        end
    end
    return targets
end

--- Elimina i download permanenti che corrispondono al filtro. Restituisce
-- il numero di rimozioni riuscite e l'eventuale primo errore.
function Queue:delete_downloads(key, filter)
    local removed, first_err = 0
    for _, target in ipairs(permanent_downloads(self, key, filter)) do
        local ok, err = self:delete_download(target[1], target[2])
        if ok then removed = removed + 1 else first_err = first_err or err end
    end
    return removed, first_err
end

function Queue:count_downloads(key, filter)
    return #permanent_downloads(self, key, filter)
end

--- Numero e spazio (byte) dei download permanenti che corrispondono al filtro:
-- per le conferme («Eliminare 12 capitoli? Si liberano 340 MB»).
function Queue:downloads_size(key, filter)
    local lib, bytes = self.ctx.library, 0
    local targets = permanent_downloads(self, key, filter)
    for _, t in ipairs(targets) do
        local info = lib:chapter_data(t[1]).downloads[t[2]]
        bytes = bytes + (info and info.path and fs.size(info.path) or 0)
    end
    return #targets, bytes
end

--- Capitoli nella cache della lettura online: numero e spazio (byte).
function Queue:cache_size()
    local lib, n, bytes = self.ctx.library, 0, 0
    local keys = {}
    for _, ref in pairs(lib.data.paths) do keys[ref.key] = true end
    for key in pairs(keys) do
        for _, info in pairs(lib:chapter_data(key).downloads) do
            if info.temporary and info.path and fs.is_file(info.path) then
                n, bytes = n + 1, bytes + (fs.size(info.path) or 0)
            end
        end
    end
    return n, bytes
end

--- Svuota la coda (N-08): toglie tutti i capitoli in attesa, quello in corso e
-- quelli non riusciti, con i file parziali. I capitoli già scaricati restano.
-- Restituisce il numero di capitoli tolti.
function Queue:clear()
    local jobs = self.store.data.jobs
    local n = #jobs
    if self.current then
        if self.current.handle then self.current.handle:cancel() end
        os.remove(self.current.progress_path)
        self.current = nil
    end
    for i = n, 1, -1 do
        local job = jobs[i]
        self:_take_callback(job)
        local work = Worker.work_path(self.ctx:work_dir(), job.key, job.chapter)
        if fs.is_dir(work) then fs.remove_tree(work, self.ctx:work_dir()) end
        table.remove(jobs, i)
    end
    self:_notify({ type = "clear" })
    return n
end

--- Capitoli non riusciti nella coda.
function Queue:failed_count()
    local n = 0
    for _, job in ipairs(self.store.data.jobs) do
        if job.state == "failed" then n = n + 1 end
    end
    return n
end

--- Elimina dal dispositivo il file di un capitolo importato (N-05): solo su
-- richiesta esplicita, dopo una conferma che dice quale file sparisce. Il
-- capitolo resta nella serie come «File mancante»; letture e progressi restano.
function Queue:delete_imported(key, chapter_id)
    local lib = self.ctx.library
    local entry = lib:get(key)
    local info = entry and lib:chapter_data(key).downloads[chapter_id]
    if not (info and info.path) then return nil, "File non disponibile." end
    if not (info.local_file or entry.source == "local") then return nil, "Non è un file importato." end
    if self.pins[info.path] then return nil, "Il capitolo è in uso." end
    local owner, chapter = lib:find_by_path(info.path)
    if owner ~= key or chapter ~= chapter_id then return nil, "Il file è associato a un altro capitolo." end
    if fs.exists(info.path) then
        local removed, err = os.remove(info.path)
        if not removed then return nil, tostring(err) end
    end
    lib:_refresh_counts(key)
    local saved, save_err = lib:save()
    if not saved then return nil, save_err end
    self:_notify({ type = "delete" })
    return true
end

--- Cache "online": tiene i capitoli temporanei entro il limite (MB).
function Queue:evict_online(limit_mb)
    limit_mb = limit_mb or self.ctx.settings:get("online_cache_mb")
    local lib = self.ctx.library
    local items, total = {}, 0
    for path in pairs(self.promoted_cache) do
        if not self.pins[path] and (os.remove(path) or not fs.exists(path)) then
            self.promoted_cache[path] = nil
            self.discard_after_use[path] = nil
        end
    end
    local keys = {}
    for _, ref in pairs(lib.data.paths) do keys[ref.key] = true end
    for key in pairs(keys) do
        local cdata = lib:chapter_data(key)
        for chapter_id, info in pairs(cdata.downloads) do
            if info.temporary then
                items[#items + 1] = {
                    key = key, chapter = chapter_id, path = info.path, size = info.size or 0, at = info.at or 0,
                }
                total = total + (info.size or 0)
            end
        end
    end
    table.sort(items, function(a, b)
        if a.at == b.at then return (a.path or "") < (b.path or "") end
        return a.at < b.at
    end)
    local limit = limit_mb * 1024 * 1024
    local removed, first_err = 0
    for _, item in ipairs(items) do
        if item.path and (total > limit or limit == 0 or self.discard_after_use[item.path]) then
            if self.pins[item.path] then
                if limit == 0 then self.discard_after_use[item.path] = true end
            else
                local ok, err = self:delete_download(item.key, item.chapter)
                if ok then
                    self.discard_after_use[item.path] = nil
                    total = total - item.size
                    removed = removed + 1
                else
                    first_err = first_err or err
                end
            end
        end
    end
    return removed, first_err
end

return Queue
