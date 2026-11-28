--[[--
Serializzazione deterministica di tabelle Lua (solo dati) e lettura sicura.

Usata per i file della libreria, le impostazioni, i backup e per passare i
risultati dai sottoprocessi di rete al processo principale.

Sicurezza: `decode` accetta soltanto testo che inizia con `return`, lo esegue
in un ambiente vuoto (nessuna funzione globale disponibile) e rifiuta risultati
che contengono funzioni, userdata o thread. I file sono scritti esclusivamente
da Tascabile, ma un file corrotto o manomesso non può comunque chiamare
`os`, `io` o `require`.
]]

local M = {}

local KEYWORDS = {
    ["and"] = true, ["break"] = true, ["do"] = true, ["else"] = true, ["elseif"] = true,
    ["end"] = true, ["false"] = true, ["for"] = true, ["function"] = true, ["if"] = true,
    ["in"] = true, ["local"] = true, ["nil"] = true, ["not"] = true, ["or"] = true,
    ["repeat"] = true, ["return"] = true, ["then"] = true, ["true"] = true,
    ["until"] = true, ["while"] = true, ["goto"] = true,
}

local function is_identifier(s)
    return type(s) == "string" and s:match("^[%a_][%w_]*$") ~= nil and not KEYWORDS[s]
end

local function encode_number(n)
    if n ~= n then return "0/0" end
    if n == math.huge then return "math.huge" end
    if n == -math.huge then return "-math.huge" end
    if math.floor(n) == n and math.abs(n) < 2^53 then
        return string.format("%d", n)
    end
    return string.format("%.17g", n)
end

local function sorted_keys(t)
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b)
        local ta, tb = type(a), type(b)
        if ta ~= tb then return ta < tb end
        if ta == "number" or ta == "string" then return a < b end
        return tostring(a) < tostring(b)
    end)
    return keys
end

local function encode_value(v, indent, depth, seen, out)
    local tv = type(v)
    if tv == "string" then
        out[#out + 1] = string.format("%q", v)
    elseif tv == "number" then
        out[#out + 1] = encode_number(v)
    elseif tv == "boolean" then
        out[#out + 1] = v and "true" or "false"
    elseif tv == "nil" then
        out[#out + 1] = "nil"
    elseif tv == "table" then
        if seen[v] then error("serialize: riferimento ciclico") end
        if depth > 64 then error("serialize: struttura troppo profonda") end
        seen[v] = true
        local pad = indent and string.rep(indent, depth + 1) or ""
        local nl = indent and "\n" or ""
        local n = #v
        out[#out + 1] = "{" .. nl
        -- array part first, then the remaining keys in a stable order
        for i = 1, n do
            out[#out + 1] = pad
            encode_value(v[i], indent, depth + 1, seen, out)
            out[#out + 1] = "," .. nl
        end
        for _, k in ipairs(sorted_keys(v)) do
            local is_array_key = type(k) == "number" and k >= 1 and k <= n and math.floor(k) == k
            if not is_array_key then
                out[#out + 1] = pad
                if is_identifier(k) then
                    out[#out + 1] = k
                else
                    out[#out + 1] = "["
                    encode_value(k, nil, depth + 1, seen, out)
                    out[#out + 1] = "]"
                end
                out[#out + 1] = indent and " = " or "="
                encode_value(v[k], indent, depth + 1, seen, out)
                out[#out + 1] = "," .. nl
            end
        end
        out[#out + 1] = (indent and string.rep(indent, depth) or "") .. "}"
        seen[v] = nil
    else
        error("serialize: tipo non supportato " .. tv)
    end
end

--- Serializza `value` come sorgente Lua `return …`.
-- @param value valore (tabelle, stringhe, numeri, booleani)
-- @param pretty boolean se vero usa indentazione leggibile
function M.encode(value, pretty)
    local out = { "return " }
    encode_value(value, pretty and "  " or nil, 0, {}, out)
    out[#out + 1] = "\n"
    return table.concat(out)
end

local function validate(v, depth)
    local tv = type(v)
    if tv == "table" then
        if depth > 64 then return false end
        for k, val in pairs(v) do
            if not validate(k, depth + 1) or not validate(val, depth + 1) then return false end
        end
        return true
    end
    return tv == "string" or tv == "number" or tv == "boolean"
end

--- Legge un testo prodotto da `encode`.
-- @return value oppure nil, messaggio di errore
function M.decode(text)
    if type(text) ~= "string" then return nil, "contenuto mancante" end
    local body = text:gsub("^\239\187\191", "") -- BOM UTF-8
    if not body:match("^%s*return[%s{\"%-%d]") then
        return nil, "formato non riconosciuto"
    end
    local loader = loadstring or load
    local chunk, err = loader(body, "=tascabile-data")
    if not chunk then return nil, err end
    local env = { math = { huge = math.huge } }
    if setfenv then
        setfenv(chunk, env)
    else
        -- Lua 5.2+: rebuild the chunk with an explicit environment
        chunk, err = load(body, "=tascabile-data", "t", env)
        if not chunk then return nil, err end
    end
    local ok, result = pcall(chunk)
    if not ok then return nil, result end
    if result ~= nil and not validate(result, 0) then
        return nil, "contenuto non valido"
    end
    return result
end

--- Copia profonda di una tabella di soli dati.
function M.copy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, val in pairs(v) do t[k] = M.copy(val) end
    return t
end

return M
