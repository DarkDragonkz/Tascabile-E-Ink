--[[--
Esecuzione di lavori di rete in un sottoprocesso, senza bloccare la UI.

Stesso schema di `Trapper:dismissableRunInSubprocess` di KOReader, ma senza
coroutine e senza finestra modale: il processo principale controlla il
sottoprocesso con `UIManager:scheduleIn` e riceve il risultato serializzato
da una pipe. Il lavoro può essere annullato (SIGKILL) in qualsiasi momento.

Regole per i lavori (`task`):
- solo rete e filesystem, nessuna modifica della libreria o della UI
  (il sottoprocesso ha una copia della memoria: le modifiche andrebbero perse);
- restituiscono `risultato, errore` con soli dati serializzabili.

Senza `ffi/util.runInSubProcess` (es. nei test) il lavoro gira in modo
sincrono con lo stesso contratto.
]]

local serialize = require("tascabile/util/serialize")

local Async = {}

local function scheduler()
    local ok, UIManager = pcall(require, "ui/uimanager")
    if ok then return UIManager end
    return nil
end

local function subprocess_api()
    local ok, ffiutil = pcall(require, "ffi/util")
    if ok and ffiutil and ffiutil.runInSubProcess and ffiutil.isSubProcessDone then return ffiutil end
    return nil
end

Async.force_sync = false
-- tests only: an error in a callback goes up again (a failed check there must fail the test)
Async.raise_callback_errors = false

--- Avvia `task`. `on_done(result, err)` viene chiamato nel processo principale.
-- @return handle con `:cancel()` e `.done`
--- Testo inviato dal sottoprocesso: esito di `pcall(task)` serializzato.
-- NOTE: not `ok and err or {...}`: with ok = true and err = nil that yields the crash
-- table, and every successful task came back with a fake error (found in the KOReader
-- emulator on 30/11/2026: the search screen showed "table: 0x…" instead of results).
function Async.payload(ok, result, err)
    local failure
    if ok then failure = err else failure = { kind = "crash", message = tostring(result) } end
    local sok, encoded = pcall(serialize.encode, { ok = ok, result = ok and result or nil, err = failure })
    if sok then return encoded end
    return serialize.encode({ ok = false, err = { kind = "crash", message = "risultato non serializzabile" } })
end

function Async.run(task, on_done, opts)
    opts = opts or {}
    local handle = { done = false, cancelled = false }
    handle.cancel = function() handle.cancelled = true end
    local ffiutil = (not Async.force_sync and not opts.sync) and subprocess_api() or nil
    local UIManager = scheduler()

    local function finish(result, err)
        if handle.done or handle.cancelled then return end
        handle.done = true
        if not on_done then return end
        -- the callback runs in a UIManager task, which KOReader does not protect: an
        -- error here would close KOReader (T-02). Kept on the handle and logged.
        local ok, why = xpcall(function() on_done(result, err) end, debug.traceback)
        if not ok then
            handle.error = tostring(why)
            local has_logger, logger = pcall(require, "logger")
            if has_logger and logger then logger.err("Tascabile: errore in una callback di rete:", handle.error) end
            if Async.raise_callback_errors then error(why, 0) end
        end
    end

    if not ffiutil or not UIManager then
        local ok, result, err = pcall(task)
        if not ok then finish(nil, { kind = "crash", message = tostring(result) })
        else finish(result, err) end
        return handle
    end

    local pid, read_fd = ffiutil.runInSubProcess(function(_, write_fd)
        ffiutil.writeToFD(write_fd, Async.payload(pcall(task)), true)
    end, true)

    if not pid then
        finish(nil, { kind = "crash", message = "Impossibile avviare il processo di rete." })
        return handle
    end
    handle.pid = pid -- T-11: the download queue notes it, to stop it after a restart

    local interval = 0.1
    local checks = 0
    local poll
    local function collect_later()
        local function collect()
            if ffiutil.isSubProcessDone(pid) then
                if read_fd then ffiutil.readAllFromFD(read_fd) read_fd = nil end
            else
                if read_fd and ffiutil.getNonBlockingReadSize(read_fd) ~= 0 then
                    ffiutil.readAllFromFD(read_fd)
                    read_fd = nil
                end
                UIManager:scheduleIn(3, collect)
            end
        end
        UIManager:scheduleIn(1, collect)
    end

    poll = function()
        if handle.cancelled then return end
        checks = checks + 1
        if checks % 10 == 0 then interval = math.min(interval * 2, 0.8) end
        local has_data = read_fd and ffiutil.getNonBlockingReadSize(read_fd) ~= 0
        local exited = ffiutil.isSubProcessDone(pid)
        if has_data or exited then
            local raw = read_fd and ffiutil.readAllFromFD(read_fd) or ""
            read_fd = nil
            if not exited then ffiutil.isSubProcessDone(pid, true) end
            local data = serialize.decode(raw)
            if type(data) ~= "table" then
                finish(nil, { kind = "crash", message = "Il processo di rete si è interrotto." })
            elseif data.ok then
                finish(data.result, data.err)
            else
                finish(nil, data.err)
            end
            return
        end
        UIManager:scheduleIn(interval, poll)
    end
    UIManager:scheduleIn(interval, poll)

    handle.cancel = function()
        if handle.done or handle.cancelled then return end
        handle.cancelled = true
        UIManager:unschedule(poll)
        ffiutil.terminateSubProcess(pid)
        collect_later()
    end
    return handle
end

return Async
