--[[--
Serializzazione deterministica di tabelle Lua (solo dati) e lettura sicura.

Usata per i file della libreria, le impostazioni, i backup e per passare i
risultati dai sottoprocessi di rete al processo principale.

Il lettore riconosce i valori letterali scritti da `encode`: stringhe, numeri,
booleani e tabelle. Non carica né esegue il contenuto come codice Lua.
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

local function mixed_order(a, b)
    local ta, tb = type(a), type(b)
    if ta ~= tb then return ta < tb end
    if ta == "number" or ta == "string" then return a < b end
    return tostring(a) < tostring(b)
end

--- Chiavi fuori dalla parte array (1..n), in ordine stabile. Le liste lunghe (3000
-- capitoli) non passano dall'ordinamento: le loro chiavi sono già scritte in ordine.
local function sorted_keys(t, n)
    local keys, only_strings = {}, true
    for k in pairs(t) do
        if not (type(k) == "number" and k >= 1 and k <= n and math.floor(k) == k) then
            keys[#keys + 1] = k
            if type(k) ~= "string" then only_strings = false end
        end
    end
    if only_strings then table.sort(keys) else table.sort(keys, mixed_order) end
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
        for _, k in ipairs(sorted_keys(v, n)) do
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

local ESCAPES = {
    a = "\a", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", v = "\v",
    ["\\"] = "\\", ['"'] = '"', ["'"] = "'", ["\n"] = "\n", ["\r"] = "\n",
}

local function read_data(body)
    local pos = 1

    local function invalid()
        error("formato dati non valido al byte " .. pos, 0)
    end

    local function space()
        local _, last = body:find("^%s*", pos)
        pos = last + 1
    end

    local function take(literal)
        space()
        if body:sub(pos, pos + #literal - 1) ~= literal then return false end
        pos = pos + #literal
        return true
    end

    local function require_token(literal)
        if not take(literal) then invalid() end
    end

    local function quoted(quote)
        local chunks = {}
        local special = quote == '"' and '[\\"\r\n]' or "[\\'\r\n]"
        pos = pos + 1
        while true do
            local last = body:find(special, pos)
            if not last then invalid() end
            chunks[#chunks + 1] = body:sub(pos, last - 1)
            local char = body:sub(last, last)
            pos = last + 1
            if char == quote then return table.concat(chunks) end
            if char ~= "\\" then invalid() end

            local digits = body:match("^%d%d?%d?", pos)
            if digits then
                local byte = tonumber(digits)
                if byte > 255 then invalid() end
                chunks[#chunks + 1] = string.char(byte)
                pos = pos + #digits
            else
                local escaped = body:sub(pos, pos)
                if not ESCAPES[escaped] then invalid() end
                chunks[#chunks + 1] = ESCAPES[escaped]
                pos = pos + (escaped == "\r" and body:sub(pos + 1, pos + 1) == "\n" and 2 or 1)
            end
        end
    end

    local value
    local function entries(depth)
        if depth > 64 then invalid() end
        local result, seen, index = {}, {}, 1
        while not take("}") do
            local key
            if take("[") then
                key = value(depth + 1)
                require_token("]")
                require_token("=")
            else
                local start = pos
                local name = body:match("^([%a_][%w_]*)", start)
                if is_identifier(name) then
                    pos = start + #name
                    if take("=") then key = name else pos = start end
                end
                if not key then
                    key = index
                    index = index + 1
                end
            end
            if key == nil or key ~= key or seen[key] then invalid() end
            seen[key] = true
            result[key] = value(depth + 1)
            if not take(",") and not take(";") then
                require_token("}")
                break
            end
        end
        return result
    end

    function value(depth)
        if take("{") then return entries(depth) end
        local first = body:sub(pos, pos)
        if first == '"' or first == "'" then return quoted(first) end
        if take("math.huge") then return math.huge end
        if take("-math.huge") then return -math.huge end
        if take("0/0") then return 0 / 0 end
        local number = body:match("^%-?%d+%.?%d*[eE][+-]?%d+", pos)
            or body:match("^%-?%d+%.?%d*", pos)
        if number then
            pos = pos + #number
            return tonumber(number)
        end
        local atom = body:match("^[%a_][%w_]*", pos)
        if atom ~= "true" and atom ~= "false" and atom ~= "nil" then invalid() end
        pos = pos + #atom
        if atom ~= "nil" then return atom == "true" end
    end

    space()
    if body:match("^[%a_][%w_]*", pos) ~= "return" then invalid() end
    pos = pos + #"return"
    local result = value(0)
    space()
    if pos <= #body then invalid() end
    return result
end

--- Legge un testo prodotto da `encode`.
function M.decode(text)
    if type(text) ~= "string" then return nil, "contenuto mancante" end
    local body = text:gsub("^\239\187\191", "") -- BOM UTF-8
    local ok, result = pcall(read_data, body)
    if not ok then return nil, result end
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
