--[[--
Read Comics Online (inglese: comics occidentali).

Stato verificato il 28/11/2026: tutte le pagine HTML di `readcomicsonline.ru`
rispondono `403` con `cf-mitigated: challenge` (verifica Cloudflare) a
qualsiasi client che non sia un browser completo. KOReader non può eseguire
quella verifica e Tascabile non la aggira: la fonte viene mostrata con un
avviso e ogni richiesta restituisce l'errore esplicito "cloudflare".
Le immagini del CDN (`cdn.readcomicsonline.ru`) rispondono invece 200.

Il parser è completo e testato sulle pagine reali catturate dal proprietario
il 27/10/2026 (fixture di Tascabile): se il sito toglie la verifica, la fonte
funziona senza modifiche.

ID serie: slug (`batman-2016`). ID capitolo: slug del numero (`1`, `1.1`,
`annual2022`).
]]

local Base = require("tascabile/sources/base")
local html = require("tascabile/util/html")
local model = require("tascabile/core/model")
local text = require("tascabile/util/text")
local url = require("tascabile/util/url")

local BASE = "https://readcomicsonline.ru"

local ReadComicsOnline = Base.extend({
    id = "readcomicsonline",
    name = "Read Comics Online",
    lang = "en",
    kind = model.KIND_COMIC,
    base_url = BASE,
    hosts = { "readcomicsonline.ru", "www.readcomicsonline.ru" },
    -- pages and covers on the CDN; some covers on the site itself (/uploads/manga/…/cover/)
    image_hosts = { "cdn.readcomicsonline.ru", "readcomicsonline.ru" },
    reading_direction = "ltr",
    chapter_order = "desc",
    min_interval = 1,
    listings = {
        { id = "latest", title = "Ultimi aggiornamenti" },
        { id = "popular", title = "Più visti" },
        { id = "az", title = "A → Z" },
    },
    filters = {},
    notice = "Dal 28/11/2026 il sito risponde a ogni client non browser con una verifica Cloudflare "
        .. "che KOReader non può completare da solo. Si può usare con un tuo Network Gateway che abbia "
        .. "questa fonte nel registro (impostazioni di Tascabile › Network Gateway).",
    -- id of this source in the user's Tascabile Network Gateway registry; images too
    -- when the gateway says so (`images: true` in /v1/status)
    gateway_id = "readcomicsonline",
})

local function series_id_from(href)
    return href and href:match("/comic/([%w%-_.]+)/?$")
end

