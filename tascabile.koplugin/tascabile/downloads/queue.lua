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
- attese (interruttori per ambito, non salvati): se la rete cade (sospensione,
  Wi-Fi spento), il Network Gateway non risponde o una fonte è irraggiungibile, il
  capitolo di sottofondo non diventa «non riuscito» ma torna in coda con le pagine
  già scaricate e si ferma il suo *ambito*: `network` (dispositivo senza rete: tutti
  i capitoli), `gateway` (solo le fonti che passano dal gateway) o `source:<id>`
  (solo quella fonte). Gli altri capitoli proseguono. Nuovo tentativo dopo 1, 2, 5,
  10 minuti e poi uno ogni `PROBE_INTERVAL`, o al ritorno della rete / «Riprova ora».
  Una risposta della fonte (anche un errore suo) chiude gli interruttori del capitolo.
  Con il dispositivo in rete ogni capitolo aspetta al più `WAIT_LIMIT_ONLINE` volte
  (contatore *del capitolo*, `job.waits`): poi fallisce, ma il suo ambito resta fermo
  fino al tentativo successivo, così il capitolo seguente non martella la fonte.
  `waiting` descrive l'attesa solo quando nessun capitolo può partire.
]]

local Async = require("tascabile/network/async")
local Store = require("tascabile/storage/store")
local Worker = require("tascabile/downloads/worker")
local fs = require("tascabile/util/fs")
local serialize = require("tascabile/util/serialize")
local text = require("tascabile/util/text")

local Queue = {}
Queue.__index = Queue

local PAUSING_ERRORS = { space = true, cloudflare = true }

-- seconds before a new attempt while a scope (network, gateway, source) is down
Queue.WAIT_RETRY = { 60, 120, 300, 600 }
-- after those, a scope still down is tried once every PROBE_INTERVAL seconds
Queue.PROBE_INTERVAL = 1800
-- with the device online, a chapter that waited this many times fails
Queue.WAIT_LIMIT_ONLINE = 4

--- La rete o il gateway mancano: colpa della connessione, non del capitolo.
function Queue.waits_for_network(err)
    if type(err) ~= "table" then return false end
    if err.kind == "network" or err.kind == "timeout" or err.kind == "offline" then return true end
    -- permanent: waiting would not change the answer
    if err.kind == "gateway" and (err.code == "UPSTREAM_TOO_LARGE" or err.code == "TLS_INVALID"
        or err.code == "TLS_CA_MISSING") then return false end
    return err.kind == "gateway" and (err.code == "NETWORK" or err.code == "TIMEOUT"
        or err.status == 502 or err.status == 503 or err.status == 504)
end

-- ------------------------------------------------- download rimasto --

