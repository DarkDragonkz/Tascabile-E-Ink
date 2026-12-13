--[[--
MangaWorld (italiano: manga, manhwa, manhua).

Verificato il 28/11/2026 con un client HTTP semplice (come quello di KOReader):
- il dominio attuale è `www.mangaworld.me` (`.mx` risponde 301 verso `.me`);
- le pagine sono HTML generato dal server: il vecchio payload JSON `$MC`
  usato dall'estensione Paperback di Tascabile non esiste più, quindi qui si
  leggono le schede, la scheda serie e il lettore `?style=list`;
- nessuna verifica Cloudflare per pagine e immagini (`cdn.mangaworld.me`).

ID serie: `<id numerico>/<slug>` come nell'URL (`2278/berserk`), lo stesso
formato usato da Tascabile per Paperback. ID capitolo: l'id esadecimale di
`/read/<id>`.
]]

local Base = require("tascabile/sources/base")
local html = require("tascabile/util/html")
local model = require("tascabile/core/model")
local text = require("tascabile/util/text")
local url = require("tascabile/util/url")

local BASE = "https://www.mangaworld.me"

local MangaWorld = Base.extend({
    id = "mangaworld",
    name = "MangaWorld",
    lang = "it",
    kind = model.KIND_MANGA,
    base_url = BASE,
    hosts = { "www.mangaworld.me", "mangaworld.me" },
    image_hosts = { "cdn.mangaworld.me", "*.mangaworld.me" },
    reading_direction = "rtl",
    chapter_order = "desc",
    min_interval = 1,
    listings = {
        { id = "latest", title = "Ultimi capitoli" },
        { id = "popular", title = "Più letti" },
        { id = "top_rated", title = "Più votati" },
        { id = "newest", title = "Nuove aggiunte" },
    },
})

-- Valori presi dal modulo di ricerca di /archive (novembre 2026).
MangaWorld.ADULT_GENRES = { "adulti", "hentai", "lolicon", "shotacon", "smut" }
MangaWorld.FILTERS = {
    { id = "sort", title = "Ordina per", single = true, options = {
        { "most_read", "Più letti" }, { "top_rated", "Più votati" }, { "newest", "Più recenti" },
        { "oldest", "Meno recenti" }, { "a-z", "A-Z" }, { "z-a", "Z-A" }, { "relevance", "Pertinenza" },
    } },
    { id = "status", title = "Stato", options = {
        { "ongoing", "In corso" }, { "completed", "Finito" }, { "paused", "In pausa" },
        { "dropped", "Droppato" }, { "canceled", "Cancellato" },
    } },
    { id = "type", title = "Tipologia", options = {
        { "manga", "Manga" }, { "manhwa", "Manhwa" }, { "manhua", "Manhua" }, { "oneshot", "Oneshot" },
        { "doujinshi", "Doujinshi" }, { "thai", "Thai" }, { "vietnamese", "Vietnamita" },
    } },
    { id = "genre", title = "Generi", options = {
        { "arti-marziali", "Arti Marziali" }, { "avventura", "Avventura" }, { "azione", "Azione" },
        { "commedia", "Commedia" }, { "drammatico", "Drammatico" }, { "ecchi", "Ecchi" },
        { "fantasy", "Fantasy" }, { "gender-bender", "Gender Bender" }, { "harem", "Harem" },
        { "horror", "Horror" }, { "josei", "Josei" }, { "maturo", "Maturo" }, { "mecha", "Mecha" },
        { "mistero", "Mistero" }, { "psicologico", "Psicologico" }, { "romantico", "Romantico" },
        { "sci-fi", "Sci-fi" }, { "scolastico", "Scolastico" }, { "seinen", "Seinen" },
        { "shoujo", "Shoujo" }, { "shoujo-ai", "Shoujo Ai" }, { "shounen", "Shounen" },
        { "shounen-ai", "Shounen Ai" }, { "slice-of-life", "Slice of Life" },
        { "soprannaturale", "Soprannaturale" }, { "sport", "Sport" }, { "storico", "Storico" },
        { "tragico", "Tragico" }, { "yaoi", "Yaoi" }, { "yuri", "Yuri" },
    } },
}
MangaWorld.filters = MangaWorld.FILTERS

local function is_adult_genre(slug)
    for _, g in ipairs(MangaWorld.ADULT_GENRES) do
        if g == slug then return true end
    end
    return false
end

local function series_id_from(href)
    return href and href:match("/manga/(%d+/[^/?#\"]+)")
end

