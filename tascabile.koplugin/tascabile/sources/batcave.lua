--[[--
BatCave (`batcave.biz`, inglese: comics occidentali). Aggiunta su richiesta
dell'utente il 30/11/2026.

Il sito è protetto (verifica Cloudflare e "DLE Guard"): dal Kindle funziona solo
**attraverso il Network Gateway** dell'utente, che nel suo registro ha già la fonte
`batcave` (host, percorsi e rinnovo dei cookie con FlareSolverr lato server). Le
immagini (`img.batcave.biz`, copertine in `batcave.biz/uploads`) si scaricano
direttamente. Senza gateway ogni richiesta finisce in un errore esplicito.

Pagine e API usate (le stesse del registro del gateway e dell'estensione Paperback):
- `GET /` e `/page/N/`: ultimi aggiornamenti (`li.latest`);
- `POST /comix/[page/N/]` con l'ordinamento per voto: più votati (`div.readed`);
- `GET /search/<testo>/[page/N/]`: ricerca (`div.readed`);
- `GET /<id>-<slug>.html`: scheda; i capitoli sono nel JSON `window.__DATA__`;
- `POST /engine/ajax/controller.php?mod=api&action=reader/getChapterData` con
  `{"news_id","chapter_id"}`: elenco delle immagini del capitolo.

Fixture: pagine reali catturate dal proprietario il 27/10/2026 (progetto Tascabile).
ID serie: `33758-batman-2025.html` (come Paperback). ID capitolo: `276264`.
]]

local Base = require("tascabile/sources/base")
local html = require("tascabile/util/html")
local json = require("tascabile/util/json")
local model = require("tascabile/core/model")
local text = require("tascabile/util/text")
local url = require("tascabile/util/url")

local BASE = "https://batcave.biz"
local CHAPTER_API = BASE .. "/engine/ajax/controller.php?mod=api&action=reader/getChapterData"
local TOP_RATED_FORM = "dlenewssortby=rating&dledirection=desc&set_new_sort=dle_sort_cat_1&set_direction_sort=dle_direction_cat_1"

local BatCave = Base.extend({
    id = "batcave",
    name = "BatCave",
    lang = "en",
    kind = model.KIND_COMIC,
    base_url = BASE,
    hosts = { "batcave.biz" },
    image_hosts = { "img.batcave.biz", "batcave.biz" },
    reading_direction = "ltr",
    chapter_order = "desc",
    min_interval = 1,
    listings = {
        { id = "latest", title = "Ultimi aggiornamenti" },
        { id = "top_rated", title = "Più votati" },
    },
    filters = {},
    notice = "Il sito è protetto da una verifica anti-bot che KOReader non può completare da solo: "
        .. "serve il tuo Network Gateway (impostazioni di Tascabile › Network Gateway).",
    gateway_id = "batcave",
    -- img.batcave.biz and batcave.biz/uploads refuse KOReader's TLS client (anti-bot
    -- check, seen in the emulator on 30/11/2026): pages and covers come from the
    -- gateway's image route (POST /v1/sources/batcave/image)
    gateway_images = true,
})

local function absolute(href)
    if not href or href == "" or href:find("^data:") then return nil end
    href = html.decode_entities(href)
    if href:find("^//") then href = "https:" .. href end
    -- the site sometimes writes its own hosts as http://
    href = href:gsub("^http://(img%.batcave%.biz)/", "https://%1/"):gsub("^http://(batcave%.biz)/", "https://%1/")
    return url.join(BASE .. "/", href)
end

-- slugs may contain "/" ("567-batman-/-superman-worlds-finest.html"), never ".."
local function valid_id(id)
    return id and id:match("^%d+%-[%w%-_./]+%.html$") and not id:find("..", 1, true) and id or nil
end

local function series_id_from(href)
    if not href then return nil end
    return valid_id(href:match("^https?://batcave%.biz/(%d+%-.+%.html)$") or href:match("^/(%d+%-.+%.html)$"))
end

local function title_text(fragment)
    return html.decode_entities(html.text(fragment or ""), true)
end

--- "Ultimi aggiornamenti": `<li class="latest …">` con copertina, titolo, ultimo
-- capitolo ed editore.
function BatCave.parse_latest(page)
    local items = {}
    for _, inner in html.each_element_with_class(page, "li", "latest") do
        local _, title_p = html.element_with_class(inner, "p", "latest__title")
        local a = title_p and title_p:match("<a[^>]*>")
        local id = a and series_id_from(html.attr(a, "href"))
        local title = title_p and title_text(title_p)
        if id and title ~= "" then
            local img = inner:match("<img[^>]*>")
            local _, chapter_p = html.element_with_class(inner, "p", "latest__chapter")
            local last = chapter_p and title_text(chapter_p) or nil
            -- "23.10.2026 - Title #1" → "#1"
            local issue = last and last:match("(#[%d.]+)%s*$")
            items[#items + 1] = {
                id = id, title = title,
                cover_url = img and absolute(html.attr(img, "src")),
                subtitle = issue and ("Ultimo: " .. issue) or nil,
            }
        end
    end
    return items
