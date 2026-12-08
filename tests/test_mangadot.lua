-- MangaDot on synthetic API answers (fixtures/mangadot/*-sintetico.json: invented
-- titles, no real pages or covers), through a fake transport.
local T = require("t")
local MangaDot = require("tascabile/sources/mangadot")
local Http = require("tascabile/network/http")
local Import = require("tascabile/core/anilist_import")
local Registry = require("tascabile/sources/registry")

local BASE = "https://mangadot.net"

T.test("MangaDot: ricerca ed elenchi dal JSON dell'API", function()
    local res = MangaDot.parse_list(T.fixture("mangadot/search-sintetico.json"))
    T.eq(#res.items, 3, "la riga senza id si scarta")
    T.eq(res.has_more, true)
    local a = res.items[1]
    T.eq(a.id, "501")
    T.eq(a.title, "Lanterna del Porto")
    T.eq(a.cover_url, BASE .. "/uploads/thumbs/320/aa11bb22cc33.webp.webp")
    T.eq(a.subtitle, "Ultimo: 38.5")
    T.eq(a.status, "In corso")
    T.eq(a.adult, false)
    T.same(a.genres, { "Adventure", "Drama" })
    T.eq(os.date("!%Y-%m-%d", a.updated_at), "2026-12-06")
    local b = res.items[2]
    T.eq(b.subtitle, "Manhwa · 2021", "senza ultimo capitolo: tipo e anno")
    T.eq(b.adult, false, "«erotica» senza is_adult non è 18+ (come Berserk sul sito)")
    T.eq(b.updated_at, nil)
    local c = res.items[3]
    T.eq(c.adult, true)
    T.eq(c.cover_url, nil)
    T.eq(c.status, "In pausa")

    local latest = MangaDot.parse_list(T.fixture("mangadot/latest-sintetico.json"))
    T.eq(#latest.items, 1)
    T.eq(latest.has_more, false, "ultima pagina")
    T.ok(latest.items[1].updated_at)

    local ordered = MangaDot.exact_first({ { title = "Berserk of Gluttony" }, { title = "BERSERK" }, { title = "Berserk!" } }, "berserk")
    T.eq(ordered[1].title, "BERSERK", "titolo uguale alla ricerca in cima")
    T.eq(ordered[2].title, "Berserk!")
    T.eq(ordered[3].title, "Berserk of Gluttony", "gli altri nell'ordine del sito")
    T.eq(MangaDot.parse_list("<html>cambiato</html>"), nil)
    T.eq(MangaDot.parse_list('{"error":"x"}'), nil)
    T.eq(#MangaDot.parse_list('{"manga_list":[],"pagination":{"current_page":1,"total_pages":0}}').items, 0)
end)

T.test("MangaDot: scheda con id AniList, autori e titoli alternativi", function()
    local s = MangaDot.parse_series(T.fixture("mangadot/series-sintetico.json"), "501")
    T.eq(s.key, "mangadot:501")
    T.eq(s.title, "Lanterna del Porto")
    T.eq(s.anilist_id, 424242)
    T.eq(s.author, "Autrice Finta")
    T.eq(s.artist, "Disegnatore Finto, Assistente Finto")
    T.same(s.alt_titles, { "Minato no Tourou", "港の灯籠", "Harbor Lantern" })
    T.eq(s.type_label, "Manga")
    T.eq(s.status, "In corso")
    T.eq(s.year, 2019)
    T.eq(s.cover_url, BASE .. "/uploads/aa11bb22cc33.webp")
    T.eq(s.url, BASE .. "/manga/501")
    T.contains(s.description, "inventata")
    T.eq(MangaDot.parse_series('{"manga":null}', "1"), nil)
    T.eq(MangaDot.parse_series("<html></html>", "1"), nil)
    local no_ids = MangaDot.parse_series('{"manga":{"id":7,"title":"X","anilist_id":null,"authors":null}}', "7")
    T.eq(no_ids.anilist_id, nil)
    T.eq(no_ids.author, nil)
end)

T.test("MangaDot: un capitolo per numero, dal gruppo con più capitoli", function()
    local list = MangaDot.parse_chapters(T.fixture("mangadot/chapters-sintetico.json"))
    local ids = {}
    for _, ch in ipairs(list) do ids[#ids + 1] = ch.id end
    -- ch. 1: group 10 (4 uploads) beats group 20; the Italian row is left out;
    -- ch. 4 comes from a non-user source; the one-shot keeps its place
    T.eq(table.concat(ids, ","), "u9001,u9002,u9003,u9201,7004,u9400")
    T.eq(list[2].number, 2, "\"2.00\" come numero")
    T.eq(list[3].title, "Il faro")
    T.eq(list[3].label, "Capitolo 2.5 – Il faro")
    T.eq(list[1].title, nil, "«Chapter 1» è solo il numero")
    T.eq(list[6].label, "Oneshot speciale")
    T.eq(list[6].number, nil)
    T.eq(MangaDot.parse_chapters("non json"), nil)
    T.eq(#MangaDot.parse_chapters("[]"), 0)
end)

T.test("MangaDot: pagine del capitolo solo da host di MangaDot", function()
    local pages = MangaDot.parse_pages(T.fixture("mangadot/images-sintetico.json"))
    T.eq(#pages, 3, "l'URL senza schema si scarta")
    T.eq(pages[1], BASE .. "/chapters/manga_501/user_0_ch2_en_x/001.webp")
    T.eq(pages[3], "https://cdn.mangadot.net/chapters/manga_501/user_0_ch2_en_x/003.webp")
    T.eq(MangaDot.parse_pages('{"type":"x","status":404}'), nil)
end)

local function client(routes)
    local transport = T.fake_transport(routes)
    return Http.new({ transport = transport, sleep = function() end }), transport
end

T.test("MangaDot: rete (ricerca, elenchi, scheda, capitoli, pagine)", function()
    local seen = {}
    local function json_route(fixture)
        return function(req)
            seen[#seen + 1] = req
            return { status = 200, fixture = fixture }
        end
    end
    local http = client({
        [BASE .. "/api/search?search=lanterna%20del%20porto&filters=off&page=1"] = json_route("mangadot/search-sintetico.json"),
        [BASE .. "/api/manga/section/most-tracked?page=3&limit=24"] = json_route("mangadot/latest-sintetico.json"),
        [BASE .. "/api/manga/501"] = json_route("mangadot/series-sintetico.json"),
        [BASE .. "/api/manga/501/chapters/list?lang=en"] = json_route("mangadot/chapters-sintetico.json"),
        [BASE .. "/api/uploads/9002/images"] = json_route("mangadot/images-sintetico.json"),
        [BASE .. "/api/chapters/7004/images"] = json_route("mangadot/images-sintetico.json"),
        [BASE .. "/api/uploads/9003/images"] = { status = 403, body = '{"code":"forbidden"}' },
    })
    local src = Registry.instance("mangadot", http)
    T.eq(src.name, "MangaDot")

    local found = assert(src:search("  lanterna del porto ", 1))
    T.eq(#found.items, 2, "senza 18+ resta fuori solo il titolo con is_adult")
    T.eq(found.items[1].key, "mangadot:501")
    T.eq(found.items[1].lang, "en")
    T.eq(seen[#seen].headers.Accept, "application/json")
    T.eq(seen[#seen].headers.Referer, BASE .. "/")
    found = assert(src:search("lanterna del porto", 1, {}, { show_adult = true }))
    T.eq(#found.items, 3)
    T.same(src:search("   ", 1), { items = {}, has_more = false })

    local popular = assert(src:catalog("popular", 3))
    T.eq(#popular.items, 1)
    T.eq(popular.has_more, false)

    local s = assert(src:series("501"))
    T.eq(s.anilist_id, 424242)
    T.eq(s.chapter_count, 6)
    T.eq(s.chapters[1].order, 1)
    T.eq(s.chapters[1].label, "Capitolo 1")

    local info = assert(src:series_info("501"))
    T.eq(info.chapters, nil, "la scheda leggera non chiede i capitoli")

    local pages = assert(src:pages("501", "u9002"))
    T.eq(#pages, 3)
    T.eq(#assert(src:pages("501", "7004")), 3, "capitolo non caricato da utenti: /api/chapters/")
    local _, err = src:pages("501", "u9003")
    T.contains(err.message, "verifica delle richieste", "403 dall'API: errore chiaro, nessun aggiramento")
    _, err = src:pages("501", "../x")
    T.eq(err.kind, "parse")
    _, err = src:series("501/../../x")
    T.eq(err.kind, "parse")

    T.same(src:image_headers(), { Referer = BASE .. "/" })
    T.ok(require("tascabile/util/url").validate(pages[3], src.image_hosts))
    T.ok(not require("tascabile/util/url").validate("https://altro.example.org/1.webp", src.image_hosts))
end)

T.test("MangaDot: l'importazione AniList chiede i capitoli solo della serie giusta", function()
    local asked = {}
    local http = client({
        [BASE .. "/api/search?search=Lanterna%20del%20Porto&filters=off&page=1"] = { status = 200, fixture = "mangadot/search-sintetico.json" },
        [BASE .. "/api/manga/501"] = { status = 200, fixture = "mangadot/series-sintetico.json" },
        [BASE .. "/api/manga/502"] = { status = 200, body = '{"manga":{"id":502,"title":"Giardino di Notte","anilist_id":1}}' },
        [BASE .. "/api/manga/501/chapters/list?lang=en"] = function()
            asked[#asked + 1] = "501"
            return { status = 200, fixture = "mangadot/chapters-sintetico.json" }
        end,
        [BASE .. "/api/manga/502/chapters/list?lang=en"] = function()
            asked[#asked + 1] = "502"
            return { status = 200, body = "[]" }
        end,
    })
    local src = Registry.instance("mangadot", http)
    local item = { media = 424242, status = "CURRENT", progress = 2, info = { title = "Lanterna del Porto", titles = { "Lanterna del Porto" } } }
    local found = Import.find({ src }, item)
    T.eq(found.source, "mangadot")
    T.eq(found.series.id, "501")
    T.eq(#found.series.chapters, 6)
    T.eq(table.concat(asked, ","), "501", "nessuna lista capitoli per i candidati con un altro id")

    asked = {}
    found = Import.find({ src }, { media = 777, status = "CURRENT", progress = 0, info = { title = "Lanterna del Porto", titles = { "Lanterna del Porto" } } })
    T.ok(found.missing)
    T.eq(#asked, 0)
end)

T.test("MangaDot: registrata accanto a WeebCentral, prima tra le fonti inglesi", function()
    local ids = {}
    for _, def in ipairs(Registry.definitions()) do ids[#ids + 1] = def.id end
    T.eq(table.concat(ids, ","), "mangaworld,mangadot,weebcentral,readcomicsonline,batcave")
end)