--- T-11: il sottoprocesso del download ha un suo gruppo di processi e sopravvive a un
-- riavvio di KOReader. Il suo pid, con l'ora di avvio letta da /proc, sta in
-- `cache/download-worker.lua`; alla ripartenza della coda, se lo stesso processo è
-- ancora vivo (stesso pid, capo del suo gruppo, stessa ora di avvio: mai un processo
-- estraneo che ha avuto lo stesso pid) si ferma prima di riprendere il capitolo.
local function read_proc(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local content = f:read("*a")
    f:close()
    return content
end

local proc_identity

Queue.proc = {
    stat = function(pid) return read_proc("/proc/" .. tostring(pid) .. "/stat") end,
    -- revisione della 0.35.0: the start time counts from the boot; after a restart of
    -- the Kindle a note from before means nothing (a new process could match by chance)
    boot_id = function()
        local id = read_proc("/proc/sys/kernel/random/boot_id")
        return id and id:match("%S+") or nil
    end,
    --- pid e gruppo di KOReader stesso: mai da fermare.
    self_ids = function()
        local stat = read_proc("/proc/self/stat")
        local pid = stat and tonumber(stat:match("^(%d+)"))
        local _, group = proc_identity(stat)
        return pid, group
    end,
    kill_group = function(pid)
        local ok_ffi, ffi = pcall(require, "ffi")
        if not ok_ffi then return false end
        -- kill() is declared by KOReader's ffi/util (posix_h), loaded with the subprocesses
        pcall(require, "ffi/util")
        return pcall(function() return ffi.C.kill(-pid, 9) end)
    end,
}

--- Ora di avvio (campo 22) e gruppo (campo 5) da una riga di /proc/<pid>/stat.
proc_identity = function(stat)
    if type(stat) ~= "string" then return nil end
    local after = stat:match("^.*%)%s+(.*)$") -- the name may contain spaces and parentheses
    if not after then return nil end
    local fields = {}
    for word in after:gmatch("%S+") do fields[#fields + 1] = word end
    return fields[20], tonumber(fields[3])
end

function Queue:_worker_note()
    return self.ctx.data_dir .. "/cache/download-worker.lua"
end

function Queue:_note_worker(pid)
    local start = proc_identity(Queue.proc.stat(pid))
    local boot = Queue.proc.boot_id()
    if not boot and not self.boot_warned then
        -- revisione della 0.36.0: without it a download left by a restart is never
        -- stopped (better than a wrong kill), but the log says why
        self.boot_warned = true
        require("tascabile/util/log").warn("coda: boot_id non leggibile, il pid del download non si annota:"
            .. " dopo un riavvio di KOReader un download rimasto non verrà fermato")
    end
    if not start or not boot then return end
    fs.mkdirp(self.ctx.data_dir .. "/cache")
    local ok, err = fs.write_atomic(self:_worker_note(),
        string.format("return { pid = %d, start = %q, boot = %q }\n", pid, start, boot), { sync = false })
    if not ok then require("tascabile/util/log").warn("coda: pid del download non annotato:", tostring(err)) end
end

function Queue:_forget_worker()
    os.remove(self:_worker_note())
end

function Queue:_stop_left_worker()
    local path = self:_worker_note()
    local chunk = loadfile(path)
    if not chunk then return end
    os.remove(path)
    local ok, note = pcall(setfenv(chunk, {}))
    local pid = ok and type(note) == "table" and tonumber(note.pid)
    if not pid or pid <= 1 then return end
    -- same boot of the Kindle (a note without it, from 0.35.x, is not trusted)
    local boot = Queue.proc.boot_id()
    if not boot then
        require("tascabile/util/log").warn("coda: boot_id non leggibile, il download rimasto (pid", pid,
            ") non si ferma")
        return
    end
    if note.boot ~= boot then return end
    local own_pid, own_group = Queue.proc.self_ids()
    if pid == own_pid or pid == own_group then return end
    local start, group = proc_identity(Queue.proc.stat(pid))
    if start and start == note.start and group == pid then
        Queue.proc.kill_group(pid)
        require("tascabile/util/log").warn("coda: fermato il download rimasto da prima del riavvio, pid", pid)
    end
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
        breakers = {},
        early_files = {}, -- T-7: percorso -> anteprima (downloads/early) di questa sessione
        left_early = {},  -- anteprime della sessione di prima: percorso -> { key, chapter }
        clock = opts.clock or os.time,
        schedule = opts.schedule,
        image_backend = opts.image_backend, -- tests only; nil = KOReader's
    }, Queue)
    self.store = Store.open({
        path = ctx.data_dir .. "/queue.lua",
        schema = 1,
        defaults = function() return { jobs = {} } end,
    })
    -- T-11: the download of before the restart, if still alive, stops first
    pcall(self._stop_left_worker, self)
    -- a job "running" when KOReader closed is simply queued again
    -- a request to read right away does not survive a restart (N-07)
    local jobs = self.store.data.jobs
    for i = #jobs, 1, -1 do
        local job = jobs[i]
        if job.state == "running" then job.state = "queued" end
        job.interactive = nil
        job.waits = nil
        -- T-7: an early copy is good only while its chapter is being read. KOReader may be
        -- opening it again right now (its last file): main.lua asks for the chapter anew
        if job.early then self.left_early[job.early] = { key = job.key, chapter = job.chapter } end
        -- asked by a reading, not by the user as a download: «Annulla» takes it away
        job.left = job.early and job.temporary and true or nil
        -- the file KOReader is opening now goes after ReaderReady (`drop_left`): the
        -- history and the statistics still have to read it
        if job.early and job.early == self.ctx.opening_file then self.left_job = job else self:_drop_early(job) end
        -- T-8: the chapter prepared on its own is asked again by the next reading
        if job.prefetch then
            table.remove(jobs, i)
            self:_remove_work(job)
        end
    end
    self.paused = self.store.data.paused or false
    self:_load_promoted()
    return self
end

--- Toglie l'anteprima della sessione di prima che KOReader stava riaprendo.
function Queue:drop_left()
    local job = self.left_job
    self.left_job = nil
    if not job then return end
    self:_drop_early(job)
    self:save()
end

--- Le copie della cache già passate nei download e le anteprime annullate, ancora da
-- togliere perché aperte nel lettore. L'elenco è nel file della coda: KOReader può chiudersi prima del libro.
function Queue:_load_promoted()
    local saved = self.store.data.promoted
    self.store.data.promoted = self.promoted_cache
    for path in pairs(type(saved) == "table" and saved or {}) do
        if type(path) == "string" and (text.is_inside(self.ctx:online_dir(), path)
            or text.is_inside(self.ctx:download_dir(), path)) then
            self.promoted_cache[path] = true
        end
    end
    self:_drop_promoted(self.ctx.opening_file)
end

