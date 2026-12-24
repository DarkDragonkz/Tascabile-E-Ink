-- Parser delle fonti sulle pagine reali catturate (fixture) e comportamento di rete.
local T = require("t")
local Http = require("tascabile/network/http")
local MangaWorld = require("tascabile/sources/mangaworld")
local WeebCentral = require("tascabile/sources/weebcentral")
local RCO = require("tascabile/sources/readcomicsonline")
local Registry = require("tascabile/sources/registry")
local model = require("tascabile/core/model")

local function source_with(def, routes)
    local transport, log = T.fake_transport(routes)
    local http = Http.new({ transport = transport, sleep = function() end })
    return def:new(http), log
end

-- ------------------------------------------------------------ MangaWorld --

T.test("MangaWorld: ricerca dall'archivio (fixture 11/2026)", function()
    local items = MangaWorld.parse_cards(T.fixture("mangaworld/search-berserk-2026-11.html"))
    T.eq(#items, 3)
    T.eq(items[1].id, "2278/berserk")
    T.eq(items[1].title, "Berserk")
    T.contains(items[1].cover_url, "https://cdn.mangaworld.me/mangas/")
    T.eq(items[1].status, "In corso")
    T.eq(items[1].adult, nil, "MangaWorld non segna più 18+ (0.37.1)")
end)

T.test("MangaWorld: archivio paginato e Home", function()
    local archive = T.fixture("mangaworld/archive-most-read-2026-11.html")
    local items = MangaWorld.parse_cards(archive)
    T.eq(#items, 20)
    T.ok(MangaWorld.parse_has_next(archive, 1))
    T.eq(MangaWorld.parse_has_next(archive, 400), false)
    local home = T.fixture("mangaworld/home-2026-11.html")
    local _, grid = require("tascabile/util/html").element_by_id(home, "div", "latest-grid")
    local latest = MangaWorld.parse_cards(grid)
    T.ok(#latest >= 10, "ultimi capitoli in Home: " .. #latest)
    T.eq(latest[1].id, "2127/sugarless")
    T.eq(latest[1].subtitle, "Capitolo 118")
end)

T.test("MangaWorld: scheda della serie", function()
    local s = MangaWorld.parse_series(T.fixture("mangaworld/detail-berserk-2026-11.html"), "2278/berserk")
    T.eq(s.title, "Berserk")
    T.eq(s.key, "mangaworld:2278/berserk")
    T.eq(s.author, "MIURA Kentaro")
    T.eq(s.artist, "MIURA Kentaro, Studio Gaga")
    T.eq(s.type_label, "Manga")
    T.eq(s.status, "In corso")
    T.eq(s.year, 1989)
    T.eq(#s.genres, 9)
    T.eq(s.genres[1], "Azione")
    T.eq(s.alt_titles[1], "Berserk Max")
    T.contains(s.description, "Berserk è la storia di Gatsu")
    T.contains(s.cover_url, "cdn.mangaworld.me/mangas/5fb842b84c29e1099b62b0dd.jpg")
end)

T.test("MangaWorld: 403 capitoli con volumi, in ordine di lettura", function()
    local raw = MangaWorld.parse_chapters(T.fixture("mangaworld/detail-berserk-2026-11.html"))
    T.eq(#raw, 403)
    local list = model.normalize_chapters(raw, "desc", "manga")
    T.eq(list[1].label, "Capitolo 00.01")
    T.eq(list[1].id, "5fb844014106670a1da64095")
    local last = list[#list]
    T.eq(last.number, 386)
    T.eq(last.id, "6a652c7ecb52c7154d4fad15")
    T.eq(last.volume, 44)
    local d = os.date("*t", last.date)
    T.same({ d.year, d.month, d.day }, { 2026, 7, 25 })
    local ids = {}
    for _, ch in ipairs(list) do
        T.ok(not ids[ch.id], "id duplicato " .. ch.id)
        ids[ch.id] = true
    end
end)

T.test("MangaWorld: pagine del lettore (style=list)", function()
    local pages = MangaWorld.parse_pages(T.fixture("mangaworld/reader-berserk-list-2026-11.html"))
    T.eq(#pages, 24)
    T.contains(pages[1], "/capitolo-386-6a652c7ecb52c7154d4fad15/1.jpg")
    T.contains(pages[24], "/24.png")
    for _, p in ipairs(pages) do T.contains(p, "https://cdn.mangaworld.me/chapters/") end
end)

T.test("MangaWorld: ricerca come sul sito, senza escludere generi (0.37.1: filtro 18+ tolto)", function()
    local seen
    local src = source_with(MangaWorld, setmetatable({}, { __index = function(_, u)
        seen = u
        return { fixture = "mangaworld/search-berserk-2026-11.html" }
    end }))
    local res = src:search("berserk", 1, { status = "ongoing" })
    T.eq(#res.items, 3)
    T.contains(seen, "https://www.mangaworld.me/archive?keyword=berserk")
    T.contains(seen, "status=ongoing")
    T.ok(not seen:find("exclude=", 1, true), "nessuna esclusione: " .. seen)
    T.eq(res.items[1].key, "mangaworld:2278/berserk")
end)

-- a card of the archive fixture with the genre «Adulti» (mature manga on the main site)
local function mw_adult_card(page)
    local first = page:find('<article class="card', 1, true)
    local stop = page:find('</article>', first, true)
    local card = page:sub(first, stop):gsub('genre=[%w%-]+">[^<]*<', 'genre=adulti">Adulti<', 1)
    local rest = page:sub(stop + 1)
    -- the second card gets «Hentai»: both names, as the site writes them (revisione 0.37.2, M1c)
    local second = rest:find('<article class="card', 1, true)
    if second then
        local stop2 = rest:find('</article>', second, true)
        local card2 = rest:sub(second, stop2):gsub('genre=[%w%-]+">[^<]*<', 'genre=hentai">Hentai<', 1)
        rest = rest:sub(1, second - 1) .. card2 .. rest:sub(stop2 + 1)
    end
    return page:sub(1, first - 1) .. card .. rest
end

T.test("MangaWorld: una scheda con genere Adulti resta, come sul sito principale", function()
    local page = mw_adult_card(T.fixture("mangaworld/search-berserk-2026-11.html"))
    local src = source_with(MangaWorld, setmetatable({}, { __index = function() return { body = page } end }))
    local res = assert(src:search("berserk", 1, {}))
    T.eq(#res.items, 3, "nessuna scheda scartata")
    T.eq(res.items[1].key, "mangaworld:2278/berserk")
    local function has(list, name)
        for _, g in ipairs(list or {}) do if g == name then return true end end
        return false
    end
    T.ok(has(res.items[1].genres, "Adulti"), "la scheda con «Adulti» c'è, col suo genere")
    T.ok(has(res.items[2].genres, "Hentai"), "la scheda con «Hentai» c'è, col suo genere")
end)

T.test("MangaWorld: «Ultimi» come la Home del sito, con una richiesta sola e site_count", function()
    local home = T.fixture("mangaworld/home-2026-11.html")
    local _, grid = require("tascabile/util/html").element_by_id(home, "div", "latest-grid")
    local cards = #MangaWorld.parse_cards(grid)
    local asked = {}
    local src = source_with(MangaWorld, setmetatable({}, { __index = function(_, u)
        asked[#asked + 1] = u
        if u == "https://www.mangaworld.me/" then return { body = home } end
        return { status = 503, body = "" }
    end }))
    local res = assert(src:catalog("latest", 1, {}))
    T.eq(#asked, 1, "solo la Home, nessun elenco da escludere")
    T.eq(res.items[1].key, "mangaworld:2127/sugarless")
    T.eq(res.site_count, cards, "site_count: le schede della pagina")
    assert(src:catalog("latest", 1, {}))
    T.eq(#asked, 2)
end)

T.test("MangaWorld: i Generi dei filtri sono quelli del modulo del sito", function()
    local page = T.fixture("mangaworld/archive-most-read-2026-11.html")
    local site = {}
    for v in page:gmatch('name="genre" value="([^"]+)"') do site[#site + 1] = v end
    T.eq(#site, 36)
    local genre
    for _, def in ipairs(MangaWorld.FILTERS) do if def.id == "genre" then genre = def end end
    local ours = {}
    for _, o in ipairs(genre.options) do ours[#ours + 1] = o[1] end
    T.eq(table.concat(ours, ","), table.concat(site, ","))
    T.eq(MangaWorld.ADULT_GENRES, nil, "nessun elenco di generi da escludere")
end)

T.test("MangaWorld: serie, capitoli e pagine via rete finta", function()
    local src = source_with(MangaWorld, {
        ["https://www.mangaworld.me/manga/2278/berserk"] = { fixture = "mangaworld/detail-berserk-2026-11.html" },
        ["https://www.mangaworld.me/manga/2278/berserk/read/6a652c7ecb52c7154d4fad15?style=list"] = { fixture = "mangaworld/reader-berserk-list-2026-11.html" },
    })
    local s = src:series("2278/berserk")
    T.eq(#s.chapters, 403)
    T.eq(s.chapter_count, 403)
    local pages = src:pages("2278/berserk", "6a652c7ecb52c7154d4fad15")
    T.eq(#pages, 24)
    local none, err = src:pages("2278/berserk", "ffff")
    T.eq(none, nil)
    T.eq(err.kind, "not_found")
end)

-- ----------------------------------------------------------- WeebCentral --

T.test("WeebCentral: ricerca e popolari (fixture 11/2026)", function()
    local items = WeebCentral.parse_search(T.fixture("weebcentral/search-berserk-2026-11.html"))
    T.eq(#items, 3)
    T.eq(items[1].id, "01J76XY7EF75DJNQCV04HTPDZK")
    T.eq(items[1].title, "Berserk")
    T.eq(items[1].status, "Ongoing")
    T.contains(items[1].cover_url, "temp.compsci88.com/cover/fallback/01J76XY7EF75DJNQCV04HTPDZK.jpg")
    T.eq(items[1].adult, true, "Berserk è segnalato Adult Content")
    local popular = WeebCentral.parse_search(T.fixture("weebcentral/popular-2026-11.html"))
    T.eq(#popular, 32)
end)

T.test("WeebCentral: «Ultimi aggiornamenti» viene dalla ricerca, il vecchio lettore della pagina è tolto", function()
    T.eq(WeebCentral.parse_latest, nil, "codice morto dalla 0.36.3, tolto nella 0.37.1")
end)

T.test("WeebCentral: scheda della serie", function()
    local s = WeebCentral.parse_series(T.fixture("weebcentral/detail-berserk-2026-11.html"), "01J76XY7EF75DJNQCV04HTPDZK")
    T.eq(s.title, "Berserk")
    T.eq(s.author, "MIURA Kentaro, MORI Kouji, Studio Gaga")
    T.eq(s.status, "Ongoing")
    T.eq(s.type_label, "Manga")
    T.eq(s.year, 1988)
    T.eq(s.adult, true)
    T.eq(s.official, true)
    T.eq(s.genres[1], "Action")
    T.contains(s.description, "His name is Guts")
    T.contains(s.cover_url, "01J76XY7EF75DJNQCV04HTPDZK")
end)

T.test("WeebCentral: elenco completo dei capitoli e pagine", function()
    local list = model.normalize_chapters(WeebCentral.parse_chapters(T.fixture("weebcentral/chapters-berserk-2026-11.html")), "desc", "manga")
    T.eq(#list, 403)
    T.eq(list[#list].label, "Chapter 386")
    T.eq(list[#list].id, "01KX4BFP5E3FEZ50TRS752CT9V")
    T.eq(list[#list].number, 386)
    local pages = WeebCentral.parse_pages(T.fixture("weebcentral/images-berserk-386-2026-11.html"))
    T.eq(#pages, 24)
    T.eq(pages[1], "https://scans-hot.planeptune.us/manga/Berserk/0386-001.png")
end)

T.test("WeebCentral: «Ultimi aggiornamenti» dalla ricerca del sito con adult=False (0.36.3)", function()
    local seen = {}
    local src = source_with(WeebCentral, setmetatable({}, { __index = function(_, u)
        seen[#seen + 1] = u
        return { fixture = "weebcentral/popular-2026-11.html" }
    end }))
    local res = assert(src:catalog("latest", 2, {}))
    T.eq(#seen, 1)
    T.contains(seen[1], "/search/data?")
    T.contains(seen[1], "sort=Latest+Updates")
    T.contains(seen[1], "adult=False")
    T.contains(seen[1], "offset=32")
    T.ok(not seen[1]:find("latest-updates", 1, true), "la pagina degli ultimi non ha il segno 18+")
    for _, item in ipairs(res.items) do T.eq(item.adult, false) end
end)

T.test("WeebCentral: parametri di ricerca, 18+ sempre esclusi (0.36.2) e paginazione", function()
    local seen
    local src = source_with(WeebCentral, setmetatable({}, { __index = function(_, u)
        seen = u
        return { fixture = "weebcentral/popular-2026-11.html" }
    end }))
    local res = src:catalog("popular", 2, {}, { show_adult = true })
    T.contains(seen, "sort=Popularity")
    T.contains(seen, "adult=False")
    T.contains(seen, "offset=32")
    T.contains(seen, "display_mode=Full+Display")
    T.ok(res.has_more)
    for _, item in ipairs(res.items) do T.eq(item.adult, false) end
end)

-- ------------------------------------------------------ Read Comics Online --

T.test("Read Comics Online: elenco, ricerca e titoli doppiamente codificati", function()
    local items = RCO.parse_grid(T.fixture("readcomicsonline/list-views-2026-10.html"))
    T.eq(#items, 60)
    T.eq(items[1].id, "absolute-batman-2024")
    T.eq(items[1].title, "Absolute Batman (2024-)")
    local p5 = RCO.parse_grid(T.fixture("readcomicsonline/list-views-5-2026-10.html"))
    local found = false
    for _, it in ipairs(p5) do
        if it.title == "Sonic the Hedgehog: Tangle & Whisper (2019-)" then found = true end
    end
    T.ok(found)
    local search = T.fixture("readcomicsonline/search-batman-2026-10.html")
    T.eq(#RCO.parse_grid(search), 60)
    T.ok(RCO.parse_has_next(search))
    local none = T.fixture("readcomicsonline/search-none-2026-10.html")
    T.eq(#RCO.parse_grid(none), 0)
    T.eq(RCO.parse_has_next(none), false)
end)

T.test("Read Comics Online: scheda, issue e lettore", function()
    local s = RCO.parse_series(T.fixture("readcomicsonline/detail-absolute-batman-2024-2026-10.html"), "absolute-batman-2024")
    T.eq(s.title, "Absolute Batman (2024-)")
    T.eq(s.status, "Ongoing")
    T.eq(s.author, nil)
    T.same(s.genres, { "DC Comics" })
    T.contains(s.description, "BATMAN LEGEND SCOTT SNYDER")
    T.eq(s.cover_url, "https://cdn.readcomicsonline.ru/uploads/manga/absolute-batman-2024/cover/cover_250x350.jpg?v=1757155520")
    local b = RCO.parse_series(T.fixture("readcomicsonline/detail-batman-2016-2026-10.html"), "batman-2016")
    T.eq(b.author, "Tom King")
    T.contains(b.description, '"I AM GOTHAM"')

    local raw = RCO.parse_chapters(T.fixture("readcomicsonline/detail-absolute-batman-2024-2026-10.html"), "absolute-batman-2024")
    T.eq(#raw, 26)
    local by = {}
    for _, ch in ipairs(raw) do by[ch.id] = ch end
    T.eq(by.annual2025.number, nil)
    T.eq(by.annual2025.title, "Annual 2025")
    T.eq(by["24"].number, 24)
    T.eq(by["1.1"].number, 1.1)
    T.eq(by["1.1"].title, "Noir Edition")
    local d = os.date("*t", by["1"].date)
    T.same({ d.year, d.month, d.day }, { 2024, 10, 9 })

    local batman = RCO.parse_chapters(T.fixture("readcomicsonline/detail-batman-2016-2026-10.html"), "batman-2016")
    local nums = {}
    for _, ch in ipairs(batman) do
        if ch.number then
            T.ok(not nums[ch.number], "numero duplicato " .. ch.number)
            nums[ch.number] = true
            T.ok(ch.number < 1000, "gli annual non diventano numeri")
        end
    end

    local pages = RCO.parse_pages(T.fixture("readcomicsonline/reader-absolute-batman-2024-1-2026-10.html"))
    T.eq(#pages, 45)
    T.eq(pages[1], "https://cdn.readcomicsonline.ru/uploads/manga/absolute-batman-2024/chapters/1/01.jpg")
end)

T.test("Read Comics Online: la verifica Cloudflare è un errore esplicito", function()
    local src = source_with(RCO, {
        ["https://readcomicsonline.ru/comic-list?sort=views&page=1"] = {
            status = 403, headers = { ["cf-mitigated"] = "challenge" }, body = "<title>Just a moment...</title>",
        },
    })
    local res, err = src:catalog("popular", 1)
    T.eq(res, nil)
    T.eq(err.kind, "cloudflare")
    T.ok(RCO.notice, "la UI mostra l'avviso")
end)

T.test("registro: cinque fonti con contratto completo", function()
    local defs = Registry.definitions()
    T.eq(#defs, 5)
    for _, def in ipairs(defs) do
        for _, field in ipairs({ "id", "name", "lang", "kind", "base_url", "hosts", "listings", "reading_direction" }) do
            T.ok(def[field] ~= nil, def.id .. " senza " .. field)
        end
        for _, fn in ipairs({ "catalog", "search", "series", "chapters", "pages", "image_headers" }) do
            T.eq(type(def[fn]), "function", def.id .. ":" .. fn)
        end
    end
    T.eq(Registry.definition("weebcentral").name, "WeebCentral")
end)

-- ------------------------------------------- pagina della fonte cambiata --

T.test("Pagina della fonte cambiata: errore «parse», distinto da «nessun risultato»", function()
    local function changed(what, res, err)
        T.eq(res, nil, what)
        T.eq(err and err.kind, "parse", what)
        T.contains(err.message, "cambiata")
    end
    -- MangaWorld: Home without #latest-grid; archive without the filter form and cards
    local home = T.fixture("mangaworld/home-2026-11.html"):gsub('id="latest%-grid"', 'id="ultimi"')
    local archive = T.fixture("mangaworld/search-berserk-2026-11.html")
    local no_cards = archive:gsub('<article', '<section')
    local mw = source_with(MangaWorld, setmetatable({}, { __index = function(_, u)
        if u == "https://www.mangaworld.me/" then return { body = home } end
        if u:find("keyword=nulla", 1, true) then return { body = no_cards } end
        return { body = no_cards:gsub('id="filters%-grid"', 'id="filtri"') }
    end }))
    changed("MangaWorld: Home senza la griglia", mw:catalog("latest", 1, {}, {}))
    local empty = assert(mw:search("nulla", 1, {}, {}))
    T.eq(#empty.items, 0, "MangaWorld: archivio con i filtri e zero schede = nessun risultato")
    changed("MangaWorld: archivio senza filtri né schede", mw:search("altro", 1, {}, {}))
    -- WeebCentral: an empty fragment is «no results»; a whole page or unknown cards are not
    local wc = source_with(WeebCentral, setmetatable({}, { __index = function(_, u)
        if u:find("text=nulla", 1, true) then return { body = "" } end
        if u:find("text=pagina", 1, true) then return { body = "<html><body>nuovo sito</body></html>" } end
        if u:find("sort=Latest", 1, true) then return { body = "<html><main>niente</main></html>" } end
        return { body = '<article class="card"><a href="/altro">x</a></article>' }
    end }))
    T.eq(#assert(wc:search("nulla", 1, {}, {})).items, 0, "WeebCentral: frammento vuoto = nessun risultato")
    changed("WeebCentral: pagina intera al posto del frammento", wc:search("pagina", 1, {}, {}))
    changed("WeebCentral: schede non più riconosciute", wc:search("schede", 1, {}, {}))
    changed("WeebCentral: ultimi aggiornamenti vuoti", wc:catalog("latest", 1, {}, {}))
    -- Read Comics Online: «No comics match…» is a real empty result
    local rco = source_with(RCO, setmetatable({}, { __index = function(_, u)
        if u:find("name=nulla", 1, true) then return { fixture = "readcomicsonline/search-none-2026-10.html" } end
        return { body = T.fixture("readcomicsonline/search-none-2026-10.html"):gsub("No comics match", "Nessun fumetto") }
    end }))
    T.eq(#assert(rco:search("nulla", 1)).items, 0, "Read Comics Online: nessun risultato")
    changed("Read Comics Online: elenco senza schede né messaggio", rco:search("altro", 1))
end)

-- ------------------------------------------- T-10: elenco capitoli cambiato --

T.test("T-10: una pagina dei capitoli cambiata è un errore, non «0 capitoli»", function()
    local changed = "<html><body><nav><a href=\"/\">Home</a></nav><p>Nuovo sito</p></body></html>"
    local wc = source_with(WeebCentral, { ["https://weebcentral.com/series/X1/full-chapter-list"] = { body = changed } })
    local list, err = wc:chapters("X1")
    T.eq(list, nil, "WeebCentral")
    T.eq(err.kind, "parse")
    local mw = source_with(MangaWorld, {
        ["https://www.mangaworld.me/manga/1/a"] = { body = "<h1 class=\"manga-title\">Alfa</h1><p>Nuovo sito</p>" },
    })
    list, err = mw:series("1/a")
    T.eq(list, nil, "MangaWorld")
    T.eq(err.kind, "parse")
    local rco = source_with(RCO, {
        ["https://readcomicsonline.ru/comic/alfa"] = { body = "<h1>Alfa</h1><p>Nuovo sito</p>" },
    })
    list, err = rco:series("alfa")
    T.eq(list, nil, "Read Comics Online")
    T.eq(err.kind, "parse")
end)

T.test("T-10: una serie davvero senza capitoli resta un elenco vuoto", function()
    local wc = source_with(WeebCentral, { ["https://weebcentral.com/series/X1/full-chapter-list"] = { body = "\n" } })
    T.eq(#wc:chapters("X1"), 0)
    local mw = source_with(MangaWorld, {
        ["https://www.mangaworld.me/manga/1/a"] = { body = "<h1 class=\"manga-title\">Alfa</h1><div id=\"panel-capitoli\"></div>" },
    })
    T.eq(#mw:series("1/a").chapters, 0)
    local rco = source_with(RCO, {
        ["https://readcomicsonline.ru/comic/alfa"] = { body = "<h1>Alfa</h1><h2 class=\"rc-heading text-lg\">Chapters</h2>" },
    })
    T.eq(#rco:series("alfa").chapters, 0)
end)

T.test("MangaWorld: un capitolo con meno pagine di quelle dichiarate si rifiuta", function()
    local full = T.fixture("mangaworld/reader-berserk-list-2026-11.html")
    local pages, missing = MangaWorld.parse_pages(full)
    T.eq(missing, 0)
    local function without(n)
        local out = full
        for i = #pages, #pages - n + 1, -1 do
            local a, b = out:find(pages[i], 1, true)
            out = out:sub(1, a - 1) .. "https://cdn.mangaworld.me/altro.png" .. out:sub(b + 1)
        end
        return out
    end
    local function ask(body)
        local transport = T.fake_transport({
            ["https://www.mangaworld.me/manga/2278/berserk/read/6a652c7ecb52c7154d4fad15?style=list"] = body })
        return MangaWorld:new(Http.new({ transport = transport, sleep = function() end, retries = 0 }))
            :pages("2278/berserk", "6a652c7ecb52c7154d4fad15")
    end
    T.eq(#ask(full), #pages)
    local got, err = ask(without(1))
    T.eq(got, nil)
    T.contains(err.message, "senza una pagina")
    got, err = ask(without(3))
    T.eq(got, nil)
    T.contains(err.message, "senza 3 pagine")
    -- a page without the numbered buttons: nothing to compare with
    T.eq(#ask((without(1):gsub('title="Pagina %d+"', ""))), #pages - 1)
end)

T.test("MangaWorld: titoli alternativi con le virgole e senza doppioni", function()
    local page = T.fixture("mangaworld/detail-berserk-2026-11.html")
    T.eq(#MangaWorld.parse_series(page, "2278/berserk").alt_titles, 9)
    local changed = page:gsub('"alternateName":%b[]', '"alternateName":["Uno, due e tre","BERSERK","Quattro","quattro"]')
    T.same(MangaWorld.parse_series(changed, "2278/berserk").alt_titles, { "Uno, due e tre", "Quattro" })
    -- without the list, the visible text
    local plain = page:gsub('"ComicSeries"', '"Altro"')
    T.eq(#MangaWorld.parse_series(plain, "2278/berserk").alt_titles, 9)
end)

T.test("MangaWorld: gli stati hanno le stesse parole delle altre fonti", function()
    local text = require("tascabile/util/text")
    T.eq(text.status_label("Finito"), "Conclusa")
    T.eq(text.status_label("Droppato"), "Interrotta")
    T.eq(text.status_label("Cancellato"), "Interrotta")
    T.eq(text.status_label("In corso"), "In corso")
end)

T.test("MangaWorld: un capitolo completo con numeri insoliti si legge", function()
    local function reader(buttons, images)
        local out = { "<html><body>" }
        for i = 1, images do
            out[#out + 1] = '<img class="reader-page" src="https://cdn.mangaworld.me/chapters/a/b/' .. i .. '.jpg">'
        end
        for _, b in ipairs(buttons) do out[#out + 1] = '<button title="Pagina ' .. b .. '"></button>' end
        out[#out + 1] = '<button title="Pagina successiva"></button></body></html>'
        return table.concat(out)
    end
    local function missing(buttons, images) return (select(2, MangaWorld.parse_pages(reader(buttons, images)))) end
    T.eq(missing({ 5, 6, 7 }, 3), 0, "parte da 5")
    T.eq(missing({ 1, 2, 4 }, 3), 0, "salta un numero")
    T.eq(missing({ 1, "2-3", 4 }, 3), 0, "due pagine in un'immagine")
    T.eq(missing({ 0, 1, 2 }, 3), 0, "parte da 0")
    T.eq(missing({ 1, 1, 2, 2 }, 2), 0, "pulsanti ripetuti")
    T.eq(missing({ 5, 6, 7 }, 2), 1, "una manca davvero")
    -- the same image twice: two pages arrived, one file
    local twice = reader({ 1, 2 }, 1):gsub("(<img[^>]+>)", "%1%1")
    local pages, n = MangaWorld.parse_pages(twice)
    T.eq(#pages, 1)
    T.eq(n, 0, "immagine ripetuta")
end)

T.test("MangaWorld: la pagina del capitolo interrotta si richiede, poi è un errore di rete", function()
    local full = T.fixture("mangaworld/reader-berserk-list-2026-11.html")
    local pages = MangaWorld.parse_pages(full)
    local at = select(2, full:find(pages[11], 1, true))
    local half = full:sub(1, (full:find(">", at, true)))
    local function ask(answers)
        local n = 0
        local transport = T.fake_transport({
            ["https://www.mangaworld.me/manga/2278/berserk/read/6a652c7ecb52c7154d4fad15?style=list"] = function()
                n = n + 1
                return { body = answers[n], unbounded = true }
            end })
        local got, err = MangaWorld:new(Http.new({ transport = transport, sleep = function() end, retries = 0 }))
            :pages("2278/berserk", "6a652c7ecb52c7154d4fad15")
        return got, err, n
    end
    T.eq(#MangaWorld.parse_pages(half), 11)
    local got, err, n = ask({ half, full })
    T.eq(#got, #pages)
    T.eq(n, 2)
    got, err = ask({ half, half })
    T.eq(got, nil, "mai un capitolo di 11 pagine")
    T.eq(err.kind, "network")
    got, err, n = ask({ full })
    T.eq(#got, #pages)
    T.eq(n, 1)
    -- interrupted after the buttons: the images are all there
    got, err, n = ask({ (full:gsub("</html>", "")) })
    T.eq(#got, #pages, tostring(err and err.message))
    T.eq(n, 1)
end)
