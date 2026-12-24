--[[--
Connessioni HTTPS tenute aperte tra una richiesta e l'altra.

Un capitolo sono decine di immagini dallo stesso host: aprire una connessione per
ognuna costa ogni volta nome, TCP e TLS. Qui la connessione resta aperta e serve per
la richiesta dopo.

- Le connessioni stanno nella tabella passata da chi scarica (`tascabile/network/http`,
  `keep_connections`), una per host e porta, e solo nel processo che le ha aperte.
- Una connessione torna nella tabella solo dopo una risposta letta fino in fondo e di
  lunghezza nota; a ogni dubbio si chiude, perché un resto non letto finirebbe
  nell'immagine dopo.
- Certificato e nome host si controllano all'apertura, come sempre: è `ssl.https` ad
  aprire la connessione.
- Se il server ha chiuso la connessione rimasta ferma, la richiesta riparte una volta
  sola da una connessione nuova. Solo GET senza corpo.
]]

local Keepalive = {}

-- hosts kept open at the same time: a source has one or two (pages and images)
Keepalive.MAX = 4
-- seconds: a connection unused for longer is not trusted. After the Kindle has slept the
-- server has forgotten it, and the next page would wait for the whole timeout
Keepalive.IDLE = 10
Keepalive.clock = os.time
local last_used = setmetatable({}, { __mode = "k" })

local function shut(conn)
    if not conn then return end
    -- a connection that failed before TLS has no methods of its own (LuaSec 1.3.2)
    if type(conn.close) == "function" then pcall(conn.close, conn)
    elseif conn.sock then pcall(conn.sock.close, conn.sock) end
end

--- Chiude tutte le connessioni della tabella.
function Keepalive.close(pool)
    for key, conn in pairs(pool) do
        shut(conn)
        pool[key] = nil
    end
end

--- La build di KOReader permette il riuso? Con un proxy si resta al modo normale.
function Keepalive.available(http, https)
    return type(https.tcp) == "function" and not http.PROXY
end

-- nothing to read on an idle connection: readable means closed by the server, or a leftover
local function idle(conn)
    if math.abs(Keepalive.clock() - (last_used[conn] or 0)) > Keepalive.IDLE then return false end
    local ok, readable = pcall(function()
        return require("socket").select({ conn }, nil, 0)
    end)
    return ok and type(readable) == "table" and #readable == 0
end

-- What LuaSocket sees as its socket. `close` does nothing: Keepalive.request decides
-- after the answer whether the connection is kept or closed.
local Link = {}
Link.__index = Link

function Link:settimeout(...)
    if self.conn then return self.conn:settimeout(...) end
    return 1
end

function Link:connect(host, port)
    self.key = host .. ":" .. tostring(port)
    local kept = not self.fresh and self.pool[self.key]
    self.pool[self.key] = nil
    if kept and idle(kept) then
        self.conn, self.reused = kept, true
        return self.conn:settimeout(self.timeout)
    end
    shut(kept)
    self.conn = self.open()
    self.conn:settimeout(self.timeout)
    return self.conn:connect(host, port)
end

-- Request line and headers leave together: in two small packets the second one waits
-- for the server to confirm the first.
function Link:send(data)
    self.out = (self.out or "") .. data
    return #data
end

function Link:receive(...)
    if self.out then
        local data = self.out
        self.out = nil
        local sent, err = self.conn:send(data)
        if not sent then return nil, err end
    end
    local data, err, partial = self.conn:receive(...)
    if data or (partial and partial ~= "") then self.answered = true end
    return data, err, partial
end

function Link:getfd() return self.conn:getfd() end
function Link:dirty() return self.conn:dirty() end
function Link:close() return 1 end

-- the whole answer was read and the server keeps the connection open
local function reusable(code, headers, status)
    if type(code) ~= "number" or code < 200 or code == 204 or code == 304 then return false end
    if type(headers) ~= "table" or not tostring(status):match("^HTTP/1%.1 ") then return false end
    if (headers.connection or ""):lower():find("close", 1, true) then return false end
    local coding, length = headers["transfer-encoding"], headers["content-length"]
    if coding then return coding:lower() == "chunked" and not length end
    return length ~= nil and length:match("^%d+$") ~= nil
end

local function is_timeout(err)
    err = tostring(err)
    return err:find("timeout", 1, true) or err:find("^want") ~= nil
end

--- Come `ssl.https.request`, con la connessione presa da `pool` e rimessa lì.
-- @param req { url, headers, sink, verify, cafile, redirect }
-- @param timeout secondi di attesa per blocco
function Keepalive.request(http, https, pool, req, timeout)
    local headers = {}
    for name, value in pairs(req.headers or {}) do headers[name] = value end
    headers["Connection"] = "keep-alive, TE"
    local function open()
        return https.tcp({ verify = req.verify, cafile = req.cafile })()
    end
    local function attempt(fresh)
        local link = setmetatable({ pool = pool, open = open, timeout = timeout, fresh = fresh }, Link)
        local ok, r, code, h, status = pcall(http.request, {
            url = req.url, method = "GET", headers = headers, sink = req.sink,
            redirect = false, create = function() return link end,
        })
        local kept = 0
        for _ in pairs(pool) do kept = kept + 1 end
        if ok and r and kept < Keepalive.MAX and reusable(code, h, status) then
            pool[link.key] = link.conn
            last_used[link.conn] = Keepalive.clock()
        else
            shut(link.conn)
        end
        if not ok then error(r, 0) end
        -- no status line on a reused connection: late bytes of the previous image (a server that
        -- declared it shorter than it was), taken by LuaSocket for an HTTP/0.9 answer
        if r and not h and link.reused then r, code = nil, "risposta fuori posto" end
        return link, r, code, h
    end
    local link, r, code, h = attempt(false)
    local _
    if not r and link.reused and not link.answered and not is_timeout(code) then
        _, r, code, h = attempt(true)
    end
    return r, code, h
end

return Keepalive
