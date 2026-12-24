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

T.test("http: le immagini non chiedono AVIF, che Tascabile non sa leggere", function()
    local dir = T.tmpdir("http-accept")
    local c, log = client({ ["https://cdn.mangaworld.me/1.jpg"] = T.JPEG })
    T.eq(c:download_image("https://cdn.mangaworld.me/1.jpg", dir .. "/1.part", { allowed_hosts = { "cdn.mangaworld.me" } }), "jpg")
    local accept = log[#log].headers and log[#log].headers.Accept or ""
    T.ok(accept ~= "", "header Accept presente")
    T.ok(not accept:lower():find("avif", 1, true), "niente AVIF: " .. accept)
    T.contains(accept, "image/webp")
    T.contains(accept, "image/jpeg")
end)

T.test("trasporto KOReader: un errore alla chiusura del download rimuove il file parziale", function()
    local name = "tascabile/network/transport_koreader"
    local path = T.tmpdir("transport-close") .. "/image.part"
    local original_open = io.open
    local file = assert(io.open(path, "wb"))
    local function request(req)
        assert(req.sink(T.JPEG))
        assert(req.sink(nil))
        return 1, 200, {}
    end
    local original, stubs = {}, {
        ["socket.http"] = { request = request },
        ["ssl.https"] = { request = request },
        ssl = { get_system_ca = function() return "/etc/ssl/ca.pem" end },
        socketutil = {
            set_timeout = function() end,
            reset_timeout = function() end,
            file_sink = function(handle)
                return function(chunk)
                    if chunk then return handle:write(chunk) end
                    handle:close()
                    return 1
                end
            end,
        },
    }
    for module, stub in pairs(stubs) do
        original[module], package.loaded[module] = package.loaded[module], stub
    end
    local loaded_transport = package.loaded[name]
    package.loaded[name] = nil
    io.open = function(target, mode)
        if target ~= path then return original_open(target, mode) end
        return {
            write = function(_, chunk) return file:write(chunk) end,
            flush = function() return file:flush() end,
            close = function() file:close() return nil, "spazio esaurito" end,
        }
    end
    local ok, response = pcall(function()
        return require(name)({ url = "https://example.test/image.jpg", sink_path = path })
    end)
    io.open = original_open
    for module in pairs(stubs) do package.loaded[module] = original[module] end
    package.loaded[name] = loaded_transport
    T.ok(ok, response)
    T.contains(response.error, "spazio esaurito")
    T.eq(require("tascabile/util/fs").is_file(path), false)
end)

T.test("trasporto KOReader: HTTPS sempre con verifica del certificato; senza certificati nessuna richiesta HTTPS parte (SEC-T1, 0.27.0)", function()
    local name = "tascabile/network/transport_koreader"
    local function run(system_ca, req)
        local seen
        local function request(r) seen = r return 1, 200, {} end
        local stubs = {
            ["socket.http"] = { request = request },
            ["ssl.https"] = { request = request },
            ssl = { get_system_ca = function() return system_ca end },
            socketutil = { set_timeout = function() end, reset_timeout = function() end,
                           table_sink = function(t) return function(c) if c then t[#t + 1] = c end return 1 end end },
        }
        local original = {}
        for module, stub in pairs(stubs) do original[module], package.loaded[module] = package.loaded[module], stub end
        local loaded = package.loaded[name]
        package.loaded[name] = nil
        local ok, resp = pcall(function() return require(name)(req) end)
        for module in pairs(stubs) do package.loaded[module] = original[module] end
        package.loaded[name] = loaded
        T.ok(ok, resp)
        return resp, seen
    end
    T.eq(io.open("data/ca-bundle.crt", "rb"), nil, "nessun bundle di KOReader nella cartella dei test")
    local resp, seen = run("/etc/ssl/ca.pem", { url = "https://example.test/a" })
    T.eq(resp.status, 200)
    T.eq(seen.verify, "peer")
    T.eq(seen.cafile, "/etc/ssl/ca.pem")
    resp, seen = run(nil, { url = "https://gateway.example.test/v1/status", verified = true })
    T.eq(resp.error, "tls_ca_missing")
    T.eq(seen, nil, "nessuna connessione senza certificati")
    resp, seen = run(nil, { url = "https://example.test/a" })
    T.eq(resp.error, "tls_ca_missing", "anche le fonti: mai una richiesta non verificata")
    T.eq(seen, nil)
    local Http2 = require("tascabile/network/http")
    T.eq(Http2.tls_problem({ detail = "tls_ca_missing" }), "ca_missing")
    T.eq(Http2.tls_problem({ detail = "certificate verify failed" }), "invalid")
    T.eq(Http2.tls_problem({ detail = "hostname does not match certificate" }), "invalid")
    T.eq(Http2.tls_problem({ detail = "timeout" }), nil)
    T.eq(Http2.tls_problem(nil), nil)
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

T.test("http: il contesto usa le attese di LuaSocket per limite e retry", function()
    local Context = require("tascabile/core/context")
    local old_socket = package.loaded.socket
    local now, calls = 100, {}
    package.loaded.socket = {
        gettime = function() return now end,
        sleep = function(seconds) now = now + seconds end,
    }
    local ok, err = pcall(function()
        local ctx = Context.new({
            data_dir = T.tmpdir("http-context"),
            transport = function(req)
                calls[#calls + 1] = now
                return { status = req.url:match("/retry$") and #calls == 3 and 503 or 200, body = "ok" }
            end,
        })
        local host = "https://weebcentral.com"
        T.eq(ctx.http:get_text(host .. "/a"), "ok")
        T.eq(ctx.http:get_text(host .. "/b"), "ok")
        T.eq(ctx.http:get_text("https://example.test/retry"), "ok")
        T.same(calls, { 100, 102, 102, 103.5 })
    end)
    package.loaded.socket = old_socket
    assert(ok, err)
end)

T.test("http: contesti indipendenti condividono l'ultima richiesta allo stesso host", function()
    local Context = require("tascabile/core/context")
    local fs = require("tascabile/util/fs")
    local original_lock = fs.lfs.lock
    if not original_lock then fs.lfs.lock = function() return true end end
    local old_socket = package.loaded.socket
    local now, calls = 100, {}
    package.loaded.socket = {
        gettime = function() return now end,
        sleep = function(seconds) now = now + seconds end,
    }
    local ok, err = pcall(function()
        local opts = {
            data_dir = T.tmpdir("http-shared"),
            transport = function()
                calls[#calls + 1] = now
                return { status = 200, body = "ok" }
            end,
        }
        local first, second = Context.new(opts), Context.new(opts)
        T.eq(first.http:get_text("https://weebcentral.com/a"), "ok")
        T.eq(second.http:get_text("https://weebcentral.com/b"), "ok")
        T.same(calls, { 100, 102 })
    end)
    fs.lfs.lock = original_lock
    package.loaded.socket = old_socket
    assert(ok, err)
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

T.test("http: un certificato rifiutato non si ritenta ed è un errore «tls», non un'attesa della rete", function()
    local calls = 0
    local c = Http.new({ transport = function() calls = calls + 1 return { error = "certificate verify failed" } end,
                         sleep = function() end, retries = 2 })
    local body, err = c:get_text("https://www.mangaworld.me/x", { allowed_hosts = { "www.mangaworld.me" } })
    T.eq(body, nil)
    T.eq(err.kind, "tls")
    T.eq(calls, 1, "nessun nuovo tentativo")
    T.contains(err.message, "certificato")
    T.eq(require("tascabile/downloads/queue").waits_for_network(err), false)
    local _, raw_err = c:raw("https://www.mangaworld.me/y", { allowed_hosts = { "www.mangaworld.me" } })
    T.eq(raw_err.kind, "tls")
end)

T.test("http: senza certificati l'errore lo dice e non si riprova", function()
    local calls = 0
    local c = Http.new({ transport = function() calls = calls + 1 return { error = "tls_ca_missing" } end, sleep = function() end })
    local body, err = c:get_text("https://example.test/a")
    T.eq(body, nil)
    T.eq(err.kind, "tls")
    T.eq(calls, 1)
    T.ok(err.message:find("ca-bundle.crt", 1, true), err.message)
    err = select(2, c:raw("https://example.test/b"))
    T.ok(err.message:find("ca-bundle.crt", 1, true), err.message)
end)

T.test("http: i nomi che risolvono verso la rete locale sono rifiutati, il gateway no", function()
    local answers = {
        ["evil.nip.example"] = { "192.168.1.10" },
        ["cdn.example.test"] = { "93.184.216.34", "93.184.216.35" },
        ["mixed.example.test"] = { "93.184.216.34", "127.0.0.1" },
        ["ts.example.test"] = { "100.101.102.103" },
        ["gw.example.test"] = { "10.0.0.2" },
    }
    local lookups = 0
    local now = 1000
    local c, log = client({
        ["https://cdn.example.test/a.jpg"] = "ok",
        ["https://ts.example.test/a"] = "ok",
        ["https://gw.example.test:8443/v1/status"] = "{}",
        ["https://unknown.example.test/a"] = "ok",
    }, { resolve = function(host) lookups = lookups + 1 return answers[host] end, clock = function() return now end })
    local body, err = c:get_text("https://evil.nip.example/x")
    T.eq(body, nil)
    T.eq(err.kind, "private_dns")
    T.eq(err.detail, "192.168.1.10")
    err = select(2, c:get_text("https://mixed.example.test/x"))
    T.eq(err.kind, "private_dns", "basta un indirizzo locale")
    T.eq(c:get_text("https://cdn.example.test/a.jpg"), "ok")
    T.eq(c:get_text("https://ts.example.test/a"), "ok", "Tailscale (100.64/10) resta ammessa")
    T.eq(c:get_text("https://unknown.example.test/a"), "ok", "un nome che non si risolve passa al trasporto")
    local resp = c:raw("https://gw.example.test:8443/v1/status", { allowed_hosts = { "gw.example.test" }, port = 8443 })
    T.eq(resp.status, 200, "il Network Gateway dell'utente non passa dal controllo DNS")
    local before = lookups
    c:get_text("https://cdn.example.test/a.jpg")
    T.eq(lookups, before, "risposta ricordata per 5 minuti")
    now = now + Http.DNS_TTL
    c:get_text("https://cdn.example.test/a.jpg")
    T.eq(lookups, before + 1)
    T.eq(#log > 0, true)
end)

T.test("T-07: il limite di tempo totale vale anche per le risposte tenute in memoria", function()
    local name = "tascabile/network/transport_koreader"
    local total = -1 -- KOReader's default, put back by reset_timeout after every request
    local function request(req)
        for _ = 1, 20 do
            local ok, err = req.sink("x")
            if not ok then return nil, err end
        end
        req.sink(nil)
        return 1, 200, {}
    end
    local original, stubs = {}, {
        ["socket.http"] = { request = request },
        ["ssl.https"] = { request = request },
        ssl = { get_system_ca = function() return "/etc/ssl/ca.pem" end },
        socketutil = {
            SINK_TIMEOUT_CODE = "sink timeout",
            set_timeout = function(_, _, t) total = t end,
            reset_timeout = function() total = -1 end,
            -- like KOReader: reads total_timeout when created (-1: no limit of its own)
            table_sink = function(t)
                T.ok(total >= 0, "creato dopo set_timeout")
                return function(chunk)
                    if chunk then t[#t + 1] = chunk end
                    return 1
                end
            end,
        },
    }
    for module, stub in pairs(stubs) do
        original[module], package.loaded[module] = package.loaded[module], stub
    end
    local loaded_transport = package.loaded[name]
    package.loaded[name] = nil
    local time, now = os.time, 1000
    os.time = function() now = now + 10 return now end -- a server that sends a byte every 10 s
    local ok, response = pcall(function()
        return require(name)({ url = "https://example.test/pagina" })
    end)
    os.time = time
    package.loaded[name] = loaded_transport
    for module in pairs(stubs) do package.loaded[module] = original[module] end
    assert(ok, response)
    T.eq(response.error, "timeout", "fermata dopo il limite totale")
end)

-- A fake of the parts of LuaSocket and LuaSec that keepalive.lua uses. `answer(n, conn)`
-- returns what the server sends to request number n: nothing = connection closed.
local function keepalive_libs(answer)
    local net = { opened = 0, closed = 0, sends = 0, requests = 0, params = {} }
    local https = {}
    function https.tcp(params)
        net.params[#net.params + 1] = params
        return function()
            local conn = {}
            function conn:settimeout() return 1 end
            function conn:connect() net.opened = net.opened + 1 return 1 end
            function conn:send(data)
                net.sends = net.sends + 1
                net.requests = net.requests + 1
                net.last = data
                self.reply = answer(net.requests, net.opened)
                return #data
            end
            function conn:receive()
                if not self.reply then return nil, "closed" end
                if self.reply.err then return nil, self.reply.err end
                return "HTTP/"
            end
            function conn:close() net.closed = net.closed + 1 return 1 end
            return conn
        end
    end
    local http = {}
    -- like LuaSocket: opens, sends request line and headers apart, reads, closes
    function http.request(req)
        net.redirect = req.redirect
        local link = req.create()
        link:settimeout(60)
        link:connect(req.url:match("//([^/]+)"), 443)
        link:send("GET / HTTP/1.1\r\n")
        link:send("Host: x\r\n\r\n")
        local data, err = link:receive(5)
        if not data then link:close() return nil, err end
        local reply = link.conn.reply
        if req.sink and reply.body then
            local ok, serr = req.sink(reply.body)
            if not ok then link:close() return nil, serr end
        end
        link:close()
        if reply.no_head then return 1, 200 end -- like LuaSocket with an HTTP/0.9 answer
        return 1, reply.code or 200, reply.headers or { ["content-length"] = "3" }, reply.status or "HTTP/1.1 200 OK"
    end
    return http, https, net
end

local function with_keepalive(answer, fn)
    local Keepalive = require("tascabile/network/keepalive")
    local http, https, net = keepalive_libs(answer)
    local socket, readable = package.loaded.socket, {}
    package.loaded.socket = { select = function(list) return readable[list[1]] and list or {} end }
    local pool = {}
    local function get(target, sink)
        return Keepalive.request(http, https, pool, { url = target, headers = { Referer = "r" }, sink = sink,
            verify = "peer", cafile = "/ca.pem" }, 15)
    end
    local ok, err = xpcall(function() fn(get, net, pool, readable, Keepalive) end, debug.traceback)
    package.loaded.socket = socket
    assert(ok, err)
end

T.test("connessione riusata: più immagini dello stesso host, una connessione sola e verificata", function()
    with_keepalive(function() return { body = "jpg" } end, function(get, net, pool, _, Keepalive)
        for _ = 1, 5 do
            local r, code = get("https://cdn.test/a.jpg")
            T.eq(r, 1)
            T.eq(code, 200)
        end
        T.eq(net.opened, 1)
        T.eq(net.requests, 5)
        T.eq(net.sends, 5, "riga di richiesta e intestazioni in un solo invio")
        T.contains(net.last, "GET / HTTP/1.1\r\nHost: x")
        T.eq(net.params[1].verify, "peer")
        T.eq(net.params[1].cafile, "/ca.pem")
        get("https://altro.test/a.jpg")
        T.eq(net.opened, 2, "un altro host ha la sua")
        Keepalive.close(pool)
        T.eq(net.closed, 2)
        T.eq(next(pool), nil)
    end)
end)

T.test("connessione riusata: a ogni dubbio si chiude", function()
    local doubts = {
        { headers = { ["content-length"] = "3", connection = "close" } },
        { headers = {} }, -- length unknown: ends when the server closes
        { headers = { ["content-length"] = "3", ["transfer-encoding"] = "chunked" } },
        { headers = { ["content-length"] = "3, 3" } },
        { headers = { ["content-length"] = "3" }, status = "HTTP/1.0 200 OK" },
        { headers = {}, code = 304 },
        { err = "timeout" },
    }
    for i, reply in ipairs(doubts) do
        with_keepalive(function(n) return n == 1 and reply or { body = "jpg" } end, function(get, net)
            get("https://cdn.test/a.jpg")
            T.eq(net.closed, 1, "caso " .. i)
            T.eq(get("https://cdn.test/b.jpg"), 1)
            T.eq(net.opened, 2, "caso " .. i)
        end)
    end
    with_keepalive(function() return { headers = { ["transfer-encoding"] = "chunked" } } end, function(get, net)
        get("https://cdn.test/a.jpg")
        get("https://cdn.test/b.jpg")
        T.eq(net.opened, 1, "a blocchi si legge fino in fondo: si riusa")
    end)
end)

T.test("connessione riusata: un'immagine interrotta a metà non lascia resti alla successiva", function()
    with_keepalive(function() return { body = "jpg" } end, function(get, net, pool)
        get("https://cdn.test/a.jpg")
        local r, err = get("https://cdn.test/b.jpg", function() return nil, "too_large" end)
        T.eq(r, nil)
        T.eq(err, "too_large")
        T.eq(next(pool), nil)
        T.eq(net.requests, 2, "nessuna ripetizione: il server aveva risposto")
        get("https://cdn.test/c.jpg")
        T.eq(net.opened, 2)
    end)
end)

T.test("connessione riusata: chiusa dal server mentre era ferma, la richiesta riparte una volta", function()
    -- closed before the request: seen without sending anything
    with_keepalive(function() return { body = "jpg" } end, function(get, net, pool, readable)
        get("https://cdn.test/a.jpg")
        readable[select(2, next(pool))] = true
        T.eq(get("https://cdn.test/b.jpg"), 1)
        T.eq(net.requests, 2)
        T.eq(net.opened, 2)
    end)
    -- closed while the request was leaving: sent again on a new connection
    with_keepalive(function(n) return n ~= 2 and { body = "jpg" } or nil end, function(get, net)
        get("https://cdn.test/a.jpg")
        T.eq(get("https://cdn.test/b.jpg"), 1)
        T.eq(net.requests, 3)
    end)
    -- once only, and never after a timeout
    with_keepalive(function(n) return n == 1 and { body = "jpg" } or nil end, function(get, net)
        get("https://cdn.test/a.jpg")
        local r, err = get("https://cdn.test/b.jpg")
        T.eq(r, nil)
        T.eq(err, "closed")
        T.eq(net.requests, 3)
    end)
    with_keepalive(function(n) return n == 1 and { body = "jpg" } or { err = "timeout" } end, function(get, net)
        get("https://cdn.test/a.jpg")
        T.eq(select(2, get("https://cdn.test/b.jpg")), "timeout")
        T.eq(net.requests, 2)
    end)
end)

T.test("connessione riusata: i resti di un'immagine non passano per quella dopo", function()
    with_keepalive(function(n) return n == 2 and { body = "\255\216\255resto", no_head = true } or { body = "jpg" } end,
        function(get, net, pool)
            get("https://cdn.test/a.jpg")
            local r, err = get("https://cdn.test/b.jpg")
            T.eq(r, nil, "non è una pagina")
            T.eq(err, "risposta fuori posto")
            T.eq(next(pool), nil, "la connessione si butta")
            T.eq(get("https://cdn.test/b.jpg"), 1)
            T.eq(net.opened, 2)
        end)
end)

T.test("connessione riusata: niente ripetizioni su una connessione nuova, niente redirect seguiti da soli", function()
    with_keepalive(function() return nil end, function(get, net)
        T.eq(get("https://cdn.test/a.jpg"), nil)
        T.eq(net.requests, 1)
        T.eq(net.redirect, false)
    end)
end)

T.test("transport: connessione riusata solo per i GET senza corpo, certificato sempre verificato", function()
    local name, kname = "tascabile/network/transport_koreader", "tascabile/network/keepalive"
    local reused, plain = {}, {}
    local function request(req) plain[#plain + 1] = req return 1, 200, {} end
    local original, stubs = {}, {
        ["socket.http"] = { request = request },
        ["ssl.https"] = { request = request, tcp = function() end },
        ssl = { get_system_ca = function() return "/etc/ssl/ca.pem" end },
        socketutil = { set_timeout = function() end, reset_timeout = function() end,
            table_sink = function() return function() return 1 end end },
        [kname] = { available = function() return true end,
            request = function(_, _, _, req) reused[#reused + 1] = req return 1, 200, {} end },
        ltn12 = { source = { string = function() end } },
    }
    for module, stub in pairs(stubs) do
        original[module], package.loaded[module] = package.loaded[module], stub
    end
    local loaded = package.loaded[name]
    package.loaded[name] = nil
    local ok, err = pcall(function()
        local transport, pool = require(name), {}
        transport({ url = "https://cdn.test/a.jpg", connections = pool })
        transport({ url = "https://cdn.test/a", connections = pool, method = "POST", body = "x" })
        transport({ url = "https://cdn.test/a", connections = pool, method = "HEAD" })
        transport({ url = "https://cdn.test/a.jpg" })
    end)
    package.loaded[name] = loaded
    for module in pairs(stubs) do package.loaded[module] = original[module] end
    assert(ok, err)
    T.eq(#reused, 1)
    T.eq(#plain, 3)
    T.eq(reused[1].verify, "peer")
    T.eq(reused[1].cafile, "/etc/ssl/ca.pem")
    for _, req in ipairs(plain) do T.eq(req.verify, "peer") end
end)

T.test("connessione riusata: con un proxy o una build senza `https.tcp` si resta al modo normale", function()
    local Keepalive = require("tascabile/network/keepalive")
    T.eq(Keepalive.available({}, { tcp = function() end }), true)
    T.eq(Keepalive.available({ PROXY = "http://p:1" }, { tcp = function() end }), false)
    T.eq(Keepalive.available({}, {}), false)
end)

T.test("http: le connessioni si tengono solo tra keep_connections e drop_connections, mai per il gateway", function()
    local seen = {}
    local c = Http.new({ transport = function(req) seen[#seen + 1] = req.connections or false
        return { status = 200, headers = {}, body = "x" } end, sleep = function() end })
    c:get_text("https://weebcentral.com/a")
    c:keep_connections()
    c:get_text("https://weebcentral.com/a")
    c:raw("https://weebcentral.com/v1/status")
    c:drop_connections()
    c:get_text("https://weebcentral.com/a")
    T.eq(seen[1], false)
    T.eq(type(seen[2]), "table")
    T.eq(seen[3], false, "Network Gateway: una richiesta, una connessione")
    T.eq(seen[4], false)
end)

T.test("immagini: senza lunghezza dichiarata, quella interrotta a metà si richiede", function()
    local webp = "RIFF" .. string.char(72, 0, 0, 0) .. "WEBPVP8 " .. string.rep("w", 64)
    local cases = {
        jpg = T.JPEG, webp = webp,
        png = "\137PNG\r\n\26\n" .. string.rep("p", 64) .. "\0\0\0\0IEND\174B`\130",
        gif = "GIF89a" .. string.rep("g", 64) .. ";",
    }
    local path = T.tmpdir("whole") .. "/p"
    local url = "https://cdn.test/chapters/serie-letta/capitolo-7/p"
    local Log = require("tascabile/util/log")
    local function get(route)
        local n = 0
        local transport = T.fake_transport({ [url] = function() n = n + 1 return route(n) end })
        local http = Http.new({ transport = transport, sleep = function() end, retries = 0 })
        local kind, err = http:download_image(url, path)
        return kind, n, err
    end
    for kind, body in pairs(cases) do
        local got, n = get(function() return { body = body, unbounded = true } end)
        T.eq(got, kind)
        T.eq(n, 1, kind .. " intera: una richiesta sola")
        got, n = get(function(i) return { body = i == 1 and body:sub(1, 40) or body, unbounded = true } end)
        T.eq(got, kind)
        T.eq(n, 2, kind .. " interrotta: si richiede")
        local f = io.open(path, "rb")
        T.eq(f:read("*a"), body, kind .. " intera alla fine")
        f:close()
        -- the site itself has it cut: the same twice, kept as it is
        Log.recent = {}
        got, n = get(function() return { body = body:sub(1, 40), unbounded = true } end)
        T.eq(got, kind)
        T.eq(n, 2)
        T.ok(Log.has("cdn.test"), "resta scritto nel registro")
        T.ok(not Log.has("serie-letta"), "ma non che cosa si legge")
        -- a declared length was already checked by LuaSocket
        got, n = get(function() return { body = body:sub(1, 40) } end)
        T.eq(got, kind)
        T.eq(n, 1)
    end
    T.eq((get(function() return { body = T.JPEG .. "coda", unbounded = true } end)), "jpg", "byte in più dopo la fine")
    local got, n, err = get(function(i) return { body = T.JPEG:sub(1, 30 + i), unbounded = true } end)
    T.eq(got, nil, "mai intera: errore, non una pagina tagliata")
    T.eq(n, 3)
    T.eq(err.kind, "network")
    T.eq(err.cut, true, "le copertine aspettano prima di riprovare")
    T.contains(err.message, "incompleta dal sito")
    T.ok(not err.message:find("Wi-Fi", 1, true))
    T.eq(io.open(path, "rb"), nil)
end)

T.test("connessione riusata: ferma da troppo (Kindle in pausa), se ne apre una nuova", function()
    with_keepalive(function() return { body = "jpg" } end, function(get, net, _, _, Keepalive)
        local now, clock = 1000, Keepalive.clock
        Keepalive.clock = function() return now end
        local ok, err = pcall(function()
            get("https://cdn.test/a.jpg")
            now = now + Keepalive.IDLE
            get("https://cdn.test/b.jpg")
            T.eq(net.opened, 1, "poco dopo: la stessa")
            now = now + Keepalive.IDLE + 1
            T.eq(get("https://cdn.test/c.jpg"), 1)
            T.eq(net.opened, 2)
            T.eq(net.closed, 1, "la vecchia si chiude")
        end)
        Keepalive.clock = clock
        if not ok then error(err, 0) end
    end)
end)

T.test("trasporto KOReader: dice quando la lunghezza della risposta non è dichiarata", function()
    local name = "tascabile/network/transport_koreader"
    local headers
    local function request(req)
        req.sink("ciao")
        req.sink(nil)
        return 1, 200, headers
    end
    local original, stubs = {}, {
        ["socket.http"] = { request = request },
        ["ssl.https"] = { request = request },
        ssl = { get_system_ca = function() return "/etc/ssl/ca.pem" end },
        socketutil = {
            set_timeout = function() end, reset_timeout = function() end,
            table_sink = function(t) return function(chunk) t[#t + 1] = chunk return 1 end end,
        },
    }
    for module, stub in pairs(stubs) do
        original[module], package.loaded[module] = package.loaded[module], stub
    end
    local loaded = package.loaded[name]
    package.loaded[name] = nil
    local ok, err = pcall(function()
        local transport = require(name)
        local function unbounded(h)
            headers = h
            local resp = transport({ url = "https://example.test/a" })
            T.eq(resp.body, "ciao")
            return resp.unbounded
        end
        T.eq(unbounded({}), true)
        T.eq(unbounded({ ["transfer-encoding"] = "identity" }), true)
        T.eq(unbounded({ ["content-length"] = "4" }), nil)
        T.eq(unbounded({ ["transfer-encoding"] = "chunked" }), nil)
    end)
    for module in pairs(stubs) do package.loaded[module] = original[module] end
    package.loaded[name] = loaded
    if not ok then error(err, 0) end
end)

T.test("connessione riusata: con l'orologio spostato indietro se ne apre una nuova", function()
    with_keepalive(function() return { body = "jpg" } end, function(get, net, _, _, Keepalive)
        local now, clock = 1000, Keepalive.clock
        Keepalive.clock = function() return now end
        local ok, err = pcall(function()
            get("https://cdn.test/a.jpg")
            now = now - Keepalive.IDLE - 1
            get("https://cdn.test/b.jpg")
            T.eq(net.opened, 2)
        end)
        Keepalive.clock = clock
        if not ok then error(err, 0) end
    end)
end)

-- ------------------------------------------------- A3: risposte compresse --

local Gzip = require("tascabile/network/gzip")
-- «<html>», 300 volte «<li>Capitolo</li>», «</html>»
local PAGE = "<html>" .. ("<li>Capitolo</li>"):rep(300) .. "</html>"
local PAGE_GZ = "\031\139\008\000\000\000\000\000\002\255\237\216\193\009\192\032\016\000\193\146\108\224\240\147\074\252\041\092\208\135\253\099\072\023\194\060\119\074\216\232\251\205\026\057\234\211\214\216\051\103\148\047\000\000\000\000\000\000\000\000\000\000\000\000\119\066\249\151\223\001\222\071\202\039\249\019\000\000"

T.test("http: elenchi e schede si chiedono compressi, le immagini no", function()
    T.ok(Gzip.available(), "libz presente dove girano i test")
    local seen, answer = {}, nil
    local c = Http.new({ sleep = function() end, transport = function(req)
        seen[#seen + 1] = req.headers["Accept-Encoding"]
        if req.sink_path then
            local f = assert(io.open(req.sink_path, "wb"))
            f:write("\255\216\255\224", ("x"):rep(20), "\255\217")
            f:close()
            return { status = 200, headers = {} }
        end
        return answer(req)
    end })
    local hosts = { allowed_hosts = { "a.example" } }
    answer = function() return { status = 200, headers = { ["content-encoding"] = "gzip" }, body = PAGE_GZ } end
    T.ok(#PAGE_GZ * 20 < #PAGE)
    T.ok(c:get_text("https://a.example/", hosts) == PAGE, "testo uguale")
    T.same(seen, { "gzip" })
    -- a site that ignores the request, or answers nothing
    answer = function() return { status = 200, headers = {}, body = PAGE } end
    T.ok(c:get_text("https://a.example/", hosts) == PAGE)
    answer = function() return { status = 200, headers = { ["content-encoding"] = "gzip" }, body = "" } end
    T.eq(c:get_text("https://a.example/", hosts), "")
    -- cut or damaged: asked again, not compressed
    seen = {}
    answer = function(req)
        if req.headers["Accept-Encoding"] == "identity" then return { status = 200, headers = {}, body = PAGE } end
        return { status = 200, headers = { ["content-encoding"] = "gzip" }, body = PAGE_GZ:sub(1, -10) }
    end
    T.ok(c:get_text("https://a.example/", hosts) == PAGE)
    T.same(seen, { "gzip", "identity" })
    -- an image stays as it is
    seen = {}
    T.eq(c:download_image("https://a.example/1.jpg", T.tmpdir("gzip") .. "/1", { allowed_hosts = { "a.example" } }), "jpg")
    T.same(seen, { "identity" })
end)

T.test("http: una risposta compressa non passa il limite di dimensione, né se è rovinata", function()
    T.ok(Gzip.available())
    T.ok(Gzip.inflate(PAGE_GZ, #PAGE) == PAGE, "esattamente al limite")
    local text, why = Gzip.inflate(PAGE_GZ, #PAGE - 1)
    T.eq(text, nil)
    T.eq(why, "too_large")
    for cut = 0, #PAGE_GZ - 1 do T.eq(Gzip.inflate(PAGE_GZ:sub(1, cut), 1e6), nil, "tagliata a " .. cut) end
    for at = 11, #PAGE_GZ do -- after the header, whose fields may differ
        local byte = PAGE_GZ:byte(at)
        local bad = PAGE_GZ:sub(1, at - 1) .. string.char((byte + 1) % 256) .. PAGE_GZ:sub(at + 1)
        T.eq(Gzip.inflate(bad, 1e6), nil, "rovinata a " .. at)
    end
    local calls = 0
    local c = Http.new({ sleep = function() end, transport = function()
        calls = calls + 1
        return { status = 200, headers = { ["content-encoding"] = "gzip" }, body = PAGE_GZ }
    end })
    local body, err = c:get_text("https://a.example/", { allowed_hosts = { "a.example" }, max_bytes = 1000 })
    T.eq(body, nil)
    T.eq(err.kind, "too_large")
    T.eq(calls, 1, "non si richiede")
end)
