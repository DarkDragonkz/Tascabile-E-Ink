--[[--
Client HTTP di Tascabile.

Responsabilità:
- validazione di ogni URL e di ogni redirect (solo https, host consentiti);
- limiti di dimensione delle risposte (HTML e immagini);
- intervallo minimo tra richieste allo stesso host;
- retry controllati per errori di rete, 429 e 5xx;
- classificazione degli errori (rete, HTTP, verifica anti-bot, file troppo grande).

Il trasporto vero e proprio è iniettato: sul dispositivo
`tascabile/network/transport_koreader` (LuaSocket + LuaSec di KOReader, con
verifica TLS del certificato e dell'hostname attiva per impostazione
predefinita), nei test una funzione che legge le fixture.
]]

local fs = require("tascabile/util/fs")
local Gzip = require("tascabile/network/gzip")
local url = require("tascabile/util/url")
local Http = {}
Http.__index = Http

Http.DEFAULT_UA = "Mozilla/5.0 (X11; Linux armv7l) AppleWebKit/537.36 (KHTML, like Gecko) Tascabile-E-Ink"
Http.HTML_LIMIT = 6 * 1024 * 1024
Http.IMAGE_LIMIT = 30 * 1024 * 1024

local MESSAGES = {
    network = "Connessione non riuscita. Controlla il Wi-Fi e riprova.",
    offline = "Nessuna connessione a Internet. Controlla il Wi-Fi e riprova.",
    timeout = "La fonte non ha risposto in tempo.",
    cloudflare = "La fonte richiede una verifica anti-bot (Cloudflare) che KOReader non può completare da solo. "
        .. "Si può usare con un tuo Network Gateway che abbia questa fonte (impostazioni di Tascabile › Network Gateway).",
    too_large = "Il file supera il limite di dimensione consentito.",
    blocked_url = "Indirizzo non consentito.",
    redirects = "Troppi reindirizzamenti.",
    not_found = "Contenuto non trovato sulla fonte (404).",
    rate_limited = "La fonte ha chiesto di rallentare (429). Riprova tra qualche minuto.",
    server = "La fonte ha un problema temporaneo.",
    local_io = "Impossibile aggiornare la cache delle richieste. Controlla lo spazio disponibile.",
    http = "Risposta inattesa dalla fonte.",
    tls = "Il certificato HTTPS del sito non è valido: connessione interrotta.",
    tls_ca_missing = "KOReader non ha i certificati per verificare le connessioni HTTPS (data/ca-bundle.crt): "
        .. "nessuna richiesta inviata. Reinstalla KOReader o ripristina quel file.",
    private_dns = "L'indirizzo del sito punta alla rete locale: richiesta bloccata.",
}

local function make_error(kind, extra)
    local err = { kind = kind, message = MESSAGES[kind] or MESSAGES.http }
    for k, v in pairs(extra or {}) do err[k] = v end
    if err.status and kind ~= "cloudflare" then
        err.message = err.message .. " (HTTP " .. tostring(err.status) .. ")"
    end
    return err
end
Http.error = make_error

--- Problema di certificato in un errore di rete: "ca_missing" (nessun bundle per
-- verificare), "invalid" (certificato o nome host rifiutati da LuaSec) oppure nil.
function Http.tls_problem(err)
    local detail = type(err) == "table" and type(err.detail) == "string" and err.detail or ""
    if detail == "tls_ca_missing" then return "ca_missing" end
    if detail:find("certificate", 1, true) or detail:find("hostname does not match", 1, true) then return "invalid" end
    return nil
end
Http.make_error = make_error

local function tls_error(target, detail)
    local err = make_error("tls", { url = target, detail = detail })
    if Http.tls_problem(err) == "ca_missing" then err.message = MESSAGES.tls_ca_missing end
    return err
end

--- Vero se la risposta è una pagina di verifica Cloudflare.
function Http.is_challenge(resp)
    if not resp or not resp.status then return false end
    local h = resp.headers or {}
    if (h["cf-mitigated"] or ""):lower() == "challenge" then return true end
    if resp.status == 403 or resp.status == 503 or resp.status == 429 then
        local body = resp.body or ""
        if body:find("cf-chl", 1, true) or body:find("challenge-platform", 1, true)
            or body:find("<title>Just a moment", 1, true) then
            return true
        end
    end
    return false
end