function Queue:_drop_promoted(keep)
    local changed
    for path in pairs(self.promoted_cache) do
        -- in use again: a new copy registered with the same name, or an early one
        -- (a finished one is this very copy, promoted while it was being read)
        local early = self.early_files[path]
        local again = self.ctx.library:find_by_path(path) or early and not early.complete
        if again or path ~= keep and not self.pins[path] and (os.remove(path) or not fs.exists(path)) then
            self.promoted_cache[path] = nil
            if not again then self.discard_after_use[path], self.early_files[path] = nil, nil end
            changed = true
        end
    end
    if changed then
        self.store:mark_dirty()
        self:save()
    end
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
    if not self.pins[path] and (self.promoted_cache[path] or text.is_inside(self.ctx:online_dir(), path)) then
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
    local list = {}
    for _, job in ipairs(self.store.data.jobs) do
        -- T-8: the chapter prepared on its own is not one of the user's downloads
        if not job.prefetch then list[#list + 1] = job end
    end
    return list
end

--- Capitoli ancora da scaricare (in coda o in corso; non quelli con errore né quello che
-- Tascabile prepara da solo).
function Queue:pending_count()
    local n = 0
    for _, job in ipairs(self.store.data.jobs) do
        if job.state ~= "failed" and not job.prefetch then n = n + 1 end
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
    -- a listener may leave during the round: the ones after it are still told
    local listeners = {}
    for i, fn in ipairs(self.listeners) do listeners[i] = fn end
    for _, fn in ipairs(listeners) do pcall(fn, event) end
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
    return job and not job.prefetch and job.state or nil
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
            existing.prefetch = nil -- T-8: asked by the user now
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
        -- T-12: the copy is not registered anywhere: no orphan in the downloads folder
        os.remove(dest)
        return nil, save_err
    end
    self.promoted_cache[info.path] = true
    -- only a copy inside the online cache is removed: a path from elsewhere (an old or
    -- foreign backup) is never deleted by a promotion (SEC-002)
    if not text.is_inside(self.ctx:online_dir(), info.path) then
        self.promoted_cache[info.path] = nil
        return promoted
    end
    if not self.pins[info.path] and os.remove(info.path) then self.promoted_cache[info.path] = nil end
    if self.promoted_cache[info.path] then
        self.store:mark_dirty()
        self:save()
    end
    return promoted
end

--- Qualcuno aspetta di aprire questo capitolo (la finestra «Preparazione del capitolo»).
function Queue:_awaited(job)
    return job.interactive and self.callbacks[callback_key(job.key, job.chapter)] ~= nil
end

--- Il capitolo in corso lascia il posto a un altro; le pagine arrivate restano:
-- - quello preparato da solo (T-8), a qualunque altro;
-- - ogni altro, a uno che l'utente aspetta adesso: quello aperto in anticipo (T-7) e
--   lasciato a metà, o un download normale. Mai se le pagine ci sono già tutte.
function Queue:_give_way()
    local current = self.current
    local job = current and current.job
    if not job or self:_awaited(job) then return end
    local other = self:_next_job()
    if not other or other.prefetch then return end
    if not job.prefetch then
        local p = self:_partial(current.progress_path)
        if not self:_awaited(other) or p and p.done >= p.total then return end
        job.partial = p or job.partial
    end
    self:_stop_current()
    job.state = "queued"
end

--- Prossimo capitolo da scaricare: prima le letture richieste adesso; con la coda
-- in pausa soltanto quelle. Quello che Tascabile prepara da solo (T-8) parte se non c'è
-- nient'altro da scaricare, nemmeno in attesa di una fonte.
function Queue:_next_job()
    local now, open = self.clock(), next(self.breakers) ~= nil
    local reading
    for _, job in ipairs(self.store.data.jobs) do
        if job.state == "queued" and job.interactive then
            -- the one the user is waiting for, before those left halfway
            if self:_awaited(job) then return job end
            -- T-7: a chapter already open in part waits for the network like the others
            if not (job.early and open and self:_blocked(job, now)) then reading = reading or job end
        end
    end
    if reading then return reading end
    if self.paused then return nil end
    local ahead, others
    for _, job in ipairs(self.store.data.jobs) do
        if job.state == "queued" then
            local blocked = open and self:_blocked(job, now)
            if not job.prefetch then
                if not blocked then return job end
                others = true
            elseif not blocked then
                ahead = ahead or job
            end
        end
    end
    return not others and ahead or nil
end

--- Ambiti di un capitolo: la rete (tutti), la sua fonte e, se la fonte passa dal
-- Network Gateway, il gateway.
function Queue:_scopes(job)
    local entry = self.ctx.library:get(job.key)
    local id = entry and entry.source or "?"
    local scopes = { "network", "source:" .. id }
    local ok, source = pcall(self.ctx.source, self.ctx, id)
    if ok and type(source) == "table" and source.gateway and source.gateway_id then
        scopes[#scopes + 1] = "gateway"
    end
    return scopes
end

--- Interruttore aperto che adesso ferma il capitolo, o nil.
function Queue:_blocked(job, now)
    for _, scope in ipairs(self:_scopes(job)) do
        local b = self.breakers[scope]
        if b and b.retry_at > now then return b end
    end
    return nil
end

--- Interruttori aperti in questo momento (per la schermata Download), il primo
-- tentativo per primo.
function Queue:blocked()
    local now, list = self.clock(), {}
    for _, b in pairs(self.breakers) do
        if b.retry_at > now then list[#list + 1] = b end
    end
    table.sort(list, function(a, b) return a.retry_at < b.retry_at end)
    return list
end

--- La fonte (o il gateway, o la rete) ha risposto per questo capitolo: i suoi
-- interruttori si chiudono e il suo contatore di attese riparte da zero.
function Queue:_close(job)
    for _, scope in ipairs(self:_scopes(job)) do self.breakers[scope] = nil end
    job.waits = nil
end

--- Ambito colpito da un errore di rete: senza rete il dispositivo intero; un gateway
-- che non risponde tutte le fonti che lo usano; altrimenti la fonte del capitolo.
function Queue:_error_scope(job, err)
    local offline = self.offline or require("tascabile/network/status").offline
    if offline() then return "network" end
    -- UPSTREAM_*: the gateway answered, the source behind it did not (only that source waits)
    if err.kind == "gateway" and not tostring(err.code or ""):match("^UPSTREAM_") then return "gateway" end
    local entry = self.ctx.library:get(job.key)
    return "source:" .. (entry and entry.source or "?")
end

local function scope_name(self, scope)
    if scope == "network" then return "La rete" end
    if scope == "gateway" then return "Il Network Gateway" end
    local id = scope:match("^source:(.*)$")
    local ok, source = pcall(self.ctx.source, self.ctx, id)
    return ok and type(source) == "table" and source.name or id
end

--- Nessun capitolo può partire: `waiting` descrive l'attesa più breve e un solo
-- timer riprova a quell'ora. Senza attese `waiting` è nil.
function Queue:_idle()
    self.waiting = nil
    if self.current then return end
    local now, first = self.clock(), nil
    for _, job in ipairs(self.store.data.jobs) do
        if job.state == "queued" and not job.prefetch and (job.interactive or not self.paused) then
            local b = self:_blocked(job, now)
            if b and (not first or b.retry_at < first.retry_at) then first = b end
        end
    end
    if not first then return end
    self.waiting = {
        scope = first.scope, gateway = first.scope == "gateway", network = first.scope == "network",
        name = first.name, message = first.message, attempts = first.failures, retry_at = first.retry_at,
    }
    local token = {}
    self.wake_token = token
    local ok, UIManager = pcall(require, "ui/uimanager")
    if not self.schedule and ok and UIManager and UIManager.scheduleIn then
        UIManager:scheduleIn(math.max(1, first.retry_at - now), function()
            if self.wake_token == token then self:start() end
        end)
    end
end

--- Toglie il segno di lettura immediata (lettura annullata): il capitolo resta in
-- coda come download normale, quindi fermo se la coda è in pausa.
function Queue:drop_interactive(key, chapter_id)
    local job = self:find(key, chapter_id)
    if job and job.interactive then
        job.interactive = nil
        -- nobody waits for it any more: without the network it waits like the others
        self:_take_callback(job)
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
    if self.current and not self.current.job.prefetch then
        local p = self:progress()
        local ok = type(p) == "table" and tonumber(p.total) and p.total > 0 and tonumber(p.done)
        return self.current.job, ok and { done = p.done, total = p.total } or self.current.job.partial
    end
    for _, job in ipairs(self.store.data.jobs) do
        if job.state == "queued" and job.partial and not job.prefetch then return job, job.partial end
    end
    return nil
end

function Queue:_fail(job, err, cb)
    if job.prefetch then
        -- T-8: nobody asked for it: no error to show, no pause, no wait
        local _, index = self:find(job.key, job.chapter)
        if index then table.remove(self.store.data.jobs, index) end
        self:_remove_work(job)
        self:_notify({ type = "change" })
        return self:_continue()
    end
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
    job.early = nil
    if not job.temporary then self.batch_done = (self.batch_done or 0) + 1 end
    if cb then self:pin_file(info.path) end
    self:_notify({ type = "done", job = job, info = info })
    if cb then
        pcall(cb, info)
        self:unpin_file(info.path)
    end
    if info.temporary and (not cb or self.pins[info.path]) then self:evict_online() end
    self:_continue()
end

--- 0.40.0: a download failed because its source was missing (a file that did not load)
-- goes back in the queue when the source is there again, for example
-- after a restart with the file repaired. A source taken out (MangaDot) stays failed.
function Queue:_requeue_sources_back()
    for _, job in ipairs(self.store.data.jobs) do
        if job.state == "failed" and job.error_kind == "source_missing" then
            local entry = self.ctx.library:get(job.key)
            if entry and self.ctx:source(entry.source) then
                job.state, job.error, job.error_kind = "queued", nil, nil
                self.store:mark_dirty()
            end
        end
    end
end

function Queue:start()
    if not self.ctx.update_installing then self:_give_way() end
    -- paused: _next_job only returns a chapter asked for reading (N-07)
    if self.current or self.ctx.update_installing then return end
    self:_requeue_sources_back()
    local job = self:_next_job()
    if job and job.prefetch and not self:_can_prefetch() then
        -- T-8: the network went away (or the switch was turned off) while it was in line
        self:drop_prefetch()
        job = nil
    end
    if not job then return self:_idle() end
    self.waiting, self.wake_token = nil, nil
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
        local Registry = require("tascabile/sources/registry")
        local message = Registry.gone_message(entry.source) or "Fonte non disponibile."
        local kind = not Registry.retired(entry.source) and "source_missing" or nil
        return self:_fail(job, { message = message, kind = kind }, self:_take_callback(job))
    end
    job.state = "running"
    job.error = nil
    local progress_path = ctx.data_dir .. "/cache/progress-"
        .. require("tascabile/storage/online_names").chapter_code(job.key, job.chapter) .. ".lua"
    -- T-7: open in part from the cache, then asked as a download: it ends in the cache and
    -- _complete copies it among the downloads
    local temporary = job.temporary or (job.early and text.is_inside(ctx:online_dir(), job.early)) or nil
    local root = temporary and ctx:online_dir() or ctx:download_dir()
    local dest
    if temporary then
        dest = root .. "/" .. require("tascabile/storage/online_names").file_name(job.key, job.chapter)
    else
        dest = Worker.chapter_path(root, entry, chapter)
    end
    -- asked again with its cancelled early copy still open in the reader: that file stays until
    -- the new one is there to take its place (`open_early`, `_place`)
    local lingering = self.promoted_cache[dest] and self.pins[dest] and not ctx.library:find_by_path(dest)
    if not lingering then self:_drop_promoted() end
    -- T-7: a new try of a chapter open in part ends in the same file
    dest = job.early or lingering and dest or self:_available_path(dest)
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
    local current = { job = job, progress_path = progress_path, dest = dest, root = root,
        work = Worker.work_path(ctx:work_dir(), job.key, job.chapter), split = worker_job.spreads == "split",
        min_free = (worker_job.settings.min_free_mb or 200) * 1024 * 1024,
        max_image = (worker_job.settings.max_image_mb or 30) * 1024 * 1024 }
    self.current = current
    if not job.early then
        self.early_files[dest] = nil
        os.remove(dest .. ".anteprima")
        -- a mark left by another session: no early copy now, the worker finishes by itself
        os.remove(Worker.early_mark(current.work))
    end
    if (job.early or lingering) and fs.mkdirp(current.work) then
        fs.write_atomic(Worker.early_mark(current.work), "1", { sync = false })
    end
    -- the gateway this chapter talks to: a status read by the worker is remembered
    -- only if the configuration did not change in the meantime (§9)
    local gateway_at_start = ctx.gateway
    self:_notify({ type = "start", job = job })
    if self.current ~= current then return end
    current.handle = Async.run(function()
        return Worker.download(worker_job)
    end, function(info, err)
        if self.current == current then self:_forget_worker() end
        -- /v1/status read again by the worker: remembered here, not in the chapter data
        local gateway_status = (type(info) == "table" and info.gateway_status) or (type(err) == "table" and err.gateway_status)
        if type(info) == "table" then info.gateway_status = nil end
        if type(err) == "table" then err.gateway_status = nil end
        if gateway_status and ctx.remember_gateway_status and ctx.gateway == gateway_at_start then
            pcall(ctx.remember_gateway_status, ctx, gateway_status)
        end
        if self.current ~= current then return end
        local partial = not info and self:_partial(progress_path)
        os.remove(progress_path)
        self.current = nil
        local cb = self:_take_callback(job)
        if not info then
            job.partial = partial or job.partial
            local waitable = Queue.waits_for_network(err)
            -- an answer of the source (even an error of its own): its scopes are up
            if not waitable then self:_close(job) end
            if waitable and not job.prefetch and not cb and (job.early or not job.interactive)
                and self:_wait(job, err) then return end
            return self:_fail(job, err, cb)
        end
        self:_close(job)
        info.at, info.temporary = self.clock(), temporary or nil
        local split_at = info.split_at
        info.split_at = nil
        local early = self.early_files[info.path]
        local placed, place_err = self:_place(info)
        if not placed then
            self:_drop_early(job)
            return self:_fail(job, { kind = "fs", message = tostring(place_err) }, cb)
        end
        if early and info.size and fs.size(info.path) ~= info.size then
            -- never seen: the early copy took the place of the finished chapter. It has
            -- placeholders inside: not a downloaded chapter
            self:_drop_early(job)
            return self:_fail(job, { kind = "integrity", message = "Il capitolo non è stato salvato per intero." }, cb)
        end
        local registered, register_err = ctx.library:set_download(job.key, job.chapter, info)
        if not registered then
            -- T-12: a CBZ nobody knows about would stay forever (and come back as «(2)»)
            if info.path then self:_remove_unregistered(info.path) end
            return self:_fail(job, { kind = "fs", message = register_err }, cb)
        end
        if early then early:finish(info.pages, split_at) end
        if temporary then self:_remember_name(info.path, job, info.at) end
        self:_complete(job, info, cb)
    end)
    -- a real subprocess (a pid): noted while it runs (in-process runs end before here)
    if self.current == current and current.handle and current.handle.pid then
        self:_note_worker(current.handle.pid)
    end
end

--- 0.37.3: di chi è un file della cache, anche dopo che la cache lo cancella (la
-- Cronologia di LibriMela).
function Queue:_remember_name(path, job, at)
    local ctx = self.ctx
    if not path or type(ctx.online_names) ~= "function" then return end
    local ok, saved, err = pcall(function()
        local chapter = ctx.library:find_chapter(job.key, job.chapter)
        local label = chapter and (chapter.label and tostring(chapter.label)
            or (chapter.number and ("Capitolo " .. tostring(chapter.number)))) or nil
        return ctx:online_names():remember(path, job.key, job.chapter, at, label)
    end)
    if not ok or not saved then
        require("tascabile/util/log").warn("mappa della cache online non salvata:", tostring(ok and err or saved))
    end
end

-- ------------------------------------------------ leggere mentre scarica (T-7) --

--- Pagine arrivate del capitolo, in corso o interrotto: { done, total } o nil.
function Queue:_arrived(job)
    local current = self.current
    if current and current.job == job then return self:_partial(current.progress_path) end
    return job.partial
end

--- L'anteprima aperta con questo percorso, o nil.
function Queue:early(path)
    return path and self.early_files[path] or nil
end

--- Apre in anticipo il capitolo in corso, quando ha almeno `need` pagine da leggere (una
-- doppia pagina divisa ne vale due, come nella posizione di lettura): restituisce il
-- percorso dell'anteprima da leggere, o nil se non è ancora il momento (o se lo spazio
-- non basta: allora si aspetta il capitolo intero, come prima della 0.49.0).
function Queue:open_early(key, chapter_id, need)
    local current = self.current
    local job = current and current.job
    if not job or job.key ~= key or job.chapter ~= chapter_id then return nil end
    local p = self:_arrived(job)
    -- all here: the finished chapter comes in a moment
    if not p or p.done >= p.total then return nil end
    local ready = p.done
    for i = 1, current.split and p.done or 0 do
        if fs.is_file((Worker.split_paths(current.work, i))) then ready = ready + 1 end
    end
    if ready < math.max(need or 1, 1) then return nil end
    local path = current.dest
    local early = self.early_files[path]
    if early then
        if p.total > early.total and not early:grow(p.total) then return nil end
        if not early:extend(p.done) then return nil end
    else
        local lingering = self.promoted_cache[path] and not self.ctx.library:find_by_path(path)
        if fs.exists(path) and not lingering or current.early_refused then return nil end
        -- pages, early copy and finished CBZ live together for a while; before each page
        -- the worker wants room for the largest image (check_space)
        local free = fs.free_space(current.root)
        local bytes = 0
        for _, page in pairs(Worker.present_pages(current.work)) do
            bytes = bytes + (fs.size(current.work .. "/" .. page.name) or 0)
        end
        local whole = bytes / p.done * p.total
        if free and free - (whole - bytes) - whole - math.max(whole, current.max_image) < current.min_free then
            current.early_refused = true
            return nil
        end
        if lingering then
            os.remove(path)
            self.promoted_cache[path] = nil
            self.store:mark_dirty()
        end
        local Early = require("tascabile/downloads/early")
        local err
        early, err = Early.create({ path = path, work = current.work, done = p.done, total = p.total, split = current.split,
            still = function()
                local now = self:_arrived(job)
                return self.current == current and now ~= nil and now.done < now.total
            end })
        if not early then
            require("tascabile/util/log").warn("anteprima del capitolo non creata:", tostring(err))
            return nil
        end
        early.key, early.chapter = key, chapter_id
        self.early_files[path] = early
        job.early = path
        if job.temporary then self:_remember_name(path, job, self.clock()) end
    end
    -- the reader is on its own from here: the end of the download opens nothing
    self:_take_callback(job)
    self:_notify({ type = "change", job = job })
    return path
end

--- Porta nell'anteprima le pagine arrivate, se c'è almeno la numero `need`. true: il
-- documento si può ricaricare (con l'anteprima cresciuta o con il capitolo completo).
function Queue:extend_early(path, need)
    local early = self.early_files[path]
    if not early then return nil end
    if early.complete then return true end
    local job = self:find(early.key, early.chapter)
    local p = job and self:_arrived(job)
    if not p or p.done < need or p.done >= p.total then return nil end
    -- the source added pages since the early copy was made
    if p.total > early.total and not early:grow(p.total) then return nil end
    return early:extend(p.done)
end

--- Il capitolo finito prende il posto della sua anteprima. Lo fa il processo del lettore,
-- che subito dopo riapre il documento: sulla memoria del Kindle le pagine del file
-- sostituito non si leggono più e resterebbero bianche.
function Queue:_place(info)
    local part = info.part
    info.part = nil
    if not part then return true end
    local ok, err = fs.replace(part, info.path)
    if not ok then
        os.remove(part)
        return nil, err
    end
    fs.sync_dir(info.path)
    if self.promoted_cache[info.path] then
        self.promoted_cache[info.path] = nil
        self.store:mark_dirty()
    end
    return true
end

--- Toglie l'anteprima di un capitolo (annullato, tolto dalla coda, o KOReader riavviato).
-- Se è aperta nel lettore resta finché si chiude il libro: tolta subito, sul Kindle anche
-- le pagine già arrivate diventerebbero bianche.
function Queue:_drop_early(job)
    local path = job.early
    if not path then return end
    job.early = nil
    local early = self.early_files[path]
    if early then early:close() end
    self.early_files[path] = nil
    if text.is_inside(self.ctx:online_dir(), path) or text.is_inside(self.ctx:download_dir(), path) then
        if self.pins[path] and fs.exists(path) and not self.ctx.library:find_by_path(path) then
            self.promoted_cache[path] = true
            self.store:mark_dirty()
        else
            self:_remove_unregistered(path)
        end
        os.remove(path .. ".anteprima")
        os.remove(path .. ".part")
    end
end

--- La cartella di lavoro di un capitolo, con le pagine parziali.
function Queue:_remove_work(job)
    local work = Worker.work_path(self.ctx:work_dir(), job.key, job.chapter)
    if fs.is_dir(work) then fs.remove_tree(work, self.ctx:work_dir()) end
end

-- ------------------------------------------- il capitolo successivo da solo (T-8) --

--- Toglie il capitolo preparato da solo, se non è finito.
function Queue:drop_prefetch()
    local jobs = self.store.data.jobs
    for i = #jobs, 1, -1 do
        local job = jobs[i]
        if job.prefetch then
            if self.current and self.current.job == job then self:_stop_current() end
            table.remove(jobs, i)
            self:_remove_work(job)
        end
    end
end

--- Interruttore acceso e rete già presente.
function Queue:_can_prefetch()
    local offline = self.offline or require("tascabile/network/status").offline
    return self.ctx.settings:get("prepare_next") and not offline() or false
end

--- L'interruttore «Prepara il capitolo successivo»: spento, ferma anche quello in corso.
function Queue:set_prepare_next(on)
    self.ctx.settings:set("prepare_next", on)
    if on then return end
    self:drop_prefetch()
    self:_notify({ type = "change" })
    self:start()
end

--- Prepara nella cache un capitolo che nessuno ha chiesto: dopo tutti gli altri, mai con
-- la coda in pausa o senza rete (non la accende), uno solo alla volta, senza avvisi se
-- non riesce. `size`: byte del capitolo in lettura, per non riempire la cache.
function Queue:prefetch(key, chapter_id, size)
    local ctx = self.ctx
    if self.paused or not self:_can_prefetch() then return false end
    if self:find(key, chapter_id) or ctx.library:download(key, chapter_id) then return false end
    local entry = ctx.library:get(key)
    if not entry or entry.source == "local" or not ctx:source(entry.source) then return false end
    local limit = (ctx.settings:get("online_cache_mb") or 0) * 1024 * 1024
    if limit <= 0 or (size or 0) * 2 > limit then return false end
    self:drop_prefetch()
    local jobs = self.store.data.jobs
    jobs[#jobs + 1] = { key = key, chapter = chapter_id, state = "queued", temporary = true, prefetch = true,
        added_at = self.clock() }
    self:_notify({ type = "change" })
    self:start()
    return true
end

--- Rete, gateway o fonte irraggiungibili: l'ambito colpito si ferma fino al prossimo
-- tentativo e il capitolo torna in coda con le pagine già scaricate. false se il
-- capitolo ha già aspettato WAIT_LIMIT_ONLINE volte con il dispositivo in rete: allora
-- fallisce, ma l'ambito resta fermo (il capitolo seguente non riprova subito).
function Queue:_wait(job, err)
    local scope = self:_error_scope(job, err)
    local b = self.breakers[scope] or { scope = scope, failures = 0, name = scope_name(self, scope) }
    b.failures = b.failures + 1
    b.retry_at = self.clock() + (Queue.WAIT_RETRY[b.failures] or Queue.PROBE_INTERVAL)
    b.message = err.message
    self.breakers[scope] = b
    if scope ~= "network" then
        job.waits = (job.waits or 0) + 1
        if job.waits > Queue.WAIT_LIMIT_ONLINE then
            job.waits = nil
            return false
        end
    end
    job.state = "queued"
    job.error, job.error_kind = nil, nil
    self:_notify({ type = "waiting", job = job, err = err })
    self:_continue()
    return true
end

--- La rete è tornata (risveglio, Wi-Fi) o l'utente ha scelto «Riprova ora»: un nuovo
-- tentativo adesso per ogni ambito fermo (uno per volta, come sempre). false se la
-- coda non era in attesa.
function Queue:network_back()
    if not self.waiting then return false end
    local now = self.clock()
    self.breakers.network = nil
    for _, b in pairs(self.breakers) do b.retry_at = math.min(b.retry_at, now) end
    self.waiting, self.wake_token = nil, nil
    self:_notify({ type = "change" })
    self:start()
    return true
end

--- Indirizzo o token del gateway cambiati: l'attesa del gateway di prima non vale più.
function Queue:gateway_changed()
    if not self.breakers.gateway then return false end
    self.breakers.gateway = nil
    for _, job in ipairs(self.store.data.jobs) do
        if job.state == "queued" then job.waits = nil end
    end
    self.waiting, self.wake_token = nil, nil
    self:_notify({ type = "change" })
    self:start()
    return true
end

function Queue:_continue()
    if not self:_next_job() then return self:_idle() end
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

--- Comandi dell'utente: le attese ripartono da zero (ripresa controllata).
local function reset_waits(self)
    self.waiting, self.wake_token = nil, nil
    self.breakers = {}
    for _, job in ipairs(self.store.data.jobs) do job.waits = nil end
end

--- Toglie un file della coda che la Libreria non conosce (mai un download registrato).
function Queue:_remove_unregistered(path)
    if not fs.exists(path) then return end
    if self.ctx.library:find_by_path(path) then return end
    os.remove(path)
end

--- Ferma il capitolo in corso (T-12): il worker viene fermato anche mentre scrive lo
-- zip (.part) o subito dopo la rinomina finale, prima che l'esito arrivi. Quei file
-- non sono registrati da nessuna parte: si tolgono, così non restano né tornano come
-- «(2)». Le pagine nella cartella di lavoro restano per la ripresa.
function Queue:_stop_current()
    local current = self.current
    if not current then return end
    if current.handle then current.handle:cancel() end
    self:_forget_worker()
    os.remove(current.progress_path)
    if current.dest then
        os.remove(current.dest .. ".part")
        if not current.job.early and not self.promoted_cache[current.dest] then
            self:_remove_unregistered(current.dest)
        end
    end
    self.current = nil
end

function Queue:pause()
    reset_waits(self)
    self.paused = true
    self.store.data.paused = true
    -- a chapter being prepared for reading goes on: only background downloads stop
    local current = self.current
    local finished = false
    if current and current.dest and not self.ctx.library:find_by_path(current.dest) then
        if current.job.early or self.promoted_cache[current.dest] then
            -- the finished CBZ waits next to the early copy, the work folder already gone
            finished = fs.is_file(current.dest .. ".part") and not fs.is_dir(current.work)
        else
            finished = fs.is_file(current.dest)
        end
    end
    if finished and not current.job.interactive then
        -- revisione della 0.34.0: the final rename is done, so the CBZ is complete and
        -- verified by the worker; its result arrives within a second. Stopping now would
        -- throw it away (and the pages are already gone): it finishes, is registered, and
        -- then the queue stays paused (_next_job gives nothing more).
        require("tascabile/util/log").info("pausa: il capitolo in corso è già finito, si registra prima di fermarsi")
    elseif current and not current.job.interactive then
        local job = current.job
        -- the pages already fetched stay in the work folder and are reused on resume
        -- (Worker.download): remember how far it got, for the Download screen (§27)
        job.partial = self:_partial(self.current.progress_path) or job.partial
        self:_stop_current()
        job.state = "queued"
    end
    self:_notify({ type = "pause" })
end

function Queue:resume()
    reset_waits(self)
    self.paused = false
    self.store.data.paused = false
    for _, job in ipairs(self.store.data.jobs) do
        if job.state == "failed" and PAUSING_ERRORS[job.error_kind or ""] then job.state = "queued" end
    end
    self:_notify({ type = "resume" })
    self:start()
end

function Queue:retry_failed()
    reset_waits(self)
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
    if self.current and self.current.job == job then self:_stop_current() end
    table.remove(self.store.data.jobs, index)
    self:_take_callback(job)
    self:_drop_early(job)
    self:_remove_work(job)
    self:_notify({ type = "cancel" })
    self:_continue()
end

--- Avanzamento complessivo dei download (non delle letture online): `done` capitoli
-- finiti da quando la coda si è riempita, `total` = finiti + ancora da fare (in corso
-- e in attesa, non quelli non riusciti). Torna a zero quando la coda si svuota.
function Queue:overall()
    local pending = 0
    for _, job in ipairs(self.store.data.jobs) do
        if job.state ~= "failed" and not job.temporary then pending = pending + 1 end
    end
    if pending == 0 then self.batch_done = 0 end
    local done = self.batch_done or 0
    return { done = done, total = done + pending }
end

--- Toglie i capitoli non riusciti. Restituisce quanti avevano pagine parziali, cancellate
-- con loro (file temporanei, non dell'utente: l'avviso lo dice, 0.43.3).
function Queue:clear_finished()
    local jobs = self.store.data.jobs
    local partial = 0
    for i = #jobs, 1, -1 do
        local job = jobs[i]
        if job.state == "failed" then
            table.remove(jobs, i)
            self:_drop_early(job)
            -- T-13: the pages kept to resume it go too (up to a whole chapter)
            local work = Worker.work_path(self.ctx:work_dir(), job.key, job.chapter)
            if fs.is_dir(work) then
                fs.remove_tree(work, self.ctx:work_dir())
                partial = partial + 1
            end
        end
    end
    self:_notify({ type = "clear" })
    return partial
end

-- The file of a chapter and its reference; the caller saves and tells the screens.
function Queue:_delete_file(key, chapter_id)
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
    return lib:set_download(key, chapter_id, nil)
end

--- Elimina un capitolo scaricato (i progressi di lettura restano).
function Queue:delete_download(key, chapter_id)
    local removed, err = self:_delete_file(key, chapter_id)
    if not removed then return nil, err end
    local saved, save_err = self.ctx.library:save()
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

--- Molte eliminazioni insieme: `fn(delete)` chiama `delete(key, chapter)` per ognuna;
-- conteggi, salvataggio e avviso alle schermate una volta sola, alla fine. Restituisce il
-- numero di rimozioni riuscite e l'eventuale primo errore.
function Queue:_delete_many(fn)
    local lib, removed, first_err = self.ctx.library, 0, nil
    lib:batch(function()
        fn(function(key, chapter_id)
            local ok, err = self:_delete_file(key, chapter_id)
            if ok then removed = removed + 1 else first_err = first_err or err end
            return ok
        end)
    end)
    if removed > 0 then
        local saved, save_err = lib:save()
        if not saved then first_err = first_err or save_err end
        self:_notify({ type = "delete" })
    end
    return removed, first_err
end

--- Elimina i download permanenti che corrispondono al filtro. Restituisce
-- il numero di rimozioni riuscite e l'eventuale primo errore.
function Queue:delete_downloads(key, filter)
    local targets = permanent_downloads(self, key, filter)
    return self:_delete_many(function(delete)
        for _, target in ipairs(targets) do delete(target[1], target[2]) end
    end)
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

--- Le serie che possono avere copie temporanee (C4). Prima, per saperlo, si apriva e si
-- teneva in memoria l'elenco dei capitoli di ogni serie con un file. I conteggi della
-- serie bastano, se tornano con l'indice dei file; se no si guarda dentro.
function Queue:_cache_keys()
    local lib, refs, keys = self.ctx.library, {}, {}
    for _, ref in pairs(lib.data.paths) do refs[ref.key] = (refs[ref.key] or 0) + 1 end
    for key, n in pairs(refs) do
        local entry = lib.data.series[key]
        if not entry or (entry.cached_count or 0) > 0 or (entry.missing_count or 0) > 0
            or n ~= (entry.offline_count or -1) then
            keys[#keys + 1] = key
        end
    end
    return keys
end

--- Capitoli nella cache della lettura online: numero e spazio (byte).
function Queue:cache_size()
    local lib, n, bytes = self.ctx.library, 0, 0
    for _, key in ipairs(self:_cache_keys()) do
        for _, info in pairs(lib:peek_chapter_data(key).downloads or {}) do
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
    local n = #self:jobs()
    self:_stop_current()
    for i = #jobs, 1, -1 do
        local job = jobs[i]
        self:_take_callback(job)
        self:_drop_early(job)
        self:_remove_work(job)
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
    self:_drop_promoted()
    for _, key in ipairs(self:_cache_keys()) do
        for chapter_id, info in pairs(lib:peek_chapter_data(key).downloads or {}) do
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
    return self:_delete_many(function(delete)
        for _, item in ipairs(items) do
            if item.path and (total > limit or limit == 0 or self.discard_after_use[item.path]) then
                if self.pins[item.path] then
                    if limit == 0 then self.discard_after_use[item.path] = true end
                elseif delete(item.key, item.chapter) then
                    self.discard_after_use[item.path] = nil
                    total = total - item.size
                end
            end
        end
    end)
end

return Queue
