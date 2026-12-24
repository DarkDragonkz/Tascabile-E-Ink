--[[--
Tracciamento AniList: capitoli letti e stati di lettura nei due sensi, con le
regole decise dall'utente l'08/12/2026.

- Solo manga (anche fuori dalla Libreria). Una serie con più fonti è un'opera:
  il suo «capitolo» è il numero più alto letto su tutte le fonti
  (Library:work_progress); il tracciamento sta nella fonte principale.
- Avanti in automatico: a fine capitolo (o segnando letto) l'avanzamento parte da
  solo; offline resta in una coda salvata e parte appena c'è rete.
- Indietro sempre con conferma, da entrambe le parti: il Kindle che torna da 150 a 0,
  AniList che risulta più indietro di prima, uno stato che scende (completato →
  in lettura → da leggere).
- In conflitto vince il più avanti. Rileggere un capitolo vecchio non cambia niente.
- AniList si legge all'apertura di Tascabile (una richiesta per tutta la lista).

Per ogni serie (`entry.tracking` nella fonte principale):
- `media`: id AniList; `title`, `chapters`: dati di AniList; `via`: "link"
  (dalla pagina della fonte) o "search" (scelto a mano);
- `synced` / `synced_status`: ultimo valore uguale sui due lati;
- `remote` / `remote_status`: ultimo valore letto da AniList, `checked_at`;
- `hold` / `status_hold`: il Kindle è rimasto indietro per scelta («Lascia»): non
  si chiede di nuovo e non si rimette avanti da solo.
Coda e domande in sospeso: `anilist_sync.lua`; token: storage/anilist_account.lua.
]]

local AniList = require("tascabile/network/anilist")
local Account = require("tascabile/storage/anilist_account")
local Async = require("tascabile/network/async")
local Store = require("tascabile/storage/store")
local Works = require("tascabile/storage/works")

local Tracker = {}
Tracker.__index = Tracker

Tracker.PULL_EVERY = 10 * 60

function Tracker.new(opts)
    local self = setmetatable({
        library = opts.library, http = opts.http, dir = opts.dir,
        clock = opts.clock or os.time, online_probe = opts.online,
        make_client = opts.client, soon = opts.soon,
        listeners = {},
        pull_waiters = {}, -- on_done of the requests that arrived during a pull (T-20)
        pushed_at = {}, -- media id -> push_gen of the last saved push (T-04), this session only
    }, Tracker)
    self.account = Account.open(opts.dir)
    self.store = Store.open({
        path = opts.dir .. "/anilist_sync.lua", schema = 1, clock = self.clock,
        migrations = { [1] = function(d) d.queue = d.queue or {} d.pending = d.pending or {} end },
        defaults = function() return { _schema = 0 } end,
    })
    self.data = self.store.data
    self.data.queue = type(self.data.queue) == "table" and self.data.queue or {}
    self.data.pending = type(self.data.pending) == "table" and self.data.pending or {}
    self.listener = function(kind, key, info) self:on_library_event(kind, key, info) end
    self.library:on_event(self.listener)
    return self
end

function Tracker:logged_in()
    return self.account:logged_in()
end

function Tracker:client()
    if self.make_client then return self.make_client(self.account:logged_in() and self.account:token() or nil) end
    return AniList.new({ http = self.http, token = self.account:logged_in() and self.account:token() or nil })
end

--- Avvisa chi mostra il tracciamento (la scheda della serie si ridisegna).
function Tracker:on_change(fn) self.listeners[#self.listeners + 1] = fn end

function Tracker:off_change(fn)
    for i, f in ipairs(self.listeners) do
        if f == fn then table.remove(self.listeners, i) return end
    end
end

function Tracker:_changed()
    for _, fn in ipairs(self.listeners) do pcall(fn) end
end

--- Libreria e coda AniList su disco. nil, errore se una delle due non riesce (T-18):
-- l'errore va nel registro (Store:save) e in `last_error`, che la schermata mostra.
function Tracker:save()
    local ok1, e1 = self.library:save()
    local ok2, e2 = self.store:save()
    if not ok1 or not ok2 then
        local err = (not ok1 and e1) or e2
        self.last_error = "Salvataggio non riuscito: " .. tostring(err)
        require("tascabile/util/log").warn("AniList: salvataggio non riuscito:", tostring(err))
        return nil, err
    end
    return true
end

--- Solo la coda AniList, dopo un'azione singola; l'esito va nel registro.
function Tracker:_save_queue()
    local ok, err = self.store:save()
    if not ok then
        self.last_error = "Salvataggio non riuscito: " .. tostring(err)
        require("tascabile/util/log").warn("AniList: coda non salvata:", tostring(err))
    end
    return ok, err
end

-- ------------------------------------------------------------ serie --

--- Fonte principale della serie e la sua chiave.
function Tracker:entry(key)
    local p = self.library:primary_key(key)
    return self.library:get(p), p
end

function Tracker:tracking(key)
    local e = self:entry(key)
    return e and e.tracking or nil
end

--- Id AniList letto dalle pagine delle fonti dell'opera (MangaWorld e WeebCentral
-- mettono il collegamento ad AniList nella scheda).
function Tracker:known_media(key)
    for _, k in ipairs(self.library:members(key)) do
        local e = self.library:get(k)
        if e and e.anilist_id then return e.anilist_id, e.source end
    end
    return nil
