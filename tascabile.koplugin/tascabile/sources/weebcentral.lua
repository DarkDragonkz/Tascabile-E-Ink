--[[--
WeebCentral (inglese: manga, manhwa, manhua).

Verificato il 28/11/2026 con un client HTTP semplice:
- pagine HTML server-side (frammenti htmx), nessuna verifica Cloudflare;
- ricerca e catalogo: `/search/data?…&limit=32&offset=N` (32 per pagina);
- ultimi aggiornamenti: `/latest-updates/<pagina>`;
- capitoli: `/series/<ULID>/full-chapter-list`;
- pagine: `/chapters/<ULID>/images?…&reading_style=long_strip`;
- `robots.txt` chiede `Crawl-delay: 10` ai crawler: Tascabile non è un
  crawler (ogni richiesta parte da un'azione dell'utente) ma mantiene comunque
  almeno 2 secondi tra le richieste HTML e scarica un capitolo alla volta.

ID serie: ULID (`01J76XY7EF75DJNQCV04HTPDZK`); `/series/<ULID>` funziona anche
senza slug, quindi l'id non cambia se il titolo viene modificato.
Le immagini delle scansioni arrivano da host che ruotano (`*.planeptune.us`
e altri): per le immagini è ammesso qualsiasi host https pubblico.
]]

local Base = require("tascabile/sources/base")
local html = require("tascabile/util/html")
local model = require("tascabile/core/model")
local text = require("tascabile/util/text")
local url = require("tascabile/util/url")

local BASE = "https://weebcentral.com"
local PAGE_SIZE = 32

local WeebCentral = Base.extend({
    id = "weebcentral",
    name = "WeebCentral",
    adult_content = true, -- has 18+ titles: its own switch in «Gestione delle fonti»
    lang = "en",
    kind = model.KIND_MANGA,
    base_url = BASE,
    hosts = { "weebcentral.com", "www.weebcentral.com" },
    image_hosts = nil, -- any public https host (scan CDNs rotate)
    reading_direction = "rtl",
    chapter_order = "desc",
    min_interval = 2,
    listings = {
        { id = "latest", title = "Ultimi aggiornamenti" },
        { id = "popular", title = "Popolari" },
        { id = "subscribed", title = "Più seguiti" },
        { id = "recent", title = "Aggiunti di recente" },
    },
})

WeebCentral.FILTERS = {
    { id = "sort", title = "Ordina per", single = true, options = {
        { "Popularity", "Popolarità" }, { "Subscribers", "Più seguiti" }, { "Recently Added", "Aggiunti di recente" },
        { "Latest Updates", "Ultimi aggiornamenti" }, { "Alphabet", "A-Z" }, { "Best Match", "Pertinenza" },
    } },
    { id = "included_status", title = "Stato", options = {
        { "Ongoing", "In corso" }, { "Complete", "Completato" }, { "Hiatus", "In pausa" }, { "Canceled", "Cancellato" },
    } },
    { id = "included_type", title = "Tipologia", options = {
        { "Manga", "Manga" }, { "Manhwa", "Manhwa" }, { "Manhua", "Manhua" }, { "OEL", "OEL" },
    } },
    { id = "included_tag", title = "Generi", options = {
        { "Action", "Action" }, { "Adventure", "Adventure" }, { "Comedy", "Comedy" }, { "Drama", "Drama" },
        { "Fantasy", "Fantasy" }, { "Historical", "Historical" }, { "Horror", "Horror" },
        { "Isekai", "Isekai" }, { "Martial Arts", "Martial Arts" }, { "Mecha", "Mecha" },
        { "Mystery", "Mystery" }, { "Psychological", "Psychological" }, { "Romance", "Romance" },
        { "School Life", "School Life" }, { "Sci-fi", "Sci-fi" }, { "Seinen", "Seinen" },
        { "Shoujo", "Shoujo" }, { "Shounen", "Shounen" }, { "Slice of Life", "Slice of Life" },
        { "Sports", "Sports" }, { "Supernatural", "Supernatural" }, { "Tragedy", "Tragedy" },
    } },
}
WeebCentral.filters = WeebCentral.FILTERS

