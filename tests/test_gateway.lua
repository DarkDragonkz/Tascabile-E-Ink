-- Network Gateway client. Address and token here are fake examples: the real ones
-- are typed by the user in the plugin settings and never appear in the repository.
local T = require("t")
local Gateway = require("tascabile/network/gateway")
local Http = require("tascabile/network/http")
local Registry = require("tascabile/sources/registry")
local json = require("tascabile/util/json")
local serialize = require("tascabile/util/serialize")
local url = require("tascabile/util/url")

local ORIGIN = "https://gateway.example.test:8445"
local TOKEN = string.rep("ab12", 16)
local FETCH = ORIGIN .. "/v1/sources/readcomicsonline/fetch"

T.test("json: decodifica di oggetti, array, escape, null e numeri", function()
    local v = assert(json.decode('{"a":[1,2.5,-3e2,true,false,null],"s":"x\\"y\\\\z\\n\\u00e8\\ud83d\\ude00","o":{}}'))
    T.eq(#v.a, 6)
    T.eq(v.a[2], 2.5)
    T.eq(v.a[3], -300)
    T.eq(v.a[4], true)
    T.eq(v.a[6], json.null)
    T.eq(v.s, 'x"y\\z\nè😀')
    T.eq(next(v.o), nil)
    T.eq(json.decode("  [ ]  ")[1], nil)
    for _, bad in ipairs({ "", "{", '{"a":}', "[1,]", '"\\x"', "nul", '{"a":1} x', '"a\nb"' }) do
        local r, err = json.decode(bad)
        T.eq(r, nil, bad)
        T.contains(err, "JSON non valido")
    end
    -- round trip, with explicit null
    local back = json.decode(json.encode({ method = "GET", body = json.null, headers = {} }))
    T.eq(back.method, "GET")
    T.eq(back.body, json.null)
end)

T.test("gateway: indirizzo solo https con host (e porta), token di 64 esadecimali", function()
    local p = assert(Gateway.parse_origin(ORIGIN .. "/"))
    T.eq(p.origin, ORIGIN)
    T.eq(p.port, 8445)
    T.eq(assert(Gateway.parse_origin("https://gateway.example.test")).origin, "https://gateway.example.test")
    for _, bad in ipairs({ "http://gateway.example.test:8445", "https://gateway.example.test:8445/v1",
        "https://user:pw@gateway.example.test", "https://127.0.0.1:8191", "https://192.168.1.2:8445", "gateway.example.test", "" }) do
        T.eq(Gateway.parse_origin(bad), nil, bad)
    end
    T.eq(Gateway.valid_token(TOKEN), true)
    T.eq(Gateway.valid_token(TOKEN:sub(2)), false)
    T.eq(Gateway.valid_token(string.rep("g", 64)), false)
    -- the extra port is allowed only when asked, never by default
    T.eq(url.validate(ORIGIN .. "/healthz"), false)
    T.eq(url.validate(ORIGIN .. "/healthz", nil, 8445), true)
end)

local function gateway_with(routes)
    local transport, log = T.fake_transport(routes)
    local http = Http.new({ transport = transport, sleep = function() end })
    return Gateway.new({ origin = ORIGIN, token = TOKEN, http = http }), log, http
end

local function envelope(body, status)
    return json.encode({ status = status or 200, url = "https://readcomicsonline.ru/comic-list?sort=views&page=1",
        headers = { ["content-type"] = "text/html; charset=utf-8" }, body = body })
end

T.test("gateway: Read Comics Online passa dal gateway (POST, Bearer, header filtrati), immagini no", function()
    local list_html = T.fixture("readcomicsonline/list-views-2026-10.html")
    local seen
    local gw, log = gateway_with({ [FETCH] = function(req)
        seen = req
        return { status = 200, body = envelope(list_html) }
    end })
    local rco = Registry.instance("readcomicsonline", gw.http, gw)
    T.eq(rco.gateway, gw)
    local page, err = rco:catalog("popular", 1, {})
    T.ok(page, err and err.message)
    T.ok(#page.items > 10, "titoli dal parser di sempre")
    T.eq(seen.method, "POST")
    T.eq(seen.headers.Authorization, "Bearer " .. TOKEN)
    T.eq(seen.headers["Content-Type"], "application/json")
    T.eq(seen.block_timeout, 60, "attesa lunga per il rinnovo dei cookie")
    local sent = json.decode(seen.body)
    T.eq(sent.method, "GET")
    T.eq(sent.url, "https://readcomicsonline.ru/comic-list?sort=views&page=1")
    T.eq(sent.headers.Referer, "https://readcomicsonline.ru/")
    T.eq(sent.headers["Accept-Language"], nil, "solo gli header inoltrati dal gateway")
    T.eq(sent.body, json.null)
    T.eq(#log, 1, "una sola richiesta")
    -- images stay direct: the source keeps no gateway path for them
    T.eq(rco:image_headers().Authorization, nil)
    -- MangaWorld never uses the gateway
    T.eq(Registry.instance("mangaworld", gw.http, gw).gateway, nil)
end)

T.test("gateway: errori chiari, nessun nuovo tentativo, token mai negli errori", function()
    local cases = {
        { status = 401, error = "UNAUTHORIZED", expect = "token" },
        { status = 404, error = "UNKNOWN_SOURCE", expect = "registro" },
        { status = 403, error = "HUMAN_VERIFICATION_REQUIRED", expect = "verifica" },
        { status = 503, error = "SOLVER_COOLDOWN", expect = "Riprova tra 60 s", headers = { ["retry-after"] = "60" } },
        { status = 429, error = "RATE_LIMITED", expect = "Troppe richieste" },
        { status = 502, error = "UPSTREAM_UNAVAILABLE", expect = "non riesce a raggiungere la fonte" },
        { status = 503, error = "MAINTENANCE", expect = "temporaneamente non disponibile (HTTP 503)" },
        { status = 500, error = "SOMETHING_ELSE", expect = "non ha risposto correttamente" },
    }
    for _, c in ipairs(cases) do
        local gw, log = gateway_with({ [FETCH] = { status = c.status, headers = c.headers, body = json.encode({ error = c.error }) } })
        local rco = Registry.instance("readcomicsonline", gw.http, gw)
        local page, err = rco:catalog("popular", 1, {})
        T.eq(page, nil, c.error)
        T.eq(err.kind, "gateway")
        T.eq(err.code, c.error)
        T.contains(err.message, c.expect)
        T.eq(#log, 1, c.error .. ": nessun nuovo tentativo")
        T.eq(serialize.encode(err):find(TOKEN, 1, true), nil, "token assente dall'errore")
    end
    -- unreachable gateway and non-JSON answers
    local gw = gateway_with({ [FETCH] = { error = "connection refused" } })
    local _, err = gw:fetch("readcomicsonline", "https://readcomicsonline.ru/")
    T.eq(err.code, "NETWORK")
    gw = gateway_with({ [FETCH] = { status = 200, body = "<html>proxy</html>" } })
    _, err = gw:fetch("readcomicsonline", "https://readcomicsonline.ru/")
    T.eq(err.code, "INVALID_RESPONSE")
    -- the site's own 404 reaches the source as "not found", like the direct path
    gw = gateway_with({ [FETCH] = { status = 200, body = envelope("missing", 404) } })
    local body
    body, err = gw:get_text("readcomicsonline", "https://readcomicsonline.ru/comic/x", {}, { "readcomicsonline.ru" })
    T.eq(body, nil)
    T.eq(err.kind, "not_found")
    -- a final URL outside the source hosts is refused
    gw = gateway_with({ [FETCH] = { status = 200, body = json.encode({ status = 200, url = "https://evil.example/", headers = {}, body = "x" }) } })
    body, err = gw:get_text("readcomicsonline", "https://readcomicsonline.ru/", {}, { "readcomicsonline.ru" })
    T.eq(err.kind, "blocked_url")
end)

T.test("gateway: healthz pubblico e status con il token", function()
    local health_req, status_req
    local gw = gateway_with({
        [ORIGIN .. "/healthz"] = function(req) health_req = req return { status = 200, body = '{"ok":true}' } end,
        [ORIGIN .. "/v1/status"] = function(req)
            status_req = req
            return { status = 200, body = '{"ok":true,"catalogEnabled":false,"sourceTransport":null,'
                .. '"sources":[{"id":"batcave","enabled":true,"solverConfigured":true}]}' }
        end,
    })
    T.eq(gw:health(), true)
    T.eq(health_req.headers.Authorization, nil, "healthz senza token")
    local st = assert(gw:status())
    T.eq(st.sources[1].id, "batcave")
    T.eq(st.sources[1].enabled, true)
    T.eq(status_req.headers.Authorization, "Bearer " .. TOKEN)
    T.ok(serialize.encode(st), "dati semplici, passano dal sottoprocesso")
end)

T.test("gateway: impostazioni e contesto (spento finché mancano indirizzo o token)", function()
    local Context = require("tascabile/core/context")
    local dir = T.tmpdir("gw-ctx")
    local transport = T.fake_transport({})
    local ctx = Context.new({ data_dir = dir .. "/data", download_dir = dir .. "/dl", transport = transport })
    T.eq(ctx.gateway, nil)
    T.eq(ctx:source("readcomicsonline").gateway, nil)
    local ok, err = ctx.settings:set("gateway_url", "http://gateway.example.test:8445")
    T.eq(ok, nil)
    T.contains(err, "https")
    T.eq(ctx.settings:set("gateway_token", "123"), nil)
    T.ok(ctx.settings:set("gateway_url", ORIGIN .. "/"))
    ctx:reload_gateway()
    T.eq(ctx.gateway, nil, "senza token resta spento")
    T.ok(ctx.settings:set("gateway_token", TOKEN:upper()))
    T.eq(ctx.settings:get("gateway_token"), TOKEN)
    ctx:reload_gateway()
    T.ok(ctx.gateway)
    T.eq(ctx:source("readcomicsonline").gateway, ctx.gateway)
    -- a source object handed out before the gateway changes follows it (screens keep it)
    local held = ctx:source("readcomicsonline")
    ctx.settings:clear_gateway()
    ctx:reload_gateway()
    T.eq(held.gateway, nil)
    T.eq(ctx:source("mangaworld").gateway, nil)
    T.ok(ctx.settings:set("gateway_url", ORIGIN))
    T.ok(ctx.settings:set("gateway_token", TOKEN))
    ctx:reload_gateway()
    T.eq(held.gateway, ctx.gateway, "stesso oggetto, ora con il gateway")
    T.eq(ctx:source("mangaworld").gateway, nil)
    local notice, limited = ctx:source("readcomicsonline"):notice_text()
    T.contains(notice, "Network Gateway")
    T.eq(limited, false)
    -- the text changes once, when /v1/status is first read; then it stays the same
    -- at every visit, also with the gateway rebuilt from the settings (a new start)
    T.ok(ctx:remember_gateway_status({ sources = { { id = "readcomicsonline", images = true } } }))
    local known = ctx:source("readcomicsonline"):notice_text()
    T.eq(known, "Pagine e immagini tramite il tuo Network Gateway.")
    ctx:reload_gateway()
    T.eq(ctx:source("readcomicsonline"):notice_text(), known, "stesso testo dopo un nuovo avvio")
    -- removing clears the daily backup too
    ctx.settings:save()
    local fs = require("tascabile/util/fs")
    fs.copy(ctx.settings.store.path, ctx.settings.store.path .. ".bak")
    T.ok(fs.read(ctx.settings.store.path .. ".bak"):find(TOKEN, 1, true), "backup con il token prima")
    local gw_before = ctx.gateway
    -- a damaged copy set aside at load time holds the token in clear too (T4)
    local corrupt = ctx.settings.store.path .. ".corrupt"
    T.ok(fs.write_atomic(corrupt, "return { gateway_token = '" .. TOKEN .. "', rotto"))
    local other = ctx.settings.store.path .. ".corrupt-estraneo"
    T.ok(fs.write_atomic(other, "x"))
    T.ok(ctx.settings:clear_gateway())
    T.eq(fs.is_file(corrupt), false, "copia danneggiata con il token rimossa")
    T.eq(fs.is_file(other), true)
    T.eq(fs.read(ctx.settings.store.path):find(TOKEN, 1, true), nil)
    T.eq(fs.read(ctx.settings.store.path .. ".bak"):find(TOKEN, 1, true), nil, "backup ripulito")
    ctx:reload_gateway()
    T.eq(ctx.gateway, nil)
    ctx.gateway = gw_before
    -- the gateway object never exposes the token as a field
    for k, v in pairs(ctx.gateway) do
        T.ok(not (type(v) == "string" and v:find(TOKEN, 1, true)), "campo " .. tostring(k))
    end
end)

T.test("gateway: importazione una tantum da gateway.txt (file sempre eliminato)", function()
    local Context = require("tascabile/core/context")
    local fs = require("tascabile/util/fs")
    local dir = T.tmpdir("gw-import")
    local ctx = Context.new({ data_dir = dir .. "/data", download_dir = dir .. "/dl", transport = T.fake_transport({}) })
    local file = ctx.data_dir .. "/gateway.txt"
    T.eq(ctx:import_gateway_file(), nil, "nessun file, nessun messaggio")
    -- Windows Notepad: BOM, CRLF, comments, spaces
    fs.write_atomic(file, "\239\187\191# Network Gateway\r\nindirizzo = " .. ORIGIN .. "/\r\ntoken = " .. TOKEN:upper() .. "\r\n")
    local msg = ctx:import_gateway_file()
    T.contains(msg, "importato")
    T.contains(msg, "Provalo in Impostazioni Tascabile › Network Gateway", "S-07: il nome della pagina, con la maiuscola")
    T.eq(msg:find(TOKEN, 1, true), nil, "token assente dal messaggio")
    T.eq(fs.is_file(file), false, "file eliminato")
    T.eq(ctx.settings:get("gateway_url"), ORIGIN)
    T.eq(ctx.settings:get("gateway_token"), TOKEN)
    T.ok(ctx.gateway)
    T.eq(ctx:source("readcomicsonline").gateway, ctx.gateway)
    -- wrong token: nothing kept, file removed anyway
    ctx.settings:clear_gateway()
    fs.write_atomic(file, "url: " .. ORIGIN .. "\ntoken: 1234\n")
    msg = ctx:import_gateway_file()
    T.contains(msg, "Token del Network Gateway non valido")
    T.eq(fs.is_file(file), false)
    T.eq(ctx.settings:get("gateway_url"), nil)
    -- http address refused
    fs.write_atomic(file, "indirizzo = http://gateway.example.test:8445\ntoken = " .. TOKEN .. "\n")
    T.contains(ctx:import_gateway_file(), "Indirizzo del Network Gateway non valido")
    T.eq(fs.is_file(file), false)
    -- empty template
    fs.write_atomic(file, "indirizzo =\ntoken =\n")
    T.contains(ctx:import_gateway_file(), "non conteneva")
end)

T.test("gateway: importazione invalida o non salvabile conserva la configurazione precedente", function()
    local Context = require("tascabile/core/context")
    local fs = require("tascabile/util/fs")
    local ctx = Context.new({ data_dir = T.tmpdir("gw-import-preserve"), transport = T.fake_transport({}) })
    T.ok(ctx.settings:set("gateway_url", ORIGIN))
    T.ok(ctx.settings:set("gateway_token", TOKEN))
    T.ok(ctx.settings:save())
    ctx:reload_gateway()
    local saved_settings = fs.read(ctx.settings.store.path)
    local file = ctx.data_dir .. "/gateway.txt"
    T.ok(fs.write_atomic(file, "url=https://new.example.test\ntoken=invalido\n"))
    T.contains(ctx:import_gateway_file(), "Token del Network Gateway non valido")
    T.eq(ctx.gateway.origin, ORIGIN)
    T.eq(ctx.settings:get("gateway_url"), ORIGIN)
    T.eq(fs.read(ctx.settings.store.path), saved_settings)
    T.eq(fs.is_file(file), false)

    T.ok(fs.write_atomic(file, "url=https://new.example.test\ntoken=" .. string.rep("cd", 32) .. "\n"))
    local original_write = fs.write_atomic
    fs.write_atomic = function(path, data)
        if path == ctx.settings.store.path then return nil, "spazio esaurito" end
        return original_write(path, data)
    end
    local ok, msg = pcall(ctx.import_gateway_file, ctx)
    fs.write_atomic = original_write
    T.ok(ok, msg)
    T.contains(msg, "Impossibile salvare")
    T.eq(ctx.gateway.origin, ORIGIN)
    T.eq(ctx.settings:get("gateway_url"), ORIGIN)
    T.eq(ctx.settings:get("gateway_token"), TOKEN)
    T.eq(fs.read(ctx.settings.store.path), saved_settings)
    T.eq(fs.is_file(file), false)

    T.ok(fs.write_atomic(file, "url=https://new.example.test\ntoken=" .. string.rep("cd", 32) .. "\n"))
    local original_remove = fs.remove
    fs.remove = function(path)
        if path == file then return nil, "permesso negato" end
        return original_remove(path)
    end
    ok, msg = pcall(ctx.import_gateway_file, ctx)
    fs.remove = original_remove
    T.ok(ok, msg)
    T.contains(msg, "Impossibile eliminare gateway.txt")
    T.eq(ctx.settings:get("gateway_url"), ORIGIN)
    T.eq(fs.read(ctx.settings.store.path), saved_settings)
    T.eq(fs.is_file(file), true)
    T.ok(fs.remove(file))
end)

T.test("gateway: una pulizia fallita del backup lascia le impostazioni disponibili per riprovare", function()
    local Settings = require("tascabile/storage/settings")
    local fs = require("tascabile/util/fs")
    local path = T.tmpdir("gateway-clear-backup") .. "/settings.lua"
    local settings = Settings.open(path)
    T.ok(settings:set("gateway_url", ORIGIN))
    T.ok(settings:set("gateway_token", TOKEN))
    T.ok(settings:save())
    T.ok(fs.copy(path, path .. ".bak"))
    local original = fs.write_atomic
    fs.write_atomic = function(target, data)
        if target == path .. ".bak" then return nil, "spazio esaurito" end
        return original(target, data)
    end
    local ok, cleared, message = pcall(settings.clear_gateway, settings)
    fs.write_atomic = original
    T.ok(ok, cleared)
    T.eq(cleared, nil)
    T.contains(message, "Impossibile ripulire il backup")
    T.eq(settings:get("gateway_token"), TOKEN)
    T.eq(Settings.open(path):get("gateway_token"), TOKEN)
    T.ok(settings:clear_gateway())
    T.eq(Settings.open(path):get("gateway_token"), nil)
    T.eq(fs.read(path .. ".bak"):find(TOKEN, 1, true), nil)
end)

T.test("gateway: un indirizzo già salvato ma invalido lascia spento il client", function()
    local Context = require("tascabile/core/context")
    local fs = require("tascabile/util/fs")
    local dir = T.tmpdir("gateway-invalid-on-start")
    T.ok(fs.write_atomic(dir .. "/settings.lua", serialize.encode({
        _schema = 1, gateway_url = "indirizzo non valido", gateway_token = TOKEN,
    })))
    local ctx = Context.new({ data_dir = dir, transport = T.fake_transport({}) })
    T.eq(ctx.gateway, nil)
    T.ok(ctx:source("mangaworld"))
end)

T.test("gateway: protocollo facoltativo, stato di un'altra configurazione ignorato", function()
    local body = '{"ok":true,"protocol":%s,"sources":[{"id":"batcave","enabled":true,"images":true}]}'
    for value, expected in pairs({ ["2"] = 2, ['"x"'] = false, ["1.5"] = false, ["0"] = false }) do
        local gw = gateway_with({
            [ORIGIN .. "/v1/status"] = function() return { status = 200, body = body:format(value) } end,
        })
        T.eq(assert(gw:status()).protocol, expected or nil, value)
    end
    local Context = require("tascabile/core/context")
    local dir = T.tmpdir("gw-stale")
    local ctx = Context.new({ data_dir = dir .. "/data", download_dir = dir .. "/dl", transport = T.fake_transport({}) })
    T.ok(ctx.settings:save_gateway(ORIGIN, TOKEN))
    ctx:reload_gateway()
    local old = ctx.gateway
    ctx:reload_gateway()
    T.ok(old ~= ctx.gateway, "nuova configurazione, nuovo oggetto")
    local status = { sources = { { id = "batcave", enabled = true, images = true } } }
    T.eq(ctx:remember_gateway_status(status, 100, old), false, "risposta della configurazione di prima")
    T.eq(ctx.gateway:images_for("batcave"), nil)
    T.eq(ctx:remember_gateway_status(status, 100, ctx.gateway), true)
    T.eq(ctx.gateway:images_for("batcave"), true)

end)

T.test("gateway: certificato non valido o assente, messaggio chiaro e nessun token (SEC-T1)", function()
    for detail, code in pairs({ ["certificate verify failed"] = "TLS_INVALID", tls_ca_missing = "TLS_CA_MISSING" }) do
        local gw = gateway_with({
            [ORIGIN .. "/v1/status"] = function() return { error = detail } end,
        })
        local st, err = gw:status()
        T.eq(st, nil)
        T.eq(err.code, code, detail)
        T.contains(err.message, "token")
        T.eq(serialize.encode(err):find(TOKEN, 1, true), nil)
    end
end)

T.test("gateway: «Rimuovi indirizzo e token» toglie anche una copia danneggiata con un token più vecchio", function()
    local Context = require("tascabile/core/context")
    local fs = require("tascabile/util/fs")
    local dir = T.tmpdir("gw-corrupt-old")
    local ctx = Context.new({ data_dir = dir .. "/data", download_dir = dir .. "/dl", transport = T.fake_transport({}) })
    T.ok(ctx.settings:save_gateway(ORIGIN, TOKEN))
    local corrupt = ctx.settings.store.path .. ".corrupt"
    T.ok(fs.write_atomic(corrupt, "return { gateway_token = '" .. string.rep("cd34", 16) .. "', rotto"))
    T.ok(ctx.settings:clear_gateway())
    T.eq(fs.is_file(corrupt), false)
    -- a damaged copy without any token stays, for diagnosis
    T.ok(fs.write_atomic(corrupt, "return { theme = 'mela', rotto"))
    T.ok(ctx.settings:save_gateway(ORIGIN, TOKEN))
    T.ok(ctx.settings:clear_gateway())
    T.eq(fs.is_file(corrupt), true)
end)
