--[[--
Strumenti HTML minimali, scritti per i parser delle fonti.

Non è un parser DOM completo: KOReader include `htmlparser`, ma su pagine da
400–750 KB costruire l'albero intero costa memoria e tempo su un e-reader.
Qui si lavora per segmenti: si individua il blocco che interessa (per classe o
id), se ne estrae l'HTML interno con il conteggio dell'annidamento e si leggono
attributi e testo. Tutte le funzioni sono pure e testabili con LuaJIT.

Presupposto: i tag delle fonti supportate sono in minuscolo (verificato sulle
pagine catturate in `fixtures/`).
]]

local M = {}

local NAMED = {
    amp = "&", lt = "<", gt = ">", quot = '"', apos = "'", nbsp = " ",
    laquo = "«", raquo = "»", hellip = "…", mdash = "—", ndash = "–",
    lsquo = "‘", rsquo = "’", ldquo = "“", rdquo = "”", copy = "©", reg = "®",
    agrave = "à", aacute = "á", egrave = "è", eacute = "é", igrave = "ì", iacute = "í",
    ograve = "ò", oacute = "ó", ugrave = "ù", uacute = "ú", Agrave = "À", Egrave = "È",
    Eacute = "É", Igrave = "Ì", Ograve = "Ò", Ugrave = "Ù", ccedil = "ç", ntilde = "ñ",
    auml = "ä", ouml = "ö", uuml = "ü", szlig = "ß", times = "×", deg = "°", middot = "·",
}

--- Codifica un code point Unicode in UTF-8.
function M.utf8_char(cp)
    cp = tonumber(cp)
    if not cp or cp < 0 or cp > 0x10FFFF or (cp >= 0xD800 and cp <= 0xDFFF) then
        return "\239\191\189" -- U+FFFD
    end
    if cp < 0x80 then
        return string.char(cp)
    elseif cp < 0x800 then
        return string.char(0xC0 + math.floor(cp / 0x40), 0x80 + cp % 0x40)
    elseif cp < 0x10000 then
        return string.char(0xE0 + math.floor(cp / 0x1000),
            0x80 + math.floor(cp / 0x40) % 0x40, 0x80 + cp % 0x40)
    end
    return string.char(0xF0 + math.floor(cp / 0x40000),
        0x80 + math.floor(cp / 0x1000) % 0x40,
        0x80 + math.floor(cp / 0x40) % 0x40, 0x80 + cp % 0x40)
end

local function decode_once(s)
    return (s:gsub("&(#?[%w]+);", function(ent)
        if ent:sub(1, 2) == "#x" or ent:sub(1, 2) == "#X" then
            return M.utf8_char(tonumber(ent:sub(3), 16))
        elseif ent:sub(1, 1) == "#" then
            return M.utf8_char(tonumber(ent:sub(2), 10))
        end
        return NAMED[ent]
    end))
end

--- Decodifica le entità HTML. Alcuni siti codificano due volte (`&amp;amp;`):
-- con `deep` vero si ripete finché il testo cambia (massimo tre passaggi).
function M.decode_entities(s, deep)
    if not s or s == "" then return s or "" end
    local out = decode_once(s)
    if deep then
        for _ = 1, 2 do
            if not out:find("&[#%w]+;") then break end
            local again = decode_once(out)
            if again == out then break end
            out = again
        end
    end
    return out
end