--- Griglia di copertine. Due layout osservati il 27/10/2026:
-- `/comic-list` usa `<div class="group …">` con immagine e link al titolo,
-- `/advanced-search` usa `<a class="group">` con immagine e `<p>` del titolo.
function ReadComicsOnline.parse_grid(page)
    local found = {}
    for _, name in ipairs({ "a", "div" }) do
        for tag, s, e in html.each_tag(page, name) do
            if html.has_class(tag, "group") then
                local inner, close_end = html.inner(page, name, e)
                found[#found + 1] = { pos = s, tag = tag, inner = inner }
                local _ = close_end
            end
        end
    end
    table.sort(found, function(a, b) return a.pos < b.pos end)
    local items = {}
    for _, card in ipairs(found) do
        local id = series_id_from(html.attr(card.tag, "href"))
        local title
        if not id then
            for a, _, ae in html.each_tag(card.inner, "a") do
                id = series_id_from(html.attr(a, "href"))
                if id then
                    title = html.text((html.inner(card.inner, "a", ae)))
                    break
                end
            end
        end
        local img = card.inner:match("<img[^>]*>")
        local p = card.inner:match("<p[^>]*>(.-)</p>")
        if (not title or title == "") and p then title = html.text(p) end
        if (not title or title == "") and img then title = html.attr(img, "alt") end
        if id and title and title ~= "" then
            items[#items + 1] = {
                source = "readcomicsonline", id = id,
                -- the site double-encodes some titles ("&amp;amp;")
                title = html.decode_entities(title, true),
                cover_url = img and html.attr(img, "src") or nil,
            }
        end
    end
    return items
end

function ReadComicsOnline.parse_has_next(page)
    for tag in html.each_tag(page, "a") do
        if html.attr(tag, "rel") == "next" then return true end
    end
    return false
end

function ReadComicsOnline.parse_series(page, series_id)
    local _, h1e = page:find("<h1[^>]*>")
    if not h1e then return nil end
    local title = html.text((html.inner(page, "h1", h1e)))
    if title == "" then return nil end
    local cover
    for img in html.each_tag(page, "img") do
        local src = html.attr(img, "src") or ""
        if src:find("/cover/", 1, true) then cover = src break end
    end
    local status
    for tag, _, e in html.each_tag(page, "span") do
        if html.has_class(tag, "rounded-full") then
            status = html.text((html.inner(page, "span", e)))
            break
        end
    end
    local author
    local as = page:find(">Author:</span>", 1, true)
    if as then
        local a_s, a_e = page:find("<a[^>]*>", as)
        if a_s then author = html.text((html.inner(page, "a", a_e))) end
    end
    local genres = {}
    for tag, _, e in html.each_tag(page, "a") do
        if (html.attr(tag, "href") or ""):find("/comic-list/category/", 1, true) then
            local g = html.text((html.inner(page, "a", e)))
            if g ~= "" then genres[#genres + 1] = g end
        end
    end
    local description = ""
    for tag, _, e in html.each_tag(page, "p") do
        if html.has_class(tag, "leading-relaxed") then
            description = html.text(html.inner(page, "p", e), true)
            break
        end
    end
    return {
        source = "readcomicsonline",
        id = series_id,
        key = model.series_key("readcomicsonline", series_id),
        title = html.decode_entities(title, true),
        alt_titles = {},
        cover_url = cover,
        author = author,
        status = status,
        genres = genres,
        publisher = genres[1],
        description = description,
        lang = "en",
        kind = model.KIND_COMIC,
        url = BASE .. "/comic/" .. series_id,
    }
end

--- Capitoli (issue) nell'ordine del sito, dal più recente.
function ReadComicsOnline.parse_chapters(page, series_id)
    local list = {}
    local prefix = "/comic/" .. series_id .. "/"
    for tag, s, e in html.each_tag(page, "a") do
        local _ = s
        local href = html.attr(tag, "href") or ""
        local pos = href:find(prefix, 1, true)
        if pos and tag:find("justify-between", 1, true) then
            local slug = href:sub(pos + #prefix):gsub("/.*$", "")
            local inner = html.inner(page, "a", e)
            local label = inner:match('<span class="text%-brand%-400">(.-)</span>')
            label = label and html.text(label) or ("#" .. slug)
            local spans = html.elements(inner, "span")
            local date_text = spans[#spans] and html.text(spans[#spans].inner) or ""
            local number = slug:match("^%d+%.?%d*$") and tonumber(slug) or nil
            local title = ""
            if not number then
                title = label:gsub("^#", "")
            elseif slug:find(".", 1, true) then
                -- "1.1" is a variant of issue 1 ("Noir Edition"): keep the site label
                local rest = label:gsub("^#%s*[%d.]+%s*", "")
                title = rest
            end
            list[#list + 1] = {
                id = slug,
                number = number,
                title = title,
                label = number and ("Issue " .. text.number_label(number)) or title,
                date = text.parse_english_date(date_text),
                url = BASE .. prefix .. slug,
            }
        end
    end
    return list
end

function ReadComicsOnline.parse_pages(page)
    local pages, seen = {}, {}
    local _, reader = html.element_by_id(page, "div", "reader-all")
    for tag in html.each_tag(reader or "", "img") do
        local src = html.attr(tag, "src") or html.attr(tag, "data-src")
        if src then
            src = url.join(BASE, src)
            if not seen[src] then
                seen[src] = true
                pages[#pages + 1] = src
            end
        end
    end
    return pages
end

-- ------------------------------------------------------------------ rete --

function ReadComicsOnline:_list(target, page)
    local body, err = self:fetch(target)
    if not body then return nil, err end
    local items = {}
    for _, item in ipairs(ReadComicsOnline.parse_grid(body)) do items[#items + 1] = self:summary(item) end
    -- with no results the site says «No comics match those filters.»
    local structure = body:find("No comics", 1, true) ~= nil
    return self:list_result(items, ReadComicsOnline.parse_has_next(body), structure, "pagina dell'elenco")
end

-- sort values from the <select name="sort"> of /comic-list (az, za, views, latest)
local SORTS = { latest = "latest", popular = "views", az = "az" }

function ReadComicsOnline:catalog(listing, page)
    page = page or 1
    return self:_list(BASE .. "/comic-list?sort=" .. (SORTS[listing] or "views") .. "&page=" .. page, page)
end

function ReadComicsOnline:search(query, page)
    page = page or 1
    return self:_list(BASE .. "/advanced-search?" .. url.query({ { "name", text.trim(query or "") }, { "page", tostring(page) } }, true), page)
end

function ReadComicsOnline:series(series_id)
    local body, err = self:fetch(BASE .. "/comic/" .. series_id)
    if not body then return nil, err end
    local s = ReadComicsOnline.parse_series(body, series_id)
    if not s then return nil, { kind = "parse", message = "Scheda Read Comics Online non riconosciuta." } end
    local raw = ReadComicsOnline.parse_chapters(body, series_id)
    -- no chapter and no "Chapters" heading: the site changed, not "0 chapters" (T-10)
    if #raw == 0 and not body:find(">%s*Chapters") then return nil, self:changed("elenco dei capitoli") end
    s.chapters = model.normalize_chapters(raw, self.chapter_order, self.kind)
    s.chapter_count = #s.chapters
    return s
end

function ReadComicsOnline:chapters(series_id)
    local s, err = self:series(series_id)
    if not s then return nil, err end
    return s.chapters
end

function ReadComicsOnline:pages(series_id, chapter_id)
    local body, err = self:fetch(BASE .. "/comic/" .. series_id .. "/" .. chapter_id)
    if not body then return nil, err end
    local pages = ReadComicsOnline.parse_pages(body)
    if #pages == 0 then
        return nil, { kind = "parse", message = "Read Comics Online: nessuna pagina trovata." }
    end
    return pages
end

function ReadComicsOnline:image_headers()
    return { Referer = BASE .. "/" }
end

return ReadComicsOnline
