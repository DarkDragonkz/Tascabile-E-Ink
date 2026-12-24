-- Rotta immagini del Network Gateway per ogni fonte con `images: true` in /v1/status
-- (Read Comics Online come BatCave). Gateway finto, indirizzo e token finti.
local T = require("t")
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
local TOKEN = string.rep("ab", 32)
local STATUS = ORIGIN .. "/v1/status"
local FETCH = ORIGIN .. "/v1/sources/readcomicsonline/fetch"
local IMAGE = ORIGIN .. "/v1/sources/readcomicsonline/image"
local CDN = "https://cdn.readcomicsonline.ru/uploads/manga/batman-2016/chapters/1/"
local PAGES = { CDN .. "01.jpg", CDN .. "02.webp", CDN .. "03.jpg" }

local function chapter_html()
    local imgs = {}
    for _, p in ipairs(PAGES) do imgs[#imgs + 1] = '<img class="img-responsive" src="' .. p .. '">' end
    return '<html><body><div id="reader-all">' .. table.concat(imgs) .. '</div></body></html>'
end

local function status_body(images)
    return json.encode({ ok = true, sources = {
        { id = "batcave", enabled = true, solverConfigured = true, images = true },
        { id = "readcomicsonline", enabled = true, solverConfigured = true, images = images },
    } })
end

--- Gateway finto: /v1/status con `images` per RCO, pagina del capitolo, rotta immagini;
-- il CDN risponde come la verifica anti-bot e non deve mai essere contattato.
local function setup(images, extra)
    local log = { status = 0, image = {}, direct = 0 }
    local routes = {
        [STATUS] = function() log.status = log.status + 1; return { status = 200, body = status_body(images) } end,
        [FETCH] = function(req)
            local env = json.decode(req.body)
            return { status = 200, body = json.encode({ status = 200, url = env.url,
                headers = { ["content-type"] = "text/html" }, body = chapter_html() }) }
        end,
        [IMAGE] = function(req)
            log.image[#log.image + 1] = json.decode(req.body).url
            return { status = 200, headers = { ["content-type"] = "image/jpeg" }, body = T.JPEG }
        end,
    }
    for _, p in ipairs(PAGES) do
        routes[p] = function() log.direct = log.direct + 1; return { status = 403, headers = { ["cf-mitigated"] = "challenge" }, body = "" } end
    end
    for k, v in pairs(extra or {}) do routes[k] = v end
    local http = Http.new({ transport = T.fake_transport(routes), sleep = function() end, retries = 0 })
    local gw = Gateway.new({ origin = ORIGIN, token = TOKEN, http = http })
    return gw, http, log
end

local function job(http, gw, name)
    local root = T.tmpdir(name)
    return {
        root = root, work_root = root .. "/.lavoro",
        series = { key = "readcomicsonline:batman-2016", id = "batman-2016", title = "Batman (2016-)", kind = "comic", lang = "en" },
        chapter = { id = "1", label = "Issue 1", number = 1, title = "" },
        source = Registry.instance("readcomicsonline", http, gw),
        settings = { max_chapter_mb = 250, max_image_mb = 30, min_free_mb = 200 },
        free_space = function() return 10 * 1024 * 1024 * 1024 end,
    }
end

T.test("gateway immagini: Read Comics Online con images:true scarica le tavole dalla rotta immagini", function()
    local gw, http, log = setup(true)
    local j = job(http, gw, "rco-gw-img")
    -- never checked: the worker reads /v1/status before the chapter
    T.eq(gw:images_for("readcomicsonline"), nil)
    local info, err = require("tascabile/downloads/worker").download(j)
    T.ok(info, err and err.message)
    T.eq(log.status, 1, "stato letto una volta prima del capitolo")
    T.eq(gw:images_for("readcomicsonline"), true)
    T.eq(info.pages, 3)
    T.eq(log.direct, 0, "nessuna tavola chiesta direttamente al CDN")
    T.same(log.image, PAGES)
    T.ok(info.gateway_status and info.gateway_status.sources, "stato nuovo restituito al processo principale")
    local notice = j.source:notice_text()
    T.contains(notice, "Pagine e immagini")
    -- a fresh state is not read again
    local info2 = require("tascabile/downloads/worker").download(job(http, gw, "rco-gw-img2"))
    T.ok(info2)
    T.eq(log.status, 1, "stato recente: nessuna nuova lettura")
    T.eq(info2.gateway_status, nil)
end)

T.test("gateway immagini: con images:false resta il download diretto e l'errore chiaro", function()
    local gw, http, log = setup(false)
    local j = job(http, gw, "rco-gw-noimg")
    local info, err = require("tascabile/downloads/worker").download(j)
    T.eq(info, nil)
    T.eq(gw:images_for("readcomicsonline"), false)
    T.eq(#log.image, 0, "nessuna richiesta alla rotta immagini")
    T.eq(log.direct, 1, "tavola chiesta al CDN")
    T.contains(err.message, "il gateway non scarica le immagini")
    T.contains(err.message, "cdn.readcomicsonline.ru")
    T.ok(err.gateway_status, "lo stato letto torna anche con l'errore")
end)

T.test("gateway immagini: stato recente «no», server aggiornato nel frattempo → riletto alla verifica anti-bot", function()
    local gw, http, log = setup(true)
    gw:set_images({ readcomicsonline = false }, os.time())
    local info, err = require("tascabile/downloads/worker").download(job(http, gw, "rco-gw-updated"))
    T.ok(info, err and err.message)
    T.eq(log.direct, 1, "una sola tavola chiesta al CDN")
    T.eq(log.status, 1, "stato riletto una volta")
    T.same(log.image, PAGES, "tutte le tavole dalla rotta immagini, anche la prima")
    T.ok(info.gateway_status, "stato nuovo restituito al processo principale")
    T.eq(gw:images_for("readcomicsonline"), true)
    -- server still without images: one status read, the clear error
    local gw2, http2, log2 = setup(false)
    gw2:set_images({ readcomicsonline = false }, os.time())
    local info2, err2 = require("tascabile/downloads/worker").download(job(http2, gw2, "rco-gw-still-no"))
    T.eq(info2, nil)
    T.eq(log2.status, 1)
    T.eq(log2.direct, 1)
    T.contains(err2.message, "il gateway non scarica le immagini")
    T.ok(err2.gateway_status)
end)

T.test("gateway immagini: stato vecchio riletto, stato illeggibile lascia il valore della fonte", function()
    local gw, http, log = setup(true)
    local src = Registry.instance("readcomicsonline", http, gw)
    local bc = Registry.instance("batcave", http, gw)
    T.eq(src:images_via_gateway(), false, "senza stato: RCO diretta come prima")
    T.eq(bc:images_via_gateway(), true, "senza stato: BatCave dal gateway come prima")
    local now = 1000000
    gw:set_images({ readcomicsonline = false }, now)
    T.eq(src:refresh_gateway_images(now + 60), nil, "stato recente: niente richiesta")
    T.eq(log.status, 0)
    local st = src:refresh_gateway_images(now + Gateway.IMAGES_MAX_AGE + 1)
    T.ok(st, "stato vecchio: riletto")
    T.eq(log.status, 1)
    T.eq(src:images_via_gateway(), true)
    -- gateway down: the remembered state stays
    local gw2, http2 = setup(true, { [STATUS] = { status = 502, body = '{"error":"UPSTREAM_UNAVAILABLE"}' } })
    gw2:set_images({ readcomicsonline = true }, 1)
    local src2 = Registry.instance("readcomicsonline", http2, gw2)
    T.eq(src2:refresh_gateway_images(now), nil)
    T.eq(src2:images_via_gateway(), true, "stato ricordato tenuto")
    -- a source missing from the registry: its own default
    gw:set_images({ { id = "batcave", enabled = true, images = false } }, now)
    T.eq(src:images_via_gateway(), false)
    T.eq(bc:images_via_gateway(), false, "il gateway dice images:false anche per BatCave")
    gw:set_images({ { id = "readcomicsonline", enabled = false, images = true } }, now)
    T.eq(src:images_via_gateway(), false, "fonte spenta sul gateway: niente rotta immagini")
end)

T.test("gateway immagini: stato ricordato nelle impostazioni e copertine RCO dal gateway", function()
    local Context = require("tascabile/core/context")
    local dir = T.tmpdir("rco-gw-ctx")
    local cover = "https://cdn.readcomicsonline.ru/uploads/manga/batman-2016/cover/cover_250x350.jpg?v=2"
    local site_cover = "https://readcomicsonline.ru/uploads/manga/batman-2016/cover/cover_250x350.jpg"
    local seen = {}
    local transport = T.fake_transport({
        [STATUS] = { status = 200, body = status_body(true) },
        [IMAGE] = function(req) seen[#seen + 1] = json.decode(req.body).url; return { status = 200, body = T.PNG } end,
        [cover] = { status = 403, headers = { ["cf-mitigated"] = "challenge" }, body = "" },
    })
    local ctx = Context.new({ data_dir = dir .. "/data", download_dir = dir .. "/dl", transport = transport })
    T.ok(ctx.settings:set("gateway_url", ORIGIN))
    T.ok(ctx.settings:set("gateway_token", TOKEN))
    ctx:reload_gateway()
    T.eq(image_source(ctx, cover), nil, "stato non ancora letto: copertina diretta")
    -- «Verifica il Network Gateway» / «Verifica connessione»: the state is remembered
    ctx:remember_gateway_status(ctx.gateway:status(), 1234)
    T.eq(image_source(ctx, cover).id, "readcomicsonline")
    T.eq(image_source(ctx, site_cover).id, "readcomicsonline", "copertine anche sul sito")
    local saved = ctx.settings:get("gateway_images")
    T.eq(saved.sources.readcomicsonline, true)
    T.eq(saved.checked, 1234)
    T.eq(tostring(require("tascabile/util/serialize").encode(saved)):find(TOKEN, 1, true), nil, "token mai salvato con lo stato")
    -- next start: the state comes back from the settings
    ctx:reload_gateway()
    T.eq(ctx.gateway:images_for("readcomicsonline"), true)
    local ready = {}
    ctx.covers:request(cover, "https://readcomicsonline.ru/", function(p) ready[#ready + 1] = p end)
    T.eq(#ready, 1)
    T.same(seen, { cover })
    -- another gateway address: the old state is not used
    T.ok(ctx.settings:set("gateway_url", "https://altro.example.test"))
    ctx:reload_gateway()
    T.eq(ctx.gateway:images_for("readcomicsonline"), nil)
end)

T.test("gateway immagini: copertine con stato non letto o vecchio rileggono /v1/status una volta", function()
    local Context = require("tascabile/core/context")
    local dir = T.tmpdir("rco-gw-covers")
    local c1 = "https://cdn.readcomicsonline.ru/uploads/manga/a/cover/cover_250x350.jpg"
    local c2 = "https://cdn.readcomicsonline.ru/uploads/manga/b/cover/cover_250x350.jpg"
    local status_calls, seen, direct, down = 0, {}, 0, false
    local challenge = function() direct = direct + 1; return { status = 403, headers = { ["cf-mitigated"] = "challenge" }, body = "" } end
    local transport = T.fake_transport({
        [STATUS] = function()
            status_calls = status_calls + 1
            if down then return { status = 503, body = '{"error":"UPSTREAM_UNAVAILABLE"}' } end
            return { status = 200, body = status_body(true) }
        end,
        [IMAGE] = function(req) seen[#seen + 1] = json.decode(req.body).url; return { status = 200, body = T.PNG } end,
        [c1] = challenge, [c2] = challenge,
    })
    local ctx = Context.new({ data_dir = dir .. "/data", download_dir = dir .. "/dl", transport = transport })
    T.ok(ctx.settings:set("gateway_url", ORIGIN))
    T.ok(ctx.settings:set("gateway_token", TOKEN))
    ctx:reload_gateway()
    local ready = {}
    ctx.covers:request(c1, nil, function(p) ready[#ready + 1] = p end)
    ctx.covers:request(c2, nil, function(p) ready[#ready + 1] = p end)
    T.eq(#ready, 2, "entrambe le copertine arrivano")
    T.eq(status_calls, 1, "stato letto una sola volta")
    T.same(seen, { c1, c2 })
    T.eq(direct, 0, "nessuna richiesta diretta alla fonte")
    T.eq(ctx.settings:get("gateway_images").sources.readcomicsonline, true, "stato ricordato")
    -- gateway down with an old state: one attempt, then the remembered state for 5 minutes
    ctx.gateway.images_checked = 1
    down = true
    local c3 = "https://cdn.readcomicsonline.ru/uploads/manga/c/cover/cover_250x350.jpg"
    local c4 = "https://cdn.readcomicsonline.ru/uploads/manga/d/cover/cover_250x350.jpg"
    ctx.covers:request(c3, nil, function(p) ready[#ready + 1] = p end)
    ctx.covers:request(c4, nil, function(p) ready[#ready + 1] = p end)
    T.eq(status_calls, 2, "gateway giù: un solo tentativo")
    T.eq(#ready, 4, "le copertine usano lo stato ricordato (images:true)")
    T.eq(direct, 0)
end)

T.test("gateway immagini: un piccolo passo indietro dell'orologio non fa rileggere lo stato", function()
    local gw = setup(true)
    gw:set_images({ readcomicsonline = true }, 1000)
    T.eq(gw:images_stale(1000), false)
    T.eq(gw:images_stale(999), false, "sincronizzazione dell'ora: un secondo indietro")
    T.eq(gw:images_stale(1000 - Gateway.CLOCK_SLACK - 1), true, "orologio spostato indietro")
    T.eq(gw:images_stale(1000 + Gateway.IMAGES_MAX_AGE + 1), true, "stato vecchio")
end)

T.test("copertine: limite in pixel letto dall'intestazione prima della decodifica (T3)", function()
    local Covers = require("tascabile/network/covers")
    local fs = require("tascabile/util/fs")
    local dir = T.tmpdir("covers-size")
    local function be32(n) return string.char(math.floor(n / 16777216) % 256, math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256) end
    local function png(w, h) return "\137PNG\r\n\26\n" .. be32(13) .. "IHDR" .. be32(w) .. be32(h) .. "\8\2\0\0\0" end
    local function check(name, data)
        local path = dir .. "/" .. name
        T.ok(fs.write_atomic(path, data))
        return Covers.check_size(path)
    end
    T.eq(check("ok.png", png(1500, 2250)), true)
    local ok, err = check("bomb.png", png(20000, 20000))
    T.eq(ok, nil)
    T.eq(err.kind, "too_large")
    T.contains(err.message, "20000×20000")
    ok = check("wide.png", png(12000, 100))
    T.eq(ok, nil, "un lato oltre 10000 pixel")
    ok = check("pixels.png", png(5000, 4000))
    T.eq(ok, nil, "oltre 16 milioni di pixel")
    T.eq(check("broken.png", "\137PNG\r\n\26\nrotto"), true, "intestazione illeggibile: decide KOReader")
end)

T.test("copertine Atsumaru: un «-w360.webp» già salvato in Libreria si legge come «-medium.webp»", function()
    -- series opened after the site's change (14/12/2026) stored a -w360.webp cover that the
    -- CDN does not have (404): without reopening each of them, the cache asks and finds the
    -- -medium.webp of the same poster, and the cache cleanup keeps it for the Library
    local Covers = require("tascabile/network/covers")
    local Async = require("tascabile/network/async")
    local fs = require("tascabile/util/fs")
    local hash = require("tascabile/util/hash")
    local dir = T.tmpdir("atsu-w360")
    fs.mkdirp(dir .. "/covers")
    local asked = {}
    local http = { download_image = function(_, url, part)
        asked[#asked + 1] = url
        fs.write_atomic(part, T.JPEG)
        return "jpg"
    end }
    local run = Async.run
    Async.run = function(work, cb) cb(work()) return { cancel = function() end } end
    local ok, err = pcall(function()
        local covers = Covers.new({ data_dir = dir, http = http })
        local stored = "https://cdn.atsu.moe/static/posters/w-w360.webp"
        local good = "https://cdn.atsu.moe/static/posters/w-medium.webp"
        T.eq(Covers.fix(stored), good)
        -- 0.43.3: the original poster too (up to 7.5 MB, over MAX_COVER): its medium
        T.eq(Covers.fix("https://cdn.atsu.moe/static/posters/w.jpg"), good, "l'originale diventa la media")
        T.eq(Covers.fix("https://cdn.atsu.moe/static/posters/A_b9.png"), "https://cdn.atsu.moe/static/posters/A_b9-medium.webp")
        T.eq(Covers.fix("https://cdn.atsu.moe/static/posters/w-large.webp"), "https://cdn.atsu.moe/static/posters/w-large.webp")
        T.eq(Covers.fix(good), good)
        T.eq(Covers.fix("https://cdn.atsu.moe/static/pages/w.jpg"), "https://cdn.atsu.moe/static/pages/w.jpg", "solo i poster")
        T.eq(Covers.fix("https://altro.example/x-w360.webp"), "https://altro.example/x-w360.webp", "solo il CDN di Atsumaru")
        T.eq(Covers.fix("https://cdn.atsu.moe/static/posters/w-w360.jpg"), "https://cdn.atsu.moe/static/posters/w-w360.jpg",
            "solo la WebP che il CDN non ha")
        local got
        covers:request(stored, nil, function(p) got = p end)
        T.same(asked, { good }, "si chiede la media che il CDN ha")
        T.eq(got, dir .. "/covers/" .. hash.key(good) .. ".jpg")
        T.eq(covers:path(stored), got, "la Home di LibriMela la trova con l'indirizzo salvato")
        T.eq(covers:request(stored), got, "già in cache: nessuna nuova richiesta")
        T.eq(#asked, 1)
        T.eq(covers:trim(0, { [stored] = true }), 0, "la pulizia la tiene per la Libreria")
        T.ok(fs.is_file(got))
    end)
    Async.run = run
    if not ok then error(err, 0) end
end)

T.test("copertine Atsumaru: l'originale salvato si chiede media, con ripiego; quella già in cache resta", function()
    -- 0.43.3: 9 Atsumaru covers out of 14 were missing on the Kindle copy: old entries keep
    -- the original poster (some over 2 MB). The cache asks its medium; a poster without one
    -- (404) falls back to the original; an original already in the cache is used as it is.
    local Covers = require("tascabile/network/covers")
    local Async = require("tascabile/network/async")
    local fs = require("tascabile/util/fs")
    local hash = require("tascabile/util/hash")
    local dir = T.tmpdir("atsu-orig")
    fs.mkdirp(dir .. "/covers")
    local asked, missing = {}, {}
    local http = { download_image = function(_, url, part)
        asked[#asked + 1] = url
        if missing[url] then return nil, { kind = "not_found", message = "404" } end
        fs.write_atomic(part, T.JPEG)
        return "jpg"
    end }
    local run = Async.run
    Async.run = function(work, cb) cb(work()) return { cancel = function() end } end
    local ok, err = pcall(function()
        local covers = Covers.new({ data_dir = dir, http = http })
        local P = "https://cdn.atsu.moe/static/posters/"
        -- already in the cache under the original: no request, the same file
        local cached = dir .. "/covers/" .. hash.key(P .. "old.jpg") .. ".jpg"
        fs.write_atomic(cached, T.JPEG)
        T.eq(covers:path(P .. "old.jpg"), cached, "quella in cache si usa")
        T.eq(covers:request(P .. "old.jpg"), cached)
        T.eq(#asked, 0, "nessuna richiesta")
        -- not cached: the medium
        local got
        covers:request(P .. "big.jpg", nil, function(p) got = p end)
        T.same(asked, { P .. "big-medium.webp" })
        T.eq(got, covers:path(P .. "big.jpg"))
        -- no medium on the CDN: the original, kept where the saved address finds it
        missing[P .. "solo-medium.webp"] = true
        asked, got = {}, nil
        covers:request(P .. "solo.png", nil, function(p) got = p end)
        T.same(asked, { P .. "solo-medium.webp", P .. "solo.png" }, "404 sulla media: l'originale")
        T.ok(got and fs.is_file(got), "arrivata")
        T.eq(covers:path(P .. "solo.png"), got, "e si ritrova con l'indirizzo salvato")
        T.ok(not covers.failed[P .. "solo-medium.webp"], "non esclusa")
        -- a passing error on the medium: no fallback to the heavy original, asked again later
        local slow = P .. "lento-medium.webp"
        local orig_dl = http.download_image
        http.download_image = function(_, url, part)
            asked[#asked + 1] = url
            if url == slow then return nil, { kind = "timeout", message = "tempo" } end
            return orig_dl(_, url, part)
        end
        asked = {}
        covers:request(P .. "lento.jpg")
        T.same(asked, { slow }, "tempo scaduto: niente originale")
        T.ok(covers.retry_at[slow], "si richiede più tardi")
        http.download_image = orig_dl
        -- both missing: excluded as a real «not found»
        missing[P .. "x-medium.webp"], missing[P .. "x.jpg"] = true, true
        asked = {}
        covers:request(P .. "x.jpg")
        T.same(asked, { P .. "x-medium.webp", P .. "x.jpg" })
        T.ok(covers.failed[P .. "x-medium.webp"], "mancano tutte e due: esclusa")
        T.eq(covers:request(P .. "x.jpg"), nil)
        T.eq(#asked, 2, "e non si richiede")
        -- the cleanup keeps for the Library both the original and the medium
        local medium = covers:path(P .. "big.jpg")
        T.eq(covers:trim(0, { [P .. "old.jpg"] = true, [P .. "big.jpg"] = true, [P .. "solo.png"] = true }), 0)
        T.ok(fs.is_file(cached) and fs.is_file(medium) and fs.is_file(got))
    end)
    Async.run = run
    if not ok then error(err, 0) end
end)

T.test("T-22: copertine, un errore passeggero non le esclude fino al riavvio; rinomina fallita = errore", function()
    local Covers = require("tascabile/network/covers")
    local Async = require("tascabile/network/async")
    local fs = require("tascabile/util/fs")
    local dir = T.tmpdir("t22")
    fs.mkdirp(dir .. "/covers")
    local answer = { nil, { kind = "timeout", message = "tempo scaduto" } }
    local calls = 0
    local http = { download_image = function(_, _, part)
        calls = calls + 1
        if answer[1] then fs.write_atomic(part, answer[1]) return "jpg" end
        return nil, answer[2]
    end }
    local run = Async.run
    Async.run = function(work, cb) cb(work()) return { cancel = function() end } end
    local now = 1000
    local saved_time = os.time
    local ok, err = pcall(function()
        local covers = Covers.new({ data_dir = dir, http = http })
        covers.clock = function() return now end
        local url = "https://esempio.test/copertina.jpg"
        for _, kind in ipairs({ "timeout", "server", "rate_limited", "cloudflare" }) do
            answer = { nil, { kind = kind, message = kind } }
            covers.retry_at = {}
            covers:request(url)
            T.ok(not covers.failed[url], kind .. ": non esclusa per la sessione")
            -- not at once again (no hammering), but later yes
            local before = calls
            covers:request(url)
            T.eq(calls, before, kind .. ": non subito")
            now = now + Covers.TRANSIENT_RETRY + 1
            answer = { T.JPEG }
            local got
            covers:request(url, nil, function(p) got = p end)
            T.ok(got and fs.is_file(got), kind .. ": arrivata al tentativo dopo")
            os.remove(got)
        end
        -- a real «not found» stays excluded
        answer = { nil, { kind = "not_found", message = "404" } }
        local url2 = "https://esempio.test/manca.jpg"
        covers:request(url2)
        T.ok(covers.failed[url2], "404: esclusa")
        -- the final rename fails: no callback with a path that does not exist
        answer = { T.JPEG }
        local url3 = "https://esempio.test/rinomina.jpg"
        local rename = os.rename
        os.rename = function(a, b) if a:find("%.part$") then return nil, "permesso negato" end return rename(a, b) end
        local got
        covers:request(url3, nil, function(p) got = p end)
        os.rename = rename
        T.eq(got, nil, "nessun percorso inesistente alla schermata")
    end)
    Async.run, os.time = run, saved_time
    assert(ok, err)
end)

T.test("copertine MangaWorld: quella oltre 2 MB si sostituisce con la miniatura del sito", function()
    local Covers = require("tascabile/network/covers")
    local Async = require("tascabile/network/async")
    local fs = require("tascabile/util/fs")
    local dir = T.tmpdir("mw-big")
    fs.mkdirp(dir .. "/covers")
    local asked, reply = {}, {}
    local http = { download_image = function(_, url, part)
        asked[#asked + 1] = url
        if reply[url] then return nil, { kind = reply[url], message = "no" } end
        fs.write_atomic(part, T.JPEG)
        return "jpg"
    end }
    local run = Async.run
    Async.run = function(work, cb) cb(work()) return { cancel = function() end } end
    local ok, err = pcall(function()
        local covers = Covers.new({ data_dir = dir, http = http })
        local C, M = "https://cdn.mangaworld.me/mangas/", "https://www.mangaworld.me/thumbs/card/mangas/"
        local got
        local function ask(url) asked, got = {}, nil covers:request(url, nil, function(p) got = p end) end
        reply[C .. "a1.gif?17"] = "too_large"
        ask(C .. "a1.gif?17")
        T.same(asked, { C .. "a1.gif?17", M .. "a1.gif" })
        T.ok(got and fs.is_file(got))
        T.eq(covers:path(C .. "a1.gif?17"), got, "si ritrova con l'indirizzo della scheda")
        ask(C .. "b2.jpg")
        T.same(asked, { C .. "b2.jpg" }, "le altre restano com'erano")
        reply[C .. "c3.jpg"] = "not_found"
        ask(C .. "c3.jpg")
        T.same(asked, { C .. "c3.jpg" }, "solo se troppo grande")
        reply[C .. "d4.jpg"], reply[M .. "d4.jpg"] = "too_large", "not_found"
        ask(C .. "d4.jpg")
        T.eq(got, nil)
        T.ok(covers.failed[C .. "d4.jpg"])
        -- few bytes but too many pixels
        local check = Covers.check_size
        Covers.check_size = function(part)
            if #asked == 1 then return nil, { kind = "too_large", message = "pixel" } end
            return check(part)
        end
        ask(C .. "f6.jpg")
        Covers.check_size = check
        T.same(asked, { C .. "f6.jpg", M .. "f6.jpg" })
        T.ok(got)
        -- cut at every try: not again at every screen, but after a pause
        local download = http.download_image
        http.download_image = function(_, url)
            asked[#asked + 1] = url
            return nil, { kind = "network", message = "tagliata", cut = true }
        end
        ask(C .. "g7.jpg")
        ask(C .. "g7.jpg")
        http.download_image = download
        T.eq(#asked, 0)
        T.ok(not covers.failed[C .. "g7.jpg"])
        reply["https://altro.example/mangas/e5.jpg"] = "too_large"
        ask("https://altro.example/mangas/e5.jpg")
        T.eq(#asked, 1, "solo MangaWorld")
    end)
    Async.run = run
    if not ok then error(err, 0) end
end)

T.test("C5: un sito lento o fermo non trattiene le copertine della schermata dopo", function()
    local Covers = require("tascabile/network/covers")
    local Async = require("tascabile/network/async")
    local fs = require("tascabile/util/fs")
    local now, slow, asked = 1000, 0, {}
    local http = { keep_connections = function() end, drop_connections = function() end,
        download_image = function(_, url, part)
            asked[#asked + 1] = url:match("([^/]+)%.jpg$")
            now = now + slow
            if url:find("ferma") then return nil, { kind = "timeout", message = "15 s" } end
            fs.write_atomic(part, T.JPEG)
            return "jpg"
        end }
    local run, waiting = Async.run, {}
    Async.run = function(work, cb)
        waiting[#waiting + 1] = function() local r = work(); return function() cb(r) end end
        return {}
    end
    local function go() return table.remove(waiting, 1)() end
    local ok, err = pcall(function()
        local dir = T.tmpdir("c5b")
        fs.mkdirp(dir .. "/covers")
        local covers = Covers.new({ data_dir = dir, http = http })
        covers.clock = function() return now end
        local got = {}
        local function ask(url) covers:request(url, nil, function() got[#got + 1] = url end) end
        -- slow, but it answers: a group lasts BATCH_SECONDS, then what came is shown
        slow = 2
        for i = 1, 5 do ask("https://a.example/s" .. i .. ".jpg") end
        go()()
        go()()
        T.eq(#got, 3, "la prima, poi le due arrivate in 3 secondi")
        go()()
        T.eq(#got, 5, "le altre dopo, nel loro ordine")
        T.eq(table.concat(asked, " "), "s1 s2 s3 s4 s5")
        T.eq(next(covers.queued), nil)
        -- a site that does not answer: one attempt, then the others one at a time
        slow, asked = 15, {}
        ask("https://a.example/ok.jpg")
        ask("https://a.example/ferma1.jpg")
        ask("https://a.example/ferma2.jpg")
        ask("https://a.example/ferma3.jpg")
        go()()
        slow = 30
        local finish = go()
        T.eq(table.concat(asked, " "), "ok ferma1", "il gruppo si ferma al primo errore passeggero")
        -- the user goes to another screen, which asks for one of the same covers too
        covers:clear_pending()
        ask("https://a.example/ferma3.jpg")
        ask("https://b.example/nuova.jpg")
        finish()
        T.eq(covers.queued["https://a.example/ferma2.jpg"], nil, "quella che non serve più non torna in coda")
        T.ok(covers.queued["https://a.example/ferma3.jpg"], "quella chiesta di nuovo sì")
        go()()
        go()()
        T.eq(table.concat(asked, " "), "ok ferma1 ferma3 nuova")
        T.eq(got[#got], "https://b.example/nuova.jpg")
        T.eq(#waiting, 0)
        T.eq(covers.running, false)
        T.eq(next(covers.queued), nil)
    end)
    Async.run = run
    assert(ok, err)
end)

T.test("C5: la prima copertina da sola, le altre dello stesso sito insieme; un errore resta suo", function()
    local Covers = require("tascabile/network/covers")
    local Async = require("tascabile/network/async")
    local fs = require("tascabile/util/fs")
    local kept, dropped, now_open = 0, 0, false
    local http = {
        keep_connections = function() kept, now_open = kept + 1, true end,
        drop_connections = function() dropped, now_open = dropped + 1, false end,
        download_image = function(_, url, part)
            if url:find("manca") then fs.write_atomic(part, "<html>404") return nil, { kind = "not_found", message = "404" } end
            if url:find("rotta") then error("guasto") end
            fs.write_atomic(part, T.JPEG)
            return "jpg"
        end,
    }
    local run, waiting = Async.run, {}
    Async.run = function(work, cb) waiting[#waiting + 1] = function() cb(work()) end return {} end
    local got = {}
    local ok, err = pcall(function()
        local dir = T.tmpdir("c5")
        fs.mkdirp(dir .. "/covers")
        local covers = Covers.new({ data_dir = dir, http = http })
        local function ask(url) covers:request(url, nil, function() got[#got + 1] = url end) end
        for i = 1, 4 do ask("https://a.example/" .. i .. ".jpg") end
        ask("https://b.example/x.jpg")
        ask("https://a.example/manca.jpg")
        ask("https://a.example/rotta.jpg")
        T.eq(#waiting, 1)
        waiting[1]()
        T.eq(#got, 1, "la prima arriva subito")
        T.eq(kept, 0, "da sola: niente da tenere aperto")
        T.eq(#waiting, 2)
        waiting[2]()
        T.eq(#got, 4, "le altre tre dello stesso sito in un processo solo")
        T.eq(kept, 1)
        T.eq(dropped, 1)
        T.eq(now_open, false)
        T.eq(covers.failed["https://a.example/manca.jpg"], true)
        T.eq(#fs.list(dir .. "/covers"), 4, "la pagina d'errore del sito non resta nella cartella")
        T.eq(covers.failed["https://a.example/3.jpg"], nil)
        T.eq(#waiting, 3, "poi l'altro sito")
        waiting[3]()
        T.eq(got[5], "https://b.example/x.jpg")
        T.eq(#waiting, 3)
        T.eq(covers.running, false)
        T.eq(next(covers.queued), nil)
    end)
    Async.run = run
    assert(ok, err)
end)
