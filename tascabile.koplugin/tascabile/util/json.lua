--[[--
Encoder JSON minimale per l'esportazione della libreria (solo scrittura).
Tabelle con chiavi 1..n diventano array, le altre oggetti con chiavi ordinate.
]]

local M = {}

local ESCAPES = { ['"'] = '\\"', ["\\"] = "\\\\", ["\b"] = "\\b", ["\f"] = "\\f", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }

local function encode_string(s)
    return '"' .. s:gsub('[%c"\\]', function(c)
        return ESCAPES[c] or string.format("\\u%04x", c:byte())
    end) .. '"'
end

local function is_array(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    for i = 1, n do
        if t[i] == nil then return false end
    end
    return true, n
end

local function encode(v, out, depth)
    local tv = type(v)
    if tv == "nil" then out[#out + 1] = "null"
    elseif tv == "boolean" then out[#out + 1] = v and "true" or "false"
    elseif tv == "number" then
        if v ~= v or v == math.huge or v == -math.huge then out[#out + 1] = "null"
        elseif math.floor(v) == v and math.abs(v) < 2^53 then out[#out + 1] = string.format("%d", v)
        else out[#out + 1] = string.format("%.14g", v) end
    elseif tv == "string" then out[#out + 1] = encode_string(v)
    elseif tv == "table" then
        if depth > 64 then error("json: struttura troppo profonda") end
        local arr, n = is_array(v)
        if arr and n > 0 then
            out[#out + 1] = "["
            for i = 1, n do
                if i > 1 then out[#out + 1] = "," end
                encode(v[i], out, depth + 1)
            end
            out[#out + 1] = "]"
        else
            local keys = {}
            for k in pairs(v) do keys[#keys + 1] = tostring(k) end
            table.sort(keys)
            out[#out + 1] = "{"
            for i, k in ipairs(keys) do
                if i > 1 then out[#out + 1] = "," end
                out[#out + 1] = encode_string(k) .. ":"
                local val = v[k]
                if val == nil then val = v[tonumber(k)] end
                encode(val, out, depth + 1)
            end
            out[#out + 1] = "}"
        end
    else
        error("json: tipo non supportato " .. tv)
    end
end

function M.encode(v)
    local out = {}
    encode(v, out, 0)
    return table.concat(out)
end

return M