--- @param opts table { transport, user_agent, clock, sleep, retries, min_interval, rate_limit_dir, resolve }
-- `resolve(host)`: indirizzi IPv4 del nome (lista) oppure nil; se c'è, `request`
-- rifiuta i nomi che puntano alla rete locale (vedi `Http:_check_dns`).
function Http.new(opts)
    opts = opts or {}
    local has_socket, socket = pcall(require, "socket")
    return setmetatable({
        transport = assert(opts.transport, "http: transport mancante"),
        user_agent = opts.user_agent or Http.DEFAULT_UA,
        clock = opts.clock or (has_socket and socket.gettime) or os.time,
        sleep = opts.sleep or (has_socket and socket.sleep) or function(seconds)
            require("socket").sleep(seconds)
        end,
        retries = opts.retries or 2,
        min_interval = opts.min_interval or {},
        rate_limit_dir = fs.lfs and fs.lfs.lock and opts.rate_limit_dir,
        last_request = {},
        resolve = opts.resolve,
        resolved = {},
        log = opts.log,
    }, Http)
end

-- The file lock survives concurrent forks and is released on close or process exit.
-- Keep the timestamp in a separate file so an interrupted write leaves the previous one intact.
local function reserve_turn(self, path, interval)
    local lock, err = io.open(path .. ".lock", "ab")
    if not lock then return nil, err end
    local locked
    for _ = 1, 100 do
        locked, err = fs.lfs.lock(lock, "w")
        if locked then break end
        self.sleep(0.02)
    end
    if not locked then
        lock:close()
        return nil, err
    end
    local last = tonumber((fs.read(path)))
    local now = self.clock()
    -- If the system clock went backwards, begin a new interval.
    local wait = last and last <= now and math.max(0, last + interval - now) or 0
    local saved = true
    if wait == 0 then saved, err = fs.write_atomic(path, string.format("%.6f", now), { sync = false }) end
    lock:close()
    if not saved then return nil, err end
    return wait
end

function Http:_wait_turn(host)
    local interval = self.min_interval[host]
    if not interval then return true end
    if self.rate_limit_dir then
        local path = self.rate_limit_dir .. "/request-" .. host
        while true do
            local wait, err = reserve_turn(self, path, interval)
            if not wait then return nil, make_error("local_io", { detail = err }) end
            if wait == 0 then return true end
            self.sleep(wait)
        end
    end
    local last = self.last_request[host]
    if last then
        local wait = last + interval - self.clock()
        if wait > 0 then self.sleep(wait) end
    end
    self.last_request[host] = self.clock()
    return true
end

--- Richiesta con redirect, retry e controlli.
-- @param target URL assoluto
-- @param opts { allowed_hosts, headers, method, sink_path, max_bytes, retries, accept_status = { [n] = true } }
-- @return risposta { status, headers, body, url } oppure nil, errore
function Http:request(target, opts)
    opts = opts or {}
    local allowed = opts.allowed_hosts
    local current = target
    local max_bytes = opts.max_bytes or (opts.sink_path and Http.IMAGE_LIMIT or Http.HTML_LIMIT)
    for _ = 1, 6 do
        local ok, why = url.validate(current, allowed)
        if not ok then return nil, make_error("blocked_url", { url = current, detail = why }) end
        local dns_ok, dns_err = self:_check_dns(current)
        if not dns_ok then return nil, dns_err end
        local resp, err = self:_attempt(current, opts, max_bytes)
        if not resp then return nil, err end
        local status = resp.status
        if status >= 300 and status < 400 and resp.headers and resp.headers.location then
            current = url.join(current, resp.headers.location)
            if opts.sink_path then os.remove(opts.sink_path) end
        else
            resp.url = current
            return resp
        end
    end
    return nil, make_error("redirects", { url = target })
end

Http.DNS_TTL = 300