end

--- Collega la serie a un manga di AniList (`media`: id o { id, title, chapters }).
function Tracker:track(key, media, via)
    local e, p = self:entry(key)
    if not (e and Works.linkable(e)) then return nil, "solo i manga si collegano ad AniList" end
    if type(media) ~= "table" then media = { id = tonumber(media) } end
    if not tonumber(media.id) then return nil, "manga AniList non valido" end
    local old = e.tracking
    e.tracking = { media = tonumber(media.id), title = media.title, chapters = media.chapters, via = via or "link" }
    if old and old.media ~= e.tracking.media then self:_drop_queue(old.media) end
    e.tracking_off = nil
    self.library.store:mark_dirty()
    self:sync(p)
    self:_changed()
    return e.tracking
end

--- Scollega da AniList: la voce su AniList resta com'è; qui non si sincronizza più
-- (e non si ricollega da sola).
function Tracker:untrack(key)
    local e, p = self:entry(key)
    if not (e and e.tracking) then return end
    self:_drop_queue(e.tracking.media)
    e.tracking = nil
    e.tracking_off = true
    for i = #self.data.pending, 1, -1 do
        if self.data.pending[i].key == p then table.remove(self.data.pending, i) end
    end
    self.library.store:mark_dirty()
    self.store:mark_dirty()
    self:save()
    self:_changed()
end

function Tracker:_drop_queue(media)
    if media then self.data.queue[tostring(media)] = nil self.store:mark_dirty() end
end

--- Collegamento automatico (anche fuori dalla Libreria): con l'accesso fatto e l'id
-- AniList nella pagina della fonte, la prima lettura collega la serie.
function Tracker:_auto_track(p)
    local e = self.library:get(p)
    if not self:logged_in() or e.tracking or e.tracking_off then return false end
    local media = self:known_media(p)
    if not media then return false end
    e.tracking = { media = media, via = "link" }
    self.library.store:mark_dirty()
    return true
end

-- ---------------------------------------------------- cambi sul Kindle --

function Tracker:on_library_event(kind, key, info)
    if self.applying or not (kind == "read" or kind == "status" or kind == "chapters") then return end
    local e, p = self:entry(key)
    if not (e and Works.linkable(e)) then return end
    if kind == "read" then
        if not e.tracking and not (info.value and self:_auto_track(p)) then return end
        self:_local_progress(p, info)
    elseif kind == "status" then
        if e.tracking then self:_local_status(p, info) end
    elseif kind == "chapters" then
        if e.tracking then self:_catch_up(p) end
    end
end

function Tracker:_local_progress(p, info)
    local e = self.library:get(p)
    local t = e.tracking
    local n = self.library:work_progress(p)
    local s = t.synced
    -- reading on after «Lascia»: still behind AniList by choice, from here
    if t.hold and n > t.hold and s and n < s then t.hold = n end
    if s == nil or n > s then
        t.hold = nil
        if n > 0 then self:_enqueue(p, { progress = n }) else self:_unqueue(t, "progress", true) end
        return
    end
    local op = self.data.queue[tostring(t.media)]
    if n == s and op and op.progress and tonumber(t.remote) and t.remote < s then
        -- AniList itself had gone back and the Kindle's chapter was on its way there («Tieni»):
        -- it still has to go, up to here
        if op.progress ~= n then self:_enqueue(p, { progress = n, force_progress = op.force_progress }) end
        return
    end
    -- back to what AniList has (a chapter marked by mistake offline, then unmarked): what
    -- was waiting is no longer true and must not go
    self:_unqueue(t, "progress", n == s)
    if n < s and info.value == false and t.hold ~= n then
        self:_ask({ kind = "local_back", key = p, from = s, to = n })
    end
end

function Tracker:_local_status(p, info)
    local e = self.library:get(p)
    local t = e.tracking
    local new = AniList.FROM_LOCAL[info.value or ""]
    if not new or not e.in_library then return end
    if t.synced_status == new then
        if t.remote_status == nil or t.remote_status == new then return self:_unqueue(t, "status", true) end
        -- AniList itself had gone back to another status and this one was on its way («Tieni»)
        local op = self.data.queue[tostring(t.media)]
        if op and op.status then self:_enqueue(p, { status = new, force_status = true }) end
        return
    end
    if t.synced_status and AniList.rank(new) < AniList.rank(t.synced_status) then
        self:_unqueue(t, "status")
        if t.status_hold ~= new then
            self:_ask({ kind = "local_status_back", key = p, from = t.synced_status, to = new })
        end
    else
        t.status_hold = nil
        self:_enqueue(p, { status = new })
    end
end

