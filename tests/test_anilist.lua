-- Client AniList (risposte GraphQL finte), accesso con il QR del Network Gateway
-- (contratto proposto) e importazione della lista. Token e indirizzi sono finti.
local T = require("t")
local AniList = require("tascabile/network/anilist")
local Gateway = require("tascabile/network/gateway")
local Http = require("tascabile/network/http")
local Library = require("tascabile/storage/library")
local Tracker = require("tascabile/core/tracker")
local Import = require("tascabile/core/anilist_import")
local model = require("tascabile/core/model")
local json = require("tascabile/util/json")

local TOKEN = "eyJhbGciOiJSUzI1NiJ9.eyJzdWIiOiIxMjMifQ.c2lnbmF0dXJlLWRpLXByb3Zh"
local ORIGIN = "https://gateway.example.test:8445"
local GW_TOKEN = string.rep("ab12", 16)

local function client(handler)
    local transport, log = T.fake_transport({ [AniList.ENDPOINT] = function(req)
        local body = json.decode(req.body)
        return handler(body.query, body.variables or {}, req)
    end })
    local http = Http.new({ transport = transport, sleep = function() end })
    return AniList.new({ http = http, token = TOKEN }), log
end

local function reply(data) return { status = 200, body = json.encode({ data = data }) } end

T.test("AniList: utente, lista e voce con il token nell'intestazione", function()
    local c, log = client(function(q, vars)
        if q:find("Viewer") then return reply({ Viewer = { id = 7, name = "lettore" } }) end
        if q:find("MediaListCollection") then
            T.eq(vars.userId, 7)
            return reply({ MediaListCollection = { lists = {
                { entries = { { id = 1, mediaId = 30002, status = "CURRENT", progress = 120, updatedAt = 50,
                    media = { id = 30002, format = "MANGA", chapters = json.null,
                        title = { romaji = "Berserk", english = "Berserk", userPreferred = "Berserk" },
                        synonyms = { "ベルセルク" } } } } },
                { entries = { { id = 2, mediaId = 30013, status = "PLANNING", progress = 0,
                    media = { id = 30013, format = "NOVEL", title = { romaji = "Altro" } } } } },
            } } })
        end
        if q:find("MediaList%(") then
            if vars.mediaId == 1 then return { status = 404, body = json.encode({ data = { MediaList = json.null },
                errors = { { message = "Not Found.", status = 404 } } }) } end
            return reply({ MediaList = { id = 1, mediaId = vars.mediaId, status = "PAUSED", progress = 3 } })
        end
        return nil
    end)
    local v = assert(c:viewer())
    T.eq(v.id, 7)
    T.eq(v.name, "lettore")
    T.eq(log[1].headers["Authorization"], "Bearer " .. TOKEN)
    T.eq(log[1].method, "POST")
    local coll = assert(c:collection(7))
    T.eq(coll[30002].progress, 120)
    T.eq(coll[30002].status, "CURRENT")
    T.eq(coll[30002].info.title, "Berserk")
    T.eq(coll[30002].info.chapters, nil, "capitoli sconosciuti (serie in corso)")
    T.eq(coll[30013].info.format, "NOVEL")
    T.eq(c:list_entry(7, 1), false, "non in lista")
    local e = assert(c:list_entry(7, 30002))
    T.eq(e.status, "PAUSED")
    T.eq(e.progress, 3)
end)

T.test("AniList: salvataggio con le sole variabili date, errori senza token", function()
    local seen
    local c = client(function(q, vars)
        if q:find("SaveMediaListEntry") then
            seen = { q = q, vars = vars }
            return reply({ SaveMediaListEntry = { id = 1, mediaId = vars.mediaId, status = vars.status or "CURRENT", progress = vars.progress or 0 } })
        end
        return { status = 401, body = json.encode({ errors = { { message = "Invalid token", status = 401 } } }) }
    end)
    local r = assert(c:save(30002, { progress = 12.5 }))
    T.eq(r.progress, 12)
    T.eq(seen.vars.progress, 12, "solo capitoli interi")
    T.eq(seen.vars.status, nil)
    T.eq(seen.q:find("$status", 1, true), nil)
    c:save(30002, { status = "COMPLETED" })
    T.eq(seen.vars.status, "COMPLETED")
    T.eq(seen.vars.progress, nil)
    local v, err = c:viewer()
    T.eq(v, nil)
    T.eq(err.kind, "unauthorized")
    T.eq(tostring(err.message):find(TOKEN, 1, true), nil)
    T.eq(AniList.valid_token(TOKEN), true)
    T.eq(AniList.valid_token("abc"), false)
end)

