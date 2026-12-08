--[[--
MangaDot (`mangadot.net`, inglese: manga, manhwa, manhua). Aggiunta su richiesta
dell'utente l'08/12/2026, accanto a WeebCentral.

Verificato l'08/12/2026 con un client HTTP semplice (confronto con WeebCentral e
comix.to nelle note di sessione):
- API JSON pubblica, dietro Cloudflare ma senza verifica;
- ricerca: `/api/search?search=…&filters=off&page=N` (20 per pagina);
- elenchi: `/api/manga/section/<latest-updates|most-tracked|top-rated|recently-added>`;
- scheda: `/api/manga/<id>` con `anilist_id` (l'id AniList c'è come campo, non come link);
- capitoli: `/api/manga/<id>/chapters/list?lang=en`, tutti insieme e senza paginazione,
  una riga per gruppo di scanlation (One Piece: 5500 righe, 2,9 MB). Si tiene un
  capitolo per numero, preferendo il gruppo che ne ha caricati di più;
- pagine: `/api/uploads/<id>/images` per i capitoli caricati dagli utenti
  (`source = "user"`, tutti quelli visti), altrimenti `/api/chapters/<id>/images`;
- immagini su `mangadot.net/chapters/…`: alcune rispondono 403 senza il Referer del sito.

Il sito ha una firma delle richieste (`X-Signature`) che il suo client usa solo quando
il server risponde 403. Tascabile non la imita: con un 403 dall'API la fonte mostra un
errore esplicito.

ID serie: il numero di MangaDot (`41`). ID capitolo: `u<numero>` per i capitoli degli
utenti, `<numero>` per gli altri.
]]

local Base = require("tascabile/sources/base")
local json = require("tascabile/util/json")
local model = require("tascabile/core/model")
local text = require("tascabile/util/text")
local url = require("tascabile/util/url")

local BASE = "https://mangadot.net"
local LIST_PAGE = 24

local MangaDot = Base.extend({
    id = "mangadot",
    name = "MangaDot",
    lang = "en",
    kind = model.KIND_MANGA,
    base_url = BASE,
    hosts = { "mangadot.net", "www.mangadot.net" },
    image_hosts = { "*.mangadot.net" },
    reading_direction = "rtl",
    chapter_order = "asc",
    min_interval = 1,
    listings = {
        { id = "latest", title = "Ultimi aggiornamenti" },
        { id = "popular", title = "Più seguiti" },
        { id = "top_rated", title = "Più votati" },
        { id = "recent", title = "Aggiunti di recente" },
    },
    filters = {},
})

local SECTIONS = {
    latest = "latest-updates", popular = "most-tracked", top_rated = "top-rated", recent = "recently-added",
}

local TYPES = { JP = "Manga", KR = "Manhwa", CN = "Manhua", TW = "Manhua" }

local STATUS = { Ongoing = "In corso", Completed = "Completato", Hiatus = "In pausa", Cancelled = "Cancellato" }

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

local function absolute(path)
    path = str(path)
    if not path then return nil end
    if path:find("^https://") then return path end
    if path:find("^/[^/]") then return BASE .. path end
    return nil
end

--- Copertina piccola per gli elenchi: `/uploads/x.webp` → `/uploads/thumbs/320/x.webp.webp`
-- (la stessa che usa il sito; un decimo del peso).
function MangaDot.thumb(photo)
    photo = str(photo)
    local name = photo and photo:match("^/uploads/([%w_%-]+%.%w+)$")
    if name then return BASE .. "/uploads/thumbs/320/" .. name .. ".webp" end
    return absolute(photo)
end

