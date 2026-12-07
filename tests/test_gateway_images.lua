-- Rotta immagini del Network Gateway per ogni fonte con `images: true` in /v1/status
-- (Read Comics Online come BatCave). Gateway finto, indirizzo e token finti.
local T = require("t")
local Gateway = require("tascabile/network/gateway")
local Http = require("tascabile/network/http")
local Registry = require("tascabile/sources/registry")
local json = require("tascabile/util/json")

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
    T.eq(ctx:image_source(cover), nil, "stato non ancora letto: copertina diretta")
    -- «Verifica il Network Gateway» / «Verifica connessione»: the state is remembered
    ctx:remember_gateway_status(ctx.gateway:status(), 1234)
    T.eq(ctx:image_source(cover).id, "readcomicsonline")
    T.eq(ctx:image_source(site_cover).id, "readcomicsonline", "copertine anche sul sito")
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
