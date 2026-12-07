--[[--
URL: codifica, composizione della query, normalizzazione e validazione.

La validazione è il primo controllo di sicurezza della rete: ogni URL deve
essere `https://`, avere un host nell'elenco consentito della fonte e non può
puntare a indirizzi locali o contenere credenziali.
]]

local M = {}

--- Codifica percentuale (RFC 3986, spazio come %20 oppure + con `plus`).
function M.encode(s, plus)
    s = tostring(s or "")
    s = s:gsub("[^%w%-%._~]", function(c)
        if plus and c == " " then return "+" end
        return string.format("%%%02X", c:byte())
    end)
    return s
end

function M.decode(s)
    s = (s or ""):gsub("%+", " ")
    return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

--- Compone una query string. `params` è una lista ordinata di coppie
-- `{ "chiave", "valore" }` così l'ordine resta stabile (utile per la cache e i test).
-- Valori tabella diventano parametri ripetuti (`genre=a&genre=b`).
function M.query(params, plus)
    local parts = {}
    for _, kv in ipairs(params) do
        local k, v = kv[1], kv[2]
        if type(v) == "table" then
            for _, item in ipairs(v) do
                parts[#parts + 1] = M.encode(k, plus) .. "=" .. M.encode(item, plus)
            end
        elseif v ~= nil and v ~= "" then
            parts[#parts + 1] = M.encode(k, plus) .. "=" .. M.encode(v, plus)
        end
    end
    return table.concat(parts, "&")
end

--- Scompone un URL assoluto: scheme, host, port, path, query.
function M.parse(u)
    if type(u) ~= "string" then return nil end
    local scheme, rest = u:match("^(%a[%w+.-]*)://(.*)$")
    if not scheme then return nil end
    local authority, path = rest:match("^([^/?#]*)(.*)$")
    local userinfo = authority:match("^(.*)@")
    local hostport = authority:gsub("^.*@", "")
    local host, port = hostport:match("^%[([^%]]+)%]:?(%d*)$")
    if not host then
        host, port = hostport:match("^([^:]*):?(%d*)$")
    end
    local p, q = path:match("^([^?#]*)%??([^#]*)")
    return {
        scheme = scheme:lower(),
        userinfo = userinfo,
        host = (host or ""):lower(),
        port = tonumber(port),
        path = (p ~= "" and p) or "/",
        query = q,
    }
end

--- Risolve un riferimento relativo rispetto a una base assoluta.
function M.join(base, ref)
    if not ref or ref == "" then return base end
    ref = ref:gsub("^%s+", ""):gsub("%s+$", ""):gsub("\\/", "/")
    if ref:match("^%a[%w+.-]*://") then return ref end
    local b = M.parse(base)
    if not b then return ref end
    if ref:sub(1, 2) == "//" then return b.scheme .. ":" .. ref end
    local origin = b.scheme .. "://" .. b.host .. (b.port and (":" .. b.port) or "")
    if ref:sub(1, 1) == "/" then return origin .. ref end
    if ref:sub(1, 1) == "?" then return origin .. b.path .. ref end
    local dir = b.path:match("^(.*/)") or "/"
    return origin .. dir .. ref
end

--- Host della rete locale o scritto in una forma numerica insolita. Le fonti non
-- usano mai indirizzi numerici abbreviati (`127.1`), interi (`2130706433`),
-- esadecimali (`0x7f000001`) o ottali (`0177.0.0.1`), che i resolver accettano
-- e che scavalcherebbero il controllo sui quattro ottetti: rifiutati (SEC-001).
local function is_private_host(host)
    host = host:gsub("%.+$", "") -- "localhost." and "127.0.0.1." are the same hosts
    if host == "localhost" or host:match("%.localhost$") or host:match("%.local$") then return true end
    if host:find(":", 1, true) then return true end -- IPv6 literals are never needed
    local last = host:match("([^.]*)$")
    local numeric = last ~= nil and (last:match("^%d+$") or last:match("^0[xX]%x*$"))
    if not numeric then return false end
    local octets = {}
    for part in (host .. "."):gmatch("([^.]*)%.") do octets[#octets + 1] = part end
    if #octets ~= 4 then return true end
    for i, part in ipairs(octets) do
        if not part:match("^%d+$") or (#part > 1 and part:sub(1, 1) == "0") or tonumber(part) > 255 then
            return true
        end
        octets[i] = tonumber(part)
    end
    local a, b2 = octets[1], octets[2]
    if a == 10 or a == 127 or a == 0 or a >= 224 then return true end
    if a == 169 and b2 == 254 then return true end
    if a == 172 and b2 >= 16 and b2 <= 31 then return true end
    if a == 192 and b2 == 168 then return true end
    return false
end

local function host_allowed(host, allowed)
    for _, pattern in ipairs(allowed or {}) do
        if pattern:sub(1, 2) == "*." then
            local suffix = pattern:sub(2) -- ".example.com"
            if host == pattern:sub(3) or host:sub(-#suffix) == suffix then return true end
        elseif host == pattern then
            return true
        end
    end
    return false
end

--- Verifica che un URL sia utilizzabile per una richiesta.
-- @param u string URL assoluto
-- @param allowed lista di host consentiti (`"*.dominio"` accetta i sottodomini)
-- @return true oppure false, motivo
--- @param allowed lista di host (anche "*.dominio") o nil
-- @param port porta ammessa oltre alla 443 (solo il Network Gateway dell'utente)
function M.validate(u, allowed, port)
    if type(u) ~= "string" or #u > 2048 then return false, "URL non valido" end
    if u:find("[%c%s]") then return false, "URL con caratteri non validi" end
    local p = M.parse(u)
    if not p then return false, "URL non valido" end
    if p.scheme ~= "https" then return false, "Sono ammessi solo URL https" end
    if p.userinfo then return false, "URL con credenziali non ammesso" end
    if p.host == "" or is_private_host(p.host) then return false, "Host non ammesso" end
    if p.port and p.port ~= 443 and p.port ~= port then return false, "Porta non ammessa" end
    if allowed and not host_allowed(p.host, allowed) then
        return false, "Host non consentito per questa fonte: " .. p.host
    end
    return true
end

M._host_allowed = host_allowed
--- Vero per un host della rete locale (anche un indirizzo risolto da un nome).
M.is_private_host = is_private_host

return M
