--[[--
Testi di "Continua", gli stessi ovunque (Home, moduli di SimpleUI, scheda della
serie). La regola su quale capitolo proporre è in `Library:resume()`; qui solo le
parole:

- "Riprendi · Cap. 181 · 10%"  capitolo iniziato e non finito;
- "Leggi il successivo · Cap. 182"  l'ultimo aperto è finito;
- "Inizia · Cap. 1"  nessuna lettura;
- "Primo non letto · Cap. 1"  nessuna lettura, ma l'ultimo capitolo segnato come letto;
- "Sei in pari"  letto l'ultimo capitolo uscito, la serie continua;
- "Serie completata"  letto tutto e la serie è conclusa (o segnata come completata).
]]

local Resume = {}

--- "Capitolo 181" → "Cap. 181" (anche "Serie - Capitolo 181"), "Issue 12" e "#12" →
-- "Numero 12", il nome della scheda (text.chapter_label); altrimenti l'etichetta com'è.
function Resume.short_label(label)
    -- imported files: the archive's extension is not part of the number («003.cbz»)
    label = tostring(label or ""):gsub("%.[Cc][Bb][Zz7RrTt]$", ""):gsub("%.[Pp][Dd][Ff]$", ""):gsub("%.[Zz][Ii][Pp]$", "")
    -- also after the series name, as in imported files ("Serie - Capitolo 002 (…)")
    local n = label:match("%f[%a][Cc]apitolo%s*(%d[%w%.%-]*)") or label:match("%f[%a][Cc]hapter%s*(%d[%w%.%-]*)")
        or label:match("^[Cc]apitolo%s*([%w%.%-]+)") or label:match("^[Cc]hapter%s*([%w%.%-]+)")
        or label:match("^[Cc]ap%.?%s*([%d][%w%.%-]*)")
    if n then return "Cap. " .. n end
    n = label:match("^[Ii]ssue%s*#?%s*([%w%.%-]+)") or label:match("^#%s*([%w%.%-]+)")
    if n then return "Numero " .. n end
    return label
end

--- Percentuale intera (almeno 1 se iniziato), oppure nil.
function Resume.percent(progress)
    local p = progress and tonumber(progress.percent)
    if not p or p <= 0 then return nil end
    return math.max(1, math.min(99, math.floor(p * 100)))
end

local FINISHED = { "complet", "conclus", "finit", "terminat", "ended", "finished" }

--- La pubblicazione della serie è conclusa (secondo la fonte) o l'utente l'ha
-- segnata come completata?
function Resume.series_finished(entry)
    if not entry then return false end
    if entry.reading_status == "completed" then return true end
    local status = tostring(entry.status or ""):lower()
    for _, word in ipairs(FINISHED) do
        if status:find(word, 1, true) then return true end
    end
    return false
end

--- Descrive il risultato di `Library:resume()`:
-- { text = pulsante, short = didascalia breve, enabled = c'è un capitolo da aprire,
--   chapter, action, percent }
function Resume.describe(r, entry)
    if not r or not r.chapter then
        return { text = "Nessun capitolo", short = "", enabled = false }
    end
    local cap = Resume.short_label(r.chapter.label)
    if r.action == "resume" then
        local pct = Resume.percent(r.progress) or Resume.percent(entry and entry.last_chapter)
        local short = pct and (cap .. " · " .. pct .. "%") or cap
        return { text = "Riprendi · " .. short, short = short, enabled = true,
                 chapter = r.chapter, action = r.action, percent = pct }
    elseif r.action == "next" then
        return { text = "Leggi il successivo · " .. cap, short = "Prossimo · " .. cap, enabled = true,
                 chapter = r.chapter, action = r.action }
    elseif r.action == "unread" then
        return { text = "Primo non letto · " .. cap, short = "Non letto · " .. cap, enabled = true,
                 chapter = r.chapter, action = r.action }
    elseif r.action == "start" then
        return { text = "Inizia · " .. cap, short = "Inizia · " .. cap, enabled = true,
                 chapter = r.chapter, action = r.action }
    end
    local done = Resume.series_finished(entry) and "Serie completata" or "Sei in pari"
    return { text = done, short = done, enabled = false, chapter = r.chapter, action = r.action }
end

--- Dove riprendere `key` e come dirlo.
function Resume.for_series(library, key)
    local entry = library:get(key)
    return Resume.describe(library:resume(key), entry), entry
end

return Resume