end

--- Ricerca e "più votati": `<div class="readed …">`.
function BatCave.parse_readed(page)
    local items = {}
    -- cards are cut at the start of the next one: the rating widget inside a card has
    -- unbalanced <div>s on some pages, so nesting-aware matching swallowed a card
    local starts = {}
    for tag, s in html.each_tag(page, "div") do
        if html.has_class(tag, "readed") then starts[#starts + 1] = s end
    end
    for i, s in ipairs(starts) do
        local inner = page:sub(s, (starts[i + 1] or (#page + 1)) - 1)
        local _, title_h = html.element_with_class(inner, "h2", "readed__title")
        local a = title_h and title_h:match("<a[^>]*>")
        local id = a and series_id_from(html.attr(a, "href"))
        local title = title_h and title_text(title_h)
        if id and title ~= "" then
            local img = inner:match("<img[^>]*>")
            local meta = {}
            for _, m in html.each_element_with_class(inner, "div", "readed__meta-item") do
                local t = title_text(m)
                if t ~= "" then meta[#meta + 1] = t end
            end
            items[#items + 1] = {
                id = id, title = title,
                cover_url = img and absolute(html.attr(img, "data-src") or html.attr(img, "src")),
                subtitle = #meta > 0 and table.concat(meta, " · ") or nil,
            }
        end
    end
    return items
end

--- C'è una pagina successiva? Cerca un link a `/page/<n+1>/`.
function BatCave.parse_has_next(page, current)
    local want = "/page/" .. ((current or 1) + 1) .. "/"
    for tag in html.each_tag(page, "a") do
        local href = html.attr(tag, "href") or ""
        if href:sub(-#want) == want then return true end
    end
    return false
end

--- JSON assegnato a `window.__DATA__` (solo l'oggetto bilanciato, non il resto dello script).
function BatCave.parse_data(page)
    local _, start = page:find("window%.__DATA__%s*=%s*")
    if not start then return nil end
    local first = page:find("{", start + 1, true)
    if not first or page:sub(start + 1, first - 1):find("%S") then return nil end
    local depth, quoted, escaped = 0, false, false
    for i = first, #page do
        local ch = page:sub(i, i)
        if quoted then
            if escaped then escaped = false
            elseif ch == "\\" then escaped = true
            elseif ch == '"' then quoted = false end
        elseif ch == '"' then quoted = true
        elseif ch == "{" then depth = depth + 1
        elseif ch == "}" then
            depth = depth - 1
            if depth == 0 then return json.decode(page:sub(first, i)) end
        end
    end
    return nil
end

local function parse_date(s)
    local d, m, y = tostring(s or ""):match("^(%d+)%.(%d+)%.(%d%d%d%d)$")
    if not d then return nil end
    return os.time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 })
end

function BatCave.parse_series(page, series_id)
    local _, header = html.element_with_class(page, "header", "page__header")
    local h1 = header and header:match("<h1[^>]*>(.-)</h1>")
    local title = h1 and title_text(h1) or ""
    if title == "" then return nil end
    local _, poster = html.element_with_class(page, "div", "page__poster")
    local img = poster and poster:match("<img[^>]*>")
    local fields = {}
    local _, list = html.element_with_class(page, "ul", "page__list")
    for li in (list or ""):gmatch("<li[^>]*>(.-)</li>") do
        local label = li:match("<div[^>]*>(.-)</div>")
        if label then
            label = html.text(label):gsub(":%s*$", "")
            local rest = li:gsub("<div[^>]*>.-</div>", "", 1)
            fields[label] = title_text(rest)
        end
    end
    local genres = {}
    local _, tags = html.element_with_class(page, "div", "page__tags")
    for g in (tags or ""):gmatch("<a[^>]*>(.-)</a>") do
        local t = title_text(g)
        if t ~= "" then genres[#genres + 1] = t end
    end
    local release = fields["Release type"]
    local status = release == "Ongoing" and "In corso" or (release == "Completed" and "Completato" or release)
    local _, desc_div = html.element_with_class(page, "div", "page__text")
    return {
        source = "batcave",
        id = series_id,
        key = model.series_key("batcave", series_id),
        title = title,
        alt_titles = {},
        cover_url = img and absolute(html.attr(img, "src")),
        author = fields.Writer,
        artist = fields.Artist,
        status = status,
        genres = genres,
        publisher = fields.Publisher,
        year = tonumber(fields.Year or ""),
        description = desc_div and html.text(desc_div, true) or "",
        lang = "en",
        kind = model.KIND_COMIC,
        url = BASE .. "/" .. series_id,
    }
end

--- Capitoli (issue) dal JSON della scheda, dal più recente.
function BatCave.parse_chapters(page)
    local data = BatCave.parse_data(page)
    if type(data) ~= "table" or type(data.chapters) ~= "table" then return nil end
    local list = {}
    for _, ch in ipairs(data.chapters) do
        if type(ch) == "table" and tonumber(ch.id) and type(ch.title) == "string" then
            local number = tonumber(ch.posi)
            local site_title = html.decode_entities(ch.title, true)
            -- "Batman (2025-) #14" is just the number; keep other titles (annuals, specials)
            local extra = site_title:match("#[%d.]+%s*$") and "" or site_title
            list[#list + 1] = {
                id = tostring(math.floor(tonumber(ch.id))),
                number = number,
                title = extra,
                label = number and ("Issue " .. text.number_label(number)) or site_title,
                date = parse_date(ch.date),
            }
        end
    end
    return list
end

--- Immagini del capitolo dalla risposta dell'API del lettore.
function BatCave.parse_pages(body)
    local data = json.decode(body or "")
    local images = type(data) == "table" and type(data.data) == "table" and data.data.images
    if type(images) ~= "table" then return nil end
    local pages = {}
    for _, src in ipairs(images) do
        local u = type(src) == "string" and absolute(src)
        if u then pages[#pages + 1] = u end
    end
    return pages
end

-- ------------------------------------------------------------------ rete --

-- pages answered with the site's own anti-bot page instead of content
local function is_guard(body)
    return body:find("__guard_trust", 1, true) or body:find("DLE Guard", 1, true) or body:find("cf-chl-", 1, true)
end

function BatCave:get(target, opts)
    local body, err = self:fetch(target, opts)
    if not body then return nil, err end
    if is_guard(body) then
        return nil, { kind = "cloudflare", message = self.notice }
    end
    return body
end

function BatCave:_list(body, parser, page)
    local items = {}
    for _, item in ipairs(parser(body)) do items[#items + 1] = self:summary(item) end
    -- DLE pages keep their content block (#dle-content) also with no results
    local structure = body:find('id="dle-content"', 1, true) ~= nil
    return self:list_result(items, BatCave.parse_has_next(body, page), structure, "pagina dell'elenco")
end

function BatCave:catalog(listing, page)
    page = page or 1
    local suffix = page > 1 and ("page/" .. page .. "/") or ""
    if listing == "top_rated" then
        local body, err = self:get(BASE .. "/comix/" .. suffix, {
            method = "POST",
            headers = { ["Content-Type"] = "application/x-www-form-urlencoded" },
            body = TOP_RATED_FORM,
        })
        if not body then return nil, err end
        return self:_list(body, BatCave.parse_readed, page)
    end
    local body, err = self:get(BASE .. "/" .. suffix)
    if not body then return nil, err end
    return self:_list(body, BatCave.parse_latest, page)
end

function BatCave:search(query, page)
    page = page or 1
    query = text.trim(query or "")
    if query == "" then return { items = {}, has_more = false } end
    local target = BASE .. "/search/" .. url.encode(query) .. (page > 1 and ("/page/" .. page .. "/") or "")
    local body, err = self:get(target)
    if not body then return nil, err end
    return self:_list(body, BatCave.parse_readed, page)
end

function BatCave:series(series_id)
    if not valid_id(tostring(series_id)) then
        return nil, { kind = "parse", message = "ID BatCave non valido." }
    end
    local body, err = self:get(BASE .. "/" .. series_id)
    if not body then return nil, err end
    local s = BatCave.parse_series(body, series_id)
    local chapters = s and BatCave.parse_chapters(body)
    if not s or not chapters then return nil, { kind = "parse", message = "Scheda BatCave non riconosciuta." } end
    s.chapters = model.normalize_chapters(chapters, self.chapter_order, self.kind)
    s.chapter_count = #s.chapters
    return s
end

function BatCave:chapters(series_id)
    local s, err = self:series(series_id)
    if not s then return nil, err end
    return s.chapters
end

function BatCave:pages(series_id, chapter_id)
    local news_id = tostring(series_id):match("^(%d+)%-")
    if not news_id or not tostring(chapter_id):match("^%d+$") then
        return nil, { kind = "parse", message = "Capitolo BatCave non valido." }
    end
    local body, err = self:get(CHAPTER_API, {
        method = "POST",
        headers = { ["Content-Type"] = "application/json", ["X-Requested-With"] = "XMLHttpRequest",
                    Referer = BASE .. "/" .. series_id },
        body = json.encode({ news_id = news_id, chapter_id = tostring(chapter_id) }),
    })
    if not body then return nil, err end
    local pages = BatCave.parse_pages(body)
    if not pages or #pages == 0 then
        return nil, { kind = "parse", message = "BatCave: nessuna pagina nel capitolo." }
    end
    return pages
end

function BatCave:image_headers()
    return { Referer = BASE .. "/" }
end

return BatCave