--- Capitoli appena elencati (una serie importata da AniList, una fonte nuova): le
-- letture di AniList arrivano anche qui, se il Kindle non è indietro per scelta.
function Tracker:_catch_up(p)
    local t = self.library:get(p).tracking
    local remote = tonumber(t.synced) or 0
    if t.hold or remote <= self.library:work_progress(p) then return end
    self.applying = true
    local ok = pcall(self.library.mark_read_upto_number, self.library, p, remote)
    self.applying = false
    if ok then self.library.store:mark_dirty() end
end

-- -------------------------------------------------------------- coda --

--- Mette in coda un invio (uno per manga: l'ultimo vince). `fields`: progress,
-- status, force_progress, force_status (dopo una conferma: anche all'indietro).
function Tracker:_enqueue(p, fields, no_flush)
    local e = self.library:get(p)
    local t = e and e.tracking
    if not t then return end
    local id = tostring(t.media)
    local op = self.data.queue[id] or { media = t.media }
    op.key = p
    op.at = self.clock()
    self.seqs = self.seqs or {}
    op.seq = (tonumber(op.seq) or self.seqs[id] or 0) + 1
    -- a new change is a new try: the count and the wait of the old one do not apply
    op.failures, op.retry_at = nil, nil
    if fields.progress ~= nil then op.progress, op.force_progress = fields.progress, fields.force_progress end
    if fields.status ~= nil then
        op.status, op.force_status, op.expect_status = fields.status, fields.force_status, t.synced_status
        op.auto_status = nil
    end
    -- a progress with no status yet: the status of the Library (reading by default)
    if op.status == nil and op.progress and op.progress > 0 and not t.synced_status then
        op.status = e.in_library and AniList.FROM_LOCAL[e.reading_status or ""] or "CURRENT"
        if op.status == "PLANNING" then op.status = "CURRENT" end
        op.auto_status = true -- only there to go with the progress
    end
    self.data.queue[id] = op
    self.store:mark_dirty()
    -- T-18: inside a loop (`no_flush`: the reconcile of pull and sync) only in
    -- memory, the caller saves once at the end; a single action writes once
    if not no_flush then
        self:_save_queue()
        self:flush_soon()
    end
end

--- Toglie dalla coda il capitolo o lo stato (`what`) che non serve più mandare: il Kindle
-- è tornato a ciò che AniList ha già. Una modifica confermata dall'utente (force_*) resta,
-- salvo con `all`.
function Tracker:_unqueue(t, what, all)
    local id = tostring(t.media)
    local op = self.data.queue[id]
    if not op or op[what] == nil or (op["force_" .. what] and not all) then return end
    op[what], op["force_" .. what] = nil, nil
    if what == "status" then op.expect_status, op.auto_status = nil, nil
    elseif op.auto_status then op.status, op.expect_status, op.auto_status = nil, nil, nil end
    -- a new number: the answer to a send already on its way is not about this any more
    op.seq = (tonumber(op.seq) or 0) + 1
    self.seqs = self.seqs or {}
    self.seqs[id] = op.seq
    if op.progress == nil and op.status == nil then self.data.queue[id] = nil end
    self.store:mark_dirty()
    self:_save_queue()
end

--- Invio tra un attimo: a fine capitolo la libreria finisce di salvare prima, e più
-- cambi vicini (stato e capitolo) partono insieme.
function Tracker:flush_soon()
    if self.soon then return self.soon(function() self:flush() end) end
    local ok, UIManager = pcall(require, "ui/uimanager")
    if not (ok and type(UIManager) == "table" and UIManager.scheduleIn) then return self:flush() end
    if self.flush_scheduled then return end
    self.flush_scheduled = function()
        self.flush_scheduled = nil
        self:flush()
    end
    UIManager:scheduleIn(1, self.flush_scheduled)
end

function Tracker:queued(key)
    local t = self:tracking(key)
    return t and self.data.queue[tostring(t.media)] or nil
end

function Tracker:queue_size()
    local n = 0
    for _ in pairs(self.data.queue) do n = n + 1 end
    return n
end

--- Rete disponibile senza chiedere di accendere il Wi-Fi (a fine capitolo non si
-- interrompe la lettura: offline l'invio resta in coda).
function Tracker:_online()
    if self.online_probe then return self.online_probe() end
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if not ok or type(NetworkMgr) ~= "table" then return true end
    local probe = NetworkMgr.isConnected or NetworkMgr.isOnline
    if type(probe) ~= "function" then return true end
    local ok_p, online = pcall(probe, NetworkMgr)
    return ok_p and online and true or false
end

--- Invii in un sottoprocesso: per ogni manga si legge la voce su AniList e si
-- salva solo se il Kindle è più avanti (o dopo una conferma). Solo rete: niente
-- libreria qui dentro.
function Tracker.push(client, user, ops)
    local out = { results = {} }
    if not user then
        local viewer, err = client:viewer()
        if not viewer then return nil, err end
        user, out.user = viewer, viewer
    end
    for _, op in ipairs(ops) do
        local r = { media = op.media, key = op.key, seq = op.seq }
        local remote, err = client:list_entry(user.id, op.media)
        if remote == nil then
            r.err = err
            out.results[#out.results + 1] = r
            if type(err) == "table" and err.kind == "unauthorized" then out.unauthorized = true break end
            -- T-17: AniList asks to slow down: the others wait for the next occasion
            if type(err) == "table" and err.kind == "rate_limited" then out.rate_limited = true break end
        else
            r.remote = remote
            local rp = remote and remote.progress or 0
            local rs = remote and remote.status or nil
            local fields = {}
            if op.progress and (op.force_progress or op.progress > rp) then fields.progress = op.progress end
            if op.status and op.status ~= rs and (op.force_status or rs == op.expect_status
                or AniList.rank(op.status) >= AniList.rank(rs)) then
                fields.status = op.status
            end
            if not remote and fields.progress and not fields.status then fields.status = "CURRENT" end
            if next(fields) then
                local saved, serr = client:save(op.media, fields)
                if saved then
                    r.saved, r.sent = saved, fields
                else
                    r.err = serr
                    local kind = type(serr) == "table" and serr.kind
                    if kind == "unauthorized" or kind == "rate_limited" then
                        out[kind] = true
                        out.results[#out.results + 1] = r
                        break
                    end
                end
            end
            out.results[#out.results + 1] = r
        end
    end
    return out
end

-- ------------------------------------------------------------ annulla --

--- A-8: un cambio di letture in blocco che si può ancora annullare. Finché non arriva
-- `release` l'invio per quest'opera resta in coda (e le domande aspettano); `restore`
-- rimette coda, collegamento e domande di quest'opera come prima: AniList non ha
-- ricevuto niente, come se nulla fosse successo.
function Tracker:hold(key)
    local copy = require("tascabile/util/serialize").copy
    local e, p = self:entry(key)
    local snap = { key = p, held = true, tracking = e and copy(e.tracking), ops = {}, pending = {} }
    for id, op in pairs(self.data.queue) do
        if op.key == p then snap.ops[id] = copy(op) end
    end
    for _, item in ipairs(self.data.pending) do
        if item.key == p then snap.pending[#snap.pending + 1] = copy(item) end
    end
    self.held = self.held or {}
    self.held[p] = (self.held[p] or 0) + 1
    return snap
end

--- Fine dell'attesa: gli invii trattenuti partono (`quiet`: senza farli partire).
function Tracker:release(snap, quiet)
    if not (snap and snap.held) then return end
    snap.held = false
    local n = (self.held and self.held[snap.key] or 1) - 1
    self.held[snap.key] = n > 0 and n or nil
    if quiet then return end
    if next(self.held) == nil then self:_show_pending() end
    self:flush_soon()
end

function Tracker:restore(snap)
    if not snap then return end
    local copy = require("tascabile/util/serialize").copy
    self:release(snap, true)
    local e = self.library:get(snap.key)
    if e then
        e.tracking = copy(snap.tracking)
        self.library.store:mark_dirty()
    end
    for id, op in pairs(self.data.queue) do
        if op.key == snap.key then self.data.queue[id] = nil end
    end
    for id, op in pairs(snap.ops) do self.data.queue[id] = copy(op) end
    local pending = {}
    for _, item in ipairs(self.data.pending) do
        if item.key ~= snap.key then pending[#pending + 1] = item end
    end
    for _, item in ipairs(snap.pending) do pending[#pending + 1] = copy(item) end
    self.data.pending = pending
    self.store:mark_dirty()
    self:_save_queue()
    self:_changed()
    if not self.held or next(self.held) == nil then self:_show_pending() end
    -- 0.46.1 (revisione, problema 8): the queue as it was may hold a change released
    -- before this hold (a first «Segna tutto» not sent yet): it goes now, not at the next chance
    if next(snap.ops) ~= nil and not (self.held and self.held[snap.key]) then self:flush_soon() end
end

function Tracker:flush(on_done)
    local now = self.clock()
    local ops = {}
    local held = self.held or {}
    for _, op in pairs(self.data.queue) do
        -- revisione della 0.35.0: after an error AniList is asked again only later
        -- A-8: a change that can still be undone waits
        if not (tonumber(op.retry_at) and op.retry_at > now) and not held[op.key or ""] then
            local copy = {}
            for k, v in pairs(op) do copy[k] = v end
            ops[#ops + 1] = copy
        end
    end
    if self.flushing or not self:logged_in() or #ops == 0 or not self:_online() then
        if on_done then on_done(nil) end
        return
    end
    self.flushing = true
    local client, user = self:client(), self.account:user()
    Async.run(function() return Tracker.push(client, user, ops) end, function(result, err)
        self.flushing = false
        self:_after_push(result, err)
        if on_done then on_done(result, err) end
    end)
end

--- Errori che vengono da AniList e non dalla rete (quelli di rete non si contano mai).
-- Solo `not_found` (manga unito o tolto da AniList) è permanente: `api` e `invalid`
-- possono venire da un guasto passeggero del server (revisione della 0.35.0) e la voce
-- resta in coda, con un'attesa crescente fra un tentativo e l'altro.
local COUNTED = { api = true, not_found = true, invalid = true }
local PERMANENT = { not_found = true }
Tracker.MAX_FAILURES = 3
Tracker.RETRY_WAIT = { 60, 300, 900, 3600 } -- secondi; poi sempre l'ultimo

local function field_names(op)
    if op.status and op.progress then return "Stato e capitolo", "inviati" end
    if op.status then return "Stato", "inviato" end
    return "Capitolo letto", "inviato"
end

--- T-17: un invio non riuscito resta in coda. Dopo un errore di AniList si riprova più
-- tardi; dopo `MAX_FAILURES` errori permanenti la voce si toglie e l'utente lo sa
-- (avviso nella finestra di Tascabile, schermata AniList e registro).
function Tracker:_push_failed(id, op, r)
    local msg = type(r.err) == "table" and r.err.message or tostring(r.err)
    self.last_error = msg
    local kind = type(r.err) == "table" and r.err.kind
    if not (op and op.seq == r.seq and COUNTED[kind or ""]) then return end
    op.failures = (tonumber(op.failures) or 0) + 1
    if not PERMANENT[kind] or op.failures < Tracker.MAX_FAILURES then
        local waits = Tracker.RETRY_WAIT
        op.retry_at = self.clock() + waits[math.min(op.failures, #waits)]
        return
    end
    self.data.queue[id] = nil
    local e = self:entry(r.key)
    local title = e and e.title or ("manga " .. id)
    local what, sent = field_names(op)
    self.last_error = what .. " di «" .. title .. "» non " .. sent .. " ad AniList: " .. msg
    require("tascabile/util/log").warn("AniList: invio tolto dalla coda dopo", op.failures, "errori:", msg)
    self.data.pending[#self.data.pending + 1] = { kind = "dropped", key = r.key, title = title,
        what = what, sent = sent, message = msg }
end

function Tracker:_unauthorized()
    self.account:mark_expired()
    self.last_error = AniList.MESSAGES.unauthorized
end

function Tracker:_after_push(result, err)
    if not result then
        if type(err) == "table" and err.kind == "unauthorized" then self:_unauthorized() end
        self.last_error = type(err) == "table" and err.message or tostring(err)
        self:_changed()
        return
    end
    if result.user then self.account:set_user(result.user) end
    if result.unauthorized then self:_unauthorized() end
    local sent, failed = {}, false
    for _, r in ipairs(result.results or {}) do
        local id = tostring(r.media)
        local op = self.data.queue[id]
        sent[id] = r.seq
        if r.err then failed = true end
        if not r.err then
            if op and op.seq == r.seq then self.data.queue[id] = nil end
            -- T-21: the series may have changed primary source since the enqueue
            local e, p = self:entry(r.key)
            local t = e and e.tracking
            if t and t.media == r.media then
                if r.saved then
                    -- T-15: synced only for what was really sent; the rest (AniList
                    -- further on) is the reconcile's job
                    local sent_fields = r.sent or {}
                    if sent_fields.progress ~= nil then t.synced, t.hold = r.saved.progress, nil end
                    if sent_fields.status ~= nil then t.synced_status, t.status_hold = r.saved.status, nil end
                    -- T-04: a list read before this moment is old for this manga
                    self.push_gen = (self.push_gen or 0) + 1
                    self.pushed_at[id] = self.push_gen
                end
                self:_reconcile(p, r.saved or r.remote)
                -- unmarked on the Kindle while it was being sent: ask, as after any send
                local n = self.library:work_progress(p)
                if r.sent and r.sent.progress and not (op and op.seq == r.seq) and t.synced and n < t.synced
                    and t.hold ~= n then
                    self:_ask({ kind = "local_back", key = p, from = t.synced, to = n })
                end
                -- the same for a status put back meanwhile
                local mine = AniList.FROM_LOCAL[e.reading_status or ""]
                if r.sent and r.sent.status and not (op and op.seq == r.seq) and mine and e.in_library
                    and t.synced_status and AniList.rank(mine) < AniList.rank(t.synced_status)
                    and t.status_hold ~= mine then
                    self:_ask({ kind = "local_status_back", key = p, from = t.synced_status, to = mine })
                end
            end
        else
            self:_push_failed(id, op, r)
        end
    end
    if not failed and not result.unauthorized then self.last_error = nil end -- AniList answers again
    self.store:mark_dirty()
    self:save()
    self:_changed()
    self:_show_pending()
    -- changes that arrived while sending (or after a reconcile) go now; after an
    -- error the queue waits for the next occasion
    if not failed and not result.unauthorized then
        for id, op in pairs(self.data.queue) do
            if sent[id] ~= op.seq then return self:flush_soon() end
        end
    end
end

-- ------------------------------------------------------- da AniList --

--- T-04: vero se un invio per questo manga è finito dopo `gen` (la lettura della
-- lista partita prima è vecchia: `synced` viene già dalla risposta dell'invio).
function Tracker:_pushed_since(media, gen)
    return (self.pushed_at[tostring(media)] or 0) > gen
end

--- Confronta la voce di AniList (`remote`: { progress, status } o false se il
-- manga non è nella lista) con il Kindle e applica le regole.
function Tracker:_reconcile(p, remote)
    local lib = self.library
    local e = lib:get(p)
    local t = e and e.tracking
    if not t then return end
    local now = self.clock()
    local r = remote and tonumber(remote.progress) or 0
    local rs = remote and remote.status or nil
    if remote and remote.info then
        t.title = remote.info.title or t.title
        t.chapters = remote.info.chapters or t.chapters
    end
    t.remote, t.remote_status, t.checked_at = r, rs, now
    local n = lib:work_progress(p)
    local s, ss = t.synced, t.synced_status
    local push = {}

    -- chapters
    if s == nil then
        -- first time: the furthest wins, no question
        if r > n and not t.hold then self:_apply_forward(p, r) n = lib:work_progress(p) end
        t.synced = r
        if n > r then push.progress = n end
    elseif r > s then
        -- moved on AniList since the last time: forward here too
        if r > n then self:_apply_forward(p, r) n = lib:work_progress(p) end
        t.synced, t.hold = r, nil
        if n > r then push.progress = n end
    elseif r < s then
        -- AniList went back: ask before going back here
        if n > r then
            self:_ask({ kind = "remote_back", key = p, remote = r, remote_status = rs, kindle = n, from = s })
        else
            t.synced = r
        end
    elseif n > s then
        push.progress = n
    end

    -- statuses (not on the list yet: the next progress adds it with the Library's status)
    if rs ~= ss and not (ss == nil and not remote) then
        if ss == nil or AniList.rank(rs) >= AniList.rank(ss) then
            t.synced_status = rs
            local wanted = rs and AniList.TO_LOCAL[rs]
            if wanted and e.in_library and e.reading_status ~= wanted then
                local local_rank = AniList.rank(AniList.FROM_LOCAL[e.reading_status or ""])
                if ss == nil and local_rank > AniList.rank(rs) then
                    -- first time and the Kindle is further on: the Kindle wins
                    push.status = AniList.FROM_LOCAL[e.reading_status]
                else
                    self.applying = true
                    pcall(lib.set_status, lib, p, wanted)
                    self.applying = false
                end
            end
        else
            self:_ask({ kind = "remote_status_back", key = p, from = ss, to = rs,
                current = AniList.FROM_LOCAL[e.reading_status or ""] })
        end
    elseif ss and e.in_library then
        -- revisione della 0.35.0: AniList as last sent, but the Library's status is another
        -- one (a send dropped or lost): it goes again, as the chapters do with n > s.
        -- Not a lower status (that one asks first) nor one left behind by choice.
        -- Revisione della 0.36.0: never when the Library already says what AniList says
        -- (REPEATING is «reading» here, like CURRENT): the user's choice on AniList stays.
        local mine = AniList.FROM_LOCAL[e.reading_status or ""]
        if mine and mine ~= ss and AniList.TO_LOCAL[ss] ~= e.reading_status
            and t.status_hold ~= mine and AniList.rank(mine) >= AniList.rank(ss) then
            push.status = mine
        end
    end
    lib.store:mark_dirty()
    -- whoever reconciles sends the queue afterwards (pull, sync, a finished push)
    if push.progress or push.status then self:_enqueue(p, push, true) end
end

function Tracker:_apply_forward(p, n)
    self.applying = true
    pcall(self.library.mark_read_upto_number, self.library, p, n)
    self.applying = false
end

--- Lettura della lista all'apertura di Tascabile (al massimo ogni 10 minuti, solo
-- se c'è già rete). Poi gli invii in coda. `opts.force`: subito («Sincronizza ora»).
-- `opts.read_only` (A-7, apertura di un capitolo dal lettore): solo la lettura, la
-- coda resta per la prossima occasione (fine capitolo, rete che torna, finestra).
function Tracker:pull(opts)
    opts = opts or {}
    local function done(...)
        if opts.on_done then opts.on_done(...) end
        local waiters = self.pull_waiters
        self.pull_waiters = {}
        for _, fn in ipairs(waiters) do pcall(fn, ...) end
    end
    if self.pulling then
        -- T-20: one is running already (the automatic one at the opening): its
        -- result serves this request too
        if opts.on_done then self.pull_waiters[#self.pull_waiters + 1] = opts.on_done end
        return
    end
    if not self:logged_in() then return done(nil) end
    if not self:_online() then return done(nil, { kind = "offline" }) end
    local now = self.clock()
    if not opts.force and self.data.pulled_at and now - self.data.pulled_at < Tracker.PULL_EVERY then
        if not opts.read_only then self:flush() end
        return done(nil)
    end
    self.pulling = true
    local started = self.push_gen or 0
    local client, user = self:client(), self.account:user()
    Async.run(function()
        local out = {}
        local u = user
        if not u then
            local viewer, err = client:viewer()
            if not viewer then return nil, err end
            u, out.user = viewer, viewer
        end
        local coll, err = client:collection(u.id)
        if not coll then return nil, err end
        out.collection = coll
        return out
    end, function(result, err)
        self.pulling = false
        if not result then
            if type(err) == "table" and err.kind == "unauthorized" then self:_unauthorized() end
            self.last_error = type(err) == "table" and err.message or tostring(err)
            self:_changed()
            return done(nil, err)
        end
        if result.user then self.account:set_user(result.user) end
        self.data.pulled_at = self.clock()
        self.collection = result.collection
        self.last_error = nil
        for key, e in pairs(self.library.data.series) do
            if e.tracking and not self.library:is_secondary(key) and not self:_pushed_since(e.tracking.media, started) then
                local remote = result.collection[e.tracking.media] or result.collection[tostring(e.tracking.media)]
                self:_reconcile(key, remote or false)
            end
        end
        self.store:mark_dirty()
        self:save()
        if not opts.read_only then self:flush() end
        self:_changed()
        self:_show_pending()
        done(result.collection)
    end)
end

--- Sincronizza una serie sola (dopo il collegamento o «Sincronizza ora»).
function Tracker:sync(key, on_done)
    local t = self:tracking(key)
    if not t or not self:logged_in() or not self:_online() then
        if on_done then on_done(nil) end
        return
    end
    local _, p = self:entry(key)
    local client, user = self:client(), self.account:user()
    local media = t.media
    local started = self.push_gen or 0
    Async.run(function()
        local out = {}
        local u = user
        if not u then
            local viewer, err = client:viewer()
            if not viewer then return nil, err end
            u, out.user = viewer, viewer
        end
        local remote, err = client:list_entry(u.id, media)
        if remote == nil then return nil, err end
        out.remote = remote
        if not out.remote then out.info = client:media_by_id(media) end
        return out
    end, function(result, err)
        if not result then
            if type(err) == "table" and err.kind == "unauthorized" then self:_unauthorized() end
            self.last_error = type(err) == "table" and err.message or tostring(err)
        else
            if result.user then self.account:set_user(result.user) end
            self.last_error = nil
            local e = self.library:get(p)
            if e and e.tracking and e.tracking.media == media and not self:_pushed_since(media, started) then
                if result.info then
                    e.tracking.title = e.tracking.title or result.info.title
                    e.tracking.chapters = e.tracking.chapters or result.info.chapters
                end
                self:_reconcile(p, result.remote)
            end
            self:save()
            self:flush()
        end
        self:_changed()
        self:_show_pending()
        if on_done then on_done(result, err) end
    end)
end

-- ----------------------------------------------------------- conferme --

function Tracker:_ask(item)
    for _, p in ipairs(self.data.pending) do
        if p.kind == item.kind and p.key == item.key then
            for k, v in pairs(item) do p[k] = v end
            self.store:mark_dirty()
            return self:_show_pending()
        end
    end
    self.data.pending[#self.data.pending + 1] = item
    self.store:mark_dirty()
    self:_save_queue()
    self:_show_pending()
end

function Tracker:pending_count()
    return #self.data.pending
end

--- Chi mostra le domande: `ui(question, item, answer)` con answer(scelta) (App).
function Tracker:attach(ui)
    self.ui = ui
    self:_show_pending()
end

function Tracker:detach(ui)
    if self.ui == ui then self.ui = nil self.asking = false end
end

function Tracker:_show_pending()
    if self.asking or not self.ui then return end
    -- A-8: no question over an «Annulla» still on screen
    if self.held and next(self.held) ~= nil then return end
    local item = self.data.pending[1]
    if not item then return end
    local q = self:question(item)
    if not q then
        table.remove(self.data.pending, 1)
        return self:_show_pending()
    end
    self.asking = true
    self.ui(q, item, function(choice)
        self.asking = false
        for i, p in ipairs(self.data.pending) do
            if p == item then table.remove(self.data.pending, i) break end
        end
        self:answer(item, choice)
        self.store:mark_dirty()
        self:save()
        self:_changed()
        self:_show_pending()
    end)
end

local function chapter(n) return "Cap. " .. tostring(math.floor(tonumber(n) or 0)) end

local function status_label(status)
    return status and AniList.LABELS[status] or "non in lista"
end

--- Testo della domanda: { title, text, buttons = { { id, text } … } }.
function Tracker:question(item)
    local e = self:entry(item.key)
    if not (e and e.tracking) then return nil end
    local title = e.title or "La serie"
    if item.kind == "remote_back" then
        local local_status = AniList.FROM_LOCAL[e.reading_status or ""] or "CURRENT"
        return {
            title = title .. " è tornato indietro su AniList",
            text = "Su AniList risulta " .. chapter(item.remote) .. " · " .. status_label(item.remote_status)
                .. ", su questo Kindle " .. chapter(item.kindle) .. " · " .. status_label(local_status)
                .. ". Vuoi ricominciare anche qui?\nSe tieni il Kindle, AniList torna a " .. chapter(item.kindle)
                .. ". Le letture di ogni capitolo restano salvate in Tascabile fino a che non ricominci.",
            buttons = { { id = "restart", text = "Ricomincia da " .. math.floor(item.remote) },
                        { id = "keep", text = "Tieni " .. chapter(item.kindle) } },
        }
    elseif item.kind == "local_back" then
        return {
            title = "Riportare AniList indietro?",
            text = "Su AniList " .. title .. " passerebbe da " .. chapter(item.from) .. " a " .. chapter(item.to)
                .. ".\nI capitoli sul Kindle sono già segnati come non letti. Se annulli, AniList resta a "
                .. chapter(item.from) .. ".",
            buttons = { { id = "lower", text = "Riporta a " .. math.floor(item.to) },
                        { id = "keep", text = "Lascia " .. math.floor(item.from) } },
        }
    elseif item.kind == "remote_status_back" then
        return {
            title = title .. ": stato tornato indietro su AniList",
            text = "Su AniList lo stato è passato da «" .. status_label(item.from) .. "» a «" .. status_label(item.to)
                .. "». Vuoi lo stesso stato anche qui?",
            buttons = { { id = "apply", text = "Usa «" .. status_label(item.to) .. "»" },
                        { id = "keep", text = "Tieni «" .. status_label(item.current or item.from) .. "»" } },
        }
    elseif item.kind == "dropped" then
        return {
            title = item.what .. " di «" .. tostring(item.title or title) .. "» non " .. item.sent .. " ad AniList",
            text = tostring(item.message) .. "\nAniList ha risposto con lo stesso errore " .. Tracker.MAX_FAILURES
                .. " volte: l'invio è stato tolto dalla coda. Su questo Kindle non cambia nulla; puoi"
                .. " aggiornare la voce dal sito di AniList o collegare di nuovo la serie.",
            buttons = { { id = "ok", text = "OK" } },
        }
    elseif item.kind == "local_status_back" then
        return {
            title = "Riportare indietro lo stato su AniList?",
            text = "Su AniList " .. title .. " passerebbe da «" .. status_label(item.from) .. "» a «"
                .. status_label(item.to) .. "». Se annulli, AniList resta «" .. status_label(item.from) .. "».",
            buttons = { { id = "lower", text = "Cambia su AniList" }, { id = "keep", text = "Lascia su AniList" } },
        }
    end
    return nil
end

--- Applica la risposta (nil: «Annulla»).
function Tracker:answer(item, choice)
    local lib = self.library
    local e, p = self:entry(item.key)
    local t = e and e.tracking
    if not t then return end
    item.key = p
    if item.kind == "local_back" then
        if choice == "lower" then
            self:_enqueue(item.key, { progress = item.to, force_progress = true })
        else
            t.hold = item.to
        end
    elseif item.kind == "remote_back" then
        if choice == "restart" then
            self.applying = true
            pcall(lib.mark_unread_above_number, lib, item.key, item.remote)
            self.applying = false
            t.synced, t.hold = item.remote, nil
        elseif choice == "keep" then
            self:_enqueue(item.key, { progress = lib:work_progress(item.key), force_progress = true })
        end
    elseif item.kind == "remote_status_back" then
        if choice == "apply" then
            t.synced_status = item.to
            local wanted = item.to and AniList.TO_LOCAL[item.to]
            if wanted and e.in_library then
                self.applying = true
                pcall(lib.set_status, lib, item.key, wanted)
                self.applying = false
            end
        elseif choice == "keep" and item.current then
            self:_enqueue(item.key, { status = item.current, force_status = true })
        end
    elseif item.kind == "local_status_back" then
        if choice == "lower" then
            self:_enqueue(item.key, { status = item.to, force_status = true })
        else
            t.status_hold = item.to
        end
    end
    lib.store:mark_dirty()
end

-- ------------------------------------------------------------ testi --

--- Riga del Tracking nella scheda della serie, oppure nil se non è collegata.
function Tracker:describe(key)
    local e, p = self:entry(key)
    local t = e and e.tracking
    if not t then return nil end
    local status = t.synced_status or t.remote_status
    local title = "AniList · " .. (status and AniList.LABELS[status] or "collegato")
    local parts = {}
    local n = self.library:work_progress(p)
    local total = tonumber(t.chapters)
    parts[#parts + 1] = chapter(n) .. (total and total > 0 and (" di " .. total) or "")
    if not self:logged_in() then
        parts[#parts + 1] = self.account:token() and "accedi di nuovo" or "accedi per sincronizzare"
    elseif self:queued(p) then
        parts[#parts + 1] = "invio in coda"
    elseif t.checked_at then
        parts[#parts + 1] = "sincronizzato alle " .. os.date("%H:%M", t.checked_at)
    end
    return { title = title, subtitle = table.concat(parts, " · "), media = t.media,
             title_short = "AniList · " .. chapter(n), short = chapter(n) }
end

return Tracker
