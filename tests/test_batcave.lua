-- BatCave on real pages captured on 27/10/2026 (fixtures from the Tascabile project),
-- served through a fake Network Gateway (fake address and token).
local T = require("t")
local BatCave = require("tascabile/sources/batcave")
local Gateway = require("tascabile/network/gateway")
local Http = require("tascabile/network/http")
local Registry = require("tascabile/sources/registry")
local json = require("tascabile/util/json")

-- the routing covers.lua uses: owner of the image host, if its images go through the gateway
local function image_source(ctx, image_url)
    local source = ctx:gateway_image_owner(image_url)
    if source and source:images_via_gateway() then return source end
    return nil
end

local ORIGIN = "https://gateway.example.test:8445"
local FETCH = ORIGIN .. "/v1/sources/batcave/fetch"
local BASE = "https://batcave.biz"

T.test("BatCave: ultimi aggiornamenti dalla home", function()
    local items = BatCave.parse_latest(T.fixture("batcave/home-2026-10.html"))
    T.eq(#items, 24)
    T.eq(items[1].id, "38936-star-wars-the-mandalorian-and-grogu-nightmare-on-nevarro-2026.html")
    T.contains(items[1].title, "Star Wars: The Mandalorian and Grogu")
    T.eq(items[1].subtitle, "Ultimo: #1")
    for _, it in ipairs(items) do T.ok(it.cover_url:find("^https://batcave%.biz/uploads/mini/"), it.cover_url) end
    T.eq(BatCave.parse_has_next(T.fixture("batcave/home-2026-10.html"), 1), true)
end)

T.test("BatCave: ricerca e più votati", function()
    local search = BatCave.parse_readed(T.fixture("batcave/search-batman-2026-10.html"))
    T.eq(#search, 10)
    T.eq(search[1].id, "33758-batman-2025.html")
    T.eq(search[1].title, "Batman (2025-)")
    T.eq(search[1].subtitle, "DC Comics · 2025")
    T.ok(search[1].cover_url:find("^https://batcave%.biz/uploads/"))
    T.eq(BatCave.parse_has_next(T.fixture("batcave/search-batman-2026-10.html"), 1), true)
    local top = BatCave.parse_readed(T.fixture("batcave/top-rated-2026-10.html"))
    T.eq(#top, 10)
    T.eq(top[1].title, "Harley Quinn Fartacular: Silent Butt Deadly (2025-)")
end)

T.test("BatCave: scheda e capitoli da window.__DATA__", function()
    local page = T.fixture("batcave/detail-batman-2025-2026-10.html")
    local s = BatCave.parse_series(page, "33758-batman-2025.html")
    T.eq(s.title, "Batman (2025-)")
    T.eq(s.author, "Matt Fraction")
    T.contains(s.artist, "Jorge Jim")
    T.eq(s.status, "In corso")
    T.eq(s.publisher, "DC Comics")
    T.eq(s.cover_url, BASE .. "/uploads/posts/hd/33758.webp")
    T.contains(s.description, "A new dawn breaks over Gotham City")
    T.same(s.genres, { "action", "adventure", "crime", "fighting", "martial arts", "superhero" })
    local chapters = BatCave.parse_chapters(page)
    T.eq(#chapters, 14)
    T.eq(chapters[1].id, "276264")
    T.eq(chapters[1].number, 14)
    T.eq(chapters[1].label, "Issue 14")
    T.eq(os.date("%d/%m/%Y", chapters[1].date), "07/10/2026")
    T.eq(chapters[#chapters].number, 1)
end)

T.test("BatCave: pagine dall'API del lettore, in ordine", function()
    local pages = BatCave.parse_pages(T.fixture("batcave/chapter-data-2026-10.json"))
    T.eq(#pages, 37)
    for i, p in ipairs(pages) do
        T.ok(p:find("^https://img%.batcave%.biz/img/34/33758/276264/" .. i .. "%-"), p)
    end
    T.eq(BatCave.parse_pages("<html>guard</html>"), nil)
end)

local function envelope(fixture, target)
    return json.encode({ status = 200, url = target, headers = { ["content-type"] = "text/html" }, body = T.fixture(fixture) })
end

T.test("BatCave: tutto passa dal gateway (POST per più votati e capitoli)", function()
    local calls = {}
    local transport = T.fake_transport({ [FETCH] = function(req)
        local env = json.decode(req.body)
        calls[#calls + 1] = env
        if env.url == BASE .. "/" then return { status = 200, body = envelope("batcave/home-2026-10.html", env.url) } end
        if env.url == BASE .. "/comix/" then return { status = 200, body = envelope("batcave/top-rated-2026-10.html", env.url) } end
        if env.url == BASE .. "/search/batman" then return { status = 200, body = envelope("batcave/search-batman-2026-10.html", env.url) } end
        if env.url == BASE .. "/33758-batman-2025.html" then return { status = 200, body = envelope("batcave/detail-batman-2025-2026-10.html", env.url) } end
        if env.url:find("reader/getChapterData", 1, true) then
            return { status = 200, body = envelope("batcave/chapter-data-2026-10.json", env.url) }
        end
        return { status = 200, body = json.encode({ status = 404, url = env.url, headers = {}, body = "" }) }
    end })
    local http = Http.new({ transport = transport, sleep = function() end })
    local gw = Gateway.new({ origin = ORIGIN, token = string.rep("cd", 32), http = http })
    local src = Registry.instance("batcave", http, gw)
    T.eq(src.gateway, gw)

    local latest = assert(src:catalog("latest", 1))
    T.eq(#latest.items, 24)
    T.eq(latest.has_more, true)
    local top = assert(src:catalog("top_rated", 1))
    T.eq(#top.items, 10)
    T.eq(calls[#calls].method, "POST")
    T.contains(calls[#calls].body, "dlenewssortby=rating&dledirection=desc")
    T.eq(calls[#calls].headers["Content-Type"], "application/x-www-form-urlencoded")
    local found = assert(src:search("batman", 1))
    T.eq(found.items[1].id, "33758-batman-2025.html")
    local s = assert(src:series("33758-batman-2025.html"))
    T.eq(s.chapter_count, 14)
    local pages = assert(src:pages("33758-batman-2025.html", "276264"))
    T.eq(#pages, 37)
    local api = calls[#calls]
    T.eq(api.method, "POST")
    T.same(json.decode(api.body), { news_id = "33758", chapter_id = "276264" })
    T.eq(api.headers["Content-Type"], "application/json")
    T.eq(api.headers["X-Requested-With"], "XMLHttpRequest")
end)

T.test("BatCave: senza gateway la pagina di protezione è un errore esplicito", function()
    local transport = T.fake_transport({ [BASE .. "/"] = "<html><script>var __guard_trust=1</script></html>" })
    local http = Http.new({ transport = transport, sleep = function() end })
    local src = Registry.instance("batcave", http, nil)
    local page, err = src:catalog("latest", 1)
    T.eq(page, nil)
    T.eq(err.kind, "cloudflare")
    T.contains(err.message, "Network Gateway")
    local notice, limited = src:notice_text()
    T.contains(notice, "Network Gateway")
    T.eq(limited, true)
    T.eq(src:series("../etc/passwd"), nil, "ID non valido rifiutato")
end)

local IMAGE = ORIGIN .. "/v1/sources/batcave/image"
local TOKEN = string.rep("cd", 32)

local function chapter_job(http, gw, root)
    return {
        root = root, work_root = root .. "/.lavoro",
        series = { key = "batcave:33758-batman-2025.html", id = "33758-batman-2025.html", title = "Batman (2025-)", kind = "comic", lang = "en" },
        chapter = { id = "276264", label = "Issue 14", number = 14, title = "" },
        source = Registry.instance("batcave", http, gw),
        settings = { max_chapter_mb = 250, max_image_mb = 30, min_free_mb = 200 },
        free_space = function() return 10 * 1024 * 1024 * 1024 end,
    }
end

T.test("BatCave: pagine del capitolo dalla rotta immagini del gateway, mai dirette", function()
    local images = {}
    local routes = {
        [FETCH] = function(req)
            local env = json.decode(req.body)
            return { status = 200, body = envelope("batcave/chapter-data-2026-10.json", env.url) }
        end,
        [IMAGE] = function(req)
            images[#images + 1] = { env = json.decode(req.body), auth = req.headers.Authorization, type = req.headers["Content-Type"], sink = req.sink_path }
            return { status = 200, headers = { ["content-type"] = "image/jpeg" }, body = T.JPEG }
        end,
    }
    -- the image host itself answers like the anti-bot check: it must never be contacted
    local direct = 0
    for _, img in ipairs(BatCave.parse_pages(T.fixture("batcave/chapter-data-2026-10.json"))) do
        routes[img] = function() direct = direct + 1; return { status = 403, headers = { ["cf-mitigated"] = "challenge" }, body = "" } end
    end
    local http = Http.new({ transport = T.fake_transport(routes), sleep = function() end, retries = 0 })
    local gw = Gateway.new({ origin = ORIGIN, token = TOKEN, http = http })
    local job = chapter_job(http, gw, T.tmpdir("bc-gw-img"))
    T.eq(job.source:images_via_gateway(), true)
    local info, err = require("tascabile/downloads/worker").download(job)
    T.ok(info, err and err.message)
    T.eq(info.pages, 37)
    T.eq(direct, 0, "nessuna immagine scaricata direttamente")
    T.eq(#images, 37)
    for k in pairs(images[1].env) do T.eq(k, "url", "solo {url} nella busta") end
    T.ok(images[1].env.url:find("^https://img%.batcave%.biz/img/34/33758/276264/1%-"), images[1].env.url)
    T.eq(images[1].auth, "Bearer " .. TOKEN)
    T.eq(images[1].type, "application/json")
    T.ok(images[1].sink, "corpo scritto su file")
    T.eq(require("tascabile/downloads/zip").verify(info.path), 38)
    local notice, limited = job.source:notice_text()
    T.contains(notice, "Pagine e immagini")
    T.eq(limited, false)
end)

T.test("BatCave: errori della rotta immagini chiari, file rimosso, nessun nuovo tentativo", function()
    local reply = {}
    local calls = 0
    local transport = T.fake_transport({ [IMAGE] = function() calls = calls + 1; return reply end })
    local http = Http.new({ transport = transport, sleep = function() end })
    local gw = Gateway.new({ origin = ORIGIN, token = TOKEN, http = http })
    local src = Registry.instance("batcave", http, gw)
    local dir = T.tmpdir("bc-gw-err")
    local part = dir .. "/p.part"
    local img = "https://img.batcave.biz/img/34/33758/276264/1-c494ef7b937de3961685f9bd638ffada.jpg?s=6Lzo3pHI5KfcV6ZBmJwARg"
    local function try(r)
        reply = r
        local before = calls
        local kind, err = src:download_image(img, part, { max_bytes = 1024 * 1024 })
        T.eq(calls - before, 1, "una sola richiesta")
        T.eq(kind, nil)
        T.eq(require("tascabile/util/fs").is_file(part), false, "nessun file parziale")
        T.eq(tostring(err.message):find(TOKEN, 1, true), nil, "token mai nel messaggio")
        return err
    end
    -- gateway without the image route (older server): INVALID_REQUEST on the unknown path
    local err = try({ status = 400, headers = { ["content-type"] = "application/json" }, body = '{"error":"INVALID_REQUEST"}' })
    T.eq(err.code, "INVALID_REQUEST")
    T.contains(err.message, "aggiorna")
    err = try({ status = 502, body = '{"error":"HUMAN_VERIFICATION_REQUIRED"}' })
    T.eq(err.code, "HUMAN_VERIFICATION_REQUIRED")
    err = try({ status = 429, headers = { ["retry-after"] = "7" }, body = '{"error":"RATE_LIMITED"}' })
    T.contains(err.message, "7 s")
    err = try({ status = 404, body = '{"error":"NOT_FOUND"}' })
    T.eq(err.kind, "not_found")
    err = try({ status = 200, body = "<html>not an image</html>" })
    T.eq(err.code, "INVALID_RESPONSE")
    err = try({ error = "timeout" })
    T.eq(err.code, "TIMEOUT")
    -- an address outside the source's image hosts never reaches the gateway
    local kind, berr = src:download_image("https://evil.example.test/x.jpg", part)
    T.eq(kind, nil)
    T.eq(berr.kind, "blocked_url")
end)

T.test("BatCave: copertine tramite il gateway, le altre fonti dirette", function()
    local Context = require("tascabile/core/context")
    local dir = T.tmpdir("bc-covers")
    local cover = "https://batcave.biz/uploads/posts/hd/33758.webp"
    local other = "https://cdn.mangaworld.me/mangas/5f/cover.jpg"
    local seen = {}
    local transport = T.fake_transport({
        [IMAGE] = function(req) seen[#seen + 1] = json.decode(req.body).url; return { status = 200, body = T.PNG } end,
        [cover] = { status = 403, headers = { ["cf-mitigated"] = "challenge" }, body = "" },
        [other] = { status = 200, body = T.JPEG },
    })
    local ctx = Context.new({ data_dir = dir .. "/data", download_dir = dir .. "/dl", transport = transport })
    T.eq(image_source(ctx, cover), nil, "senza gateway: diretta")
    T.ok(ctx.settings:set("gateway_url", ORIGIN))
    T.ok(ctx.settings:set("gateway_token", TOKEN))
    ctx:reload_gateway()
    T.eq(image_source(ctx, cover).id, "batcave")
    T.eq(image_source(ctx, other), nil)
    local ready = {}
    ctx.covers:request(cover, BASE .. "/", function(p) ready[#ready + 1] = p end)
    ctx.covers:request(other, "https://www.mangaworld.me/", function(p) ready[#ready + 1] = p end)
    T.eq(#ready, 2)
    T.same(seen, { cover })
    T.ok(ready[1]:find("%.png$"), ready[1])
    T.ok(ctx.covers:path(other))
end)

T.test("BatCave: elenco senza #dle-content e senza schede = pagina cambiata", function()
    local src = setmetatable({}, { __index = BatCave })
    local search = T.fixture("batcave/search-batman-2026-10.html")
    local empty = assert(src:_list(search:gsub('class="readed ', 'class="letto '), BatCave.parse_readed, 1))
    T.eq(#empty.items, 0, "contenitore presente, zero schede: nessun risultato")
    local res, err = src:_list(search:gsub('class="readed ', 'class="letto '):gsub('id="dle%-content"', 'id="contenuto"'),
        BatCave.parse_readed, 1)
    T.eq(res, nil)
    T.eq(err.kind, "parse")
    T.contains(err.message, "BatCave")
end)
