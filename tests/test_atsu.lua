-- Atsumaru (atsu.moe) on synthetic API answers (fixtures/atsu/*-sintetico.json: invented
-- titles, no real pages or covers), through a fake transport.
local T = require("t")
local Atsu = require("tascabile/sources/atsu")
local Http = require("tascabile/network/http")
local Import = require("tascabile/core/anilist_import")
local Registry = require("tascabile/sources/registry")

local url = require("tascabile/util/url")

local BASE = "https://atsu.moe"
local CDN = "https://cdn.atsu.moe"

T.test("Atsu: ricerca solo fumetti, copertine WebP al posto di AVIF", function()
    local res = Atsu.parse_search(T.fixture("atsu/search-sintetico.json"))
    T.eq(#res.items, 3, "il romanzo e la riga senza id si scartano")
    T.eq(res.has_more, true, "30 risultati, pagina 1 da 24")
    local a = res.items[1]
    T.eq(a.id, "aB3dE")
    T.eq(a.title, "Lanterna del Porto")
    T.eq(a.cover_url, CDN .. "/static/posters/finto1-small.webp", "mai AVIF: Tascabile non lo decodifica")
    T.eq(a.status, "In corso")
    T.eq(a.subtitle, "Manga · 2019")
    T.eq(a.adult, false)
    local b = res.items[2]
    T.eq(b.cover_url, nil)
    T.eq(b.status, "Completato")
    T.eq(res.items[3].adult, true)
    T.eq(res.items[3].status, "In pausa")
    T.eq(Atsu.parse_search("<html>cambiato</html>"), nil)
    T.eq(Atsu.parse_search('{"message":"x"}'), nil)
    T.eq(#Atsu.parse_search('{"found":0,"page":1,"hits":[]}').items, 0)

    local latest = Atsu.parse_items(T.fixture("atsu/latest-sintetico.json"), 24)
    T.eq(#latest.items, 2)
    T.eq(latest.has_more, false, "meno voci del limite: ultima pagina")
    T.eq(latest.items[1].cover_url, CDN .. "/static/posters/finto1-small.webp")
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
    T.eq(s.cover_url, CDN .. "/static/posters/finto1.jpg", "la copertina grande è JPG")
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
        .. (safe and "%20%26%26%20isAdult%3A%3Dfalse%20%26%26%20tags%3A%21%3D%5BHentai%2CSmut%5D" or "")
        .. "&per_page=24&page=1"
end
-- the check of a list without 18+: which of these ids are for adults (flag or Hentai/Smut tag)
local function adult_check_url(ids)
    return BASE .. "/collections/manga/documents/search?q=%2A&query_by=title&filter_by="
        .. url.encode("id:[`" .. table.concat(ids, "`,`") .. "`] && (isAdult:=true || tags:=[Hentai,Smut])")
        .. "&include_fields=id&per_page=" .. #ids
end
local CHAPTERS = BASE .. "/api/manga/allChapters?mangaId=aB3dE"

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
        [search_url("lanterna%20del%20porto", false)] = json_route("atsu/search-sintetico.json"),
        [BASE .. "/api/home2/recentlyUpdated?offset=0&limit=24&mediums=Comic"] = json_route("atsu/latest-sintetico.json"),
        [adult_check_url({ "aB3dE" })] = { status = 200, body = '{"found":0,"page":1,"hits":[]}' },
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
    T.eq(#found.items, 2, "senza 18+ resta fuori il titolo per adulti")
    T.eq(found.items[1].key, "atsu:aB3dE")
    T.eq(found.items[1].lang, "en")
    T.eq(seen[#seen].headers.Accept, "application/json")
    found = assert(src:search("lanterna del porto", 1, {}, { show_adult = true }))
    T.eq(#found.items, 3)
    T.same(src:search("   ", 1), { items = {}, has_more = false })

    local latest = assert(src:catalog("latest", 1))
    T.eq(#latest.items, 1, "senza 18+")
    local popular = assert(src:catalog("popular", 3, {}, { show_adult = true }))
    T.eq(#popular.items, 2)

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
        [search_url("Lanterna%20del%20Porto", false)] = { status = 200, fixture = "atsu/search-sintetico.json" },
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

T.test("Atsu: 18+ anche dai tag Hentai e Smut, non i manga maturi (Berserk, GANTZ)", function()
    local body = '{"found":4,"page":1,"hits":['
        .. '{"document":{"id":"h1","title":"Uno","medium":"Comic","isAdult":false,"tags":["Romance","Hentai"]}},'
        .. '{"document":{"id":"s1","title":"Due","medium":"Comic","isAdult":false,"tags":["Smut"]}},'
        .. '{"document":{"id":"b1","title":"Tre","medium":"Comic","isAdult":false,"tags":["Action","Horror"],"mbContentRating":"Erotica"}},'
        .. '{"document":{"id":"g1","title":"Quattro","medium":"Comic","isAdult":false,"tags":["Sci-Fi","Adult"]}}]}'
    local items = Atsu.parse_search(body).items
    T.eq(items[1].adult, true, "Hentai")
    T.eq(items[2].adult, true, "Smut")
    T.eq(items[3].adult, false, "come Berserk: maturo, «Erotica» per il sito, non hentai")
    T.eq(items[4].adult, false, "come GANTZ: tag «Adult» da solo")
    local detail = T.fixture("atsu/series-sintetico.json")
    T.eq(Atsu.parse_series(detail, "aB3dE").adult, false)
    local smut = detail:gsub('"name": "Drama"', '"name": "Smut"')
    T.eq(Atsu.parse_series(smut, "aB3dE").adult, true, "scheda: genere Smut")
end)

T.test("Atsu: gli elenchi senza 18+ tolgono anche i titoli con tag Hentai o Smut", function()
    local check = adult_check_url({ "aB3dE" })
    local latest = BASE .. "/api/home2/recentlyUpdated?offset=0&limit=24&mediums=Comic"
    local http = client({
        [latest] = { status = 200, fixture = "atsu/latest-sintetico.json" },
        [check] = { status = 200, body = '{"found":1,"page":1,"hits":[{"document":{"id":"aB3dE"}}]}' },
    })
    local src = Registry.instance("atsu", http)
    local res = assert(src:catalog("latest", 1))
    T.eq(#res.items, 0, "aD1lT segnato dal sito, aB3dE dai tag")
    T.eq(res.site_count, 2, "la pagina del sito non era vuota: l'elenco non è finito")
    -- the check fails: the list is not shown unchecked
    http = client({
        [latest] = { status = 200, fixture = "atsu/latest-sintetico.json" },
        [check] = { status = 500, body = "errore" },
    })
    src = Registry.instance("atsu", http)
    local none, err = src:catalog("latest", 1)
    T.eq(none, nil)
    T.ok(err, "errore della verifica")
    T.contains(err.message, "contenuti per adulti", "il messaggio dice perché l'elenco manca")
    T.ok(err.kind, "il tipo resta, per «Riprova»")
    -- with 18+ shown no check is asked
    http = client({ [latest] = { status = 200, fixture = "atsu/latest-sintetico.json" } })
    src = Registry.instance("atsu", http)
    T.eq(#assert(src:catalog("latest", 1, {}, { show_adult = true })).items, 2)
end)

T.test("Atsu: con i 18+ accesi l'elenco è quello normale, mai adult=1 (per il sito: solo adulti)", function()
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

T.test("Atsu: id con - e _ (comuni sul sito) non fermano l'elenco, e il controllo li trova", function()
    local list = BASE .. "/api/home2/recentlyUpdated?offset=0&limit=24&mediums=Comic"
    local body = '{"items":['
        .. '{"id":"9hp_","title":"Uno","isAdult":false,"medium":"Comic"},'
        .. '{"id":"-MDN","title":"Due","isAdult":false,"medium":"Comic"},'
        .. '{"id":"aB3dE","title":"Tre","isAdult":false,"medium":"Comic"}]}'
    local http = client({
        [list] = { status = 200, body = body },
        [adult_check_url({ "9hp_", "-MDN", "aB3dE" })] = { status = 200, body = '{"found":1,"page":1,"hits":[{"document":{"id":"-MDN"}}]}' },
    })
    local src = Registry.instance("atsu", http)
    local res, err = src:catalog("latest", 1)
    T.ok(res, "elenco mostrato: " .. tostring(err and err.message))
    local titles = {}
    for _, it in ipairs(res and res.items or {}) do titles[#titles + 1] = it.title end
    T.eq(table.concat(titles, ","), "Uno,Tre", "tolto il titolo per adulti con il - nell'id")
    -- an id that could break the filter still stops the list (never unchecked)
    http = client({ [list] = { status = 200, body = '{"items":[{"id":"a`,b","title":"X","isAdult":false,"medium":"Comic"}]}' } })
    local none = Registry.instance("atsu", http):catalog("latest", 1)
    T.eq(none, nil, "un id con apici o virgole non va nel filtro")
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
