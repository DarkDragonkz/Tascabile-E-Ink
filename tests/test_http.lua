local T = require("t")
local Http = require("tascabile/network/http")

local function client(routes, opts)
    local transport, log = T.fake_transport(routes)
    opts = opts or {}
    opts.transport = transport
    opts.sleep = function() end
    return Http.new(opts), log
end

T.test("http: segue i redirect validandoli", function()
    local c = client({
        ["https://www.mangaworld.mx/"] = { status = 301, headers = { location = "https://www.mangaworld.me/" } },
        ["https://www.mangaworld.me/"] = "<html>ok</html>",
    })
    local body = c:get_text("https://www.mangaworld.mx/", { allowed_hosts = { "www.mangaworld.mx", "www.mangaworld.me" } })
    T.eq(body, "<html>ok</html>")
end)

T.test("http: redirect verso host non consentito o http bloccato", function()
    local c = client({
        ["https://weebcentral.com/a"] = { status = 302, headers = { location = "https://tracker.example.net/x" } },
        ["https://weebcentral.com/b"] = { status = 302, headers = { location = "http://weebcentral.com/c" } },
    })
    local body, err = c:get_text("https://weebcentral.com/a", { allowed_hosts = { "weebcentral.com" } })
    T.eq(body, nil)
    T.eq(err.kind, "blocked_url")
    body, err = c:get_text("https://weebcentral.com/b", { allowed_hosts = { "weebcentral.com" } })
    T.eq(err.kind, "blocked_url", "declassamento a http")
end)

T.test("http: riconosce la verifica Cloudflare (403 cf-mitigated)", function()
    local c = client({
        ["https://readcomicsonline.ru/"] = { status = 403, headers = { ["cf-mitigated"] = "challenge" }, body = "<title>Just a moment...</title>" },
    })
    local body, err = c:get_text("https://readcomicsonline.ru/", { allowed_hosts = { "readcomicsonline.ru" } })
    T.eq(body, nil)
    T.eq(err.kind, "cloudflare")
    T.contains(err.message, "Network Gateway")
end)

T.test("http: retry su 503 e 429, poi successo", function()
    local calls = 0
    local c, log = client({
        ["https://weebcentral.com/x"] = function()
            calls = calls + 1
            if calls == 1 then return { status = 503, body = "busy" } end
            if calls == 2 then return { status = 429, body = "slow" } end
            return "ok"
        end,
    })
    T.eq(c:get_text("https://weebcentral.com/x", { allowed_hosts = { "weebcentral.com" } }), "ok")
    T.eq(#log, 3)
end)

T.test("http: errori di rete esauriti i tentativi", function()
    local c, log = client({ ["https://weebcentral.com/x"] = { error = "connection refused" } }, { retries = 2 })
    local body, err = c:get_text("https://weebcentral.com/x", { allowed_hosts = { "weebcentral.com" } })
    T.eq(body, nil)
    T.eq(err.kind, "network")
    T.eq(#log, 3)
    local c2 = client({ ["https://weebcentral.com/t"] = { error = "timeout" } }, { retries = 0 })
    local _, terr = c2:get_text("https://weebcentral.com/t", { allowed_hosts = { "weebcentral.com" } })
    T.eq(terr.kind, "timeout")
end)

T.test("http: 404 e 403 non diventano liste vuote", function()
    local c = client({ ["https://weebcentral.com/forbidden"] = { status = 403, body = "no" } })
    local _, err = c:get_text("https://weebcentral.com/missing", { allowed_hosts = { "weebcentral.com" } })
    T.eq(err.kind, "not_found")
    _, err = c:get_text("https://weebcentral.com/forbidden", { allowed_hosts = { "weebcentral.com" } })
    T.eq(err.kind, "http")
    T.eq(err.status, 403)
end)

T.test("http: limite di dimensione", function()
    local c = client({ ["https://weebcentral.com/big"] = string.rep("x", 2000) })
    local _, err = c:get_text("https://weebcentral.com/big", { allowed_hosts = { "weebcentral.com" }, max_bytes = 1000 })
    T.eq(err.kind, "too_large")
end)

T.test("http: download immagine con controllo del tipo", function()
    local dir = T.tmpdir("http-img")
    local c = client({
        ["https://cdn.mangaworld.me/1.jpg"] = T.JPEG,
        ["https://cdn.mangaworld.me/fake.jpg"] = "<html>errore</html>",
    })
    local kind = c:download_image("https://cdn.mangaworld.me/1.jpg", dir .. "/1.part", { allowed_hosts = { "cdn.mangaworld.me" } })
    T.eq(kind, "jpg")
    local bad, err = c:download_image("https://cdn.mangaworld.me/fake.jpg", dir .. "/2.part", { allowed_hosts = { "cdn.mangaworld.me" } })
    T.eq(bad, nil)
    T.contains(err.detail, "non è un'immagine")
    T.eq(io.open(dir .. "/2.part", "rb"), nil, "file non valido rimosso")
end)

T.test("http: intervallo minimo tra richieste allo stesso host", function()
    local now, waits = 100, {}
    local transport = T.fake_transport({ ["https://weebcentral.com/a"] = "a" })
    local c = Http.new({
        transport = transport, min_interval = { ["weebcentral.com"] = 2 },
        clock = function() return now end,
        sleep = function(s) waits[#waits + 1] = s now = now + s end,
    })
    c:get_text("https://weebcentral.com/a", { allowed_hosts = { "weebcentral.com" } })
    c:get_text("https://weebcentral.com/a", { allowed_hosts = { "weebcentral.com" } })
    T.same(waits, { 2 })
end)

T.test("http: riconoscimento dei formati immagine", function()
    T.eq(Http.image_kind(T.JPEG), "jpg")
    T.eq(Http.image_kind(T.PNG), "png")
    T.eq(Http.image_kind("RIFF\0\0\0\0WEBPVP8 "), "webp")
    T.eq(Http.image_kind("GIF89a.."), "gif")
    T.eq(Http.image_kind("<!DOCTYPE html>"), nil)
end)

T.test("async: un compito riuscito non restituisce un errore finto (bug trovato nell'emulatore)", function()
    local Async = require("tascabile/network/async")
    local serialize = require("tascabile/util/serialize")
    local ok_data = serialize.decode(Async.payload(true, { items = { 1, 2 } }, nil))
    T.eq(ok_data.ok, true)
    T.eq(#ok_data.result.items, 2)
    T.eq(ok_data.err, nil, "nessun errore se il compito riesce")
    local with_err = serialize.decode(Async.payload(true, nil, { kind = "network", message = "giù" }))
    T.eq(with_err.err.kind, "network")
    local crashed = serialize.decode(Async.payload(false, "boom"))
    T.eq(crashed.err.kind, "crash")
    T.eq(crashed.err.message, "boom")
end)
