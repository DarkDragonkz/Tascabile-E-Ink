-- Micro framework di test: nessuna dipendenza, gira con LuaJIT 2.1 / Lua 5.1.

local T = { results = { passed = 0, failed = 0, failures = {} }, current_file = "?" }

local function fmt(v)
    if type(v) == "string" then return string.format("%q", v) end
    if type(v) == "table" then
        local ok, s = pcall(function() return require("tascabile/util/serialize").encode(v) end)
        if ok then return (s:gsub("^return ", ""):gsub("\n$", "")) end
    end
    return tostring(v)
end

function T.test(name, fn)
    local ok, err = xpcall(fn, debug.traceback)
    if ok then
        T.results.passed = T.results.passed + 1
        io.write("  ok   ", name, "\n")
    else
        T.results.failed = T.results.failed + 1
        T.results.failures[#T.results.failures + 1] = T.current_file .. " :: " .. name .. "\n" .. tostring(err)
        io.write("  FAIL ", name, "\n")
    end
end

function T.eq(actual, expected, msg)
    if actual ~= expected then
        error((msg and (msg .. ": ") or "") .. "atteso " .. fmt(expected) .. ", ottenuto " .. fmt(actual), 2)
    end
end

function T.ok(value, msg)
    if not value then error(msg or "condizione falsa", 2) end
    return value
end

function T.near(actual, expected, eps, msg)
    if type(actual) ~= "number" or math.abs(actual - expected) > (eps or 1e-9) then
        error((msg and (msg .. ": ") or "") .. "atteso ~" .. tostring(expected) .. ", ottenuto " .. tostring(actual), 2)
    end
end

function T.same(actual, expected, msg)
    local a, b = fmt(actual), fmt(expected)
    if a ~= b then error((msg and (msg .. ": ") or "") .. "\natteso:   " .. b .. "\nottenuto: " .. a, 2) end
end

function T.contains(haystack, needle, msg)
    if type(haystack) ~= "string" or not haystack:find(needle, 1, true) then
        error((msg and (msg .. ": ") or "") .. fmt(needle) .. " non trovato in " .. fmt(haystack and haystack:sub(1, 200)), 2)
    end
end

function T.fixture(path)
    local f = assert(io.open(T.root .. "/fixtures/" .. path, "rb"), "fixture mancante: " .. path)
    local data = f:read("*a")
    f:close()
    return data
end

--- Cartella temporanea pulita per un test.
function T.tmpdir(name)
    local fs = require("tascabile/util/fs")
    local dir = T.tmp .. "/" .. name .. "-" .. tostring(os.time()) .. "-" .. tostring(math.random(1e6))
    fs.mkdirp(dir)
    return dir
end

--- Trasporto finto: risponde dalle fixture o da funzioni, registra le richieste.
function T.fake_transport(routes)
    local log = {}
    local function transport(req)
        log[#log + 1] = req
        local route = routes[req.url]
        if type(route) == "function" then route = route(req) end
        if not route then return { status = 404, headers = {}, body = "not found" } end
        if type(route) == "string" then route = { status = 200, body = route } end
        if route.error then return { error = route.error } end
        local body = route.body or (route.fixture and T.fixture(route.fixture)) or ""
        if req.max_bytes and #body > req.max_bytes then return { error = "too_large" } end
        if req.sink_path then
            local f = assert(io.open(req.sink_path, "wb"))
            f:write(body)
            f:close()
            body = nil
        end
        return { status = route.status or 200, headers = route.headers or {}, body = body, unbounded = route.unbounded }
    end
    return transport, log
end

T.JPEG = "\255\216\255\224\0\16JFIF\0\1\1\0\0\1\0\1\0\0" .. string.rep("x", 64) .. "\255\217"
T.PNG = "\137PNG\r\n\26\n" .. string.rep("p", 64)

return T
