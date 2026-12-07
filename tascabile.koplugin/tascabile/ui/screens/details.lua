--[[--
Trama e dettagli di una serie, in una pagina di Tascabile (prima era la finestra di
testo di KOReader): titolo con «indietro», la trama a pagine (scorrimento o frecce,
niente scorrimento inerziale) e sotto i dati della serie in un gruppo.
]]

local C = require("tascabile/ui/components")

local Details = {}
Details.__index = Details

function Details.new(app, entry, source)
    return setmetatable({ app = app, entry = entry, source = source, title = "Trama e dettagli", page = 1 }, Details)
end

function Details:top_bar()
    return { title = self.title }
end

function Details:on_page(delta)
    local target = self.page + delta
    if target >= 1 and target <= (self.pages or 1) then
        self.page = target
        self.app:refresh("flip")
    end
end

--- Dati della serie come { label, value } (solo quelli presenti).
function Details:facts()
    local e = self.entry
    local out = {}
    local function add(label, value)
        if value ~= nil and value ~= "" then out[#out + 1] = { label = label, value = tostring(value) } end
    end
    add("Autore", e.author)
    if e.artist ~= e.author then add("Disegni", e.artist) end
    add("Stato", e.status)
    add("Fonte", self.source and self.source.name or "File locali")
    add("Lingua", e.lang == "it" and "Italiano" or (e.lang == "en" and "Inglese" or e.lang))
    add(e.kind == "comic" and "Issue" or "Capitoli", e.chapter_count)
    if e.completed_count and e.chapter_count then add("Letti", e.completed_count .. " di " .. e.chapter_count) end
    if (e.downloaded_count or 0) > 0 then add("Scaricati", e.downloaded_count) end
    if (e.imported_count or 0) > 0 then add("Importati", e.imported_count) end
    if (e.cached_count or 0) > 0 then add("In cache", e.cached_count) end
    if (e.missing_count or 0) > 0 then add("File mancanti", e.missing_count) end
    if type(e.genres) == "table" and #e.genres > 0 then add("Generi", table.concat(e.genres, ", ")) end
    if type(e.alt_titles) == "table" and #e.alt_titles > 0 then
        -- the first few are enough: some sources list dozens, in every script
        local MAX = 5
        local shown = {}
        for i = 1, math.min(MAX, #e.alt_titles) do shown[i] = e.alt_titles[i] end
        local more = #e.alt_titles - #shown
        add("Altri titoli", table.concat(shown, " · ") .. (more > 0 and (" · e altri " .. more) or ""))
    end
    return out
end

--- Gruppo dei dati: etichetta grigia sopra, valore sotto (anche su più righe).
function Details:facts_widget(w)
    local theme = self.app.theme
    local inner = C.group_inner_w(w)
    local pad = C.px(16)
    local rows = {}
    for _, f in ipairs(self:facts()) do
        local value = C.textbox(theme, f.value, inner - pad * 2, 17)
        rows[#rows + 1] = C.vgroup({
            C.vspace(C.px(10)),
            C.hgroup({ C.hspace(pad), C.text(theme, f.label, 14, { color = theme.text2 }) }),
            C.vspace(C.px(2)),
            C.hgroup({ C.hspace(pad), value }),
            C.vspace(C.px(10)),
        })
    end
    if #rows == 0 then return nil end
    return C.vgroup({ C.group_header(theme, w, "Dettagli"), C.group(theme, w, rows) })
end

--- Parole della trama che entrano in `h` a partire dalla parola `first`
-- (ricerca binaria sull'altezza del testo). Restituisce il widget e l'indice seguente.
local function fit_words(theme, words, first, width, h, size)
    local function box(last) return C.textbox(theme, table.concat(words, " ", first, last), width, size) end
    if box(#words):getSize().h <= h then return box(#words), #words + 1 end
    local lo, hi = first, #words
    while lo < hi do
        local mid = math.floor((lo + hi + 1) / 2)
        if box(mid):getSize().h <= h then lo = mid else hi = mid - 1 end
    end
    if lo < first then return nil, first end
    -- not below the first word: one word always goes, or the page would be empty
    if box(lo):getSize().h > h and lo == first then return box(first), first + 1 end
    return box(lo), lo + 1
end

--- Pagine: la trama a pezzi, poi il gruppo dei dati (sulla stessa pagina se c'è posto).
function Details:paginate(w, h)
    local theme = self.app.theme
    local pad = C.px(20)
    local width = w - pad * 2
    local size = 18
    local words = {}
    for word in (self.entry.description or ""):gsub("%s+", " "):gmatch("%S+") do words[#words + 1] = word end
    local pages = {}
    local page, used = {}, 0
    local function push(widget)
        page[#page + 1] = widget
        used = used + widget:getSize().h
    end
    local function new_page()
        pages[#pages + 1] = page
        page, used = {}, 0
    end
    if #words > 0 then
        local caption = C.group_header(theme, w, "Trama")
        local i = 1
        while i <= #words do
            if #page == 0 then push(caption) end
            local box, nxt = fit_words(theme, words, i, width, h - used - C.px(8), size)
            if not box then new_page() else
                push(C.hgroup({ C.hspace(pad), box }))
                i = nxt
                if i <= #words then new_page() end
            end
        end
        push(C.vspace(C.px(8)))
    end
    local facts = self:facts_widget(w)
    if facts then
        if #page > 0 and used + facts:getSize().h > h then new_page() end
        push(facts)
    end
    if #page > 0 then new_page() end
    return pages
end

function Details:build(w, h)
    local theme = self.app.theme
    local ph = C.px(48)
    local pages = self:paginate(w, h)
    if #pages > 1 then pages = self:paginate(w, h - ph) end
    if #pages == 0 then
        return C.empty_state(theme, w, h, "Nessun dettaglio", "La fonte non ha fornito trama né dati per questa serie.")
    end
    self.pages = #pages
    if self.page > self.pages then self.page = self.pages end
    local body = C.top(w, #pages > 1 and h - ph or h, C.vgroup(pages[self.page]))
    if #pages == 1 then return body end
    return C.vgroup({ body, C.pager(theme, w, self.page, self.pages, function(p) self.page = p self.app:refresh("flip") end) })
end

return Details