T.test("AniList: stati locali e di AniList nei due sensi", function()
    for remote, loc in pairs({ CURRENT = "reading", PLANNING = "plan", PAUSED = "paused", COMPLETED = "completed", DROPPED = "dropped" }) do
        T.eq(AniList.TO_LOCAL[remote], loc)
        T.eq(AniList.FROM_LOCAL[loc], remote)
    end
    T.eq(AniList.TO_LOCAL.REPEATING, "reading")
    T.ok(AniList.rank("COMPLETED") > AniList.rank("CURRENT"))
    T.ok(AniList.rank("CURRENT") > AniList.rank("PLANNING"))
end)

-- --------------------------------------------------------- QR (gateway) --

local function gateway(routes)
    local transport, log = T.fake_transport(routes)
    local http = Http.new({ transport = transport, sleep = function() end })
    return Gateway.new({ origin = ORIGIN, token = GW_TOKEN, http = http }), log
end

T.test("Gateway: codice QR per AniList e attesa dell'accesso (contratto proposto)", function()
    local polls = 0
    local gw, log = gateway({
        [ORIGIN .. "/v1/anilist/login"] = { status = 200, body = json.encode({ code = "AB12-CD", url = "https://gateway.example.test:8445/a/AB12-CD", expiresIn = 300 }) },
        [ORIGIN .. "/v1/anilist/login/AB12-CD"] = function()
            polls = polls + 1
            if polls == 1 then return { status = 200, body = json.encode({ status = "pending" }) } end
            return { status = 200, body = json.encode({ status = "done", accessToken = TOKEN }) }
        end,
    })
    local login = assert(gw:anilist_login())
    T.eq(login.code, "AB12-CD")
    T.eq(login.expires_in, 300)
    T.contains(login.url, "https://")
    T.eq(log[1].method, "POST")
    T.eq(assert(gw:anilist_poll(login.code)).status, "pending")
    local done = assert(gw:anilist_poll(login.code))
    T.eq(done.status, "done")
    T.eq(done.token, TOKEN)
    -- an unknown code is an expired one
    T.eq(assert(gw:anilist_poll("ZZ")).status, "expired")
end)

T.test("Gateway: senza la strada AniList si propone il file anilist.txt", function()
    local gw = gateway({})
    local r, err = gw:anilist_login()
    T.eq(r, nil)
    T.eq(err.code, "ANILIST_NOT_SUPPORTED")
    T.contains(err.message, "anilist.txt")
    gw = gateway({ [ORIGIN .. "/v1/anilist/login"] = { status = 200, body = json.encode({ code = "X", url = "http://non-sicuro" }) } })
    r, err = gw:anilist_login()
    T.eq(r, nil)
    T.eq(err.code, "INVALID_RESPONSE", "indirizzo non https rifiutato")
end)

-- ---------------------------------------------------------- importazione --