--- Riduce gli spazi bianchi consecutivi e taglia gli estremi.
-- Lo spazio non separabile (U+00A0, byte C2 A0) va sostituito come sequenza:
-- una classe di caratteri `[\194\160]` toglierebbe quei byte anche da lettere
-- come "à" (C3 A0), lasciando UTF-8 non valido.
function M.squish(s)
    if not s then return "" end
    return (s:gsub("\194\160", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

--- Testo visibile di un frammento HTML (tag rimossi, entità decodificate).
-- @param keep_newlines boolean conserva le interruzioni di riga di <br> e </p>
function M.text(fragment, keep_newlines)
    if not fragment then return "" end
    local s = fragment
    s = s:gsub("<script.-</script>", " "):gsub("<style.-</style>", " "):gsub("<!%-%-.-%-%->", " ")
    if keep_newlines then
        s = s:gsub("<br%s*/?>", "\n"):gsub("</p>", "\n")
        s = s:gsub("<[^>]*>", "")
        s = M.decode_entities(s, true)
        local lines = {}
        for line in (s .. "\n"):gmatch("([^\n]*)\n") do
            line = M.squish(line)
            if line ~= "" then lines[#lines + 1] = line end
        end
        return table.concat(lines, "\n")
    end
    s = s:gsub("<[^>]*>", " ")
    return M.squish(M.decode_entities(s, true))
end

--- Valore di un attributo nel testo di un tag di apertura.
function M.attr(tag, name)
    if not tag then return nil end
    local escaped = name:gsub("%-", "%%-")
    -- the leading %s avoids matching "data-src" when asking for "src"
    local v = tag:match("%s" .. escaped .. "%s*=%s*\"([^\"]*)\"")
        or tag:match("%s" .. escaped .. "%s*=%s*'([^']*)'")
        or tag:match("%s" .. escaped .. "%s*=%s*([^%s>\"']+)")
    if v then return M.decode_entities(v) end
    return nil
end

--- Vero se il tag ha la classe `class` (confronto su token interi).
function M.has_class(tag, class)
    local classes = M.attr(tag, "class")
    if not classes then return false end
    for token in classes:gmatch("%S+") do
        if token == class then return true end
    end
    return false
end

--- Itera sui tag di apertura `<name …>` restituendo tag, inizio e fine.
function M.each_tag(html, name, init)
    local pos = init or 1
    local pattern = "<" .. name .. "[%s>/]"
    return function()
        while true do
            local s = html:find(pattern, pos)
            if not s then return nil end
            local e = html:find(">", s, true)
            if not e then return nil end
            pos = e + 1
            return html:sub(s, e), s, e
        end
    end
end

--- Primo tag `<name>` con la classe indicata (oppure `nil`).
function M.find_tag_with_class(html, name, class, init)
    for tag, s, e in M.each_tag(html, name, init) do
        if M.has_class(tag, class) then return tag, s, e end
    end
    return nil
end

--- Primo tag `<name>` con un attributo uguale a `value`.
function M.find_tag_with_attr(html, name, attr_name, value, init)
    for tag, s, e in M.each_tag(html, name, init) do
        if M.attr(tag, attr_name) == value then return tag, s, e end
    end
    return nil
end

local VOID = {
    area = true, base = true, br = true, col = true, embed = true, hr = true, img = true,
    input = true, link = true, meta = true, source = true, track = true, wbr = true,
}

--- HTML interno dell'elemento il cui tag di apertura termina a `open_end`.
-- Tiene conto dell'annidamento di elementi con lo stesso nome.
-- @return inner, posizione finale del tag di chiusura
function M.inner(html, name, open_end)
    if VOID[name] then return "", open_end end
    local depth = 1
    local pos = open_end + 1
    local open_pat = "<" .. name .. "[%s>/]"
    local close_pat = "</" .. name .. "%s*>"
    while true do
        local cs, ce = html:find(close_pat, pos)
        if not cs then
            return html:sub(open_end + 1), #html
        end
        local os_ = html:find(open_pat, pos)
        if os_ and os_ < cs then
            local oe = html:find(">", os_, true) or os_
            -- a self-closing "<div/>" does not open a new level
            if html:sub(oe - 1, oe - 1) ~= "/" then depth = depth + 1 end
            pos = oe + 1
        else
            depth = depth - 1
            if depth == 0 then
                return html:sub(open_end + 1, cs - 1), ce
            end
            pos = ce + 1
        end
    end
end

--- Itera sugli elementi `<name>` con una classe: restituisce tag e HTML interno.
function M.each_element_with_class(html, name, class, init)
    local pos = init or 1
    return function()
        while true do
            local tag, _, e = M.find_tag_with_class(html, name, class, pos)
            if not tag then return nil end
            local inner, close_end = M.inner(html, name, e)
            pos = close_end + 1
            return tag, inner
        end
    end
end

--- Itera sugli elementi `<name>` più esterni (quelli annidati restano
-- nell'HTML interno del genitore): restituisce tag e HTML interno.
function M.each_tag_elements(html, name, init)
    local pos = init or 1
    local pattern = "<" .. name .. "[%s>/]"
    return function()
        local s = html:find(pattern, pos)
        if not s then return nil end
        local e = html:find(">", s, true)
        if not e then return nil end
        local inner, close_end = M.inner(html, name, e)
        pos = VOID[name] and e + 1 or close_end + 1
        return html:sub(s, e), inner
    end
end

--- Primo elemento `<name>` con la classe indicata: tag e HTML interno.
function M.element_with_class(html, name, class, init)
    local tag, _, e = M.find_tag_with_class(html, name, class, init)
    if not tag then return nil end
    local inner = M.inner(html, name, e)
    return tag, inner
end

--- Elemento con un `id` preciso.
function M.element_by_id(html, name, id)
    local tag, _, e = M.find_tag_with_attr(html, name, "id", id)
    if not tag then return nil end
    return tag, (M.inner(html, name, e))
end

--- Tutti gli elementi `<name>` (tag di apertura e HTML interno) in ordine.
function M.elements(html, name)
    local list = {}
    local pos = 1
    while true do
        local s = html:find("<" .. name .. "[%s>/]", pos)
        if not s then break end
        local e = html:find(">", s, true)
        if not e then break end
        local tag = html:sub(s, e)
        local inner, close_end = M.inner(html, name, e)
        list[#list + 1] = { tag = tag, inner = inner }
        pos = VOID[name] and e + 1 or close_end + 1
    end
    return list
end

--- Contenuto di un meta tag (`property` o `name`).
function M.meta(html, key)
    for tag in M.each_tag(html, "meta") do
        if M.attr(tag, "property") == key or M.attr(tag, "name") == key then
            return M.attr(tag, "content")
        end
    end
    return nil
end

return M