local function genre_slugs(fragment)
    local slugs, names = {}, {}
    for tag, s, e in html.each_tag(fragment, "a") do
        local href = html.attr(tag, "href") or ""
        local slug = href:match("[?&]genre=([^&\"]+)")
        if slug then
            slugs[#slugs + 1] = slug
            names[#names + 1] = html.text((html.inner(fragment, "a", e)))
        end
        local _ = s
    end
    return slugs, names
end

--- Schede delle liste (archivio, ricerca, home): restituisce i riassunti.
function MangaWorld.parse_cards(page)
    local items = {}
    for tag, inner in html.each_element_with_class(page, "article", "card") do
        local _ = tag
        local cover_tag = html.find_tag_with_class(inner, "a", "card-cover")
        local id = series_id_from(cover_tag and html.attr(cover_tag, "href"))
        if not id then
            for a in html.each_tag(inner, "a") do
                id = series_id_from(html.attr(a, "href"))
                if id and not (html.attr(a, "href") or ""):find("/read/", 1, true) then break end
                id = nil
            end
        end
        local _, title_inner = html.element_with_class(inner, "h3", "card-title")
        local title = title_inner and html.text(title_inner)
        local img = inner:match("<img[^>]*>")
        local cover = img and (html.attr(img, "src") or html.attr(img, "data-src"))
        if (not title or title == "") and img then title = html.attr(img, "alt") end
        if id and title and title ~= "" then
            local slugs, names = genre_slugs(inner)
            local adult = false
            for _, slug in ipairs(slugs) do
                if is_adult_genre(slug) then adult = true end
            end
            local _, tags_inner = html.element_with_class(inner, "div", "card-tags")
            local type_label, status_label
            if tags_inner then
                local _, t_inner = html.element_with_class(tags_inner, "a", "tag")
                if not t_inner then _, t_inner = html.element_with_class(tags_inner, "span", "tag") end
                type_label = t_inner and html.text(t_inner)
                local _, s_inner = html.element_with_class(tags_inner, "a", "status")
                if not s_inner then _, s_inner = html.element_with_class(tags_inner, "span", "status") end
                status_label = s_inner and html.text(s_inner)
            end
            -- Home cards list the latest chapters: the first one is the subtitle
            local _, chname = html.element_with_class(inner, "span", "ch-name")
            local latest = chname and html.text((chname:gsub('<span class="ch%-short">.-</span>', "")))
            items[#items + 1] = {
                source = "mangaworld", id = id, title = html.decode_entities(title, true),
                cover_url = cover and url.join(BASE, cover) or nil,
                subtitle = latest or type_label,
                status = status_label,
                genres = names,
                adult = adult,
            }
        end
    end
    return items
end

--- Vero se la paginazione contiene un collegamento alla pagina successiva.
function MangaWorld.parse_has_next(page, current)
    local nxt = tostring((current or 1) + 1)
    for tag in html.each_tag(page, "a") do
        local href = html.attr(tag, "href") or ""
        if href:match("[?&]page=" .. nxt .. "$") or href:match("[?&]page=" .. nxt .. "&") then
            return true
        end
    end
    return false
end

local function fact_value(facts, label)
    for _, div in ipairs(html.elements(facts, "div")) do
        local dt = div.inner:match("<dt>(.-)</dt>")
        if dt and html.text(dt):lower():find(label, 1, true) then
            local dd = div.inner:match("<dd>(.-)</dd>") or ""
            local values = {}
            for a, _, e in html.each_tag(dd, "a") do
                local _ = a
                values[#values + 1] = html.text((html.inner(dd, "a", e)))
            end
            if #values == 0 then values[1] = html.text(dd) end
            return table.concat(values, ", ")
        end
    end
    return nil
end

--- Scheda della serie.
function MangaWorld.parse_series(page, series_id)
    local _, h1 = html.element_with_class(page, "h1", "manga-title")
    local title = h1 and html.text(h1) or html.meta(page, "og:title")
    if not title or title == "" then return nil end
    local _, alt = html.element_with_class(page, "p", "manga-alt")
    local alt_titles = {}
    if alt then
        local list = html.text((alt:gsub("<strong>.-</strong>", "")))
        for part in list:gmatch("[^,]+") do
            part = text.trim(part)
            if part ~= "" then alt_titles[#alt_titles + 1] = part end
        end
    end
    local _, cover_box = html.element_with_class(page, "div", "manga-cover")
    local img = cover_box and cover_box:match("<img[^>]*>")
    local cover = img and html.attr(img, "src") or html.meta(page, "og:image")
    local _, chips = html.element_with_class(page, "ul", "hero-chips")
    local slugs, genres = genre_slugs(chips or "")
    local adult = false
    for _, slug in ipairs(slugs) do
        if is_adult_genre(slug) then adult = true end
    end
    local _, facts = html.element_with_class(page, "dl", "manga-facts")
    facts = facts or ""
    local _, plot = html.element_with_class(page, "p", "manga-plot")
    local year = fact_value(facts, "anno")
    return {
        source = "mangaworld",
        id = series_id,
        key = model.series_key("mangaworld", series_id),
        title = title,
        alt_titles = alt_titles,
        cover_url = cover and url.join(BASE, cover) or nil,
        author = fact_value(facts, "autor"),
        artist = fact_value(facts, "artist"),
        type_label = fact_value(facts, "tipo"),
        status = fact_value(facts, "stato"),
        year = year and tonumber(year:match("%d%d%d%d")) or nil,
        views = fact_value(facts, "visualizzazioni"),
        genres = genres,
        adult = adult,
        description = plot and html.text(plot, true) or "",
        lang = "it",
        kind = model.KIND_MANGA,
        anilist_id = Base.anilist_id(page),
        url = BASE .. "/manga/" .. series_id,
    }
end

local function parse_chapter_rows(fragment, volume, out)
    for tag, s, e in html.each_tag(fragment, "li") do
        local _ = s
        if html.has_class(tag, "ch-row") then
            local inner = html.inner(fragment, "li", e)
            local a = inner:match("<a[^>]*>")
            local href = a and html.attr(a, "href") or ""
            local id = html.attr(tag, "data-chapter") or href:match("/read/([%w]+)")
            local _, name = html.element_with_class(inner, "span", "ch-name")
            local label = name and html.text(name) or (a and html.attr(a, "title")) or id
            local _, date = html.element_with_class(inner, "span", "ch-date")
            if id then
                out[#out + 1] = {
                    id = id,
                    label = label,
                    number = text.chapter_number(label),
                    volume = volume,
                    date = date and text.parse_italian_date(html.text(date)) or nil,
                    url = href ~= "" and href or nil,
                }
            end
        end
    end
end

--- Elenco dei capitoli dalla scheda della serie, nell'ordine del sito (decrescente).
function MangaWorld.parse_chapters(page)
    local list = {}
    local _, panel = html.element_by_id(page, "div", "panel-capitoli")
    panel = panel or page
    -- volumes first: each <div class="volume"> carries its own chapter list;
    -- the rest of the panel holds loose chapters (series without volumes)
    local gaps = {}
    local pos = 1
    while true do
        local tag, s, e = html.find_tag_with_class(panel, "div", "volume", pos)
        if not tag then break end
        local inner, close_end = html.inner(panel, "div", e)
        local _, vname = html.element_with_class(inner, "span", "volume-name")
        local volume = vname and text.first_number(html.text(vname)) or nil
        parse_chapter_rows(inner, volume, list)
        gaps[#gaps + 1] = panel:sub(pos, s - 1)
        pos = close_end + 1
    end
    gaps[#gaps + 1] = panel:sub(pos)
    parse_chapter_rows(table.concat(gaps), nil, list)
    return list
end

--- Pagine del capitolo dal lettore in modalità elenco.
function MangaWorld.parse_pages(page)
    local pages, seen = {}, {}
    for tag in html.each_tag(page, "img") do
        if html.has_class(tag, "reader-page") or tag:find("data-reader-image", 1, true) then
            local src = html.attr(tag, "src") or html.attr(tag, "data-src")
            if src then
                src = url.join(BASE, src)
                if src:find("/chapters/", 1, true) and not seen[src] then
                    seen[src] = true
                    pages[#pages + 1] = src
                end
            end
        end
    end
    return pages
end

-- ------------------------------------------------------------------ rete --

MangaWorld.ADULT_LIST_PAGES = 20 -- 140 titles (7 pages) on 13/12/2026
MangaWorld.ADULT_LIST_TTL = 6 * 3600

--- Ids of the titles in the adult genres, from the archive filtered on them (the site
-- joins repeated `genre`), kept in memory for a few hours. nil, error if a page fails.
function MangaWorld:_adult_ids()
    local now = os.time()
    if self.adult_ids and now - (self.adult_ids_at or 0) < MangaWorld.ADULT_LIST_TTL then return self.adult_ids end
    local ids = {}
    for page = 1, MangaWorld.ADULT_LIST_PAGES do
        local q = { { "genre", MangaWorld.ADULT_GENRES }, { "sort", "newest" } }
        if page > 1 then q[#q + 1] = { "page", tostring(page) } end
        local body, err = self:fetch(BASE .. "/archive?" .. url.query(q, true))
        if not body then return nil, err end
        local cards = MangaWorld.parse_cards(body)
        if #cards == 0 and not body:find('id="filters-grid"', 1, true) then
            return nil, self:changed("elenco dei titoli per adulti")
        end
        for _, item in ipairs(cards) do ids[item.id] = true end
        if not MangaWorld.parse_has_next(body, page) then break end
    end
    self.adult_ids, self.adult_ids_at = ids, now
    return ids
end

-- 18+ always excluded (0.36.2: the option is gone, the user's decision)
function MangaWorld:_archive(params, page, filters)
    filters = filters or {}
    local q = {}
    for _, kv in ipairs(params) do q[#q + 1] = kv end
    for _, def in ipairs(MangaWorld.FILTERS) do
        local v = filters[def.id]
        if v ~= nil and v ~= "" then q[#q + 1] = { def.id, v } end
    end
    q[#q + 1] = { "exclude", MangaWorld.ADULT_GENRES }
    if page and page > 1 then q[#q + 1] = { "page", tostring(page) } end
    local body, err = self:fetch(BASE .. "/archive?" .. url.query(q, true))
    if not body then return nil, err end
    local items = {}
    local cards = MangaWorld.parse_cards(body)
    for _, item in ipairs(cards) do
        if not item.adult then items[#items + 1] = self:summary(item) end
    end
    -- the archive (also the search) always has the filter form, with or without results
    local structure = #cards > 0 or body:find('id="filters-grid"', 1, true) ~= nil
    return self:list_result(items, MangaWorld.parse_has_next(body, page or 1), structure, "pagina dell'archivio")
end

function MangaWorld:catalog(listing, page, filters)
    page = page or 1
    if listing == "latest" then
        local target = page > 1 and (BASE .. "/?page=" .. page) or (BASE .. "/")
        local body, err = self:fetch(target)
        if not body then return nil, err end
        local _, grid = html.element_by_id(body, "div", "latest-grid")
        if not grid then return nil, self:changed("griglia degli ultimi capitoli") end
        -- the Home cards have no genres: the titles of the adult genres come from the
        -- site's archive filtered on them (a few pages, once per session; 0.36.3)
        local adult, aerr = self:_adult_ids()
        if not adult then
            local why = type(aerr) == "table" and aerr.message or tostring(aerr or "")
            return nil, { kind = type(aerr) == "table" and aerr.kind or "network",
                message = "Ultimi capitoli non mostrati: non riesco a leggere l'elenco dei titoli per adulti da escludere ("
                    .. why:gsub("%.$", "") .. "). Riprova, oppure apri «Più letti»." }
        end
        local items = {}
        for _, item in ipairs(MangaWorld.parse_cards(grid)) do
            if not item.adult and not adult[item.id] then items[#items + 1] = self:summary(item) end
        end
        return { items = Base.unique(items), has_more = MangaWorld.parse_has_next(body, page) }
    end
    local sort = ({ popular = "most_read", top_rated = "top_rated", newest = "newest" })[listing] or "most_read"
    local f = {}
    for k, v in pairs(filters or {}) do f[k] = v end
    f.sort = f.sort or sort
    return self:_archive({}, page, f)
end

function MangaWorld:search(query, page, filters)
    query = text.trim(query or "")
    return self:_archive({ { "keyword", query } }, page, filters)
end

function MangaWorld:series(series_id)
    local body, err = self:fetch(BASE .. "/manga/" .. series_id)
    if not body then return nil, err end
    local s = MangaWorld.parse_series(body, series_id)
    if not s then return nil, { kind = "parse", message = "Scheda MangaWorld non riconosciuta." } end
    local raw = MangaWorld.parse_chapters(body)
    -- no chapter and no chapter panel: the site changed, not "0 chapters" (T-10)
    if #raw == 0 and not body:find("panel-capitoli", 1, true) then return nil, self:changed("elenco dei capitoli") end
    s.chapters = model.normalize_chapters(raw, self.chapter_order, self.kind)
    s.chapter_count = #s.chapters
    return s
end

function MangaWorld:chapters(series_id)
    local s, err = self:series(series_id)
    if not s then return nil, err end
    return s.chapters
end

function MangaWorld:pages(series_id, chapter_id)
    local body, err = self:fetch(BASE .. "/manga/" .. series_id .. "/read/" .. chapter_id .. "?style=list")
    if not body then return nil, err end
    local pages = MangaWorld.parse_pages(body)
    if #pages == 0 then
        return nil, { kind = "parse", message = "MangaWorld: nessuna pagina trovata per questo capitolo." }
    end
    return pages
end

function MangaWorld:image_headers()
    return { Referer = BASE .. "/" }
end

return MangaWorld
