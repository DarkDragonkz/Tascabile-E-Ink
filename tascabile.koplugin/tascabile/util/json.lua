--[[--
JSON minimale: encoder (esportazione della libreria, richieste al Network Gateway) e
decoder (risposte del Network Gateway). Tabelle con chiavi 1..n diventano array, le
altre oggetti con chiavi ordinate. `M.null` rappresenta `null` in scrittura e lettura.
]]

local M = {}

M.null = setmetatable({}, { __tostring = function() return "null" end })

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
    if tv == "nil" or v == M.null then out[#out + 1] = "null"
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

-- ------------------------------------------------------------------ decoder

local function utf8_char(cp)
    if cp < 0x80 then return string.char(cp)
    elseif cp < 0x800 then return string.char(0xC0 + math.floor(cp / 0x40), 0x80 + cp % 0x40)
    elseif cp < 0x10000 then
        return string.char(0xE0 + math.floor(cp / 0x1000), 0x80 + math.floor(cp / 0x40) % 0x40, 0x80 + cp % 0x40)
    end
    return string.char(0xF0 + math.floor(cp / 0x40000), 0x80 + math.floor(cp / 0x1000) % 0x40,
        0x80 + math.floor(cp / 0x40) % 0x40, 0x80 + cp % 0x40)
end

local UNESCAPE = { ['"'] = '"', ["\\"] = "\\", ["/"] = "/", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }

local Decoder = {}
Decoder.__index = Decoder

function Decoder:fail(what)
    error({ json_error = string.format("JSON non valido (%s, posizione %d)", what, self.pos) }, 0)
end

function Decoder:skip()
    self.pos = self.s:find("[^ \t\r\n]", self.pos) or (#self.s + 1)
end

function Decoder:value(depth)
    if depth > 64 then self:fail("annidamento eccessivo") end
    self:skip()
    local c = self.s:sub(self.pos, self.pos)
    if c == "{" then return self:object(depth)
    elseif c == "[" then return self:array(depth)
    elseif c == '"' then return self:string()
    elseif self.s:find("^true", self.pos) then self.pos = self.pos + 4 return true
    elseif self.s:find("^false", self.pos) then self.pos = self.pos + 5 return false
    elseif self.s:find("^null", self.pos) then self.pos = self.pos + 4 return M.null
    end
    local num = self.s:match("^-?%d+%.?%d*[eE]?[-+]?%d*", self.pos)
    if num and num ~= "" and num ~= "-" then
        self.pos = self.pos + #num
        local n = tonumber(num)
        if not n then self:fail("numero") end
        return n
    end
    self:fail("valore inatteso")
end

function Decoder:string()
    local s, i = self.s, self.pos + 1
    local out = {}
    while true do
        local j = s:find('["\\%c]', i)
        if not j then self:fail("stringa non chiusa") end
        out[#out + 1] = s:sub(i, j - 1)
        local c = s:sub(j, j)
        if c == '"' then self.pos = j + 1 break end
        if c ~= "\\" then self:fail("carattere di controllo nella stringa") end
        local e = s:sub(j + 1, j + 1)
        if e == "u" then
            local hex = s:match("^%x%x%x%x", j + 2)
            if not hex then self:fail("escape \\u") end
            local cp = tonumber(hex, 16)
            local nxt = j + 6
            if cp >= 0xD800 and cp <= 0xDBFF then
                local low = s:match("^\\u(%x%x%x%x)", nxt)
                local lo = low and tonumber(low, 16)
                if lo and lo >= 0xDC00 and lo <= 0xDFFF then
                    cp = 0x10000 + (cp - 0xD800) * 0x400 + (lo - 0xDC00)
                    nxt = nxt + 6
                else
                    cp = 0xFFFD
                end
            elseif cp >= 0xDC00 and cp <= 0xDFFF then
                cp = 0xFFFD
            end
            out[#out + 1] = utf8_char(cp)
            i = nxt
        elseif UNESCAPE[e] then
            out[#out + 1] = UNESCAPE[e]
            i = j + 2
        else
            self:fail("escape non valido")
        end
    end
    return table.concat(out)
end

function Decoder:array(depth)
    local t = {}
    self.pos = self.pos + 1
    self:skip()
    if self.s:sub(self.pos, self.pos) == "]" then self.pos = self.pos + 1 return t end
    while true do
        t[#t + 1] = self:value(depth + 1)
        self:skip()
        local c = self.s:sub(self.pos, self.pos)
        self.pos = self.pos + 1
        if c == "]" then return t end
        if c ~= "," then self:fail("atteso , o ]") end
    end
end

function Decoder:object(depth)
    local t = {}
    self.pos = self.pos + 1
    self:skip()
    if self.s:sub(self.pos, self.pos) == "}" then self.pos = self.pos + 1 return t end
    while true do
        self:skip()
        if self.s:sub(self.pos, self.pos) ~= '"' then self:fail("attesa una chiave") end
        local key = self:string()
        self:skip()
        if self.s:sub(self.pos, self.pos) ~= ":" then self:fail("atteso :") end
        self.pos = self.pos + 1
        t[key] = self:value(depth + 1)
        self:skip()
        local c = self.s:sub(self.pos, self.pos)
        self.pos = self.pos + 1
        if c == "}" then return t end
        if c ~= "," then self:fail("atteso , o }") end
    end
end

--- Decodifica `text`. Restituisce il valore oppure nil, messaggio d'errore.
function M.decode(text)
    if type(text) ~= "string" then return nil, "JSON non valido (non è testo)" end
    local d = setmetatable({ s = text, pos = 1 }, Decoder)
    local ok, result = pcall(function()
        local v = d:value(0)
        d:skip()
        if d.pos <= #text then d:fail("testo dopo il valore") end
        return v
    end)
    if ok then return result end
    if type(result) == "table" and result.json_error then return nil, result.json_error end
    return nil, "JSON non valido"
end

function M.encode(v)
    local out = {}
    encode(v, out, 0)
    return table.concat(out)
end

return M