local function chapters(prefix, from, to)
    local list = {}
    for n = from, to do list[#list + 1] = { id = prefix .. n, label = "Capitolo " .. n, number = n } end
    return model.normalize_chapters(list, "asc", "manga")
end

local function fake_source(id, lang, catalog)
    local s = { id = id, lang = lang, name = id, kind = "manga", searches = {}, opened = {} }
    function s.search(_, query)
        s.searches[#s.searches + 1] = query
        local items = {}
        for sid, info in pairs(catalog) do
            if Import.norm(info.title):find(Import.norm(query), 1, true) then
                items[#items + 1] = { source = id, id = sid, title = info.title }
            end
        end
        table.sort(items, function(a, b) return a.id < b.id end)
        return { items = items }
    end
    function s.series(_, sid)
        s.opened[#s.opened + 1] = sid
        local info = catalog[sid]
        return { source = id, id = sid, title = info.title, lang = lang, kind = "manga", anilist_id = info.anilist,
                 chapters = chapters(id .. sid, 1, info.chapters or 10) }
    end
    return s
end

local function import_env(name)
    local dir = T.tmpdir(name)
    local lib = Library.open(dir .. "/library", { clock = function() return 1000 end })
    local tracker = Tracker.new({ library = lib, dir = dir, clock = function() return 1000 end,
        online = function() return true end, client = function() return {} end, soon = function() end })
    return { library = lib, tracker = tracker }
end

local function item(media, status, progress, title)
    return { media = media, status = status, progress = progress, info = { title = title, titles = { title } } }
end

T.test("Importazione: solo In lettura, Da leggere e In pausa, niente romanzi né doppioni", function()
    local coll = {
        [1] = { media = 1, status = "CURRENT", progress = 5, info = { title = "A" } },
        [2] = { media = 2, status = "COMPLETED", progress = 9, info = { title = "B" } },
        [3] = { media = 3, status = "PLANNING", progress = 0, info = { title = "C" } },
        [4] = { media = 4, status = "PAUSED", progress = 2, info = { title = "D" } },
        [5] = { media = 5, status = "DROPPED", progress = 1, info = { title = "E" } },
        [6] = { media = 6, status = "REPEATING", progress = 3, info = { title = "F" } },
        [7] = { media = 7, status = "CURRENT", progress = 3, info = { title = "G", format = "NOVEL" } },
    }
    local ids = {}
    for _, w in ipairs(Import.wanted(coll, { [3] = "x:1" })) do ids[#ids + 1] = w.media end
    T.eq(table.concat(ids, ","), "1,4,6")
end)

T.test("Importazione: italiano prima, poi inglese; la serie giusta è quella con lo stesso id", function()
    local mw = fake_source("mangaworld", "it", {
        ["1/berserk"] = { title = "Berserk", anilist = 30002, chapters = 20 },
        ["2/berserk-gaiden"] = { title = "Berserk Gaiden", anilist = 99 },
    })
    local wc = fake_source("weebcentral", "en", {
        ["01/vagabond"] = { title = "Vagabond", anilist = 30656, chapters = 15 },
    })
    local found = Import.find({ mw, wc }, item(30002, "CURRENT", 12, "Berserk"))
    T.eq(found.source, "mangaworld")
    T.eq(found.series.id, "1/berserk")
    T.eq(#wc.searches, 0, "trovato in italiano: l'inglese non si cerca")
    found = Import.find({ mw, wc }, item(30656, "PLANNING", 0, "Vagabond"))
    T.eq(found.source, "weebcentral")
    T.eq(found.lang, "en")
    found = Import.find({ mw, wc }, item(30003, "CURRENT", 0, "Berserk"))
    T.ok(found.missing, "stesso titolo ma id diverso: non trovato")
    T.eq(found.unreachable, nil)
    local down = { id = "giu", lang = "it", search = function() return nil, { kind = "network" } end, series = function() end }
    found = Import.find({ down }, item(30002, "CURRENT", 0, "Berserk"))
    T.ok(found.unreachable, "nessuna fonte ha risposto: da riprovare, non «non trovato»")

    local ctx = import_env("import-apply")
    local summary = { added = 0, english = 0, merged = {}, missing = {}, unreachable = {}, linked = 0 }
    local key = Import.apply(ctx, item(30002, "CURRENT", 12, "Berserk"), Import.find({ mw, wc }, item(30002, "CURRENT", 12, "Berserk")), summary)
    local e = ctx.library:get(key)
    T.ok(e.in_library)
    T.eq(e.reading_status, "reading")
    T.eq(e.tracking.media, 30002)
    T.eq(e.tracking.synced, 12)
    T.eq(ctx.library:work_progress(key), 12, "letti fino al capitolo di AniList")
    T.eq(ctx.tracker:queue_size(), 0, "nulla da rimandare ad AniList")
    Import.apply(ctx, item(30656, "PAUSED", 0, "Vagabond"), Import.find({ mw, wc }, item(30656, "PAUSED", 0, "Vagabond")), summary)
    Import.apply(ctx, item(1, "PLANNING", 0, "Sconosciuto"), { media = 1, missing = true }, summary)
    Import.apply(ctx, item(2, "PLANNING", 0, "Irraggiungibile"), { media = 2, missing = true, unreachable = true }, summary)
    T.eq(summary.added, 2)
    T.eq(summary.english, 1)
    T.eq(summary.missing[1], "Sconosciuto")
    local text = Import.summary_text(summary)
    T.contains(text, "Da AniList: 2 manga aggiunti")
    T.contains(text, "1 solo in inglese")
    T.contains(text, "1 non trovato")
    T.contains(text, "1 da riprovare")
    T.eq(summary.unreachable[1], "Irraggiungibile")
    -- the import's own changes never go back to AniList as local edits
    T.eq(#ctx.tracker.data.pending, 0)
    -- the list of the manga not added: what is added by hand later leaves it
    local left = Import.skipped(summary, ctx.library)
    T.eq(#left.missing, 1)
    T.eq(left.missing[1], "Sconosciuto")
    T.eq(left.unreachable[1], "Irraggiungibile")
    local by_hand = ctx.library:upsert({ source = "mangaworld", id = "9/sconosciuto", title = "Sconosciuto", lang = "it", kind = "manga", anilist_id = 1 }).key
    ctx.library:set_chapters(by_hand, chapters("mw", 1, 3))
    ctx.library:add(by_hand)
    left = Import.skipped(summary, ctx.library)
    T.eq(#left.missing, 0, "aggiunto a mano: non più nella lista")
    T.eq(#left.unreachable, 1)
    T.eq(#Import.skipped(nil, ctx.library).missing, 0, "nessuna importazione: lista vuota")
end)

T.test("Importazione: la stessa serie in un'altra fonte si unisce, quella già in Libreria si collega", function()
    local ctx = import_env("import-merge")
    local lib = ctx.library
    local wc_key = lib:upsert({ source = "weebcentral", id = "01/berserk", title = "Berserk", lang = "en", kind = "manga", anilist_id = 30002 }).key
    lib:set_chapters(wc_key, chapters("wc", 1, 30))
    lib:add(wc_key)
    local known = Import.known(lib)
    T.eq(known[30002], wc_key, "già in Libreria con l'id della pagina")
    T.eq(#Import.wanted({ [30002] = { media = 30002, status = "CURRENT", progress = 4, info = {} } }, known), 0)
    local n = Import.link_known(ctx, { [30002] = { media = 30002, status = "CURRENT", progress = 4 } }, known)
    T.eq(n, 1)
    T.eq(lib:get(wc_key).tracking.media, 30002)
    T.eq(lib:work_progress(wc_key), 4, "AniList più avanti: letti fino al 4")
    -- a second source found by the import joins the same work
    local mw = fake_source("mangaworld", "it", { ["1/berserk"] = { title = "Berserk", anilist = 30002, chapters = 20 } })
    local summary = { added = 0, english = 0, merged = {}, missing = {}, unreachable = {}, linked = 0 }
    Import.apply(ctx, item(30002, "CURRENT", 4, "Berserk"), Import.find({ mw }, item(30002, "CURRENT", 4, "Berserk")), summary)
    T.eq(#lib:members(wc_key), 2)
    T.eq(summary.merged[1], "Berserk")
    T.eq(summary.added, 0)
end)

T.test("T-20: importazione, un errore su un manga si vede e va nel registro; finestra chiusa: niente avvisi", function()
    local env = import_env("t20")
    local coll = { [11] = item(11, "CURRENT", 2, "Primo"), [12] = item(12, "CURRENT", 1, "Secondo") }
    local ctx = { library = env.library, tracker = {
        logged_in = function() return true end,
        pull = function(_, opts) opts.on_done(coll) end,
        data = {}, store = { mark_dirty = function() end },
    } }
    function ctx.enabled_sources() return { fake_source("mangaworld", "it", {}) } end
    function ctx.save() return true end
    local alerts = {}
    local app = { ctx = ctx }
    function app.alert(_, text) alerts[#alerts + 1] = text end
    function app.notice() end
    function app.refresh() end
    function app.online(_, fn) fn() end
    local apply, find = Import.apply, Import.find
    Import.find = function() return { missing = false } end
    Import.apply = function(_, it, _, summary)
        if it.media == 12 then error("dati inattesi") end
        summary.added = summary.added + 1
    end
    local Log = require("tascabile/util/log")
    Log.recent = {}
    local ok, err = pcall(Import.start, app)
    Import.apply, Import.find = apply, find
    assert(ok, err)
    T.eq(#alerts, 1)
    T.contains(alerts[1], "Secondo", "il manga con l'errore è nel riepilogo")
    T.ok(Log.has("Secondo"), "e nel registro")
    T.eq(Import.running, false)
    -- the window is closed while searching: no alert on a closed window
    alerts = {}
    Import.find = function() app.closed = true return { missing = true } end
    ok, err = pcall(Import.start, app)
    Import.find = find
    assert(ok, err)
    T.eq(#alerts, 0, "nessun avviso a finestra chiusa")
    T.eq(Import.running, false)
    -- closed during the first batch: the next batches are not searched at all
    coll = {}
    for i = 1, Import.BATCH + 2 do coll[100 + i] = item(100 + i, "CURRENT", 1, "Manga " .. i) end
    app.closed = nil
    local searched = 0
    Import.find = function() searched = searched + 1 app.closed = true return { missing = true } end
    ok, err = pcall(Import.start, app)
    Import.find = find
    assert(ok, err)
    T.eq(searched, Import.BATCH, "solo il lotto già partito")
    T.eq(#alerts, 0)
end)