local function series_id_from(href)
    return href and href:match("/series/(%w+)")
end

local function labelled_value(fragment, label)
    -- <strong>Label:</strong> … until the end of the enclosing block
    local s = fragment:find("<strong[^>]*>%s*" .. label)
    if not s then return nil end
    local e = fragment:find("</strong>", s, true)
    local li = fragment:find("</li>", e, true) or #fragment + 1
    local div = fragment:find("</div>", e, true) or #fragment + 1
    local stop = math.min(li, div)
    local block = fragment:sub(e + 9, stop - 1)
    local values = {}
    for tag, _, te in html.each_tag(block, "a") do
        local _ = tag
        values[#values + 1] = html.text((html.inner(block, "a", te)))
    end
    if #values == 0 then
        for part in html.text(block):gmatch("[^,]+") do
            part = text.trim(part)
            if part ~= "" then values[#values + 1] = part end
        end
    end
    return values
end

--- Schede dei risultati di ricerca (modalità "Full Display").
function WeebCentral.parse_search(page)
    local items = {}
    for tag, inner in html.each_tag_elements(page, "article") do
        if not (tag:find("p-4", 1, true) and tag:find("bg-base-300", 1, true)) then goto continue end
        do
            local id, slug_href
            for a in html.each_tag(inner, "a") do
                local href = html.attr(a, "href")
                id = series_id_from(href)
                if id then slug_href = href break end
            end
            local img = inner:match("<img[^>]*>")
            local title
            local _, link = html.element_with_class(inner, "a", "line-clamp-1")
            if link then title = html.text(link) end
            if (not title or title == "") and img then
                title = (html.attr(img, "alt") or ""):gsub(" cover$", "")
            end
            if id and title and title ~= "" then
                local status = labelled_value(inner, "Status")
                local typ = labelled_value(inner, "Type")
                local year = labelled_value(inner, "Year")
                local tags = labelled_value(inner, "Tag") or {}
                items[#items + 1] = {
                    source = "weebcentral", id = id, title = html.decode_entities(title, true),
                    cover_url = img and html.attr(img, "src") or nil,
                    status = status and status[1] or nil,
                    subtitle = table.concat({ typ and typ[1] or nil, year and year[1] or nil }, " · "),
                    adult = inner:find('data-tip="Adult Content"', 1, true) ~= nil,
                    genres = tags,
                    url = slug_href,
                }
            end
        end
        ::continue::
    end
    return items
end

--- Ultimi aggiornamenti: serie con l'ultimo capitolo uscito.
function WeebCentral.parse_latest(page)
    local items = {}
    for tag, inner in html.each_tag_elements(page, "article") do
        local id
        for a in html.each_tag(inner, "a") do
            id = series_id_from(html.attr(a, "href"))
            if id then break end
        end
        if id then
            local img = inner:match("<img[^>]*>")
            local title = html.attr(tag, "data-tip")
            if not title then
                local _, t = html.element_with_class(inner, "div", "truncate")
                title = t and html.text(t)
            end
            local chapter = inner:match("<span>%s*([^<]-)%s*</span>")
            local time_tag = inner:match("<time[^>]*>")
            if title and title ~= "" then
                items[#items + 1] = {
                    source = "weebcentral", id = id, title = html.decode_entities(title, true),
                    cover_url = img and html.attr(img, "src") or nil,
                    subtitle = chapter and html.text(chapter) or nil,
                    updated_at = time_tag and text.parse_iso_date(html.attr(time_tag, "datetime")) or nil,
                }
            end
        end
    end
    return items
end

--- Scheda della serie.
function WeebCentral.parse_series(page, series_id)
    local title
    for tag, _, e in html.each_tag(page, "h1") do
        local _ = tag
        title = html.text((html.inner(page, "h1", e)))
        if title ~= "" then break end
    end
    if not title or title == "" then return nil end
    local cover
    for img in html.each_tag(page, "img") do
        local alt = html.attr(img, "alt") or ""
        if alt:find(" cover$") then cover = html.attr(img, "src") break end
    end
    local authors = labelled_value(page, "Author") or {}
    local tags = labelled_value(page, "Tag") or {}
    local typ = labelled_value(page, "Type")
    local status = labelled_value(page, "Status")
    local released = labelled_value(page, "Released")
    local adult = labelled_value(page, "Adult Content")
    local official = labelled_value(page, "Official Translation")
    local description = ""
    local ds = page:find("<strong>Description</strong>", 1, true)
    if ds then
        local ps, pe = page:find("<p[^>]*>", ds)
        if ps then
            local inner = html.inner(page, "p", pe)
            description = html.text(inner, true)
        end
    end
    local alt_titles = {}
    local as = page:find("<strong>Associated Name", 1, true)
    if as then
        local ul_s, ul_e = page:find("<ul[^>]*>", as)
        if ul_s then
            for _, li in ipairs(html.elements(html.inner(page, "ul", ul_e), "li")) do
                local t = html.text(li.inner)
                if t ~= "" then alt_titles[#alt_titles + 1] = t end
            end
        end
    end
    return {
        source = "weebcentral",
        id = series_id,
        key = model.series_key("weebcentral", series_id),
        title = html.decode_entities(title, true),
        alt_titles = alt_titles,
        cover_url = cover,
        author = table.concat(authors, ", "),
        genres = tags,
        type_label = typ and typ[1] or nil,
        status = status and status[1] or nil,
        year = released and tonumber((released[1] or ""):match("%d%d%d%d")) or nil,
        adult = adult and (adult[1] or ""):lower() == "yes" or false,
        official = official and (official[1] or ""):lower() == "yes" or false,
        description = description,
        lang = "en",
        kind = model.KIND_MANGA,
        anilist_id = Base.anilist_id(page),
        url = BASE .. "/series/" .. series_id,
    }
end

--- Elenco completo dei capitoli (ordine del sito: dal più recente).
function WeebCentral.parse_chapters(page)
    local list = {}
    for tag, s, e in html.each_tag(page, "a") do
        local _ = s
        local href = html.attr(tag, "href") or ""
        local id = href:match("/chapters/(%w+)$")
        if id then
            local inner = html.inner(page, "a", e)
            -- innermost non-empty span: the label sits next to "Last Read"/badge spans
            local label
            for stag, _, se in html.each_tag(inner, "span") do
                local _ = stag
                local sinner = html.inner(inner, "span", se)
                if not sinner:find("<span", 1, true) then
                    local t = html.text(sinner)
                    if t ~= "" and t ~= "Last Read" then label = t break end
                end
            end
            local time_tag = inner:match("<time[^>]*>")
            label = label or id
            list[#list + 1] = {
                id = id,
                label = label,
                number = text.chapter_number(label),
                date = time_tag and text.parse_iso_date(html.attr(time_tag, "datetime")) or nil,
                url = BASE .. "/chapters/" .. id,
            }
        end
    end
    return list
end

--- Immagini del capitolo in modalità striscia continua.
function WeebCentral.parse_pages(page)
    local pages, seen = {}, {}
    for tag in html.each_tag(page, "img") do
        local src = html.attr(tag, "src")
        if src and src:match("^https://") and not src:find("weebcentral.com/static", 1, true)
            and not src:find("/static/images/", 1, true) and not seen[src] then
            seen[src] = true
            pages[#pages + 1] = src
        end
    end
    return pages
end

-- ------------------------------------------------------------------ rete --

function WeebCentral:_search(params, page, filters, show_adult)
    filters = filters or {}
    page = page or 1
    local q = {
        { "author", "" },
        { "text", params.text or "" },
        { "sort", filters.sort or params.sort or "Best Match" },
        { "order", (filters.sort == "Alphabet" or params.sort == "Alphabet") and "Ascending" or "Descending" },
        { "official", "Any" },
        { "anime", "Any" },
        { "adult", show_adult and "Any" or "False" },
        { "included_status", filters.included_status },
        { "included_type", filters.included_type },
        { "included_tag", filters.included_tag },
        { "display_mode", "Full Display" },
        { "limit", tostring(PAGE_SIZE) },
        { "offset", tostring((page - 1) * PAGE_SIZE) },
    }
    local body, err = self:fetch(BASE .. "/search/data?" .. url.query(q, true))
    if not body then return nil, err end
    local items = {}
    local parsed = WeebCentral.parse_search(body)
    for _, item in ipairs(parsed) do
        if show_adult or not item.adult then items[#items + 1] = self:summary(item) end
    end
    local raw_count = select(2, body:gsub('<article class="bg%-base%-300 flex gap%-4 p%-4">', ""))
    -- /search/data answers with a fragment of cards: a whole page (<html>) or cards that
    -- are there but no longer recognised mean the site changed; an empty fragment is
    -- just «no results»
    local structure = #parsed > 0 or not (body:find("<html", 1, true) or body:find("<article", 1, true))
    return self:list_result(items, raw_count >= PAGE_SIZE or body:find("offset=" .. (page * PAGE_SIZE), 1, true) ~= nil,
        structure, "pagina dei risultati")
end

function WeebCentral:catalog(listing, page, filters, opts)
    opts = opts or {}
    page = page or 1
    if listing == "latest" then
        local body, err = self:fetch(BASE .. "/latest-updates/" .. page)
        if not body then return nil, err end
        local items = {}
        for _, item in ipairs(WeebCentral.parse_latest(body)) do items[#items + 1] = self:summary(item) end
        -- the latest updates are never empty: none recognised means the page changed
        return self:list_result(items, body:find("/latest%-updates/" .. (page + 1)) ~= nil, false,
            "pagina degli ultimi aggiornamenti")
    end
    local sort = ({ popular = "Popularity", subscribed = "Subscribers", recent = "Recently Added" })[listing] or "Popularity"
    return self:_search({ sort = sort }, page, filters, opts.show_adult)
end

function WeebCentral:search(query, page, filters, opts)
    opts = opts or {}
    return self:_search({ text = text.trim(query or ""), sort = "Best Match" }, page, filters, opts.show_adult)
end

function WeebCentral:series(series_id)
    local body, err = self:fetch(BASE .. "/series/" .. series_id)
    if not body then return nil, err end
    local s = WeebCentral.parse_series(body, series_id)
    if not s then return nil, { kind = "parse", message = "Scheda WeebCentral non riconosciuta." } end
    local chapters, cerr = self:chapters(series_id)
    if not chapters then return nil, cerr end
    s.chapters = chapters
    s.chapter_count = #chapters
    return s
end

function WeebCentral:chapters(series_id)
    local body, err = self:fetch(BASE .. "/series/" .. series_id .. "/full-chapter-list")
    if not body then return nil, err end
    local raw = WeebCentral.parse_chapters(body)
    -- no chapter but a real page (links): the site changed, not "0 chapters" (T-10)
    if #raw == 0 and body:find("<a", 1, true) then return nil, self:changed("elenco dei capitoli") end
    return model.normalize_chapters(raw, self.chapter_order, self.kind)
end

function WeebCentral:pages(series_id, chapter_id)
    local _ = series_id
    local body, err = self:fetch(BASE .. "/chapters/" .. chapter_id
        .. "/images?is_prev=False&current_page=1&reading_style=long_strip")
    if not body then return nil, err end
    local pages = WeebCentral.parse_pages(body)
    if #pages == 0 then
        return nil, { kind = "parse", message = "WeebCentral: nessuna pagina trovata per questo capitolo." }
    end
    return pages
end

function WeebCentral:image_headers()
    return { Referer = BASE .. "/" }
end

return WeebCentral
