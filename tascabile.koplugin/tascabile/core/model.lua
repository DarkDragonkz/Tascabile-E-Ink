--[[--
Modello dati condiviso tra fonti, libreria e interfaccia.

Identificatori stabili:
- serie:    `<fonte>:<id della serie nella fonte>`   es. `mangaworld:2278/berserk`
- capitolo: id fornito dalla fonte, unico all'interno della serie

Gli id delle fonti sono scelti tra le parti più stabili degli URL (id numerici
o ULID), così un cambio di titolo o di slug non duplica la serie né perde i
progressi.
]]

local text = require("tascabile/util/text")

local M = {}

M.KIND_MANGA = "manga"
M.KIND_COMIC = "comic"

function M.series_key(source_id, series_id)
    return source_id .. ":" .. series_id
end

function M.split_key(key)
    local source_id, series_id = (key or ""):match("^([%w_]+):(.+)$")
    return source_id, series_id
end

--- Riassunto di una serie nei risultati di ricerca o di catalogo.
function M.summary(t)
    assert(t.source and t.id and t.title, "summary: source, id e title sono obbligatori")
    return {
        key = M.series_key(t.source, t.id),
        source = t.source,
        id = t.id,
        title = text.trim(t.title),
        cover_url = t.cover_url,
        kind = t.kind,
        lang = t.lang,
        subtitle = t.subtitle,     -- es. ultimo capitolo, tipo o anno
        status = t.status,
        adult = t.adult or false,
        genres = t.genres,
        updated_at = t.updated_at,
    }
end

--- Normalizza la lista dei capitoli: ordine crescente di lettura, `order`
-- progressivo, etichetta leggibile e niente duplicati.
-- @param chapters lista nell'ordine della fonte
-- @param source_order "desc" se la fonte elenca dal più recente
function M.normalize_chapters(chapters, source_order, kind)
    local list, seen = {}, {}
    for i, ch in ipairs(chapters) do
        if ch.id and not seen[ch.id] then
            seen[ch.id] = true
            ch._site = i
            list[#list + 1] = ch
        end
    end
    if source_order == "desc" then
        local n = #list
        for i = 1, math.floor(n / 2) do list[i], list[n - i + 1] = list[n - i + 1], list[i] end
        for i, ch in ipairs(list) do ch._site = i end
    end
    -- sort by number only when every chapter has one: otherwise the site order is
    -- the only trustworthy order (specials, annuals, extras)
    local all_numbered = #list > 0
    for _, ch in ipairs(list) do
        if not ch.number then all_numbered = false break end
    end
    if all_numbered then
        table.sort(list, function(a, b)
            if a.number ~= b.number then return a.number < b.number end
            return a._site < b._site
        end)
    end
    local word = kind == M.KIND_COMIC and "Issue" or "Capitolo"
    for i, ch in ipairs(list) do
        ch.order = i
        ch._site = nil
        if not ch.label or ch.label == "" then
            if ch.number then
                ch.label = word .. " " .. text.number_label(ch.number)
            else
                ch.label = ch.title or ch.id
            end
        end
    end
    return list
end

--- Nome del file CBZ di un capitolo: "Capitolo 012.5", "Issue 004", "Annual 2025".
function M.chapter_filename(chapter, kind)
    local word = kind == M.KIND_COMIC and "Issue" or "Capitolo"
    local base
    if chapter.number then
        base = word .. " " .. text.pad_number(chapter.number, 3)
        if chapter.title and chapter.title ~= "" and kind == M.KIND_COMIC then
            base = base .. " - " .. chapter.title
        end
    else
        base = chapter.label or chapter.title or chapter.id
    end
    return text.safe_filename(base, 100) .. ".cbz"
end

return M
