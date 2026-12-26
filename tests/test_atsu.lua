-- Atsumaru (atsu.moe) on synthetic API answers (fixtures/atsu/*-sintetico.json: invented
-- titles, no real pages or covers), through a fake transport.
local T = require("t")
local Atsu = require("tascabile/sources/atsu")
local Http = require("tascabile/network/http")
local Import = require("tascabile/core/anilist_import")
local Registry = require("tascabile/sources/registry")


local BASE = "https://atsu.moe"
local CDN = "https://cdn.atsu.moe"

T.test("Atsu: ricerca solo fumetti, copertine verticali (media) in WebP al posto di AVIF", function()
    local res = Atsu.parse_search(T.fixture("atsu/search-sintetico.json"))
    T.eq(#res.items, 3, "il romanzo e la riga senza id si scartano")
    T.eq(res.has_more, true, "30 risultati, pagina 1 da 24")
    local a = res.items[1]
    T.eq(a.id, "aB3dE")
    T.eq(a.title, "Lanterna del Porto")
    -- posterSmall is a 180x180 square cut by the site: in a vertical frame it looked squashed
    T.eq(a.cover_url, CDN .. "/static/posters/finto1-medium.webp", "verticale 2:3, mai AVIF")
    T.eq(a.status, "In corso")
    T.eq(a.subtitle, "Manga · 2019")
    T.eq(a.adult, false)
    local b = res.items[2]
    T.eq(b.cover_url, nil)
    T.eq(b.status, "Completato")
    T.eq(res.items[3].adult, true)
    T.eq(res.items[3].cover_url, CDN .. "/static/posters/finto4-small.webp", "solo la quadrata: meglio di niente")
    T.eq(res.items[3].status, "In pausa")
    T.eq(Atsu.parse_search("<html>cambiato</html>"), nil)
    T.eq(Atsu.parse_search('{"message":"x"}'), nil)
    T.eq(#Atsu.parse_search('{"found":0,"page":1,"hits":[]}').items, 0)

    local latest = Atsu.parse_items(T.fixture("atsu/latest-sintetico.json"), 24)
    T.eq(#latest.items, 2)
    T.eq(latest.has_more, false, "meno voci del limite: ultima pagina")
    T.eq(latest.items[1].cover_url, CDN .. "/static/posters/finto1-medium.webp", "smallImage è quadrata: si usa mediumImage")
    T.eq(latest.items[2].cover_url, CDN .. "/static/posters/finto4.jpg", "senza la media: la grande, verticale, prima della quadrata")
    T.eq(os.date("!%Y-%m-%d", latest.items[1].updated_at), "2026-12-06")
    T.eq(Atsu.parse_items('{"items":[{"id":"q","title":"Q","medium":"Novel"}]}', 1).items[1], nil, "niente romanzi")
    T.eq(Atsu.parse_items('{"error":1}', 24), nil)
end)

T.test("Atsu: scheda con id AniList, autori, disegnatori e titoli alternativi", function()
    local s = Atsu.parse_series(T.fixture("atsu/series-sintetico.json"), "aB3dE")
    T.eq(s.key, "atsu:aB3dE")
    T.eq(s.title, "Lanterna del Porto")
    T.eq(s.anilist_id, 424242, "l'id arriva come stringa")
    T.eq(s.author, "Autrice Finta")
    T.eq(s.artist, "Disegnatore Finto")
    T.same(s.alt_titles, { "Harbor Lantern", "Minato no Tourou", "港の灯籠" })
    T.same(s.genres, { "Adventure", "Drama" })
    T.eq(s.type_label, "Manga")
    T.eq(s.status, "In corso")
    T.eq(s.year, 2019)
    -- the medium poster (360x540, ~66 KB) also here: the large JPG (720x972, ~700 KB) ended
    -- up in the Library and in «Continua» for nothing (0.37.1)
    T.eq(s.cover_url, CDN .. "/static/posters/finto1-medium.webp", "la media anche nella scheda")
    T.eq(s.url, BASE .. "/manga/aB3dE")
    T.eq(s.lang, "en")
    T.contains(s.description, "inventata")
    T.eq(Atsu.parse_series('{"mangaPage":null}', "x"), nil)
    T.eq(Atsu.parse_series("<html></html>", "x"), nil)
    T.eq(Atsu.parse_series('{"mangaPage":{"id":"n","title":"N","medium":"Novel"}}', "n"), nil, "un romanzo non è una serie")
    local bare = Atsu.parse_series('{"mangaPage":{"id":"b","title":"B","anilistId":null,"authors":null,"poster":null}}', "b")
    T.eq(bare.anilist_id, nil)
    T.eq(bare.author, nil)
    T.eq(bare.cover_url, nil)
    local big = Atsu.parse_series('{"mangaPage":{"id":"g","title":"G","poster":{"image":"posters/g.jpg"}}}', "g")
    T.eq(big.cover_url, CDN .. "/static/posters/g.jpg", "senza la media: la grande")
end)

T.test("Atsu: la media «-w360.avif» della scheda diventa «-medium.webp» (il CDN non ha «-w360.webp»)", function()
    -- 14/12/2026: the series page names its posters -w360/-w240.avif; their WebP twins answer
    -- 404, so the cover failed and left the Library and LibriMela's Home without it. The
    -- same poster as -medium.webp (360x540) and -large.webp (400x600) is there.
    local s = Atsu.parse_series('{"mangaPage":{"id":"w","title":"W","poster":{"image":"posters/w.jpg",'
        .. '"smallImage":"posters/w-w240.avif","mediumImage":"posters/w-w360.avif",'
        .. '"largeImage":"posters/w-large.avif"}}}', "w")
    T.eq(s.cover_url, CDN .. "/static/posters/w-medium.webp", "la media in WebP, col nome che il CDN ha")
    T.eq(Atsu.image("posters/w-w240.avif"), CDN .. "/static/posters/w-medium.webp", "mai la -w240 quadrata o assente")
    T.eq(Atsu.image("/static/posters/w-large.avif"), CDN .. "/static/posters/w-large.webp")
    T.eq(Atsu.image("posters/w-medium.avif"), CDN .. "/static/posters/w-medium.webp", "il nome di prima resta com'era")
    T.eq(Atsu.image("posters/a-w360x.avif"), CDN .. "/static/posters/a-w360x.webp", "solo il suffisso esatto")
end)

T.test("Atsu: un campo copertina null o vuoto passa al successivo (json.null)", function()
    local res = Atsu.parse_items('{"items":[{"id":"n","title":"N","posterMedium":null,'
        .. '"mediumImage":"","poster":"posters/n.jpg","posterSmall":"posters/n-small.webp"}]}', 24)
    T.eq(res.items[1].cover_url, CDN .. "/static/posters/n.jpg", "null e stringa vuota saltati")
    local s = Atsu.parse_series('{"mangaPage":{"id":"m","title":"M","poster":'
        .. '{"mediumImage":null,"image":"posters/m.jpg"}}}', "m")
    T.eq(s.cover_url, CDN .. "/static/posters/m.jpg")
end)

T.test("Atsu: un campo copertina presente ma inutilizzabile passa al successivo", function()
    local res = Atsu.parse_items('{"items":[{"id":"n","title":"N","posterMedium":"m-medium.webp",'
        .. '"mediumImage":"https://altro.example/x.webp","poster":"posters/n.jpg"}]}', 24)
    T.eq(res.items[1].cover_url, CDN .. "/static/posters/n.jpg", "nome senza cartella e altro host saltati")
    local s = Atsu.parse_series('{"mangaPage":{"id":"m","title":"M","poster":'
        .. '{"mediumImage":"m-medium.webp","image":"posters/m.jpg"}}}', "m")
    T.eq(s.cover_url, CDN .. "/static/posters/m.jpg")
end)

T.test("Atsu: l'id del capitolo è il numero, qualunque gruppo vinca (T-01)", function()
    local list = Atsu.parse_chapters(T.fixture("atsu/chapters-sintetico.json"))
    local ids = {}
    for _, ch in ipairs(list) do ids[#ids + 1] = ch.id end
    T.eq(table.concat(ids, ","), "1,2,2.5,3,4,5,7.1,xoS1", "numeri in ordine, poi le righe senza numero")
    T.eq(list[1].number, 1)
    T.eq(list[3].label, "Capitolo 2.5 – Il faro")
    T.eq(list[4].label, "Capitolo 3 – La tempesta")
    T.eq(list[1].title, nil, "«Chapter 1» è solo il numero")
    T.eq(list[7].number, 7.1)
    T.eq(list[8].label, "Oneshot speciale")
    T.eq(list[8].number, nil)
    T.eq(os.date("!%Y-%m-%d", list[1].date), "2026-12-02", "data della versione scelta (gruppo A)")

    -- the same chapters with the other group ahead keep exactly the same ids
    local doc = require("tascabile/util/json").decode(T.fixture("atsu/chapters-sintetico.json"))
    for _, row in ipairs(doc.chapters) do
        if row.scanlationMangaId == "grpB" then row.scanlationMangaId = "grpZ" end
    end
    for i = 1, 3 do
        doc.chapters[#doc.chapters + 1] = { id = "extra" .. i, number = 100 + i, scanlationMangaId = "grpZ" }
    end
    local other = Atsu.parse_chapters(require("tascabile/util/json").encode(doc))
    local same = {}
    for _, ch in ipairs(other) do same[ch.id] = true end
    for _, id in ipairs(ids) do T.ok(same[id], "id stabile anche se cambia il gruppo: " .. id) end

    -- locked chapters: the site makes them in the page from the series' `lockedChapters`
    -- (ids "locked:<group>:<number>"), allChapters does not list them; if it ever did,
    -- they stay out (no "new" chapter that cannot be downloaded)
    doc = require("tascabile/util/json").decode(T.fixture("atsu/chapters-sintetico.json"))
    doc.chapters[#doc.chapters + 1] = { id = "locked:grpA:8", number = 8, scanlationMangaId = "grpA" }
    doc.chapters[#doc.chapters + 1] = { id = "c9A", number = 9, scanlationMangaId = "grpA", locked = true }
    local with_locked = Atsu.parse_chapters(require("tascabile/util/json").encode(doc))
    T.eq(#with_locked, #list, "i capitoli bloccati non entrano")
    T.eq(Atsu.versions(require("tascabile/util/json").encode(doc))["8"], nil)

    T.eq(Atsu.parse_chapters("non json"), nil)
    T.eq(#Atsu.parse_chapters('{"chapters":[]}'), 0)
end)

T.test("Atsu: versione da scaricare per numero, dal gruppo con più capitoli", function()
    local rows = Atsu.versions(T.fixture("atsu/chapters-sintetico.json"))
    T.eq(rows["1"], "c1A", "gruppo A (5 righe) batte gruppo B (4)")
    T.eq(rows["2.5"], "c25B", "solo il gruppo B ce l'ha")
    T.eq(rows["7.1"], "c71A")
    T.eq(rows.xoS1, "oS1")
end)

T.test("Atsu: pagine solo dal CDN", function()
    local pages = Atsu.parse_pages(T.fixture("atsu/read-sintetico.json"))
    T.eq(#pages, 3, "l'URL senza schema si scarta")
    T.eq(pages[1], CDN .. "/static/pages/aB3dE/c2A/0.webp", "atsu.moe/static risponde 410: si usa il CDN")
    T.eq(pages[3], CDN .. "/static/pages/aB3dE/c2A/2.webp")
    T.eq(Atsu.parse_pages('{"readChapter":null}'), nil)
end)

local function client(routes)
    local transport = T.fake_transport(routes)
    return Http.new({ transport = transport, sleep = function() end }), transport
end

local function search_url(q, safe)
    return BASE .. "/collections/manga/documents/search?q=" .. q
        .. "&query_by=title%2CenglishTitle%2CotherNames&filter_by=medium%3A%3DComic%20%26%26%20hidden%3A%3Dfalse"
        .. (safe and "%20%26%26%20isAdult%3A%3Dfalse" or "")
        .. "&per_page=24&page=1"
end
local CHAPTERS = BASE .. "/api/manga/allChapters?mangaId=aB3dE"

-- 26/12/2026: the newest chapters exist only as AVIF (the WebP twin answers 404), and
-- KOReader has no AVIF decoder: another group's version, or a clear answer.
T.test("Atsu: capitolo solo in AVIF, l'altra versione leggibile o un motivo chiaro", function()
    local LIST = BASE .. "/api/manga/allChapters?mangaId=op"
    local READ = BASE .. "/api/read/chapter?mangaId=op&chapterId="
    local function rows(list)
        local out = {}
        for _, r in ipairs(list) do
            out[#out + 1] = string.format('{"id":"%s","number":%s,"scanlationMangaId":"%s","createdAt":%d}', r[1], r[2], r[3], r[4])
        end
        return '{"chapters":[' .. table.concat(out, ",") .. "]}"
    end
    local function read(ext)
        return '{"readChapter":{"pages":[{"image":"/static/pages/op/x/0.' .. ext .. '"},{"image":"/static/pages/op/x/1.' .. ext .. '"}]}}'
    end
    local asked = {}
    local function body(name, data, status)
        return function()
            asked[#asked + 1] = name
            return { status = status or 200, body = data }
        end
    end
    -- group A has the most rows; of chapter 1 there are three more versions
    local list = rows({ { "a1", 1, "A", 1 }, { "a2", 2, "A", 1 }, { "a3", 3, "A", 1 }, { "b1", 1, "B", 5 },
        { "b2", 2, "B", 5 }, { "c1", 1, "C", 9 } })
    local function pages(routes, chapter)
        asked = {}
        routes[LIST] = body("list", list)
        return Registry.instance("atsu", (client(routes))):pages("op", chapter.id, chapter)
    end

    -- a readable chapter costs one request, as before
    local got = assert(pages({ [READ .. "a1"] = body("a1", read("webp")) }, { id = "1", version = "a1" }))
    T.eq(#got, 2)
    T.same(asked, { "a1" })

    -- the first readable version, by the same order as the choice (rows, then the newest)
    got = assert(pages({
        [READ .. "a1"] = body("a1", read("avif")), [READ .. "b1"] = body("b1", read("webp")),
        [READ .. "c1"] = body("c1", read("avif")),
    }, { id = "1", version = "a1" }))
    T.eq(got[1], CDN .. "/static/pages/op/x/0.webp")
    T.same(asked, { "a1", "list", "b1" })

    -- a version that went away is skipped
    got = assert(pages({
        [READ .. "a1"] = body("a1", read("avif")), [READ .. "b1"] = body("b1", "", 404),
        [READ .. "c1"] = body("c1", read("webp")),
    }, { id = "1", version = "a1" }))
    T.eq(#got, 2)

    -- only AVIF: why, with a kind of its own; no page is asked
    local none, err = pages({ [READ .. "a3"] = body("a3", read("avif")) }, { id = "3", version = "a3" })
    T.eq(none, nil)
    T.eq(err.kind, "unreadable")
    T.contains(err.message, "AVIF")
    T.same(asked, { "a3", "list" })
    -- the same without the version saved: the list is asked once
    none, err = pages({ [READ .. "a3"] = body("a3", read("avif")) }, { id = "3" })
    T.eq(none, nil)
    T.eq(err.kind, "unreadable")
    T.same(asked, { "list", "a3" })

    -- a version that answers with an error does not hide a readable one after it
    got = assert(pages({
        [READ .. "a1"] = body("a1", read("avif")), [READ .. "b1"] = body("b1", "", 403),
        [READ .. "c1"] = body("c1", read("webp")),
    }, { id = "1", version = "a1" }))
    T.eq(#got, 2)
    -- no network: no other request, the chapter waits like any other
    none, err = pages({
        [READ .. "a1"] = body("a1", read("avif")), [READ .. "b1"] = function() return { error = "timeout" } end,
        [READ .. "c1"] = body("c1", read("webp")),
    }, { id = "1", version = "a1" })
    T.eq(none, nil)
    T.ok(require("tascabile/downloads/queue").waits_for_network(err), tostring(err.kind))
    T.same(asked, { "a1", "list" })

    -- another error and nothing readable: that is the answer, «only AVIF» is not known
    none, err = pages({
        [READ .. "a2"] = body("a2", read("avif")), [READ .. "b2"] = body("b2", "", 500),
    }, { id = "2", version = "a2" })
    T.eq(none, nil)
    T.ok(err.kind ~= "unreadable", tostring(err.kind))
end)

T.test("Atsu: rete (ricerca, elenchi, scheda, capitoli, pagine)", function()
    local seen, asked = {}, 0
    local function json_route(fixture)
        return function(req)
            seen[#seen + 1] = req
            return { status = 200, fixture = fixture }
        end
    end
    local http = client({
        [search_url("lanterna%20del%20porto", true)] = json_route("atsu/search-sintetico.json"),
        [BASE .. "/api/home2/recentlyUpdated?offset=0&limit=24&mediums=Comic"] = json_route("atsu/latest-sintetico.json"),
        [BASE .. "/api/home2/popular?offset=48&limit=24&mediums=Comic&timeframe=weekly"] = json_route("atsu/latest-sintetico.json"),
        [BASE .. "/api/manga/page?id=aB3dE"] = json_route("atsu/series-sintetico.json"),
        [CHAPTERS] = function(req)
            asked = asked + 1
            return json_route("atsu/chapters-sintetico.json")(req)
        end,
        [BASE .. "/api/read/chapter?mangaId=aB3dE&chapterId=c2A"] = json_route("atsu/read-sintetico.json"),
        [BASE .. "/api/read/chapter?mangaId=aB3dE&chapterId=oS1"] = json_route("atsu/read-sintetico.json"),
        [BASE .. "/api/read/chapter?mangaId=aB3dE&chapterId=c3A"] = json_route("atsu/read-sintetico.json"),
    })
    local src = Registry.instance("atsu", http)
    T.eq(src.name, "Atsumaru")

    local found = assert(src:search("  lanterna del porto ", 1))
    T.eq(#found.items, 2, "come Safe sul sito: resta fuori il titolo isAdult")
    T.eq(found.items[1].key, "atsu:aB3dE")
    T.eq(found.items[1].lang, "en")
    T.eq(seen[#seen].headers.Accept, "application/json")
    -- the old option changes nothing: the search is always Safe
    found = assert(src:search("lanterna del porto", 1, {}, { show_adult = true }))
    T.eq(#found.items, 2)
    T.same(src:search("   ", 1), { items = {}, has_more = false })

    local latest = assert(src:catalog("latest", 1))
    T.eq(#latest.items, 1, "come Safe: senza il titolo isAdult")
    local popular = assert(src:catalog("popular", 3, {}, { show_adult = true }))
    T.eq(#popular.items, 1, "l'opzione vecchia non cambia nulla")

    local s = assert(src:series("aB3dE"))
    T.eq(s.anilist_id, 424242)
    T.eq(s.chapter_count, 8)
    T.eq(s.chapters[1].order, 1)
    T.eq(s.chapters[1].id, "1")
    T.eq(asked, 1)

    local info = assert(src:series_info("aB3dE"))
    T.eq(info.chapters, nil, "la scheda leggera non chiede i capitoli")

    -- download: every chapter runs in a process of its own (Async), so the version
    -- comes with the chapter saved in the Library (`version`), not from a memory cache
    local by_id = {}
    for _, ch in ipairs(s.chapters) do by_id[ch.id] = ch end
    T.eq(by_id["2"].version, "c2A", "la versione scelta è nella scheda del capitolo")
    T.eq(by_id.xoS1.version, "oS1")
    local pages = assert(Registry.instance("atsu", http):pages("aB3dE", "2", by_id["2"]))
    T.eq(#pages, 3)
    T.eq(#assert(Registry.instance("atsu", http):pages("aB3dE", "xoS1", by_id.xoS1)), 3, "riga senza numero: la sua versione")
    T.eq(asked, 1, "con la versione nel capitolo nessuna lista in più, anche in un processo nuovo")
    -- the version saved is gone from the site (404): the list is read again, once
    assert(Registry.instance("atsu", http):pages("aB3dE", "2", { id = "2", version = "vecchia" }))
    T.eq(asked, 2, "versione sparita: si rilegge la lista")
    assert(Registry.instance("atsu", http):pages("aB3dE", "3", { id = "3", version = "../x" }))
    T.eq(asked, 3, "una versione non valida non va in un URL: si rilegge la lista")
    -- chapters saved before `version` existed: the list, as before
    assert(Registry.instance("atsu", http):pages("aB3dE", "3"))
    T.eq(asked, 4)
    local _, err = src:pages("aB3dE", "99")
    T.eq(err.kind, "parse", "numero che il sito non ha più")
    T.contains(err.message, "99")
    _, err = src:pages("aB3dE", "../x")
    T.eq(err.kind, "parse")
    _, err = src:series("aB3dE/../../x")
    T.eq(err.kind, "parse")

    T.ok(require("tascabile/util/url").validate(pages[1], src.image_hosts))
    T.ok(require("tascabile/util/url").validate(s.cover_url, src.image_hosts))
    T.ok(not require("tascabile/util/url").validate("https://altro.example.org/1.webp", src.image_hosts))
end)

T.test("Atsu: l'importazione AniList chiede i capitoli solo della serie giusta", function()
    local asked = {}
    local http = client({
        [search_url("Lanterna%20del%20Porto", true)] = { status = 200, fixture = "atsu/search-sintetico.json" },
        [BASE .. "/api/manga/page?id=aB3dE"] = { status = 200, fixture = "atsu/series-sintetico.json" },
        [BASE .. "/api/manga/page?id=zZ9yY"] = { status = 200, body = '{"mangaPage":{"id":"zZ9yY","title":"Extra","medium":"Comic","anilistId":"1"}}' },
        [CHAPTERS] = function()
            asked[#asked + 1] = "aB3dE"
            return { status = 200, fixture = "atsu/chapters-sintetico.json" }
        end,
        [BASE .. "/api/manga/allChapters?mangaId=zZ9yY"] = function()
            asked[#asked + 1] = "zZ9yY"
            return { status = 200, body = '{"chapters":[]}' }
        end,
    })
    local src = Registry.instance("atsu", http)
    local item = { media = 424242, status = "CURRENT", progress = 2, info = { title = "Lanterna del Porto", titles = { "Lanterna del Porto" } } }
    local found = Import.find({ src }, item)
    T.eq(found.source, "atsu")
    T.eq(found.series.id, "aB3dE")
    T.eq(#found.series.chapters, 8)
    T.eq(table.concat(asked, ","), "aB3dE", "nessuna lista capitoli per i candidati con un altro id")
end)

T.test("Atsu: registrata al posto di MangaDot, prima tra le fonti inglesi", function()
    local ids = {}
    for _, def in ipairs(Registry.definitions()) do ids[#ids + 1] = def.id end
    T.eq(table.concat(ids, ","), "mangaworld,atsu,weebcentral,readcomicsonline,batcave")
end)

T.test("Atsu: come «Safe» del sito: nasconde solo isAdult, non i tag (decisione dell'utente, 0.36.2)", function()
    local body = '{"found":3,"page":1,"hits":['
        .. '{"document":{"id":"h1","title":"Uno","medium":"Comic","isAdult":false,"tags":["Romance","Hentai"]}},'
        .. '{"document":{"id":"s1","title":"Due","medium":"Comic","isAdult":false,"tags":["Smut"]}},'
        .. '{"document":{"id":"a1","title":"Tre","medium":"Comic","isAdult":true,"tags":["Action"]}}]}'
    local items = Atsu.parse_search(body).items
    T.eq(items[1].adult, false, "tag Hentai senza segno del sito: il sito lo mostra in Safe")
    T.eq(items[2].adult, false, "tag Smut senza segno del sito")
    T.eq(items[3].adult, true, "segnato dal sito")
    local detail = T.fixture("atsu/series-sintetico.json")
    T.eq(Atsu.parse_series(detail, "aB3dE").adult, false)
    T.eq(Atsu.parse_series(detail:gsub('"name": "Drama"', '"name": "Smut"'), "aB3dE").adult, false)
end)

T.test("Atsu: gli elenchi sono una richiesta sola, come in Safe sul sito (niente verifica in più)", function()
    local latest = BASE .. "/api/home2/recentlyUpdated?offset=0&limit=24&mediums=Comic"
    local transport, log = T.fake_transport({ [latest] = { status = 200, fixture = "atsu/latest-sintetico.json" } })
    local src = Registry.instance("atsu", Http.new({ transport = transport, sleep = function() end }))
    local res = assert(src:catalog("latest", 1))
    T.eq(#res.items, 1, "aD1lT segnato dal sito resta fuori")
    T.eq(res.items[1].title, "Lanterna del Porto")
    T.eq(#log, 1, "una sola richiesta")
end)

T.test("Atsu: mai adult=1 negli elenchi (per il sito: solo adulti), neanche con l'opzione vecchia", function()
    local asked = {}
    local http = client(setmetatable({}, { __index = function(_, u)
        asked[#asked + 1] = u
        if u:find("adult=1", 1, true) then
            -- what atsu.moe answers: adults only, in every list
            return { status = 200, body = '{"items":[{"id":"x1","title":"Solo adulti","isAdult":true,"medium":"Comic"}]}' }
        end
        if u:find("/api/home2/", 1, true) then return { status = 200, fixture = "atsu/latest-sintetico.json" } end
        return nil
    end }))
    local src = Registry.instance("atsu", http)
    for _, listing in ipairs({ "latest", "popular", "top_rated", "recent" }) do
        local res = assert(src:catalog(listing, 1, {}, { show_adult = true }))
        T.eq(res.items[1] and res.items[1].title, "Lanterna del Porto", listing .. ": l'elenco normale del sito")
    end
    for _, u in ipairs(asked) do T.ok(not u:find("adult=", 1, true), "nessun adult= in " .. u) end
end)

T.test("Atsu: id con - e _ (comuni sul sito) non fermano l'elenco", function()
    local list = BASE .. "/api/home2/recentlyUpdated?offset=0&limit=24&mediums=Comic"
    local body = '{"items":['
        .. '{"id":"9hp_","title":"Uno","isAdult":false,"medium":"Comic"},'
        .. '{"id":"-MDN","title":"Due","isAdult":false,"medium":"Comic"},'
        .. '{"id":"aB3dE","title":"Tre","isAdult":false,"medium":"Comic"}]}'
    local src = Registry.instance("atsu", client({ [list] = { status = 200, body = body } }))
    local res, err = src:catalog("latest", 1)
    T.ok(res, "elenco mostrato: " .. tostring(err and err.message))
    local keys = {}
    for _, it in ipairs(res and res.items or {}) do keys[#keys + 1] = it.key end
    T.eq(table.concat(keys, ","), "atsu:9hp_,atsu:-MDN,atsu:aB3dE")
end)

T.test("Atsu: una serie e un capitolo senza numero con - e _ nell'id si aprono e si scaricano", function()
    local series = T.fixture("atsu/series-sintetico.json"):gsub("aB3dE", "9hp_")
    local http = client({
        [BASE .. "/api/manga/page?id=9hp_"] = { status = 200, body = series },
        [BASE .. "/api/read/chapter?mangaId=9hp_&chapterId=-o_S"] = { status = 200, fixture = "atsu/read-sintetico.json" },
    })
    local src = Registry.instance("atsu", http)
    local info, err = src:series_info("9hp_")
    T.ok(info, "scheda: " .. tostring(err and err.message))
    T.eq(info and info.id, "9hp_")
    local pages, perr = src:pages("9hp_", "x-o_S", { id = "x-o_S", version = "-o_S" })
    T.ok(pages, "pagine: " .. tostring(perr and perr.message))
    -- still never a path in the URL
    T.eq(select(2, src:pages("9hp_", "x../a")).kind, "parse")
    T.eq(select(2, src:series_info("9hp_/../x")).kind, "parse")
end)
