--[[--
Funzioni di testo condivise: numeri di capitolo, date, nomi di file sicuri,
ordinamento e confronto dei titoli.
]]

local M = {}

--- Primo numero (anche decimale, con punto o virgola) contenuto nel testo.
-- "Capitolo 28.5" → 28.5, "Chapter 066,1" → 66.1, "Oneshot" → nil
function M.first_number(s)
    if not s then return nil end
    local n = s:match("(%d+[.,]%d+)") or s:match("(%d+)")
    if not n then return nil end
    return tonumber((n:gsub(",", ".")))
end

--- Numero di capitolo da un'etichetta, cercando prima le parole chiave note.
function M.chapter_number(label)
    if not label then return nil end
    local lower = label:lower()
    for _, key in ipairs({ "capitolo", "chapter", "cap%.", "ch%.", "episode", "episodio", "issue", "#" }) do
        local n = lower:match(key .. "%s*(%d+[.,]?%d*)")
        if n then
            n = n:gsub(",", "."):gsub("%.$", "")
            return tonumber(n)
        end
    end
    return M.first_number(label)
end

local SPECIAL = { "prologue", "prologo", "epilogue", "epilogo", "side%s*story", "side%s*chapter", "special", "speciale", "speciali",
    "extra", "bonus", "omake", "interlude", "interludio", "intermezzo", "spin%s*%-?%s*off", "afterword" }

--- Numero di capitolo nell'elenco di una fonte: come `chapter_number`, ma «Prologue 5»,
-- «Side Story 2» o «Vol. 3 Extra 1» non sono il capitolo 5, 2 o 1: nil, e l'elenco tiene
-- l'ordine del sito. «Chapter 12 - Special» resta il 12.
function M.listed_chapter_number(label)
    if not label then return nil end
    local s = label:lower():gsub("^%s+", "")
    for _, prefix in ipairs({ "^volume%s*%d+[%s%-:.,]*", "^vol%.?%s*%d+[%s%-:.,]*",
        "^volume%s*tbd[%s%-:.,]*", "^vol%.?%s*tbd[%s%-:.,]*", "^season%s*%d+[%s%-:.,]*",
        "^s%d+[%s%-:.,]+", "^capitolo%s+", "^chapter%s+" }) do
        s = s:gsub(prefix, "")
    end
    for _, word in ipairs(SPECIAL) do
        if s:match("^" .. word .. "%f[^%a]") or s:match("^" .. word .. "s%f[^%a]") then return nil end
    end
    return M.chapter_number(label)
end

--- Formatta un numero di capitolo: 12 → "012", 12.5 → "012.5".
function M.pad_number(n, width)
    if not n then return nil end
    width = width or 3
    local int = math.floor(n)
    local frac = n - int
    local s = string.format("%0" .. width .. "d", int)
    if frac > 0.0000001 then
        local f = string.format("%.4f", frac):gsub("^0", ""):gsub("0+$", "")
        s = s .. f
    end
    return s
end

--- Numero leggibile: 12 → "12", 12.5 → "12.5".
function M.number_label(n)
    if not n then return "" end
    if math.floor(n) == n then return string.format("%d", n) end
    return (string.format("%.4f", n):gsub("0+$", ""):gsub("%.$", ""))
end

