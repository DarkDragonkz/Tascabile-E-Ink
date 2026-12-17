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
        self.app:refresh("page")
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

--- 0.45.0 («Mela × giornale»): etichetta in maiuscoletto grigio sopra, valore con le
-- grazie sotto; i dati brevi stanno a due a due sulla stessa riga.
Details.VALUE_SIZE = 17

--- Etichetta di sezione (G-3, 0.46.0): quadratino, maiuscoletto e riga, come Esplora.
-- `no_rule`: above a group, which has its own top line (no double line).
function Details:caption(w, label, no_rule)
    local pad = C.page_pad(C.px(20))
    return C.vgroup({ C.vspace(C.px(12)), C.hgroup({ C.hspace(pad), C.section_label(self.app.theme, w - pad * 2, label,
        nil, nil, nil, { no_rule = no_rule }) }),
        C.vspace(C.px(6)) }, "left")
end

--- Valore di un dato nel carattere dei titoli, largo `width`.
function Details:value_box(s, width)
    return C.textbox(self.app.theme, s, width, Details.VALUE_SIZE, { font = C.style.title_font })
end

--- Una colonna di dato: etichetta sopra, valore sotto (anche su più righe).
-- `value` può essere un widget già misurato (un pezzo di un valore lungo).
function Details:fact_cell(label, value, width)
    local theme = self.app.theme
    if type(value) == "string" then value = self:value_box(value, width) end
    return C.vgroup({
        C.label_text(theme, C.upper(label), 12, { color = theme.text2, max_width = width }),
        C.vspace(C.px(3)),
        value,
    }, "left")
end

--- Riga dei dati: uno o due dati (`pair`: il secondo, su metà riga ciascuno).
function Details:fact_row(w, label, value, pair)
    local pad = C.px(16)
    local inner = C.group_inner_w(w) - pad * 2
    local body
    if pair then
        local gap = C.px(20)
        local half = math.floor((inner - gap) / 2)
        local a = self:fact_cell(label, value, half)
        local b = self:fact_cell(pair.label, pair.value, inner - gap - half)
        local hh = math.max(a:getSize().h, b:getSize().h)
        -- the left column is half wide whatever its text, so the right one lines up
        body = C.hgroup({ C.top(half, hh, a), C.hspace(gap), b }, "top")
    else
        body = self:fact_cell(label, value, inner)
    end
    return C.vgroup({ C.vspace(C.px(10)), C.hgroup({ C.hspace(pad), body }), C.vspace(C.px(10)) })
end

--- Dati brevi a due a due: un dato è breve se il valore entra in mezza riga
-- (Generi e Altri titoli mai: sono elenchi).
function Details:pairs(facts, w)
    local theme = self.app.theme
    local inner = C.group_inner_w(w) - C.px(32)
    local half = math.floor((inner - C.px(20)) / 2)
    local function short(f)
        if not f or f.label == "Generi" or f.label == "Altri titoli" then return false end
        return C.title_text(theme, f.value, Details.VALUE_SIZE):getSize().w <= half
            and C.label_text(theme, C.upper(f.label), 12):getSize().w <= half
    end
    local out, i = {}, 1
    while i <= #facts do
        local f = facts[i]
        if short(f) and short(facts[i + 1]) then
            out[#out + 1] = { label = f.label, value = f.value, pair = facts[i + 1] }
            i = i + 2
        else
            out[#out + 1] = f
            i = i + 1
        end
    end
    return out
end

--- Parole della trama che entrano in `h` a partire dalla parola `first`
-- (ricerca binaria sull'altezza del testo). Restituisce il widget e l'indice seguente.
local function fit_words(theme, words, first, width, h, size, font)
    local function box(last) return C.textbox(theme, table.concat(words, " ", first, last), width, size, { font = font }) end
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

--- G-9 (0.46.0): la riga `i` non entra nello spazio che resta (`room`): una riga dopo
-- che ci entra prende il suo posto, e lei va alla pagina dopo. Prima la pagina 1 restava
-- con Autore e Stato e poi spazio vuoto, con il resto a pagina 2. Restituisce true se
-- ne ha spostata una.
function Details:pull_fitting(facts, i, w, taken, room)
    local theme = self.app.theme
    for j = i + 1, #facts do
        local f = facts[j]
        local probe = {}
        for k, r in ipairs(taken) do probe[k] = r end
        probe[#probe + 1] = self:fact_row(w, f.label, f.value, f.pair)
        if C.group(theme, w, probe):getSize().h <= room then
            table.remove(facts, j)
            table.insert(facts, i, f)
            return true
        end
    end
    return false
end

--- Pagine: la trama a pezzi, poi i dati, divisi tra le pagine riga per riga
-- (ogni pagina ha il suo gruppo con l'intestazione «Dettagli»).
function Details:paginate(w, h)
    local theme = self.app.theme
    local pad = C.page_pad(C.px(20))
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
        -- G-3 (0.46.0): the labels of the other pages (accent square, rule)
        local caption = self:caption(w, "Trama")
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
    local raw = self:facts()
    local ok_pairs, facts = pcall(self.pairs, self, raw, w)
    if not ok_pairs then facts = raw end -- an error: one fact per row, as before the pairs
    local caption = self:caption(w, "Dettagli", true)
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
        local row = self:fact_row(w, f.label, f.value, f.pair)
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
            local base = C.group(theme, w, probe):getSize().h - self:value_box("x", value_w):getSize().h
            local room = h - used - cap_h - base
            local value_words = {}
            for word in f.value:gmatch("%S+") do value_words[#value_words + 1] = word end
            local box, nxt
            -- a pair of short facts never splits: it goes to the next page whole
            if room > C.px(60) and not f.pair then
                box, nxt = fit_words(theme, value_words, 1, value_w, room, Details.VALUE_SIZE, C.style.title_font)
            end
            if box and nxt > 1 then
                taken[#taken + 1] = self:fact_row(w, f.label, box)
                group = C.group(theme, w, taken)
                close_group()
                facts[i] = { label = f.label:gsub(" %(segue%)$", "") .. " (segue)",
                    value = table.concat(value_words, " ", nxt) }
                if nxt > #value_words then i = i + 1 end
                new_page()
            elseif #page > 0 or group then
                -- G-9 (0.46.0): a later row that fits takes this place; this one waits
                if not self:pull_fitting(facts, i, w, taken, h - used - cap_h) then
                    close_group()
                    new_page()
                end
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
    return C.vgroup({ body, C.pager(theme, w, self.page, self.pages, function(p) self.page = p self.app:refresh("page") end) })
end

return Details
