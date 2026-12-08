--[[--
Client del **Tascabile Network Gateway** (servizio personale dell'utente).

Contratto (docs/NETWORK_GATEWAY.md del progetto Tascabile, PR #28):
- `GET /healthz` pubblico → `{"ok":true}`;
- `GET /v1/status` con `Authorization: Bearer <token>` → fonti del registro;
- `POST /v1/sources/{id}/fetch` con `{"method","url","headers","body"}` →
  `{"status","url","headers","body"}`: solo testo (HTML), fino a 4 MiB;
- `POST /v1/sources/{id}/image` con `{"url"}` → i byte dell'immagine (fino a
  12 MiB), oppure `{"error"}` in JSON. Per le fonti con `images: true` in
  `/v1/status` (stato ricordato nelle impostazioni, `gateway_images`) e per gli
  indirizzi del registro del server; senza stato noto vale `gateway_images` della fonte.
- Accesso ad AniList con codice QR (proposta del 08/12/2026, da aggiungere al
  server: docs/GATEWAY.md): `POST /v1/anilist/login` → `{"code","url","expiresIn"}`;
  il telefono apre `url`, accede ad AniList e approva; `GET /v1/anilist/login/{code}`
  → `{"status":"pending"|"done"|"expired","accessToken"}` (il token una volta sola).
  Un gateway senza queste strade risponde 404: si usa `anilist.txt`.

Regole (decise dall'utente il 30/11/2026):
- facoltativo: senza indirizzo e token salvati nelle impostazioni non si contatta
  nessun gateway; indirizzo e token non stanno mai nel codice;
- il token non compare mai in log, messaggi d'errore o oggetti restituiti;
- HTTPS obbligatorio; la porta dell'indirizzo è ammessa solo per quell'host;
- attesa fino a 60 s (un rinnovo dei cookie può durare a lungo), **nessun nuovo
  tentativo**: su qualsiasi errore la fonte mostra un errore chiaro.
]]

local Http = require("tascabile/network/http")
local json = require("tascabile/util/json")
local url = require("tascabile/util/url")

local Gateway = {}
Gateway.__index = Gateway

Gateway.BLOCK_TIMEOUT = 60
-- the image route state read from /v1/status is checked again before a chapter
-- when older than this
Gateway.IMAGES_MAX_AGE = 6 * 3600
Gateway.TOTAL_TIMEOUT = 80
-- seconds the clock may step back (network time sync) before a saved state counts as stale
Gateway.CLOCK_SLACK = 60
Gateway.MAX_BODY = 4 * 1024 * 1024 + 64 * 1024 -- 4 MiB of page + JSON envelope
-- headers the gateway forwards; the others would be dropped anyway
local FORWARDED = { ["Accept"] = true, ["Content-Type"] = true, ["X-Requested-With"] = true, ["Referer"] = true }

local MESSAGES = {
    UNAUTHORIZED = "Il Network Gateway ha rifiutato il token: controllalo in impostazioni di Tascabile › Network Gateway.",
    HUMAN_VERIFICATION_REQUIRED = "Il Network Gateway non è riuscito a superare la verifica della fonte. Riprova più tardi.",
    ACCESS_DENIED = "Il Network Gateway ha rifiutato l'indirizzo della fonte.",
    UNKNOWN_SOURCE = "Questa fonte non è nel registro del tuo Network Gateway (va aggiunta sul server).",
    NOT_FOUND = "Il Network Gateway non conosce questa richiesta.",
    INVALID_REQUEST = "Il Network Gateway non accetta questa richiesta (indirizzo o percorso fuori dal suo registro).",
    RATE_LIMITED = "Troppe richieste al Network Gateway: riprova tra un minuto.",
    UPSTREAM_TOO_LARGE = "La pagina della fonte è troppo grande per il Network Gateway.",
    UPSTREAM_TIMEOUT = "La fonte non ha risposto in tempo al Network Gateway.",
    UPSTREAM_RATE_LIMITED = "La fonte ha chiesto al Network Gateway di rallentare.",
    SOLVER_UNAVAILABLE = "Il servizio di verifica del Network Gateway non è disponibile.",
    SOLVER_COOLDOWN = "Il Network Gateway è in pausa dopo un rinnovo non riuscito.",
    BUSY = "Il Network Gateway è occupato.",
    UPSTREAM_UNAVAILABLE = "Il Network Gateway non riesce a raggiungere la fonte in questo momento: riprova tra qualche minuto.",
}

-- 502/503/504 without a known code: the server (or what is in front of it) is down for now
local TEMPORARY = { [502] = true, [503] = true, [504] = true }

local function gw_error(code, extra)
    local message = MESSAGES[code]
    if not message and extra and TEMPORARY[extra.status] then
        message = string.format("Il Network Gateway è temporaneamente non disponibile (HTTP %d): riprova tra qualche minuto.", extra.status)
    end
    local err = { kind = "gateway", code = code, message = message or "Il Network Gateway non ha risposto correttamente." }
    for k, v in pairs(extra or {}) do err[k] = v end
    if err.retry_after then err.message = err.message .. string.format(" Riprova tra %d s.", err.retry_after) end
    return err
end

--- Errore di una risposta non 200: il codice JSON `{"error"}` del gateway.
local function status_error(resp, data)
    local code = type(data) == "table" and type(data.error) == "string" and data.error or ("HTTP_" .. tostring(resp.status))
    local retry = resp.headers and tonumber(resp.headers["retry-after"] or resp.headers["Retry-After"])
    return gw_error(code, { status = resp.status, retry_after = retry })
end

--- Controlla l'indirizzo inserito dall'utente: solo `https://host[:porta]`, senza
-- percorso, credenziali o IP letterali. Restituisce { origin, host, port } o nil, motivo.
function Gateway.parse_origin(text)
    if type(text) ~= "string" then return nil, "Indirizzo mancante" end
    text = text:gsub("^%s+", ""):gsub("%s+$", ""):gsub("/+$", "")
    local p = url.parse(text)
    if not p then return nil, "Indirizzo non valido" end
    if p.scheme ~= "https" then return nil, "Serve un indirizzo https://" end
    if p.userinfo then return nil, "L'indirizzo non deve contenere credenziali" end
    if p.path ~= "/" or (p.query and p.query ~= "") then return nil, "Solo l'indirizzo del server, senza percorso" end
    if p.port and (p.port < 1 or p.port > 65535) then return nil, "Porta non valida" end
    local ok, why = url.validate(text .. "/healthz", nil, p.port)
    if not ok then return nil, why end
    local origin = "https://" .. p.host .. (p.port and p.port ~= 443 and (":" .. p.port) or "")
    return { origin = origin, host = p.host, port = p.port }
end

function Gateway.valid_token(token)
    return type(token) == "string" and #token == 64 and token:match("^%x+$") ~= nil
end

--- Client dalle impostazioni, oppure nil se il gateway non è configurato.
function Gateway.from_settings(settings, http)
    local origin = settings:get("gateway_url")
    local token = settings:get("gateway_token")
    if not Gateway.valid_token(token) or not Gateway.parse_origin(origin) then return nil end
    local gw = Gateway.new({ origin = origin, token = token, http = http })
    -- image route per source, as /v1/status said at the last check
    local saved = settings:get("gateway_images")
    if type(saved) == "table" and saved.origin == gw.origin then
        gw:set_images(saved.sources, saved.checked)
    end
    return gw
end

--- Ricorda quali fonti hanno la rotta immagini (`sources`: elenco di /v1/status
-- oppure tabella id → booleano) e quando è stato controllato.
function Gateway:set_images(sources, checked)
    local map = {}
    for k, v in pairs(type(sources) == "table" and sources or {}) do
        if type(k) == "string" and type(v) == "boolean" then
            map[k] = v
        elseif type(v) == "table" and type(v.id) == "string" then
            map[v.id] = v.enabled ~= false and v.images == true
        end
    end
    self.images = map
    self.images_checked = tonumber(checked)
    return map
end

--- true / false se /v1/status ha detto se la fonte `id` ha la rotta immagini,
-- nil se non lo si sa (mai controllato o fonte assente dal registro).
function Gateway:images_for(id)
    if type(self.images) ~= "table" then return nil end
    return self.images[id]
end

--- Lo stato delle immagini è da rileggere (mai letto o più vecchio di IMAGES_MAX_AGE)?
function Gateway:images_stale(now)
    local checked = self.images_checked
    if not checked then return true end
    now = now or os.time()
    -- a clock set back (more than a network time sync's small step) also means "read again"
    return now < checked - Gateway.CLOCK_SLACK or now - checked > Gateway.IMAGES_MAX_AGE
end

--- Rilegge /v1/status e aggiorna lo stato delle immagini. Restituisce lo stato
-- (come `status()`) oppure nil, errore; in caso di errore lo stato di prima resta.
function Gateway:refresh_images(now)
    local status, err = self:status()
    if not status then return nil, err end
    self:set_images(status.sources, now or os.time())
    return status
end

function Gateway.new(opts)
    local parsed = assert(Gateway.parse_origin(opts.origin), "gateway: indirizzo non valido")
    -- the token lives in a closure, not in a field: tables can end up serialised or logged
    local token = opts.token
    local self = setmetatable({
        origin = parsed.origin, host = parsed.host, port = parsed.port,
        http = opts.http,
    }, Gateway)
    self.auth = function() return "Bearer " .. token end
    return self
end

function Gateway:_call(method, path, body, authorized)
    local headers = { ["Accept"] = "application/json" }
    if authorized then headers["Authorization"] = self.auth() end
    if body then headers["Content-Type"] = "application/json" end
    local resp, err = self.http:raw(self.origin .. path, {
        method = method, headers = headers, body = body,
        allowed_hosts = { self.host }, port = self.port, verified = true,
        block_timeout = Gateway.BLOCK_TIMEOUT, total_timeout = Gateway.TOTAL_TIMEOUT,
        max_bytes = Gateway.MAX_BODY,
    })
    if not resp then
        -- network errors describe the gateway, never the request headers
        return nil, gw_error(Gateway.network_code(err))
    end
    local data = json.decode(resp.body or "")
    if resp.status ~= 200 then return nil, status_error(resp, data) end
    if type(data) ~= "table" then return nil, gw_error("INVALID_RESPONSE") end
    return data
end

--- Codice di un errore di rete verso il gateway (mai il dettaglio della richiesta).
function Gateway.network_code(err)
    local tls = Http.tls_problem(err)
    if tls == "ca_missing" then return "TLS_CA_MISSING" end
    if tls == "invalid" then return "TLS_INVALID" end
    return type(err) == "table" and err.kind == "timeout" and "TIMEOUT" or "NETWORK"
end

MESSAGES.TLS_CA_MISSING = "Certificati di sistema non trovati: Tascabile non può verificare il Network Gateway e non gli invia il token."
MESSAGES.TLS_INVALID = "Il certificato del Network Gateway non è valido per questo indirizzo: il token non è stato inviato."
MESSAGES.TIMEOUT = "Il Network Gateway non ha risposto entro 60 secondi."
MESSAGES.NETWORK = "Network Gateway non raggiungibile: controlla la connessione e l'indirizzo."
MESSAGES.INVALID_RESPONSE = "Risposta non valida dal Network Gateway."

MESSAGES.ANILIST_NOT_SUPPORTED = "Il tuo Network Gateway non ha ancora l'accesso ad AniList: usa il file anilist.txt."
MESSAGES.ANILIST_EXPIRED = "Il codice è scaduto: chiedine uno nuovo."

--- POST /v1/anilist/login: un codice per collegare AniList dal telefono.
-- Restituisce { code, url, expires_in } oppure nil, errore (ANILIST_NOT_SUPPORTED
-- se il gateway non ha questa strada).
function Gateway:anilist_login()
    local data, err = self:_call("POST", "/v1/anilist/login", "{}", true)
    if not data then
        if type(err) == "table" and (err.status == 404 or err.code == "NOT_FOUND") then
            return nil, gw_error("ANILIST_NOT_SUPPORTED", { status = 404 })
        end
        return nil, err
    end
    local code = type(data.code) == "string" and data.code:match("^[%w%-]+$") and data.code or nil
    local link = type(data.url) == "string" and data.url:match("^https://") and data.url or nil
    if not code or not link then return nil, gw_error("INVALID_RESPONSE") end
    return { code = code, url = link, expires_in = tonumber(data.expiresIn) or 600 }
end

--- GET /v1/anilist/login/{code}: { status = "pending"|"done"|"expired", token }.
function Gateway:anilist_poll(code)
    local data, err = self:_call("GET", "/v1/anilist/login/" .. tostring(code), nil, true)
    if not data then
        if type(err) == "table" and err.status == 404 then return { status = "expired" } end
        return nil, err
    end
    local status = data.status
    if status ~= "pending" and status ~= "done" and status ~= "expired" then return nil, gw_error("INVALID_RESPONSE") end
    if status == "done" then
        local token = data.accessToken
        if type(token) ~= "string" or token == "" then return nil, gw_error("INVALID_RESPONSE") end
        return { status = "done", token = token }
    end
    return { status = status }
end

--- GET /healthz (pubblico).
function Gateway:health()
    local data, err = self:_call("GET", "/healthz", nil, false)
    if not data then return nil, err end
    return data.ok == true, data.ok ~= true and gw_error("INVALID_RESPONSE") or nil
end

--- GET /v1/status: { sources = { {id, enabled, solverConfigured}… } }.
function Gateway:status()
    local data, err = self:_call("GET", "/v1/status", nil, true)
    if not data then return nil, err end
    -- plain data only (results cross the subprocess boundary as serialised Lua)
    local sources = {}
    for _, src in ipairs(type(data.sources) == "table" and data.sources or {}) do
        if type(src) == "table" and type(src.id) == "string" then
            sources[#sources + 1] = { id = src.id, enabled = src.enabled == true, solverConfigured = src.solverConfigured == true,
                                      images = src.images == true }
        end
    end
    -- optional `protocol` (integer) announced by newer servers; absent on the current ones
    local protocol = tonumber(data.protocol)
    if protocol and (protocol ~= math.floor(protocol) or protocol < 1 or protocol > 999) then protocol = nil end
    return { ok = data.ok == true, sources = sources, protocol = protocol }
end

--- POST /v1/sources/{id}/fetch. Restituisce { status, url, headers, body } della fonte.
function Gateway:fetch(source_id, target, opts)
    opts = opts or {}
    if not tostring(source_id):match("^[%w_-]+$") then return nil, gw_error("INVALID_REQUEST") end
    local headers = {}
    for k, v in pairs(opts.headers or {}) do
        if FORWARDED[k] then headers[k] = v end
    end
    local envelope = json.encode({ method = opts.method or "GET", url = target, headers = headers, body = opts.body or json.null })
    if #envelope > 64 * 1024 then return nil, gw_error("INVALID_REQUEST") end
    local data, err = self:_call("POST", "/v1/sources/" .. source_id .. "/fetch", envelope, true)
    if not data then return nil, err end
    if type(data.status) ~= "number" or type(data.body) ~= "string" then return nil, gw_error("INVALID_RESPONSE") end
    local headers_out = {}
    for k, v in pairs(type(data.headers) == "table" and data.headers or {}) do
        if type(k) == "string" and type(v) == "string" then headers_out[k:lower()] = v end
    end
    return { status = data.status, url = type(data.url) == "string" and data.url or target,
             headers = headers_out, body = data.body }
end

--- Come `Http:get_text` ma attraverso il gateway: (testo, risposta) oppure nil, errore.
-- Gli status della fonte diventano gli stessi errori della rete diretta (404 → not_found…).
function Gateway:get_text(source_id, target, opts, hosts)
    local ok, why = url.validate(target, hosts)
    if not ok then return nil, Http.error("blocked_url", { url = target, detail = why }) end
    local resp, err = self:fetch(source_id, target, opts)
    if not resp then return nil, err end
    if resp.status == 404 then return nil, Http.error("not_found", { url = target, status = 404 }) end
    if resp.status == 429 then return nil, Http.error("rate_limited", { url = target, status = 429 }) end
    if resp.status >= 500 then return nil, Http.error("server", { url = target, status = resp.status }) end
    if resp.status >= 400 then return nil, Http.error("http", { url = target, status = resp.status }) end
    if resp.url and not url.validate(resp.url, hosts) then
        return nil, Http.error("blocked_url", { url = resp.url })
    end
    return resp.body, resp
end

MESSAGES.IMAGE_REFUSED = "Il Network Gateway non accetta questa immagine. Se il server non è aggiornato "
    .. "gli manca la rotta delle immagini: aggiorna e ricostruisci il gateway."

--- POST /v1/sources/{id}/image: scarica l'immagine `target` nel file `path`.
-- opts: { hosts = host consentiti per l'immagine, max_bytes }
-- Restituisce il tipo ("jpg", "png", "webp", "gif") oppure nil, errore.
-- Una sola richiesta, nessun nuovo tentativo; su errore il file non resta.
function Gateway:image(source_id, target, path, opts)
    opts = opts or {}
    if not tostring(source_id):match("^[%w_-]+$") then return nil, gw_error("INVALID_REQUEST") end
    local ok, why = url.validate(target, opts.hosts)
    if not ok then return nil, Http.error("blocked_url", { url = target, detail = why }) end
    local envelope = json.encode({ url = target })
    if #envelope > 64 * 1024 then return nil, gw_error("INVALID_REQUEST") end
    local resp, err = self.http:raw(self.origin .. "/v1/sources/" .. source_id .. "/image", {
        method = "POST",
        headers = {
            ["Accept"] = "image/webp,image/png,image/jpeg,image/gif,application/json;q=0.5",
            ["Authorization"] = self.auth(),
            ["Content-Type"] = "application/json",
        },
        body = envelope,
        allowed_hosts = { self.host }, port = self.port, verified = true,
        block_timeout = Gateway.BLOCK_TIMEOUT, total_timeout = Gateway.TOTAL_TIMEOUT,
        max_bytes = opts.max_bytes or Http.IMAGE_LIMIT,
        sink_path = path,
    })
    if not resp then
        os.remove(path)
        if err.kind == "too_large" then return nil, Http.error("too_large", { url = target }) end
        return nil, gw_error(Gateway.network_code(err))
    end
    local f = io.open(path, "rb")
    local head = f and f:read(resp.status == 200 and 16 or 4096) or ""
    if f then f:close() end
    if resp.status ~= 200 then
        os.remove(path)
        local e = status_error(resp, json.decode(head))
        -- the source's own 404: same error as on the direct network
        if e.code == "NOT_FOUND" then return nil, Http.error("not_found", { url = target, status = 404 }) end
        if e.code == "INVALID_REQUEST" then e.message = MESSAGES.IMAGE_REFUSED end
        return nil, e
    end
    local kind = Http.image_kind(head)
    if not kind then
        os.remove(path)
        return nil, gw_error("INVALID_RESPONSE")
    end
    return kind
end

return Gateway
