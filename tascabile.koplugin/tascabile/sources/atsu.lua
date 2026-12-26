--[[--
Atsumaru (`atsu.moe`, inglese: manga, manhwa, manhua). Prende il posto di MangaDot su
richiesta dell'utente (12/12/2026): una sola lingua e capitoli con un'identità stabile.

Verificato il 12/12/2026 con un client HTTP semplice:
- API JSON pubblica, dietro Cloudflare ma senza verifica, anche con lo User-Agent di
  KOReader; il Network Gateway non serve;
- ricerca: l'indice Typesense del sito, `/collections/manga/documents/search`;
- elenchi: `/api/home2/<recentlyUpdated|popular|topRated|recentlyAdded>?offset&limit`;
- scheda: `/api/manga/page?id=<id>` con `anilistId` (stringa);
- capitoli: `/api/manga/allChapters?mangaId=<id>`, tutti insieme: una riga per gruppo
  di traduttori (One Piece: 1505 righe per 1201 numeri, 282 KB);
- pagine: `/api/read/chapter?mangaId=<id>&chapterId=<id del sito>`, immagini WebP su
  `cdn.atsu.moe` (`atsu.moe/static/pages/…` risponde 410). Dal 2026 i capitoli nuovi
  sono spesso solo in AVIF, senza la gemella WebP (404; 26/12/2026): vedi `Atsu:pages`;
- il catalogo contiene anche romanzi (`medium` diverso da `Comic`): si scartano.

ID serie: quello del sito (`aB3dE`). ID capitolo: il **numero** in forma canonica
(«7», «7.1»): la versione da scaricare (quale gruppo) si sceglie solo al momento del
download. Così cambiare gruppo non cambia l'identità del capitolo: letture, progressi
e download restano (il difetto T-01 di MangaDot). Le rare righe senza numero hanno
l'ID `x<id del sito>`.
]]

local Base = require("tascabile/sources/base")
local json = require("tascabile/util/json")
local model = require("tascabile/core/model")
local text = require("tascabile/util/text")
local url = require("tascabile/util/url")

local BASE = "https://atsu.moe"
local CDN = "https://cdn.atsu.moe"
local LIST_PAGE = 24

local Atsu = Base.extend({
    id = "atsu",
    name = "Atsumaru",
    lang = "en",
    kind = model.KIND_MANGA,
    base_url = BASE,
    icon_url = BASE .. "/favicon/apple-touch-icon.png", -- 0.45.0: Explore's card
    hosts = { "atsu.moe" },
    image_hosts = { "cdn.atsu.moe" },
    reading_direction = "rtl",
    chapter_order = "asc",
    min_interval = 1,
    -- the titles the site flags isAdult are dropped, as «Safe» on the site (catalog message)
    hides_adult = true,
    listings = {
        { id = "latest", title = "Ultimi aggiornamenti" },
        { id = "popular", title = "Più letti" },
        { id = "top_rated", title = "Più votati" },
        { id = "recent", title = "Aggiunti di recente" },
    },
    filters = {},
})

local SECTIONS = {
    latest = "recentlyUpdated", popular = "popular", top_rated = "topRated", recent = "recentlyAdded",
}

local STATUS = {
    Ongoing = "In corso", Completed = "Completato", Hiatus = "In pausa", Cancelled = "Cancellato",
    Releasing = "In corso", Finished = "Completato",
}

-- JSON null comes back as json.null: treat it as missing
local function val(v)
    if v == json.null then return nil end
    return v
end

local function str(v)
    v = val(v)
    if type(v) == "number" then return tostring(v) end
    if type(v) ~= "string" then return nil end
    v = text.trim(v)
    return v ~= "" and v or nil
end

-- the first cover field that gives a usable image (null, "" and unusable paths skipped,
-- unlike `or`)
local function first_image(...)
    for i = 1, select("#", ...) do
        local v = Atsu.image((select(i, ...)))
        if v then return v end
    end
    return nil
end

local function decode(body)
    local data = json.decode(body or "")
    if type(data) ~= "table" then return nil end
    return data