--- Intero con il separatore delle migliaia italiano: 1203 → "1.203".
function M.thousands(n)
    n = math.floor(tonumber(n) or 0)
    local s = tostring(math.abs(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1."):reverse()
    if out:sub(1, 1) == "." then out = out:sub(2) end
    return (n < 0 and "-" or "") .. out
end

-- Stato di pubblicazione dichiarato dalla fonte (spesso in inglese) → italiano.
-- Solo parole note: un valore sconosciuto resta com'è (mai titoli o nomi).
local STATUS_IT = {
    ongoing = "In corso", ["on going"] = "In corso", publishing = "In corso", releasing = "In corso",
    completed = "Conclusa", complete = "Conclusa", finished = "Conclusa", ended = "Conclusa",
    hiatus = "In pausa", ["on hiatus"] = "In pausa",
    cancelled = "Interrotta", canceled = "Interrotta", discontinued = "Interrotta", dropped = "Interrotta",
    upcoming = "In arrivo",
    -- MangaWorld, already in Italian: the same words as the other sources
    finito = "Conclusa", droppato = "Interrotta", cancellato = "Interrotta",
}

function M.status_label(s)
    if type(s) ~= "string" then return s end
    return STATUS_IT[M.trim(s):lower()] or s
end

--- Etichetta di un capitolo da mostrare: le etichette generiche in inglese
-- («Issue 6», «Issue #6», «Chapter 12») in italiano; le altre restano com'erano.
function M.chapter_label(label)
    if type(label) ~= "string" then return label end
    local n = label:match("^%s*[Ii]ssue%s*#?%s*(%d[%d%.]*%a?)%s*$")
    if n then return "Numero " .. n end
    n = label:match("^%s*[Cc]hapter%s*(%d[%d%.]*%a?)%s*$")
    if n then return "Capitolo " .. n end
    return label
end

--- S-07: «Numero» per i fumetti, «Capitolo» per il resto (la parola, con la maiuscola).
function M.unit_word(kind)
    return kind == "comic" and "Numero" or "Capitolo"
end

--- S-07: titolo del foglio di fine capitolo («Numero finito» per un fumetto).
function M.chapter_end_title(kind, has_next)
    local word = M.unit_word(kind)
    if has_next then return word .. " finito" end
    return word .. " finito. È l'ultimo " .. word:lower() .. " disponibile."
end

--- «12 capitoli», «1 numero» (comics): l'unità dei capitoli di un tipo di serie.
function M.units(kind, n)
    if kind == "comic" then return n == 1 and "numero" or "numeri" end
    return n == 1 and "capitolo" or "capitoli"
end

local IT_MONTHS = {
    gennaio = 1, febbraio = 2, marzo = 3, aprile = 4, maggio = 5, giugno = 6, luglio = 7,
    agosto = 8, settembre = 9, ottobre = 10, novembre = 11, dicembre = 12,
}
local EN_MONTHS = {
    jan = 1, feb = 2, mar = 3, apr = 4, may = 5, jun = 6, jul = 7, aug = 8,
    sep = 9, sept = 9, oct = 10, nov = 11, dec = 12,
}

local SHORT_MONTHS = { "gen", "feb", "mar", "apr", "mag", "giu", "lug", "ago", "set", "ott", "nov", "dic" }

--- «oggi», «ieri», altrimenti «3 dic 2026».
function M.short_date(ts, now)
    now = now or os.time()
    local d = os.date("*t", ts)
    local function same(t)
        local x = os.date("*t", t)
        return x.year == d.year and x.yday == d.yday
    end
    if same(now) then return "oggi" end
    if same(now - 24 * 3600) then return "ieri" end
    return string.format("%d %s %d", d.day, SHORT_MONTHS[d.month], d.year)
end

-- os.time interprets the table as local time: good enough for sorting and
-- "x days ago" labels, and identical on device and in tests.
local function make_time(y, m, d, hh, mm, ss)
    if not (y and m and d) then return nil end
    return os.time({ year = y, month = m, day = d, hour = hh or 12, min = mm or 0, sec = ss or 0 })
end

--- "25 Luglio 2026" → timestamp.
function M.parse_italian_date(s)
    if not s then return nil end
    local d, mon, y = s:lower():match("(%d%d?)%s+(%a+)%s+(%d%d%d%d)")
    if not d or not IT_MONTHS[mon] then return nil end
    return make_time(tonumber(y), IT_MONTHS[mon], tonumber(d))
end

--- "09 Oct 2024" / "Oct 9, 2024" → timestamp.
function M.parse_english_date(s)
    if not s then return nil end
    local lower = s:lower()
    local d, mon, y = lower:match("(%d%d?)%s+(%a+)%.?%s+(%d%d%d%d)")
    if not d then
        mon, d, y = lower:match("(%a+)%.?%s+(%d%d?),?%s+(%d%d%d%d)")
    end
    if not d or not EN_MONTHS[mon] then return nil end
    return make_time(tonumber(y), EN_MONTHS[mon], tonumber(d))
end

--- "2026-07-09T21:10:35.950Z" → timestamp (UTC trattato come ora locale).
function M.parse_iso_date(s)
    if not s then return nil end
    local y, m, d, hh, mm, ss = s:match("(%d%d%d%d)%-(%d%d)%-(%d%d)[T ](%d%d):(%d%d):(%d%d)")
    if not y then
        y, m, d = s:match("(%d%d%d%d)%-(%d%d)%-(%d%d)")
    end
    if not y then return nil end
    return make_time(tonumber(y), tonumber(m), tonumber(d), tonumber(hh), tonumber(mm), tonumber(ss))
end

local INVALID_FS = '[%c<>:"/\\|%?%*]'

--- Nome di file sicuro: niente separatori di percorso, caratteri di controllo,
-- caratteri non validi su FAT/exFAT, `.`/`..`, spazi o punti finali.
-- Lunghezza limitata in byte senza spezzare caratteri UTF-8.
function M.safe_filename(name, max_bytes)
    max_bytes = max_bytes or 120
    local s = tostring(name or "")
    s = s:gsub(INVALID_FS, "_")
    s = s:gsub("%s+", " ")
    s = s:gsub("^[%s%.]+", ""):gsub("[%s%.]+$", "")
    if s == "" or s == "." or s == ".." then s = "Senza titolo" end
    if #s > max_bytes then
        local cut = max_bytes
        -- step back to the start of a UTF-8 sequence
        while cut > 0 and s:byte(cut + 1) and s:byte(cut + 1) >= 0x80 and s:byte(cut + 1) < 0xC0 do
            cut = cut - 1
        end
        s = s:sub(1, cut):gsub("[%s%.]+$", "")
    end
    return s
end

--- Vero se `child` è contenuto in `root` (dopo la normalizzazione dei `..`).
function M.is_inside(root, child)
    local function normalize(p)
        local parts = {}
        for part in p:gsub("\\", "/"):gmatch("[^/]+") do
            if part == ".." then
                if #parts == 0 then return nil end
                parts[#parts] = nil
            elseif part ~= "." then
                parts[#parts + 1] = part
            end
        end
        return "/" .. table.concat(parts, "/")
    end
    local r, c = normalize(root), normalize(child)
    if not r or not c then return false end
    return c == r or c:sub(1, #r + 1) == r .. "/"
end

local FOLD = {
    ["à"] = "a", ["á"] = "a", ["â"] = "a", ["ä"] = "a", ["è"] = "e", ["é"] = "e", ["ê"] = "e",
    ["ë"] = "e", ["ì"] = "i", ["í"] = "i", ["î"] = "i", ["ï"] = "i", ["ò"] = "o", ["ó"] = "o",
    ["ô"] = "o", ["ö"] = "o", ["ù"] = "u", ["ú"] = "u", ["û"] = "u", ["ü"] = "u", ["ç"] = "c",
    ["ñ"] = "n",
}

--- Chiave di ordinamento: minuscolo, senza accenti comuni né punteggiatura iniziale.
function M.sort_key(s)
    s = (s or ""):lower()
    s = s:gsub("[\195][\128-\191]", function(c) return FOLD[c] or c end)
    s = s:gsub("^[%p%s]+", "")
    s = s:gsub("^the%s+", ""):gsub("^il%s+", ""):gsub("^la%s+", ""):gsub("^lo%s+", "")
    return s
end

--- Tronca a `max` caratteri (UTF-8) aggiungendo "…".
function M.truncate(s, max)
    s = s or ""
    local count, cut = 0, nil
    for pos in s:gmatch("()[^\128-\191]") do
        count = count + 1
        if count == max + 1 then cut = pos break end
    end
    if not cut then return s end
    return s:sub(1, cut - 1):gsub("%s+$", "") .. "…"
end

--- Numero di caratteri (codepoint UTF-8), non di byte: «è» conta 1. Un byte che non
-- fa parte di una sequenza UTF-8 valida conta 1 da solo (0.40.5, N1): così una stringa
-- di soli byte di continuazione non vale 0 caratteri.
function M.char_count(s)
    s = s or ""
    local n, i, len = 0, 1, #s
    while i <= len do
        local b = s:byte(i)
        local extra = (b >= 0xC2 and b <= 0xDF and 1) or (b >= 0xE0 and b <= 0xEF and 2)
            or (b >= 0xF0 and b <= 0xF4 and 3) or 0
        if extra > 0 then
            for k = 1, extra do
                local c = s:byte(i + k)
                if not c or c < 0x80 or c > 0xBF then extra = 0 break end
            end
        end
        i = i + 1 + extra
        n = n + 1
    end
    return n
end

function M.trim(s)
    return ((s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

--- Dimensione leggibile, con la virgola decimale: "820 KB", "35 MB", "1,2 GB".
function M.bytes(n)
    n = tonumber(n) or 0
    if n < 1024 * 1024 then return math.max(n > 0 and 1 or 0, math.floor(n / 1024 + 0.5)) .. " KB" end
    if n < 1024 * 1024 * 1024 then
        local mb = n / (1024 * 1024)
        return (mb < 10 and string.format("%.1f", mb):gsub("%.", ",") or tostring(math.floor(mb + 0.5))) .. " MB"
    end
    return (string.format("%.1f", n / (1024 * 1024 * 1024)):gsub("%.", ",")) .. " GB"
end

return M