--- Nomi che risolvono verso la rete locale (`*.nip.io`, DNS dell'attaccante): rifiutati
-- prima della richiesta, per le fonti, le loro immagini e GitHub. Il Network Gateway
-- passa da `raw`, senza questo controllo: è l'indirizzo scelto dall'utente, anche in
-- rete locale. 100.64.0.0/10 (Tailscale) resta ammessa come negli URL. Un nome che
-- non si risolve passa: la richiesta fallirà da sola. Il trasporto risolve di nuovo
-- il nome: un DNS che cambia risposta tra le due letture (rebinding) non è coperto.
function Http:_check_dns(target)
    if not self.resolve then return true end
    local host = url.parse(target).host
    if host:match("^[%d.]+$") then return true end -- an address: already checked by url.validate
    local now = self.clock()
    local cached = self.resolved[host]
    if cached and cached.at <= now and now - cached.at < Http.DNS_TTL then
        if cached.ok then return true end
        return nil, make_error("private_dns", { url = target, detail = cached.ip })
    end
    local ok_call, ips = pcall(self.resolve, host)
    if not ok_call or type(ips) ~= "table" then return true end
    for _, ip in ipairs(ips) do
        if url.is_private_host(tostring(ip)) then
            self.resolved[host] = { at = now, ok = false, ip = tostring(ip) }
            return nil, make_error("private_dns", { url = target, detail = tostring(ip) })
        end
    end
    self.resolved[host] = { at = now, ok = true }
    return true
end

--- Risolutore di sistema (LuaSocket): tutti gli indirizzi IPv4 del nome, o nil.
function Http.system_resolve(host)
    local ok, socket = pcall(require, "socket")
    if not ok or type(socket) ~= "table" or not socket.dns then return nil end
    local ip, info = socket.dns.toip(host)
    if not ip then return nil end
    return type(info) == "table" and type(info.ip) == "table" and info.ip or { ip }
end

--- Da qui a `drop_connections` le richieste allo stesso host usano la stessa connessione
-- HTTPS. Per chi ne fa molte di seguito (le pagine di un capitolo) e solo nel processo
-- che scarica. `raw` (Network Gateway) ne resta fuori: una richiesta, una connessione.
function Http:keep_connections()
    self.connections = self.connections or {}
end

function Http:drop_connections()
    if not self.connections then return end
    require("tascabile/network/keepalive").close(self.connections)
    self.connections = nil
end

-- A3: the text of a compressed answer in place of the compressed one
local function unpack_body(resp, max_bytes)
    local headers = resp.headers or {}
    if resp.error or (headers["content-encoding"] or ""):lower() ~= "gzip" or not resp.body or resp.body == "" then
        return resp
    end
    local text, why = Gzip.inflate(resp.body, max_bytes)
    if not text then return { error = why == "too_large" and "too_large" or "risposta compressa non valida" } end
    resp.body, headers["content-encoding"] = text, nil
    return resp
end

function Http:_attempt(target, opts, max_bytes)
    local host = url.parse(target).host
    local headers = {
        ["User-Agent"] = self.user_agent,
        ["Accept-Encoding"] = "identity",
        ["Accept"] = opts.sink_path and "image/webp,image/png,image/jpeg,*/*;q=0.8"
            or "text/html,application/xhtml+xml,*/*;q=0.8",
    }
    -- images are already compressed, and go straight to their file
    if not opts.sink_path and Gzip.available() then headers["Accept-Encoding"] = "gzip" end
    for k, v in pairs(opts.headers or {}) do headers[k] = v end
    if opts.body then headers["Content-Length"] = tostring(#opts.body) end
    local retries = opts.retries or self.retries
    local last_err
    for attempt = 0, retries do
        if attempt > 0 then self.sleep(attempt * 1.5) end
        local ready, wait_err = self:_wait_turn(host)
        if not ready then return nil, wait_err end
        local resp = self.transport({
            url = target,
            method = opts.method or "GET",
            headers = headers,
            body = opts.body,
            sink_path = opts.sink_path,
            max_bytes = max_bytes,
            verified = opts.verified,
            connections = self.connections,
        })
        if not opts.sink_path then
            resp = unpack_body(resp, max_bytes)
            -- compressed badly, or cut: the next time as it is
            if resp.error then headers["Accept-Encoding"] = "identity" end
        end
        if self.log then self.log(target, resp and resp.status, resp and resp.error) end
        if resp.error == "too_large" then
            return nil, make_error("too_large", { url = target })
        elseif resp.error and Http.tls_problem({ detail = resp.error }) then
            -- a certificate does not get better by asking again
            return nil, tls_error(target, resp.error)
        elseif resp.error then
            last_err = make_error(resp.error == "timeout" and "timeout" or "network", { url = target, detail = resp.error })
        elseif Http.is_challenge(resp) then
            return nil, make_error("cloudflare", { url = target, status = resp.status })
        elseif resp.status == 429 then
            last_err = make_error("rate_limited", { url = target, status = 429 })
        elseif resp.status >= 500 then
            last_err = make_error("server", { url = target, status = resp.status })
        elseif resp.status == 404 and not (opts.accept_status and opts.accept_status[404]) then
            return nil, make_error("not_found", { url = target, status = 404 })
        elseif resp.status >= 400 and not (opts.accept_status and opts.accept_status[resp.status]) then
            return nil, make_error("http", { url = target, status = resp.status })
        else
            return resp
        end
    end
    if opts.sink_path then os.remove(opts.sink_path) end
    return nil, last_err
end

--- Testo di una pagina HTML (o nil, errore).
--- Una sola richiesta, senza nuovi tentativi né controllo delle verifiche anti-bot:
-- per il Network Gateway, che risponde con JSON anche sugli errori.
-- opts: { method, headers, body, port, block_timeout, total_timeout, max_bytes, sink_path }
-- Con `sink_path` il corpo (anche quello di un errore) va nel file, non in `body`.
-- Restituisce { status, headers, body } oppure nil, errore (mai con gli header inviati).
function Http:raw(target, opts)
    opts = opts or {}
    local ok, why = url.validate(target, opts.allowed_hosts, opts.port)
    if not ok then return nil, make_error("blocked_url", { url = target, detail = why }) end
    local headers = { ["User-Agent"] = self.user_agent, ["Accept-Encoding"] = "identity" }
    for k, v in pairs(opts.headers or {}) do headers[k] = v end
    if opts.body then headers["Content-Length"] = tostring(#opts.body) end
    local ready, wait_err = self:_wait_turn(url.parse(target).host)
    if not ready then return nil, wait_err end
    local resp = self.transport({
        url = target,
        method = opts.method or "GET",
        headers = headers,
        body = opts.body,
        sink_path = opts.sink_path,
        max_bytes = opts.max_bytes or Http.HTML_LIMIT,
        block_timeout = opts.block_timeout,
        total_timeout = opts.total_timeout,
        verified = opts.verified,
    })
    if self.log then self.log(target, resp and resp.status, resp and resp.error) end
    if resp.error and opts.sink_path then os.remove(opts.sink_path) end
    if resp.error == "too_large" then return nil, make_error("too_large", { url = target }) end
    if resp.error and Http.tls_problem({ detail = resp.error }) then
        return nil, tls_error(target, resp.error)
    end
    if resp.error then
        return nil, make_error(resp.error == "timeout" and "timeout" or "network", { url = target, detail = resp.error })
    end
    return resp
end

function Http:get_text(target, opts)
    local resp, err = self:request(target, opts)
    if not resp then return nil, err end
    return resp.body or "", resp
end

--- Scarica in un file, controllando che sia davvero un'immagine. Se il server non ha
-- dichiarato la lunghezza si guarda anche la fine: un'immagine interrotta si richiede. Se
-- torna uguale è il sito ad averla così, e si tiene com'è.
function Http:download_image(target, path, opts)
    opts = opts or {}
    opts.sink_path = path
    local before
    for _ = 1, 3 do
        local resp, err = self:request(target, opts)
        if not resp then return nil, err end
        local f = io.open(path, "rb")
        local head = f and f:read(16) or ""
        local size = f and f:seek("end") or 0
        if f then f:close() end
        local kind = Http.image_kind(head)
        if not kind then
            os.remove(path)
            return nil, make_error("http", { url = target, detail = "la risposta non è un'immagine" })
        end
        if not resp.unbounded or Http.image_whole(path, kind) then return kind, resp end
        if size == before then
            -- only the host: the address says which chapter is being read
            require("tascabile/util/log").info("immagine senza la sua fine, uguale due volte: si tiene",
                url.parse(target).host)
            return kind, resp
        end
        before = size
    end
    os.remove(path)
    local err = make_error("network", { url = target, detail = "immagine interrotta a metà" })
    err.message, err.cut = "Un'immagine arriva incompleta dal sito. Riprova più tardi.", true
    return nil, err
end

--- L'immagine arriva fino in fondo? Dal segno di fine del formato, senza decodificarla.
function Http.image_whole(path, kind)
    local f = io.open(path, "rb")
    if not f then return false end
    local size = f:seek("end")
    f:seek("set", 0)
    local head = f:read(12) or ""
    f:seek("set", math.max(0, size - 4096))
    local tail = f:read(4096) or ""
    f:close()
    if kind == "webp" then
        local a, b, c, d = head:byte(5, 8)
        return d ~= nil and size >= 8 + a + b * 256 + c * 65536 + d * 16777216
    elseif kind == "png" then
        return tail:find("IEND", 1, true) ~= nil
    elseif kind == "gif" then
        return tail:match(";%z*$") ~= nil
    end
    return tail:find("\255\217", 1, true) ~= nil
end

--- Tipo di immagine dai primi byte (jpg, png, webp, gif) oppure nil.
function Http.image_kind(head)
    if not head or #head < 4 then return nil end
    if head:sub(1, 3) == "\255\216\255" then return "jpg" end
    if head:sub(1, 8) == "\137PNG\r\n\26\n" then return "png" end
    if head:sub(1, 4) == "RIFF" and head:sub(9, 12) == "WEBP" then return "webp" end
    if head:sub(1, 4) == "GIF8" then return "gif" end
    return nil
end

return Http