end

local function is_comic(m)
    local medium = str(m.medium)
    return medium == nil or medium == "Comic"
end

--- Immagine del CDN da un percorso del sito («posters/x.jpg», «/static/posters/x.jpg»
-- o già assoluto). AVIF diventa WebP: Tascabile non decodifica AVIF, delle copertine il
-- sito ha entrambe le varianti (delle pagine no: `parse_pages`). Le «-w360/-w240.avif» della scheda (14/12/2026) non hanno la
-- gemella WebP (404): si usa la media verticale «-medium.webp» dello stesso poster.
function Atsu.image(path)
    path = str(path)
    if not path then return nil end
    path = path:gsub("%-w%d+%.avif$", "-medium.avif"):gsub("%.avif$", ".webp")
    if path:find("^https://cdn%.atsu%.moe/") then return path end
    if path:find("^https://atsu%.moe/static/") then return CDN .. path:sub(#BASE + 1) end
    if path:find("^/static/") then return CDN .. path end
    if path:find("^[%w_%-]+/[^/]") and not path:find("^https?:") then return CDN .. "/static/" .. path end
    return nil
end

local function year_of(m)
    local y = tonumber(val(m.releaseYear)) or tonumber(val(m.year))
    if not y then
        local ms = tonumber(val(m.released))
        if ms then y = tonumber(os.date("!%Y", math.floor(ms / 1000))) end
    end
    return y
end

-- 18+ as «Safe» on atsu.moe (0.36.2, the user's decision): only the site's flag, no
-- filter of ours on tags. The site's «18+» shows adult titles only: Tascabile never asks.
local function adult_of(m)
    return val(m.isAdult) == true
end

local function summary_of(m)
    local id = str(m.id)
    local title = str(m.title)
    if not id or not title or not is_comic(m) then return nil end
    local parts = {}
    local typ, year = str(m.type), year_of(m)
    if typ then parts[#parts + 1] = typ end
    if year then parts[#parts + 1] = string.format("%d", year) end
    local updated = tonumber(val(m.updatedAt))
    return {
        source = "atsu",
        id = id,
        title = title,
        -- the medium poster (360x540, 2:3): the small one is a 180x180 square cut by the
        -- site, which in a vertical frame looked squashed (0.36.3); the square only last
        cover_url = first_image(m.posterMedium, m.mediumImage, m.poster, m.image,
            m.posterSmall, m.smallImage),
        status = STATUS[str(m.status) or ""] or str(m.status),
        subtitle = #parts > 0 and table.concat(parts, " · ") or nil,
        adult = adult_of(m),
        updated_at = updated and math.floor(updated / 1000) or nil,
    }
end

--- Risultati della ricerca (risposta Typesense): { items, has_more } oppure nil.
function Atsu.parse_search(body)
    local data = decode(body)
    if not data or type(val(data.hits)) ~= "table" then return nil end
    local items = {}
    for _, hit in ipairs(data.hits) do
        local doc = type(hit) == "table" and val(hit.document)
        local item = type(doc) == "table" and summary_of(doc)
        if item then items[#items + 1] = item end
    end
    local params = type(val(data.request_params)) == "table" and data.request_params or {}
    local per_page = tonumber(val(params.per_page)) or LIST_PAGE
    local page, found = tonumber(val(data.page)) or 1, tonumber(val(data.found)) or 0
    -- pages: X-2, «pagina 2 di 5» while the next one loads
    return { items = items, has_more = page * per_page < found, pages = math.ceil(found / per_page) }
end

--- Un elenco (`home2`): { items, has_more } oppure nil. Il sito non dice se ci sono
-- altre pagine: un elenco pieno (`limit` voci) ne ha probabilmente un'altra.
function Atsu.parse_items(body, limit)
    local data = decode(body)
    if not data or type(val(data.items)) ~= "table" then return nil end
    local items = {}
    for _, m in ipairs(data.items) do
        local item = type(m) == "table" and summary_of(m)
        if item then items[#items + 1] = item end
    end
    return { items = items, has_more = #data.items >= (limit or LIST_PAGE) }
end

local function people(list, kind)
    local out = {}
    for _, p in ipairs(type(val(list)) == "table" and list or {}) do
        local name = type(p) == "table" and str(p.name)
        local typ = type(p) == "table" and str(p.type) or "Author"
        if name and ((kind == "Artist") == (typ == "Artist")) then out[#out + 1] = name end
    end
    return #out > 0 and table.concat(out, ", ") or nil
end

local function names(list)
    local out = {}
    for _, v in ipairs(type(val(list)) == "table" and list or {}) do
        local s = type(v) == "table" and str(v.name) or str(v)
        if s then out[#out + 1] = s end
    end
    return out
end

--- Scheda della serie (senza capitoli). nil per un romanzo o una risposta diversa.
function Atsu.parse_series(body, series_id)
    local data = decode(body)
    local m = data and val(data.mangaPage)
    if type(m) ~= "table" or not is_comic(m) then return nil end
    local title = str(m.title)
    if not title then return nil end
    local id = tostring(series_id or str(m.id) or "")
    local alt, seen = {}, { [title] = true }
    local others = names(m.otherNames)
    table.insert(others, 1, str(m.englishTitle) or "")
    for _, t in ipairs(others) do
        if t ~= "" and not seen[t] then seen[t] = true alt[#alt + 1] = t end
    end
    local anilist = tonumber(str(m.anilistId))
    local poster = val(m.poster)
    return {
        source = "atsu",
        id = id,
        key = model.series_key("atsu", id),
        title = title,
        alt_titles = alt,
        -- the medium poster here too (360x540, ~66 KB): the Library and «Continua» take
        -- the series' cover from here, and the large JPG (720x972) is ~10 times the bytes
        cover_url = type(poster) == "table"
            and first_image(poster.mediumImage, poster.image, poster.largeImage)
            or Atsu.image(poster),
        author = people(m.authors, "Author"),
        artist = people(m.authors, "Artist"),
        genres = names(m.genres),
        type_label = str(m.type),
        status = STATUS[str(m.status) or ""] or str(m.status),
        year = year_of(m),
        adult = adult_of(m),
        description = str(m.synopsis) or "",
        lang = "en",
        kind = model.KIND_MANGA,
        anilist_id = anilist and math.floor(anilist) or nil,
        url = BASE .. "/manga/" .. id,
    }
end

--- ID di Tascabile di una riga: il numero in forma canonica, `x<id>` senza numero.
local function chapter_key(row)
    local number = tonumber(val(row.number))
    if number then return text.number_label(number), number end
    local id = str(row.id)
    return id and ("x" .. id) or nil, nil
end

-- One version per chapter: the group with the most rows wins (a tie: the newest
-- upload). Returns { [key] = row } and the keys in first-seen order.
-- a locked chapter (not readable yet): the site makes these in the page from the
-- series' `lockedChapters`, with ids "locked:…"; allChapters does not list them, and
-- if it ever did they stay out (a "new" chapter that cannot be downloaded)
local function usable(row)
    if type(row) ~= "table" then return false end
    local id = str(row.id)
    return id ~= nil and not id:find("^locked:") and row.locked ~= true and row.isLocked ~= true
end

local function group_sizes(rows)
    local per_group = {}
    for _, row in ipairs(rows) do
        if usable(row) then
            local g = str(row.scanlationMangaId) or "?"
            per_group[g] = (per_group[g] or 0) + 1
        end
    end
    return per_group
end

local function choose(rows)
    local per_group = group_sizes(rows)
    local best, keys = {}, {}
    for _, row in ipairs(rows) do
        if usable(row) then
            local key = chapter_key(row)
            local rank = per_group[str(row.scanlationMangaId) or "?"] or 0
            local cur = best[key]
            if not cur then
                keys[#keys + 1] = key
                best[key] = { row = row, rank = rank }
            elseif rank > cur.rank or (rank == cur.rank
                    and (tonumber(val(row.createdAt)) or 0) > (tonumber(val(cur.row.createdAt)) or 0)) then
                best[key] = { row = row, rank = rank }
            end
        end
    end
    return best, keys
end

local function rows_of(body)
    local data = decode(body)
    local rows = data and val(data.chapters)
    if type(rows) ~= "table" then return nil end
    return rows
end

--- Capitoli della serie: uno per numero, in ordine; poi le righe senza numero.
function Atsu.parse_chapters(body)
    local rows = rows_of(body)
    if not rows then return nil end
    local best, keys = choose(rows)
    local numbered, extra = {}, {}
    for _, key in ipairs(keys) do
        local row = best[key].row
        local number = tonumber(val(row.number))
        local title = str(row.title)
        -- "Chapter 12: Title" → "Title"; "Chapter 12" alone is just the number
        if title and number then
            title = title:gsub("^[Cc]hapter%s*[%d.]+%s*", ""):gsub("^[:%-]%s*", ""):gsub("^–%s*", "")
            if title == "" then title = nil end
        end
        local created = tonumber(val(row.createdAt))
        local ch = {
            id = key,
            number = number,
            title = title,
            date = created and math.floor(created / 1000) or nil,
            -- the site's id of the version chosen: saved with the chapter, so a
            -- download (a process of its own) needs no new list
            version = str(row.id),
        }
        if number then
            if title then ch.label = "Capitolo " .. text.number_label(number) .. " – " .. title end
            numbered[#numbered + 1] = ch
        else
            ch.label = title or ("Extra " .. key:sub(2))
            extra[#extra + 1] = ch
        end
    end
    table.sort(numbered, function(a, b) return a.number < b.number end)
    for _, ch in ipairs(extra) do numbered[#numbered + 1] = ch end
    return numbered
end

--- Per ogni ID di Tascabile, l'ID del sito della versione da scaricare.
function Atsu.versions(body)
    local rows = rows_of(body)
    if not rows then return nil end
    local best = choose(rows)
    local out = {}
    for key, b in pairs(best) do out[key] = str(b.row.id) end
    return out
end

--- Le altre versioni (ID del sito) di un capitolo, nell'ordine di `choose`: il gruppo con
-- più righe, poi la più recente. Senza `skip`, la versione già provata.
function Atsu.other_versions(body, chapter_id, skip)
    local rows = rows_of(body) or {}
    local per_group, found = group_sizes(rows), {}
    for _, row in ipairs(rows) do
        if usable(row) and chapter_key(row) == chapter_id and str(row.id) ~= skip then
            found[#found + 1] = { id = str(row.id), rank = per_group[str(row.scanlationMangaId) or "?"],
                at = tonumber(val(row.createdAt)) or 0 }
        end
    end
    table.sort(found, function(a, b)
        if a.rank ~= b.rank then return a.rank > b.rank end
        if a.at ~= b.at then return a.at > b.at end
        return a.id < b.id
    end)
    local out = {}
    for i, v in ipairs(found) do out[i] = v.id end
    return out
end

--- Immagini del capitolo, nell'ordine di lettura, sempre dal CDN. Il secondo valore: il
-- sito ha qualche pagina solo in AVIF, quindi questa versione non si può leggere.
function Atsu.parse_pages(body)
    local data = decode(body)
    local rc = data and val(data.readChapter)
    local list = type(rc) == "table" and val(rc.pages)
    if type(list) ~= "table" then return nil end
    local pages, avif = {}, false
    for _, p in ipairs(list) do
        local path = type(p) == "table" and str(p.image) or str(p)
        if path and path:find("%.avif$") then avif = true end
        local u = path and (path:find("^/") or path:find("^https://")) and Atsu.image(path)
        if u then pages[#pages + 1] = u end
    end
    return pages, avif
end

-- ------------------------------------------------------------------ rete --

function Atsu:get(target)
    return self:fetch(target, { headers = { Accept = "application/json" } })
end

local function same_title(a, b)
    local function norm(s) return (text.sort_key(s or ""):gsub("[^%w]", "")) end
    return norm(a) ~= "" and norm(a) == norm(b)
end

--- Risultati con il titolo uguale alla ricerca in cima, gli altri nell'ordine del sito.
function Atsu.exact_first(items, query)
    if not query then return items end
    local first, rest = {}, {}
    for _, item in ipairs(items) do
        local list = same_title(item.title, query) and first or rest
        list[#list + 1] = item
    end
    for _, item in ipairs(rest) do first[#first + 1] = item end
    return first
end

function Atsu:_result(parsed, query)
    local items = {}
    for _, item in ipairs(Atsu.exact_first(parsed.items, query)) do
        -- as the site does in «Safe»: a title it flags isAdult is not shown
        if not item.adult then items[#items + 1] = self:summary(item) end
    end
    local result = self:list_result(items, parsed.has_more, true)
    -- titles on the site's page before the 18+ filter: a page filtered empty is not
    -- the end of the list
    result.site_count = #parsed.items
    return result
end

function Atsu:catalog(listing, page, filters)
    local _ = filters
    page = math.max(1, tonumber(page) or 1)
    local section = SECTIONS[listing] or SECTIONS.latest
    local body, err = self:get(BASE .. "/api/home2/" .. section .. "?" .. url.query({
        { "offset", tostring((page - 1) * LIST_PAGE) }, { "limit", tostring(LIST_PAGE) },
        -- as «Safe» on the site: no `adult` (with `adult=1` the site sends adults only)
        { "mediums", "Comic" }, { "timeframe", section == "popular" and "weekly" or nil },
    }))
    if not body then return nil, err end
    local parsed = Atsu.parse_items(body, LIST_PAGE)
    if not parsed then return nil, self:changed("risposta dell'elenco") end
    return self:_result(parsed)
end

function Atsu:search(query, page, filters)
    local _ = filters
    page = math.max(1, tonumber(page) or 1)
    query = text.trim(query or "")
    if query == "" then return { items = {}, has_more = false } end
    -- as «Safe» on the site: isAdult:=false
    local filter = "medium:=Comic && hidden:=false && isAdult:=false"
    local body, err = self:get(BASE .. "/collections/manga/documents/search?" .. url.query({
        { "q", query }, { "query_by", "title,englishTitle,otherNames" }, { "filter_by", filter },
        { "per_page", tostring(LIST_PAGE) }, { "page", tostring(page) },
    }))
    if not body then return nil, err end
    local parsed = Atsu.parse_search(body)
    if not parsed then return nil, self:changed("risposta della ricerca") end
    return self:_result(parsed, query)
end

-- letters, digits, - and _: the site's ids («9hp_», «-MDN»), never a path (0.36.2)
local function valid_id(series_id)
    return tostring(series_id or ""):match("^[%w_%-]+$")
end

--- Scheda senza capitoli (per l'importazione da AniList, che scarta i candidati con
-- un altro id prima di chiedere i capitoli).
function Atsu:series_info(series_id)
    local id = valid_id(series_id)
    if not id then return nil, { kind = "parse", message = "ID Atsumaru non valido." } end
    local body, err = self:get(BASE .. "/api/manga/page?" .. url.query({ { "id", id } }))
    if not body then return nil, err end
    local s = Atsu.parse_series(body, id)
    if not s then return nil, { kind = "parse", message = "Scheda Atsumaru non riconosciuta." } end
    return s
end

function Atsu:series(series_id)
    local s, err = self:series_info(series_id)
    if not s then return nil, err end
    local chapters, cerr = self:chapters(s.id)
    if not chapters then return nil, cerr end
    s.chapters = chapters
    s.chapter_count = #chapters
    return s
end

function Atsu:_all_chapters(id)
    local body, err = self:get(BASE .. "/api/manga/allChapters?" .. url.query({ { "mangaId", id } }))
    if not body then return nil, err end
    return body
end

function Atsu:chapters(series_id)
    local id = valid_id(series_id)
    if not id then return nil, { kind = "parse", message = "ID Atsumaru non valido." } end
    local body, err = self:_all_chapters(id)
    if not body then return nil, err end
    local list = Atsu.parse_chapters(body)
    if not list then return nil, { kind = "parse", message = "Capitoli Atsumaru non riconosciuti." } end
    return model.normalize_chapters(list, self.chapter_order, self.kind)
end

--- Versione da scaricare per un capitolo, letta di nuovo dalla lista del sito: solo
-- quando il capitolo salvato non la porta o quella salvata non c'è più.
function Atsu:_version(id, chapter_id)
    local body, err = self:_all_chapters(id)
    if not body then return nil, err end
    local map = Atsu.versions(body)
    if not map then return nil, { kind = "parse", message = "Capitoli Atsumaru non riconosciuti." } end
    return map[chapter_id], nil, body
end

-- how many other versions of a chapter are asked for when the chosen one is only AVIF
local MAX_OTHERS = 4

--- La versione `tried` è solo in AVIF: le pagine della prima altra versione leggibile,
-- oppure un errore «unreadable» (il lettore propone le fonti collegate). `list`: la lista
-- dei capitoli, se è già stata chiesta. Senza rete ci si ferma; una versione che risponde
-- con un altro errore si salta, e l'errore torna solo se nessuna si legge («solo in AVIF»
-- non è certo).
function Atsu:_readable_version(id, chapter_id, tried, list)
    local err, failed
    if not list then
        list, err = self:_all_chapters(id)
        if not list then return nil, err end
    end
    for i, site_id in ipairs(Atsu.other_versions(list, chapter_id, tried)) do
        if i > MAX_OTHERS then break end
        local body
        body, err = self:_read(id, site_id)
        if body then
            local pages, avif = Atsu.parse_pages(body)
            if pages and #pages > 0 and not avif then return pages end
        elseif err and (err.kind == "network" or err.kind == "timeout" or err.kind == "offline") then
            return nil, err
        elseif not (err and err.kind == "not_found") then
            failed = failed or err
        end
    end
    if failed then return nil, failed end
    return nil, { kind = "unreadable",
        message = "Su Atsumaru è solo in AVIF, un formato di immagini che KOReader non legge." }
end

function Atsu:_read(id, site_id)
    return self:get(BASE .. "/api/read/chapter?" .. url.query({ { "mangaId", id }, { "chapterId", site_id } }))
end

--- Pagine di un capitolo. `chapter` (facoltativo) è il capitolo salvato in Libreria:
-- la sua `version` evita di rileggere la lista (ogni download gira in un processo
-- suo, una cache in memoria non arriverebbe mai lì).
function Atsu:pages(series_id, chapter_id, chapter)
    local id = valid_id(series_id)
    chapter_id = tostring(chapter_id or "")
    if not id or not (chapter_id:match("^%d+$") or chapter_id:match("^%d+%.%d+$") or chapter_id:match("^x[%w_%-]+$")) then
        return nil, { kind = "parse", message = "Capitolo Atsumaru non valido." }
    end
    local hint = type(chapter) == "table" and type(chapter.version) == "string"
        and chapter.version:match("^[%w_-]+$") and chapter.version or nil
    local body, err, list
    local site_id = hint
    if hint then
        body, err = self:_read(id, hint)
        -- any other error (network, server) is the answer: retrying the list won't help
        if not body and not (err and err.kind == "not_found") then return nil, err end
    end
    if not body then
        site_id, err, list = self:_version(id, chapter_id)
        if not site_id then
            if err then return nil, err end
            return nil, { kind = "parse", message = "Atsumaru non ha più il capitolo " .. chapter_id .. "." }
        end
        body, err = self:_read(id, site_id)
        if not body then return nil, err end
    end
    local pages, avif = Atsu.parse_pages(body)
    if avif then return self:_readable_version(id, chapter_id, site_id, list) end
    if not pages or #pages == 0 then
        return nil, { kind = "parse", message = "Atsumaru: nessuna pagina trovata per questo capitolo." }
    end
    return pages
end

function Atsu:image_headers()
    return { Referer = BASE .. "/" }
end

return Atsu
