-- Tracciamento AniList (core/tracker.lua) con un AniList finto: avanti in
-- automatico, indietro con conferma, coda offline, stati nei due sensi.
local T = require("t")
local Library = require("tascabile/storage/library")
local Tracker = require("tascabile/core/tracker")
local AniList = require("tascabile/network/anilist")
local Account = require("tascabile/storage/anilist_account")
local model = require("tascabile/core/model")
local fs = require("tascabile/util/fs")

local TOKEN = "eyJhbGciOiJSUzI1NiJ9.eyJzdWIiOiIxMjMifQ.c2lnbmF0dXJlLWRpLXByb3Zh"

local function chapters(prefix, from, to)
    local list = {}
    for n = from, to do list[#list + 1] = { id = prefix .. n, label = "Capitolo " .. n, number = n } end
    return model.normalize_chapters(list, "asc", "manga")
end

--- AniList finto: la lista dell'utente in memoria, le richieste contate.
local function fake_server()
    local server = { list = {}, calls = {}, user = { id = 7, name = "lettore" }, fail = nil }
    function server.client()
        local c = {}
        local function call(name)
            server.calls[#server.calls + 1] = name
            if server.fail then return nil, server.fail end
            return true
        end
        function c.viewer() local ok, err = call("viewer") if not ok then return nil, err end return server.user end
        function c.list_entry(_, _, media)
            local ok, err = call("list_entry")
            if not ok then return nil, err end
            local e = server.list[media]
            if not e then return false end
            return { media = media, progress = e.progress, status = e.status }
        end
        function c.save(_, media, fields)
            local ok, err = call("save")
            if not ok then return nil, err end
            local e = server.list[media] or { progress = 0 }
            if fields.progress then e.progress = fields.progress end
            if fields.status then e.status = fields.status end
            server.list[media] = e
            return { media = media, progress = e.progress, status = e.status }
        end
        function c.collection()
            local ok, err = call("collection")
            if not ok then return nil, err end
            local out = {}
            for media, e in pairs(server.list) do out[media] = { media = media, progress = e.progress, status = e.status } end
            return out
        end
        function c.media_by_id(_, id) return { id = id, title = "Berserk", chapters = 380 } end
        return c
    end
    return server
end

local function setup(name, opts)
    opts = opts or {}
    local dir = T.tmpdir(name)
    local clock = { t = 1000 }
    local lib = Library.open(dir .. "/library", { clock = function() return clock.t end })
    local server = fake_server()
    local net = { online = true }
    local account = Account.open(dir)
    if opts.login ~= false then account:set_token(TOKEN, server.user) end
    local tracker = Tracker.new({
        library = lib, dir = dir, clock = function() return clock.t end,
        online = function() return net.online end,
        client = function(token) return token and server.client() or server.client() end,
        soon = function(fn) fn() end,
    })
    local questions = {}
    tracker:attach(function(q, item, answer) questions[#questions + 1] = { q = q, item = item, answer = answer } end)
    local mw = lib:upsert({ source = "mangaworld", id = "1/berserk", title = "Berserk", lang = "it", kind = "manga",
        anilist_id = 30002 }).key
    lib:set_chapters(mw, chapters("mw", 1, 20))
    lib:add(mw)
    return { lib = lib, tracker = tracker, server = server, net = net, clock = clock, mw = mw, questions = questions, dir = dir }
end

--- Risponde «Annulla» a tutte le domande in sospeso.
local function drain(env)
    while #env.questions > 0 do table.remove(env.questions, 1).answer(nil) end
end

local function answer(env, choice)
    local q = table.remove(env.questions, 1)
    T.ok(q, "c'è una domanda")
    q.answer(choice)
    return q
end

T.test("AniList: token, file anilist.txt e stati", function()
    T.ok(AniList.valid_token(TOKEN))
    T.eq(AniList.valid_token("non un token"), false)
    -- 0.38.0: the client id was only for the QR login (removed in 0.37.5): its line is
    -- ignored, never taken for the token, and nothing else is returned
    local token, other = Account.parse_file("# dal PC\nclient_id=1234\ntoken=" .. TOKEN .. "\n")
    T.eq(token, TOKEN)
    T.eq(other, nil)
    T.eq((Account.parse_file("client_id=1234\n" .. TOKEN .. "\n")), TOKEN, "la riga client_id non è il token")
    T.eq(Account.client_id, nil)
    T.eq(Account.set_client_id, nil)
    T.eq(AniList.authorize_url, nil)
    -- an account file of 0.37.x with a client id: logging out keeps what is not the account
    local old = T.tmpdir("anilist-old")
    fs.write_atomic(old .. "/anilist.lua", 'return {client_id=1234,token="' .. TOKEN .. '",user_id=7,user_name="x"}')
    local acc = Account.open(old)
    T.ok(acc:logged_in())
    acc:clear()
    local again = Account.open(old)
    T.eq(again:token(), nil)
    T.eq(again:user(), nil)
    T.eq(again.data.client_id, 1234, "il dato vecchio resta com'era")
    T.eq((Account.parse_file("https://anilist.co/api/v2/oauth/pin#access_token=" .. TOKEN .. "&token_type=Bearer")), TOKEN)
    local dir = T.tmpdir("anilist-txt")
    fs.write_atomic(dir .. "/anilist.txt", TOKEN .. "\n")
    local account = Account.open(dir)
    local msg = account:import_file(dir, AniList.valid_token)
    T.contains(msg, "importato")
    T.eq(fs.exists(dir .. "/anilist.txt"), false, "il file con il token si elimina")
    T.ok(account:logged_in())
    T.eq(msg:find(TOKEN, 1, true), nil, "il messaggio non contiene il token")
    T.ok(AniList.rank("COMPLETED") > AniList.rank("CURRENT"))
    T.ok(AniList.rank("PAUSED") == AniList.rank("CURRENT"), "in pausa non è «indietro»")
    T.eq(AniList.FROM_LOCAL.paused, "PAUSED")
end)

T.test("AniList: a fine capitolo l'avanzamento parte da solo (collegamento dal link della fonte)", function()
    local env = setup("tracker-forward")
    env.lib:set_progress(env.mw, "mw5", 10, 10)
    local e = env.lib:get(env.mw)
    T.ok(e.tracking, "collegata da sola con l'id AniList della pagina")
    T.eq(e.tracking.media, 30002)
    T.eq(env.server.list[30002].progress, 5)
    T.eq(env.server.list[30002].status, "CURRENT")
    T.eq(e.tracking.synced, 5)
    T.eq(env.tracker:queue_size(), 0)
    -- rereading an old chapter changes nothing
    local calls = #env.server.calls
    env.lib:set_progress(env.mw, "mw2", 10, 10)
    T.eq(#env.server.calls, calls, "rileggere un capitolo vecchio: nessun invio")
    T.eq(env.server.list[30002].progress, 5)
end)

T.test("AniList: offline resta in coda e parte con la rete; AniList più avanti vince", function()
    local env = setup("tracker-offline")
    env.net.online = false
    env.lib:set_progress(env.mw, "mw3", 10, 10)
    T.eq(env.tracker:queue_size(), 1, "in coda")
    T.eq(env.server.list[30002], nil)
    -- meanwhile on the phone: chapter 9
    env.server.list[30002] = { progress = 9, status = "CURRENT" }
    env.net.online = true
    env.tracker:flush()
    T.eq(env.server.list[30002].progress, 9, "il Kindle più indietro non abbassa AniList")
    T.ok(env.lib:is_read(env.mw, "mw9"), "AniList più avanti: letti anche qui")
    T.eq(env.lib:is_read(env.mw, "mw10"), false)
    T.eq(env.tracker:queue_size(), 0)
    -- the queue survives a restart
    env.net.online = false
    env.lib:set_progress(env.mw, "mw12", 10, 10)
    local again = Tracker.new({ library = env.lib, dir = env.dir, online = function() return false end,
        client = function() return env.server.client() end, soon = function(fn) fn() end })
    T.eq(again:queue_size(), 1, "la coda è salvata")
end)

T.test("AniList: tornare indietro sul Kindle chiede conferma", function()
    local env = setup("tracker-local-back")
    env.lib:set_read_upto(env.mw, 15, true)
    T.eq(env.server.list[30002].progress, 15)
    env.lib:set_read_upto(env.mw, nil, false)
    T.eq(env.server.list[30002].progress, 15, "senza conferma AniList non scende")
    local q = answer(env, "keep")
    T.contains(q.q.title, "Riportare AniList indietro")
    T.eq(env.server.list[30002].progress, 15, "«Lascia»: AniList resta a 15")
    T.eq(env.lib:is_read(env.mw, "mw1"), false, "il Kindle resta indietro per scelta")
    -- pulling again does not mark them read again nor ask again
    env.tracker:pull({ force = true })
    T.eq(env.lib:is_read(env.mw, "mw1"), false)
    T.eq(#env.questions, 0)
    -- now the other answer
    env.lib:set_read_upto(env.mw, 3, true)
    env.lib:set_read_upto(env.mw, nil, false)
    answer(env, "lower")
    T.eq(env.server.list[30002].progress, 0, "«Riporta»: AniList torna indietro")
end)

T.test("AniList: AniList più indietro all'apertura chiede conferma", function()
    local env = setup("tracker-remote-back")
    env.lib:set_read_upto(env.mw, 12, true)
    T.eq(env.server.list[30002].progress, 12)
    env.server.list[30002] = { progress = 0, status = "PLANNING" }
    env.tracker:pull({ force = true })
    T.ok(env.lib:is_read(env.mw, "mw12"), "nessun cambio prima della risposta")
    local q = answer(env, "keep")
    T.contains(q.q.title, "tornato indietro su AniList")
    T.eq(env.server.list[30002].progress, 12, "«Tieni»: AniList torna al Kindle")
    T.ok(env.lib:is_read(env.mw, "mw12"))
    drain(env)
    -- again, and this time restart
    env.server.list[30002] = { progress = 4, status = "CURRENT" }
    env.tracker:pull({ force = true })
    -- the status question may come too: answer the chapter one
    local found
    for i, item in ipairs(env.questions) do
        if item.item.kind == "remote_back" then found = table.remove(env.questions, i) break end
    end
    T.ok(found)
    found.answer("restart")
    T.ok(env.lib:is_read(env.mw, "mw4"))
    T.eq(env.lib:is_read(env.mw, "mw5"), false, "«Ricomincia»: oltre il 4 non letti")
    T.eq(env.server.list[30002].progress, 4)
end)

T.test("AniList: stati nei due sensi, indietro con conferma", function()
    local env = setup("tracker-status")
    env.lib:set_read_upto(env.mw, 2, true)
    T.eq(env.server.list[30002].status, "CURRENT")
    env.lib:set_status(env.mw, "completed")
    T.eq(env.server.list[30002].status, "COMPLETED", "avanti: parte da solo")
    env.lib:set_status(env.mw, "plan")
    T.eq(env.server.list[30002].status, "COMPLETED", "indietro: aspetta la conferma")
    answer(env, "lower")
    T.eq(env.server.list[30002].status, "PLANNING")
    -- from AniList: paused (lateral) arrives on its own
    env.server.list[30002].status = "PAUSED"
    env.tracker:pull({ force = true })
    T.eq(env.lib:get(env.mw).reading_status, "paused")
    -- from AniList back to planning: question
    env.server.list[30002].status = "PLANNING"
    env.tracker:pull({ force = true })
    T.eq(env.lib:get(env.mw).reading_status, "paused")
    answer(env, "apply")
    T.eq(env.lib:get(env.mw).reading_status, "plan")
end)

T.test("AniList: opera con più fonti, il capitolo più avanti su tutte; comics esclusi", function()
    local env = setup("tracker-work")
    local wc = env.lib:upsert({ source = "weebcentral", id = "W1", title = "Berserk", lang = "en", kind = "manga",
        anilist_id = 30002 }).key
    env.lib:set_chapters(wc, chapters("wc", 1, 30))
    env.lib:add(wc)
    T.eq(env.lib:primary_key(wc), env.mw, "unite da sole")
    env.lib:set_progress(wc, "wc25", 9, 9)
    T.eq(env.server.list[30002].progress, 25, "letto su WeebCentral: vale per l'opera")
    T.ok(env.lib:get(env.mw).tracking, "il tracciamento sta nella principale")
    T.eq(env.lib:get(wc).tracking, nil)
    local d = env.tracker:describe(wc)
    T.contains(d.subtitle, "Cap. 25")
    -- a comic never
    local comic = env.lib:upsert({ source = "readcomicsonline", id = "x", title = "X", lang = "en", kind = "comic",
        anilist_id = 1 }).key
    env.lib:set_chapters(comic, chapters("c", 1, 3))
    env.lib:set_progress(comic, "c1", 5, 5)
    T.eq(env.server.list[1], nil)
    T.eq(env.lib:get(comic).tracking, nil)
end)

T.test("AniList: scollega, token scaduto, nessun accesso", function()
    local env = setup("tracker-untrack")
    env.lib:set_progress(env.mw, "mw1", 3, 3)
    env.tracker:untrack(env.mw)
    T.eq(env.lib:get(env.mw).tracking, nil)
    env.lib:set_progress(env.mw, "mw2", 3, 3)
    T.eq(env.lib:get(env.mw).tracking, nil, "scollegata a mano: non si ricollega da sola")
    T.eq(env.server.list[30002].progress, 1)
    -- expired token
    local env2 = setup("tracker-expired")
    env2.server.fail = { kind = "unauthorized", message = AniList.MESSAGES.unauthorized }
    env2.lib:set_progress(env2.mw, "mw1", 3, 3)
    T.eq(env2.tracker:logged_in(), false, "token rifiutato: accesso da rifare")
    T.eq(env2.tracker:queue_size(), 1, "l'invio resta in coda")
    T.contains(env2.tracker:describe(env2.mw).subtitle, "accedi di nuovo")
    -- never logged in: no automatic link
    local env3 = setup("tracker-nologin", { login = false })
    env3.lib:set_progress(env3.mw, "mw1", 3, 3)
    T.eq(env3.lib:get(env3.mw).tracking, nil)
end)

T.test("anilist.txt: nomi di Windows accettati e controllo a finestra aperta", function()
    local Account2 = require("tascabile/storage/anilist_account")
    local fs2 = require("tascabile/util/fs")
    for _, name in ipairs({ "anilist.txt.txt", "AniList.txt" }) do
        local dir = T.tmpdir("anilist-name")
        local acc = Account2.open(dir)
        local f = assert(io.open(dir .. "/" .. name, "wb"))
        f:write("token=" .. TOKEN .. "\n")
        f:close()
        local msg = acc:import_file(dir, AniList.valid_token)
        T.contains(msg, "importato", name)
        T.eq(acc:token(), TOKEN, name)
        T.eq(fs2.exists(dir .. "/" .. name), false, name .. ": file eliminato")
        T.eq(msg:find(TOKEN, 1, true), nil)
    end
end)

T.test("T-18: accodare dentro un ciclo non scrive a ogni voce; un salvataggio non riuscito si vede", function()
    local env = setup("t18")
    env.net.online = false
    env.lib:set_progress(env.mw, "mw3", 10, 10)
    T.ok(env.lib:get(env.mw).tracking, "serie collegata")
    local store = env.tracker.store
    local save, writes = store.save, 0
    store.save = function(s, ...) writes = writes + 1 return save(s, ...) end
    -- the reconcile of a pull: the caller saves once at the end
    for n = 4, 8 do env.tracker:_enqueue(env.mw, { progress = n }, true) end
    T.eq(writes, 0, "nessuna scrittura per ogni voce accodata nel ciclo")
    T.ok(store.dirty, "in memoria, da scrivere")
    -- a single user action: one write
    env.tracker:_enqueue(env.mw, { progress = 9 })
    T.eq(writes, 1)
    store.save = save
    -- a failing write of the AniList queue reaches Context:save and the log
    local Log = require("tascabile/util/log")
    local Context = require("tascabile/core/context")
    local ctx = setmetatable({
        library = env.lib, tracker = env.tracker,
        settings = { save = function() return true end },
        queue = { save = function() return true end },
    }, { __index = Context })
    store.save = function() return nil, "disco pieno" end
    Log.recent = {}
    local ok, err = ctx:save()
    store.save = save
    T.eq(ok, nil, "Context:save non riuscito")
    T.contains(err or "", "disco pieno")
    T.ok(Log.has("AniList"), "nel registro")
end)

--- Async.run che trattiene i lavori: `run(i)` esegue il lavoro, `deliver(i)` la risposta.
local function held_async()
    local Async = require("tascabile/network/async")
    local h = { tasks = {}, real = Async.run }
    Async.run = function(work, cb)
        h.tasks[#h.tasks + 1] = { work = work, cb = cb }
        return { cancel = function() end }
    end
    function h.run(i) local t = h.tasks[i] t.result = { n = 2, t.work() } end
    function h.deliver(i) local t = h.tasks[i] t.cb(t.result[1], t.result[2]) end
    function h.restore() Async.run = h.real end
    return h
end

T.test("T-04: una lista letta prima di un invio non fa chiedere «tornato indietro»", function()
    local env = setup("t04")
    env.lib:set_read_upto(env.mw, 10, true)
    T.eq(env.server.list[30002].progress, 10)
    drain(env)
    local h = held_async()
    local ok, err = pcall(function()
        env.tracker:pull({ force = true })
        h.run(1) -- the collection is read now: AniList says 10
        env.lib:set_read_upto(env.mw, 11, true) -- meanwhile the Kindle reads 11
        T.eq(#h.tasks, 2, "l'invio parte")
        h.run(2) h.deliver(2)
        T.eq(env.server.list[30002].progress, 11)
        h.deliver(1) -- the (old) collection arrives after the push
    end)
    h.restore()
    assert(ok, err)
    T.eq(#env.questions, 0, "nessuna domanda")
    T.ok(env.lib:is_read(env.mw, "mw11"), "il capitolo 11 resta letto")
    T.eq(env.lib:get(env.mw).tracking.synced, 11)
end)

T.test("T-15: dopo un invio del solo stato il Kindle va avanti con AniList", function()
    local env = setup("t15")
    env.lib:set_read_upto(env.mw, 10, true)
    drain(env)
    env.server.list[30002].progress = 15 -- read on the phone
    env.lib:set_status(env.mw, "paused")
    T.eq(env.server.list[30002].status, "PAUSED")
    T.ok(env.lib:is_read(env.mw, "mw15"), "il Kindle va a 15")
    T.eq(env.lib:get(env.mw).tracking.synced, 15)
end)

T.test("T-17: dopo un 429 l'invio si ferma; un errore permanente non resta in coda per sempre", function()
    local calls = 0
    local client = { list_entry = function()
        calls = calls + 1
        return nil, { kind = "rate_limited", message = AniList.MESSAGES.rate_limited }
    end }
    local out = Tracker.push(client, { id = 7 }, { { media = 1, key = "a", seq = 1, progress = 2 },
        { media = 2, key = "b", seq = 1, progress = 2 }, { media = 3, key = "c", seq = 1, progress = 2 } })
    T.eq(calls, 1, "una richiesta sola dopo il 429")
    T.ok(out.rate_limited)
    -- a 429 on the save too: the others wait
    local saves = 0
    client = { list_entry = function() return { progress = 0 } end,
        save = function() saves = saves + 1 return nil, { kind = "rate_limited", message = "429" } end }
    out = Tracker.push(client, { id = 7 }, { { media = 1, key = "a", seq = 1, progress = 2 },
        { media = 2, key = "b", seq = 1, progress = 2 }, { media = 3, key = "c", seq = 1, progress = 2 } })
    T.eq(saves, 1, "un salvataggio solo dopo il 429")
    T.ok(out.rate_limited)
    -- a transient error stays in the queue
    local env = setup("t17")
    env.net.online = false
    env.lib:set_read_upto(env.mw, 4, true)
    T.eq(env.tracker:queue_size(), 1)
    env.net.online = true
    env.server.fail = { kind = "timeout", message = "tempo scaduto" }
    for _ = 1, 5 do env.tracker:flush() end
    T.eq(env.tracker:queue_size(), 1, "un errore passeggero resta in coda")
end)

T.test("T-17: api e invalid non tolgono mai la voce: resta in coda, con un'attesa crescente", function()
    local env = setup("t17b")
    env.lib:set_read_upto(env.mw, 5, true)
    drain(env)
    T.eq(env.tracker:queue_size(), 0, "inviato")
    T.eq(env.server.list[30002].status, "CURRENT")
    env.server.fail = { kind = "invalid", message = "Risposta di AniList non valida" }
    env.lib:set_status(env.mw, "paused")
    env.lib:set_read_upto(env.mw, 8, true)
    for _ = 1, Tracker.MAX_FAILURES + 3 do
        env.clock.t = env.clock.t + 24 * 3600
        env.tracker:flush()
    end
    T.eq(env.tracker:queue_size(), 1, "la voce resta")
    local before = #env.server.calls
    env.tracker:flush()
    T.eq(#env.server.calls, before, "subito dopo un errore nessun nuovo tentativo")
    env.server.fail = { kind = "api", message = "Errore interno di AniList" }
    env.clock.t = env.clock.t + 24 * 3600
    env.tracker:flush()
    T.eq(env.tracker:queue_size(), 1)
    -- AniList answers again: status and chapter arrive
    env.server.fail = nil
    env.clock.t = env.clock.t + 24 * 3600
    env.tracker:flush()
    T.eq(env.server.list[30002].status, "PAUSED")
    T.eq(env.server.list[30002].progress, 8)
    T.eq(env.tracker:queue_size(), 0)
end)

T.test("T-17: not_found toglie la voce solo dopo MAX_FAILURES errori, e lo dice all'utente", function()
    local env = setup("t17c")
    env.lib:set_read_upto(env.mw, 5, true)
    drain(env)
    env.server.fail = { kind = "not_found", message = "AniList: manga non trovato" }
    env.lib:set_status(env.mw, "paused") -- first try, first error
    for _ = 2, Tracker.MAX_FAILURES - 1 do
        env.clock.t = env.clock.t + 24 * 3600
        env.tracker:flush()
    end
    T.eq(env.tracker:queue_size(), 1, "dopo MAX_FAILURES - 1 errori la voce c'è ancora")
    local Log = require("tascabile/util/log")
    Log.recent = {}
    env.clock.t = env.clock.t + 24 * 3600
    env.tracker:flush()
    T.eq(env.tracker:queue_size(), 0, "tolta")
    T.ok(Log.has("invio tolto dalla coda"), "nel registro")
    T.ok(not Log.has("Berserk"), "senza dire di che serie")
    local q = env.questions[#env.questions]
    T.ok(q, "avviso all'utente")
    T.contains(q and q.q.title or "", "Stato di «Berserk» non inviato ad AniList")
    if q then q.answer("ok") end
    -- an error about an older send does not count after a new change
    local op = { media = 30002, key = env.mw, seq = 5, status = "PAUSED" }
    env.tracker.data.queue["30002"] = op
    for _ = 1, Tracker.MAX_FAILURES do
        env.tracker:_push_failed("30002", op, { media = 30002, key = env.mw, seq = 4, err = env.server.fail })
    end
    T.ok(env.tracker.data.queue["30002"], "errori su dati vecchi non contano")
end)

T.test("T-17: una modifica nuova riparte da zero errori e senza attesa", function()
    local env = setup("t17e")
    env.lib:set_read_upto(env.mw, 5, true)
    drain(env)
    env.server.fail = { kind = "not_found", message = "AniList: manga non trovato" }
    env.lib:set_read_upto(env.mw, 6, true) -- first error
    for _ = 2, Tracker.MAX_FAILURES - 1 do
        env.clock.t = env.clock.t + 24 * 3600
        env.tracker:flush()
    end
    local op = env.tracker.data.queue["30002"]
    T.eq(op and op.failures, Tracker.MAX_FAILURES - 1)
    T.ok(op and op.retry_at, "in attesa")
    -- AniList answers again and the user reads on: sent at once, not in an hour
    env.server.fail = nil
    env.lib:set_read_upto(env.mw, 7, true)
    T.eq(env.server.list[30002].progress, 7, "inviato subito")
    T.eq(env.tracker:queue_size(), 0)
    -- and a new error after a new change does not drop it at once
    env.server.fail = { kind = "not_found", message = "AniList: manga non trovato" }
    env.lib:set_read_upto(env.mw, 8, true)
    env.server.fail = nil
    env.lib:set_read_upto(env.mw, 9, true)
    T.eq(env.server.list[30002].progress, 9)
end)

T.test("T-17: uno stato della Libreria non arrivato su AniList torna in coda al pull", function()
    local env = setup("t17d")
    env.lib:set_read_upto(env.mw, 5, true)
    drain(env)
    env.net.online = false
    env.lib:set_status(env.mw, "paused")
    T.eq(env.tracker:queue_size(), 1)
    env.tracker.data.queue = {} -- lost (0.35.0 dropped it after three errors)
    env.net.online = true
    env.tracker:pull({ force = true })
    drain(env)
    T.eq(env.server.list[30002].status, "PAUSED", "lo stato della Libreria arriva su AniList")
end)

T.test("revisione della 0.36.0: il pull non riscrive lo stato scelto su AniList (In rilettura, In pausa, Abbandonato)", function()
    for _, remote in ipairs({ "REPEATING", "PAUSED", "DROPPED" }) do
        local env = setup("g5c-" .. remote)
        env.lib:set_read_upto(env.mw, 5, true)
        drain(env)
        env.server.list[30002].status = remote
        for i = 1, 3 do
            env.tracker:pull({ force = true })
            drain(env)
            T.eq(env.server.list[30002].status, remote, remote .. " dopo il pull " .. i)
        end
        T.eq(env.lib:get(env.mw).reading_status, require("tascabile/network/anilist").TO_LOCAL[remote])
        T.eq(env.tracker:queue_size(), 0, "niente in coda")
    end
end)

T.test("T-21: dopo un cambio della fonte principale coda e domande seguono la serie", function()
    local env = setup("t21")
    local wc = env.lib:upsert({ source = "weebcentral", id = "berserk", title = "Berserk", lang = "en", kind = "manga" }).key
    env.lib:set_chapters(wc, chapters("wc", 1, 20))
    T.ok(env.lib:link(env.mw, wc))
    env.net.online = false
    env.lib:set_read_upto(env.mw, 6, true)
    T.eq(env.tracker:queue_size(), 1)
    T.ok(env.lib:make_primary(wc))
    T.ok(env.lib:get(wc).tracking, "il tracciamento passa alla nuova principale")
    env.net.online = true
    local before = #env.server.calls
    env.tracker:flush()
    T.eq(env.server.list[30002].progress, 6)
    T.eq(env.lib:get(wc).tracking.synced, 6, "synced aggiornato sulla nuova principale")
    T.eq(env.tracker:queue_size(), 0)
    local after = #env.server.calls
    env.tracker:flush()
    T.eq(#env.server.calls, after, "nessun invio superfluo")
    T.ok(after > before)
    -- a pending question survives the change of primary source
    env.tracker.data.pending = { { kind = "local_back", key = env.mw, from = 6, to = 3 } }
    T.ok(env.tracker:question(env.tracker.data.pending[1]), "la domanda resta")
    -- and its answer goes to the series' primary source of today
    env.net.online = false
    env.tracker:answer({ kind = "local_status_back", key = env.mw, from = "CURRENT", to = "PAUSED" }, "lower")
    local op = env.tracker.data.queue["30002"]
    T.ok(op, "la risposta mette in coda l'invio")
    T.eq(op and op.key, wc, "con la fonte principale di oggi")
    T.eq(op and op.status, "PAUSED")
end)

T.test("T-19: pull non tiene in memoria i capitoli di tutte le serie collegate", function()
    local env = setup("t19")
    env.lib:set_read_upto(env.mw, 5, true)
    drain(env)
    T.ok(env.lib:save())
    env.lib.chapter_stores = {} -- a new session: nothing opened yet
    env.tracker:pull({ force = true })
    T.eq(next(env.lib.chapter_stores), nil, "nessun file dei capitoli tenuto aperto")
    T.eq(env.lib:work_progress(env.mw), 5, "l'avanzamento si legge lo stesso")
    T.eq(#env.questions, 0)
    -- AniList further on: the forward still writes the reads
    env.server.list[30002].progress = 7
    env.tracker:pull({ force = true })
    T.ok(env.lib:is_read(env.mw, "mw7"))
    T.ok(env.lib:save())
    local again = Library.open(env.dir .. "/library")
    T.ok(again:is_read(env.mw, "mw7"), "letture salvate su disco")
end)

T.test("T-20a: una lettura chiesta mentre ne gira già una riceve il suo risultato", function()
    local env = setup("t20a")
    env.lib:set_read_upto(env.mw, 3, true)
    drain(env)
    local h = held_async()
    local got, got_err, called
    local ok, err = pcall(function()
        env.tracker:pull({ force = true }) -- the automatic one, at the opening
        env.tracker:pull({ force = true, on_done = function(c, e) called, got, got_err = true, c, e end })
        T.eq(called, nil, "aspetta la lettura in corso")
        h.run(1) h.deliver(1)
    end)
    h.restore()
    assert(ok, err)
    T.ok(called, "risposta arrivata")
    T.ok(got and got[30002], "con la lista")
    T.eq(got_err, nil)
end)

T.test("0.46.0 (A-8): «Annulla» dopo «Segna tutto come letto»: AniList non riceve niente", function()
    local env = setup("tracker-undo")
    env.lib:set_progress(env.mw, "mw5", 10, 10)
    drain(env)
    T.eq(env.server.list[30002].progress, 5, "punto di partenza")
    local before = env.lib:reads_snapshot(env.mw)
    local read_before = 0
    for _ in pairs(env.lib:chapter_data(env.mw).read) do read_before = read_before + 1 end
    -- held: the change stays in the queue while the notice is open
    local snap = env.tracker:hold(env.mw)
    env.lib:set_read_upto(env.mw, nil, true)
    env.tracker:flush()
    drain(env)
    T.eq(env.server.list[30002].progress, 5, "trattenuto finché c'è l'avviso")
    -- «Annulla»: library and queue as before, nothing sent afterwards
    env.lib:restore_reads(before)
    env.tracker:restore(snap)
    T.eq(env.tracker:queue_size(), 0, "coda come prima")
    env.tracker:flush()
    drain(env)
    T.eq(env.server.list[30002].progress, 5, "AniList non ha ricevuto niente")
    T.eq(env.lib:get(env.mw).tracking.synced, 5)
    local read = 0
    for _ in pairs(env.lib:chapter_data(env.mw).read) do read = read + 1 end
    T.eq(read, read_before, "letture come prima")
    -- the notice closes without «Annulla»: the send goes as usual
    snap = env.tracker:hold(env.mw)
    env.lib:set_read_upto(env.mw, nil, true)
    drain(env)
    T.eq(env.server.list[30002].progress, 5)
    env.tracker:release(snap)
    drain(env)
    T.eq(env.server.list[30002].progress, 20, "inviato alla chiusura dell'avviso")
end)

--- Undo.reads con un foglio finto: restituisce le opzioni passate a Sheet.undo
-- (on_close) e la funzione di «Annulla».
local function undo_with_fake_sheet(env, change)
    local Undo = require("tascabile/ui/undo")
    local real = package.loaded["tascabile/ui/sheet"]
    local got = {}
    package.loaded["tascabile/ui/sheet"] = {
        undo = function(_, on_undo, opts) got.on_undo, got.opts = on_undo, opts end,
        message = function() end,
    }
    local ok, err = pcall(Undo.reads, { library = env.lib, tracker = env.tracker }, env.mw, change, "Fatto")
    package.loaded["tascabile/ui/sheet"] = real
    assert(ok, err)
    return got
end

T.test("0.46.1 (revisione U3): chiuso l'avviso senza «Annulla», AniList riceve", function()
    local env = setup("tracker-undo-close")
    env.lib:set_progress(env.mw, "mw5", 10, 10)
    drain(env)
    local got = undo_with_fake_sheet(env, function() env.lib:set_read_upto(env.mw, nil, true) end)
    drain(env)
    T.eq(env.server.list[30002].progress, 5, "trattenuto mentre l'avviso è aperto")
    T.ok(got.opts and type(got.opts.on_close) == "function", "l'avviso sa che si chiude")
    -- the notice goes away by itself (8 s) or with a tap outside: on_close
    got.opts.on_close()
    drain(env)
    T.eq(env.server.list[30002].progress, 20, "inviato alla chiusura dell'avviso")
    T.eq(env.tracker.held and env.tracker.held[env.mw], nil, "niente più trattenuto")
    -- «Annulla» then the close: nothing sent
    got = undo_with_fake_sheet(env, function() env.lib:set_read_upto(env.mw, 10, false) end)
    got.on_undo()
    got.opts.on_close()
    drain(env)
    T.eq(env.server.list[30002].progress, 20, "annullato: AniList come prima")
end)

T.test("0.46.1 (revisione, problema 2): «Annulla» tiene i capitoli nuovi arrivati negli 8 secondi", function()
    local env = setup("tracker-undo-new")
    local data = env.lib:chapter_data(env.mw)
    data.new = { mw19 = true }
    local before = env.lib:reads_snapshot(env.mw)
    env.lib:set_read_upto(env.mw, nil, true)
    -- the Novità check marks a chapter new meanwhile
    env.lib:chapter_data(env.mw).new.mw20 = true
    env.lib:restore_reads(before)
    local now = env.lib:chapter_data(env.mw).new
    T.ok(now.mw19, "il segno di prima torna")
    T.ok(now.mw20, "il segno arrivato dopo resta")
    T.eq(env.lib:get(env.mw).new_chapters, 2)
end)

T.test("0.46.1 (revisione U4): «Annulla» toglie il collegamento nato con quella lettura", function()
    local env = setup("tracker-undo-link")
    T.eq(env.lib:get(env.mw).tracking, nil, "serie non collegata, id AniList noto dalla fonte")
    local before = env.lib:reads_snapshot(env.mw)
    local snap = env.tracker:hold(env.mw)
    env.lib:set_read_upto(env.mw, nil, true)
    T.ok(env.lib:get(env.mw).tracking, "la lettura la collega da sola")
    env.lib:restore_reads(before)
    env.tracker:restore(snap)
    T.eq(env.lib:get(env.mw).tracking, nil, "dopo «Annulla» non è collegata")
    env.tracker:flush()
    drain(env)
    T.eq(env.server.list[30002], nil, "AniList non ha ricevuto niente")
end)

T.test("0.46.1 (revisione U5): trattenere dalla chiave di una fonte secondaria trattiene l'opera", function()
    local env = setup("tracker-undo-secondary")
    env.lib:set_progress(env.mw, "mw5", 10, 10)
    drain(env)
    local wc = env.lib:upsert({ source = "weebcentral", id = "berserk", title = "Berserk", lang = "en", kind = "manga" }).key
    env.lib:set_chapters(wc, chapters("wc", 1, 20))
    T.ok(env.lib:link(env.mw, wc))
    T.eq(env.lib:primary_key(wc), env.mw)
    local snap = env.tracker:hold(wc)
    env.lib:set_read_upto(env.mw, nil, true)
    env.tracker:flush()
    drain(env)
    T.eq(env.server.list[30002].progress, 5, "trattenuto anche se chiesto dalla fonte secondaria")
    env.tracker:release(snap)
    drain(env)
    T.eq(env.server.list[30002].progress, 20)
end)

T.test("0.46.1 (revisione problema 8): «Annulla» del secondo «Segna tutto» invia il primo", function()
    local env = setup("tracker-undo-twice")
    env.lib:set_progress(env.mw, "mw5", 10, 10)
    drain(env)
    -- first: offline, the notice closes, the send waits in the queue
    env.net.online = false
    local first = env.tracker:hold(env.mw)
    env.lib:set_read_upto(env.mw, 10, true)
    env.tracker:release(first)
    drain(env)
    T.eq(env.server.list[30002].progress, 5, "offline: in coda")
    -- second, then «Annulla»: the queue is the first change again, and it goes
    local before = env.lib:reads_snapshot(env.mw)
    local second = env.tracker:hold(env.mw)
    env.lib:set_read_upto(env.mw, nil, true)
    env.net.online = true
    env.lib:restore_reads(before)
    env.tracker:restore(second)
    drain(env)
    T.eq(env.server.list[30002].progress, 10, "il primo cambio parte subito, non alla prossima occasione")
end)

T.test("0.46.0 (A-7): il controllo di AniList aprendo un capitolo da fuori è in sola lettura", function()
    local env = setup("tracker-pull-ro")
    env.lib:set_progress(env.mw, "mw5", 10, 10)
    drain(env)
    local flushed = 0
    local real = env.tracker.flush
    env.tracker.flush = function(self, ...) flushed = flushed + 1 return real(self, ...) end
    env.tracker:pull({ read_only = true })
    T.eq(flushed, 0, "sola lettura: niente invii")
    env.tracker:pull({ read_only = true })
    T.eq(flushed, 0, "anche quando il controllo è troppo vicino al precedente")
    env.tracker:pull()
    T.ok(flushed > 0, "il controllo normale invia la coda")
    env.tracker.flush = nil
end)

T.test("AniList: una modifica annullata offline non parte quando torna la rete", function()
    local env = setup("tracker-undone")
    env.lib:set_read_upto(env.mw, 10, true)
    T.eq(env.server.list[30002].progress, 10)
    env.net.online = false
    env.lib:set_read_upto(env.mw, 15, true)
    T.eq(env.tracker:queue_size(), 1)
    for n = 11, 15 do env.lib:set_read(env.mw, "mw" .. n, false) end
    T.eq(env.tracker:queue_size(), 0, "non c'è più niente da mandare")
    T.eq(#env.questions, 0, "AniList non è cambiato: nessuna domanda")
    env.net.online = true
    env.tracker:flush()
    env.tracker:pull({ force = true })
    env.lib:set_chapters(env.mw, chapters("mw", 1, 21))
    T.eq(env.server.list[30002].progress, 10)
    T.eq(env.lib:is_read(env.mw, "mw11"), false, "i capitoli non tornano letti")
    -- further back than AniList: the question, and «Lascia» leaves it at 10
    env.net.online = false
    env.lib:set_read_upto(env.mw, 15, true)
    env.lib:set_read_upto(env.mw, nil, false)
    env.net.online = true
    answer(env, "keep")
    env.tracker:flush()
    T.eq(env.server.list[30002].progress, 10)
    -- the first chapter ever, marked by mistake: the manga is not added to the list
    env.server.list[30002] = nil
    local fresh = setup("tracker-undone-first")
    fresh.net.online = false
    fresh.lib:set_read(fresh.mw, "mw1", true)
    T.eq(fresh.tracker:queue_size(), 1)
    fresh.lib:set_read(fresh.mw, "mw1", false)
    fresh.net.online = true
    fresh.tracker:flush()
    T.eq(fresh.server.list[30002], nil)
end)

T.test("AniList: uno stato cambiato e rimesso offline non parte; una conferma già data sì", function()
    local env = setup("tracker-undone-status")
    env.lib:set_status(env.mw, "reading")
    env.lib:set_progress(env.mw, "mw5", 10, 10)
    T.eq(env.server.list[30002].status, "CURRENT")
    env.net.online = false
    env.lib:set_status(env.mw, "completed")
    env.lib:set_progress(env.mw, "mw6", 10, 10)
    env.lib:set_status(env.mw, "reading")
    env.net.online = true
    env.tracker:flush()
    T.eq(env.server.list[30002].status, "CURRENT")
    T.eq(env.server.list[30002].progress, 6, "il capitolo letto invece parte")
    -- «Riporta a 3», confirmed offline, stays in the queue
    env.net.online = false
    env.lib:set_read_upto(env.mw, nil, false)
    env.lib:set_read_upto(env.mw, 3, true)
    while #env.questions > 0 do answer(env, "lower") end
    local op = env.tracker:queued(env.mw)
    T.ok(op and op.force_progress, "la conferma resta in coda")
end)

T.test("AniList: capitolo tolto mentre l'invio è in viaggio: si chiede, AniList non decide", function()
    local env = setup("tracker-undone-flight")
    env.lib:set_read_upto(env.mw, 10, true)
    local Async = require("tascabile/network/async")
    local run, land = Async.run, nil
    Async.run = function(work, cb) local r, e = work() land = function() cb(r, e) end return { cancel = function() end } end
    local ok, err = pcall(function()
        env.lib:set_read(env.mw, "mw11", true) -- sent, the answer still to come
        env.lib:set_read(env.mw, "mw11", false)
        land()
        T.eq(env.server.list[30002].progress, 11)
        T.eq(#env.questions, 1)
        T.contains(env.questions[1].q.title, "Riportare AniList indietro")
        T.eq(env.lib:is_read(env.mw, "mw11"), false)
    end)
    Async.run = run
    T.ok(ok, err)
end)

T.test("AniList: «Tieni» in attesa della rete non si perde segnando non letto un capitolo prima", function()
    local env = setup("tracker-keep-waiting")
    env.lib:set_status(env.mw, "reading")
    env.lib:set_read_upto(env.mw, 10, true)
    env.server.list[30002] = { progress = 3, status = "CURRENT" }
    env.tracker:pull({ force = true })
    env.net.online = false
    answer(env, "keep")
    T.eq(env.tracker:queue_size(), 1)
    env.lib:set_read(env.mw, "mw5", false) -- the furthest chapter is still 10
    env.lib:set_read(env.mw, "mw11", true)
    env.lib:set_read(env.mw, "mw11", false)
    env.net.online = true
    env.tracker:flush()
    T.eq(env.server.list[30002].progress, 10)
    T.eq(#env.questions, 0)
    -- the same for the status
    env.lib:set_status(env.mw, "completed")
    T.eq(env.server.list[30002].status, "COMPLETED")
    env.server.list[30002].status = "PLANNING"
    env.clock.t = env.clock.t + 3600
    env.tracker:pull({ force = true })
    env.net.online = false
    answer(env, "keep")
    env.lib:set_status(env.mw, "reading")
    env.lib:set_status(env.mw, "completed")
    drain(env)
    env.net.online = true
    env.tracker:flush()
    T.eq(env.server.list[30002].status, "COMPLETED")
end)

T.test("AniList: stato rimesso com'era mentre l'invio è in viaggio: si chiede", function()
    local env = setup("tracker-status-flight")
    env.lib:set_status(env.mw, "reading")
    env.lib:set_read_upto(env.mw, 5, true)
    local Async = require("tascabile/network/async")
    local run, land = Async.run, nil
    Async.run = function(work, cb) local r, e = work() land = function() cb(r, e) end return { cancel = function() end } end
    local ok, err = pcall(function()
        env.lib:set_status(env.mw, "completed")
        env.lib:set_status(env.mw, "reading")
        land()
        T.eq(env.server.list[30002].status, "COMPLETED")
        T.eq(#env.questions, 1)
        T.contains(env.questions[1].q.title, "Riportare indietro lo stato")
        T.eq(env.lib:get(env.mw).reading_status, "reading")
    end)
    Async.run = run
    T.ok(ok, err)
end)