-- authors arrive as a JSON-encoded string ("[\"Eiichirou Oda\"]"), sometimes as a list
local function names(v)
    v = val(v)
    if type(v) == "string" then
        local decoded = v:find("^%s*%[") and json.decode(v)
        if type(decoded) ~= "table" then return str(v) end
        v = decoded
    end
    if type(v) ~= "table" then return nil end
    local out = {}
    for _, n in ipairs(v) do
        local s = type(n) == "table" and str(n.name) or str(n)
        if s then out[#out + 1] = s end
    end
    return #out > 0 and table.concat(out, ", ") or nil
end

local function strings(list)
    local out = {}
    for _, v in ipairs(type(val(list)) == "table" and list or {}) do
        local s = type(v) == "table" and str(v.name or v.title) or str(v)
        if s then out[#out + 1] = s end
    end
    return out
end

-- the site's 18+ flag; "erotica" alone is not 18+ there (Berserk is "erotica")
local function adult(m)
    return val(m.is_adult) == true or str(m.content_rating) == "pornographic"
end

local function decode(body)
    local data = json.decode(body or "")
    if type(data) ~= "table" then return nil end
    return data
end

--- Una voce di `manga_list` (ricerca ed elenchi) come riassunto.
local function summary_of(m)
    local id = tonumber(val(m.id))
    local title = str(m.title) or str(m.title_romanized)
    if not id or not title then return nil end
    local last = tonumber(val(m.latest_chapter_number))
    local typ = TYPES[str(m.country_of_origin) or ""]
    local year = tonumber(val(m.year))
    local parts = {}
    if typ then parts[#parts + 1] = typ end
    if year then parts[#parts + 1] = string.format("%d", year) end
    local subtitle = last and ("Ultimo: " .. text.number_label(last)) or table.concat(parts, " · ")
    return {
        source = "mangadot",
        id = tostring(math.floor(id)),
        title = title,
        cover_url = MangaDot.thumb(m.photo),
        status = STATUS[str(m.status) or ""] or str(m.status),
        subtitle = subtitle ~= "" and subtitle or nil,
        adult = adult(m),
        genres = strings(m.genres),
        updated_at = text.parse_iso_date(str(m.last_chapter_date) or str(m.last_update)),
    }
end

--- Risultati di ricerca o di un elenco: { items, has_more } oppure nil (risposta non riconosciuta).
function MangaDot.parse_list(body)
    local data = decode(body)
    if not data or type(val(data.manga_list)) ~= "table" then return nil end
    local items = {}
    for _, m in ipairs(data.manga_list) do
        local item = type(m) == "table" and summary_of(m)
        if item then items[#items + 1] = item end
    end
    local p = type(val(data.pagination)) == "table" and data.pagination or {}
    local page, pages = tonumber(val(p.current_page)), tonumber(val(p.total_pages))
    local has_more
    if page and pages then has_more = page < pages else has_more = str(p.next_cursor) ~= nil end
    return { items = items, has_more = has_more }
end

--- Scheda della serie (senza capitoli).
function MangaDot.parse_series(body, series_id)
    local data = decode(body)
    local m = data and val(data.manga)
    if type(m) ~= "table" then return nil end
    local title = str(m.title) or str(m.title_romanized)
    if not title then return nil end
    local id = tostring(series_id or math.floor(tonumber(val(m.id)) or 0))
    local alt, seen = {}, { [title] = true, [""] = true }
    local others = strings(m.alt_titles)
    table.insert(others, 1, str(m.title_native) or "")
    table.insert(others, 1, str(m.title_romanized) or "")
    for _, t in ipairs(others) do
        if not seen[t] then seen[t] = true alt[#alt + 1] = t end
    end
    local anilist = tonumber(val(m.anilist_id))
    return {
        source = "mangadot",
        id = id,
        key = model.series_key("mangadot", id),
        title = title,
        alt_titles = alt,
        cover_url = absolute(m.photo),
        author = names(m.authors),
        artist = names(m.artists),
        genres = strings(m.genres),
        type_label = TYPES[str(m.country_of_origin) or ""],
        status = STATUS[str(m.status) or ""] or str(m.status),
        year = tonumber(val(m.year)),
        adult = adult(m),
        description = str(m.description) or "",
        lang = "en",
        kind = model.KIND_MANGA,
        anilist_id = anilist and math.floor(anilist) or nil,
        url = BASE .. "/manga/" .. id,
    }
end

local function group_of(row)
    return tostring(val(row.group_id) or str(row.scanlator_name) or str(row.group_name) or "?")
end

local function row_id(row)
    local n = tonumber(val(row.id))
    if not n then return nil end
    n = string.format("%d", n)
    return val(row.source) == "user" and ("u" .. n) or n
end

--- Capitoli in inglese: uno per numero, dal gruppo che ne ha caricati di più (a parità,
-- il caricamento più recente). Le righe senza numero (one-shot, extra) restano tutte.
function MangaDot.parse_chapters(body)
    local rows = decode(body)
    if type(rows) ~= "table" then return nil end
    if type(val(rows.chapters)) == "table" then rows = rows.chapters end
    local per_group = {}
    for _, row in ipairs(rows) do
        if type(row) == "table" then
            local g = group_of(row)
            per_group[g] = (per_group[g] or 0) + 1
        end
    end
    -- one slot per number, in the order of the list; unnumbered rows keep their place
    local slot, list = {}, {}
    for _, row in ipairs(rows) do
        local lang = type(row) == "table" and str(row.language)
        local id = type(row) == "table" and row_id(row)
        if id and (not lang or lang == "en") then
            local number = tonumber(val(row.chapter_number))
            local title = str(row.chapter_title)
            -- "Chapter 12: Title" → "Title"; "Chapter 12" alone is just the number
            if title and number then
                title = title:gsub("^[Cc]hapter%s*[%d.]+%s*", ""):gsub("^[:%-]%s*", ""):gsub("^–%s*", "")
                if title == "" then title = nil end
            end
            local ch = {
                id = id,
                number = number,
                title = title,
                date = text.parse_iso_date(str(row.date_added)),
                _rank = per_group[group_of(row)] or 0,
            }
            if not number then
                ch.label = title or ("Extra " .. id)
                list[#list + 1] = ch
            elseif not slot[number] then
                list[#list + 1] = ch
                slot[number] = #list
            else
                local cur = list[slot[number]]
                if ch._rank > cur._rank or (ch._rank == cur._rank and (ch.date or 0) > (cur.date or 0)) then
                    list[slot[number]] = ch
                end
            end
        end
    end
    for _, ch in ipairs(list) do
        ch._rank = nil
        if ch.title and ch.number then
            ch.label = "Capitolo " .. text.number_label(ch.number) .. " – " .. ch.title
        end
    end
    return list
end

--- Immagini del capitolo, nell'ordine di lettura.
function MangaDot.parse_pages(body)
    local data = decode(body)
    local images = data and val(data.images)
    if type(images) ~= "table" then return nil end
    local pages = {}
    for _, img in ipairs(images) do
        local u = absolute(type(img) == "table" and img.url or img)
        if u then pages[#pages + 1] = u end
    end
    return pages
end

-- ------------------------------------------------------------------ rete --

local SIGNED = "MangaDot ha attivato una verifica delle richieste che Tascabile non usa: "
    .. "la fonte per ora non è raggiungibile. Prova più tardi o usa un'altra fonte."

function MangaDot:get(target)
    local body, err = self:fetch(target, { headers = { Accept = "application/json" } })
    if not body then
        if type(err) == "table" and err.status == 403 then
            return nil, { kind = "http", status = 403, message = SIGNED }
        end
        return nil, err
    end
    return body
end

local function same_title(a, b)
    local function norm(s) return (text.sort_key(s or ""):gsub("[^%w]", "")) end
    return norm(a) ~= "" and norm(a) == norm(b)
end

--- Risultati con il titolo uguale alla ricerca in cima, gli altri nell'ordine del sito
-- (cercando «berserk» il sito mette prima «Berserk of Gluttony»).
function MangaDot.exact_first(items, query)
    if not query then return items end
    local first, rest = {}, {}
    for _, item in ipairs(items) do
        local list = same_title(item.title, query) and first or rest
        list[#list + 1] = item
    end
    for _, item in ipairs(rest) do first[#first + 1] = item end
    return first
end

function MangaDot:_list(target, show_adult, query)
    local body, err = self:get(target)
    if not body then return nil, err end
    local parsed = MangaDot.parse_list(body)
    if not parsed then return nil, self:changed("risposta dell'elenco") end
    local items = {}
    for _, item in ipairs(MangaDot.exact_first(parsed.items, query)) do
        if show_adult or not item.adult then items[#items + 1] = self:summary(item) end
    end
    return self:list_result(items, parsed.has_more, true)
end

function MangaDot:catalog(listing, page, filters, opts)
    local _ = filters
    opts = opts or {}
    page = page or 1
    local section = SECTIONS[listing] or SECTIONS.latest
    return self:_list(BASE .. "/api/manga/section/" .. section .. "?"
        .. url.query({ { "page", tostring(page) }, { "limit", tostring(LIST_PAGE) } }), opts.show_adult)
end

function MangaDot:search(query, page, filters, opts)
    local _ = filters
    opts = opts or {}
    page = page or 1
    query = text.trim(query or "")
    if query == "" then return { items = {}, has_more = false } end
    return self:_list(BASE .. "/api/search?" .. url.query({
        { "search", query }, { "filters", "off" }, { "page", tostring(page) },
    }), opts.show_adult, query)
end

local function valid_id(series_id)
    return tostring(series_id or ""):match("^%d+$")
end

--- Scheda senza capitoli: una richiesta piccola (per l'importazione da AniList, che
-- scarta i candidati con un altro id prima di chiedere i capitoli).
function MangaDot:series_info(series_id)
    local id = valid_id(series_id)
    if not id then return nil, { kind = "parse", message = "ID MangaDot non valido." } end
    local body, err = self:get(BASE .. "/api/manga/" .. id)
    if not body then return nil, err end
    local s = MangaDot.parse_series(body, id)
    if not s then return nil, { kind = "parse", message = "Scheda MangaDot non riconosciuta." } end
    return s
end

function MangaDot:series(series_id)
    local s, err = self:series_info(series_id)
    if not s then return nil, err end
    local chapters, cerr = self:chapters(s.id)
    if not chapters then return nil, cerr end
    s.chapters = chapters
    s.chapter_count = #chapters
    return s
end

function MangaDot:chapters(series_id)
    local id = valid_id(series_id)
    if not id then return nil, { kind = "parse", message = "ID MangaDot non valido." } end
    local body, err = self:get(BASE .. "/api/manga/" .. id .. "/chapters/list?lang=en")
    if not body then return nil, err end
    local list = MangaDot.parse_chapters(body)
    if not list then return nil, { kind = "parse", message = "Capitoli MangaDot non riconosciuti." } end
    return model.normalize_chapters(list, self.chapter_order, self.kind)
end

function MangaDot:pages(series_id, chapter_id)
    local _ = series_id
    local user, n = tostring(chapter_id or ""):match("^(u?)(%d+)$")
    if not n then return nil, { kind = "parse", message = "Capitolo MangaDot non valido." } end
    local route = user == "u" and "/api/uploads/" or "/api/chapters/"
    local body, err = self:get(BASE .. route .. n .. "/images")
    if not body then return nil, err end
    local pages = MangaDot.parse_pages(body)
    if not pages or #pages == 0 then
        return nil, { kind = "parse", message = "MangaDot: nessuna pagina trovata per questo capitolo." }
    end
    return pages
end

function MangaDot:image_headers()
    return { Referer = BASE .. "/" }
end

return MangaDot
