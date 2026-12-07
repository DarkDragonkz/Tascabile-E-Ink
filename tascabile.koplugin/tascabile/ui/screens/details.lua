--[[--
Trama e dettagli di una serie, in una pagina di Tascabile (prima era la finestra di
testo di KOReader): titolo con «indietro», la trama a pagine (scorrimento o frecce,
niente scorrimento inerziale) e sotto i dati della serie in un gruppo.

§26 (TE-061, TE-062): le pagine si compongono sulle altezze misurate dei pezzi.
Una trama breve lascia il resto della pagina ai dati; una lunga continua nelle
pagine seguenti; i dati si dividono riga per riga (mai un blocco intero spostato
alla pagina dopo, che lasciava mezza pagina vuota, né un blocco più alto della
pagina, che finiva sotto la barra). Il carattere resta quello normale.
]]

local C = require("tascabile/ui/components")
local text = require("tascabile/util/text")

local Details = {}
Details.__index = Details

function Details.new(app, entry, source)
    return setmetatable({ app = app, entry = entry, source = source, title = "Trama e dettagli", page = 1 }, Details)
end

--- Il titolo della serie resta riconoscibile: in alto, con «Trama e dettagli»
-- sotto nello stile Mela (negli altri stili solo il titolo della serie).
function Details:top_bar()
    return { title = self.entry.title or self.title, subtitle = self.title }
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
    add("Stato", text.status_label(e.status))
    add("Fonte", self.source and self.source.name or "File locali")
    add("Lingua", e.lang == "it" and "Italiano" or (e.lang == "en" and "Inglese" or e.lang))
    add(e.kind == "comic" and "Numeri" or "Capitoli", e.chapter_count and text.thousands(e.chapter_count))
    if e.completed_count and e.chapter_count then add("Letti", text.thousands(e.completed_count) .. " di " .. text.thousands(e.chapter_count)) end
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

--- Riga dei dati: etichetta grigia sopra, valore sotto (anche su più righe).
-- `value` può essere un widget già misurato (un pezzo di un valore lungo).
function Details:fact_row(w, label, value)
    local theme = self.app.theme
    local pad = C.px(16)
    if type(value) == "string" then value = C.textbox(theme, value, C.group_inner_w(w) - pad * 2, 17) end
    return C.vgroup({
        C.vspace(C.px(10)),
        C.hgroup({ C.hspace(pad), C.text(theme, label, 14, { color = theme.text2 }) }),
        C.vspace(C.px(2)),
        C.hgroup({ C.hspace(pad), value }),
        C.vspace(C.px(10)),
    })
end

function Details:fact_rows(w)
    local rows = {}
    for _, f in ipairs(self:facts()) do rows[#rows + 1] = self:fact_row(w, f.label, f.value) end
    return rows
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

--- Pagine: la trama a pezzi, poi i dati, divisi tra le pagine riga per riga
-- (ogni pagina ha il suo gruppo con l'intestazione «Dettagli»).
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
    -- the details: whole rows while they fit; a value taller than the space left
    -- (some sources list long alternative titles) goes on word by word, «(segue)»
    local facts = self:facts()
    local caption = C.group_header(theme, w, "Dettagli")
    local cap_h = caption:getSize().h
    local value_w = C.group_inner_w(w) - C.px(32)
    local i = 1
    local taken, group = {}, nil
    local function close_group()
        if group then push(C.vgroup({ caption, group })) end
        taken, group = {}, nil
    end
    while i <= #facts do
        local f = facts[i]
        local row = self:fact_row(w, f.label, f.value)
        taken[#taken + 1] = row
        local try = C.group(theme, w, taken)
        if used + cap_h + try:getSize().h <= h then
            group = try
            i = i + 1
        else
            taken[#taken] = nil
            -- room left for a piece of this value: the group without it, the label and margins
            local probe = {}
            for k, r in ipairs(taken) do probe[k] = r end
            probe[#probe + 1] = self:fact_row(w, f.label, "x")
            local base = C.group(theme, w, probe):getSize().h - C.textbox(theme, "x", value_w, 17):getSize().h
            local room = h - used - cap_h - base
            local value_words = {}
            for word in f.value:gmatch("%S+") do value_words[#value_words + 1] = word end
            local box, nxt
            if room > C.px(60) then box, nxt = fit_words(theme, value_words, 1, value_w, room, 17) end
            if box and nxt > 1 then
                taken[#taken + 1] = self:fact_row(w, f.label, box)
                group = C.group(theme, w, taken)
                close_group()
                facts[i] = { label = f.label:gsub(" %(segue%)$", "") .. " (segue)",
                    value = table.concat(value_words, " ", nxt) }
                if nxt > #value_words then i = i + 1 end
                new_page()
            elseif #page > 0 or group then
                close_group()
                new_page()
            else
                -- nothing fits even on an empty page (never seen): the row alone
                taken[#taken + 1] = row
                group = C.group(theme, w, taken)
                i = i + 1
                close_group()
                new_page()
            end
        end
    end
    close_group()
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
