--[[--
Scheda della serie: copertina, metadati, azioni principali ed elenco dei
capitoli paginato con lo stato di ognuno (letto, non letto, parziale,
scaricato, in download), ordine crescente/decrescente e selezione multipla.

I dati in libreria sono mostrati subito (anche offline); la fonte viene
interrogata solo se mancano i capitoli o sono più vecchi di 30 minuti, oppure
con "Aggiorna informazioni".
]]

local Bridge = require("tascabile/reader/bridge")
local Bulk = require("tascabile/ui/bulk")
local C = require("tascabile/ui/components")
local Grid = require("tascabile/ui/grid")
local Library = require("tascabile/storage/library")
local Logos = require("tascabile/ui/logos")
local Works = require("tascabile/storage/works")
local ChapterStatus = require("tascabile/ui/chapter_status")
local NetStatus = require("tascabile/network/status")
local Registry = require("tascabile/sources/registry")
local Resume = require("tascabile/ui/resume")
local Style = require("tascabile/ui/style")
local fs = require("tascabile/util/fs")
local text = require("tascabile/util/text")

local Series = {}
Series.__index = Series

local STALE_SECONDS = 30 * 60

function Series.new(app, item)
    local ctx = app.ctx
    local key = item.key
    -- make sure the series exists in the library index (progress and downloads need it)
    local entry = ctx.library:get(key) or ctx.library:upsert({
        key = key, source = item.source, id = item.id, title = item.title,
        cover_url = item.cover_url, kind = item.kind, lang = item.lang, adult = item.adult,
    })
    local self = setmetatable({
        app = app, key = key, entry = entry, page = 1, at_home = true,
        loading = false, error = nil, selecting = false, selected = {},
        description_open = false,
        -- chapter filter: all, unread, downloaded, new (Novità opens on "new")
        filter = Series.FILTER_LABELS[app.chapter_filter or ""] and app.chapter_filter or "all",
    }, Series)
    app.chapter_filter = nil
    self.title = entry.title
    self.source = entry.source ~= "local" and ctx:source(entry.source) or nil
    self.gone = ctx:gone(entry.source)
    return self
end

function Series:on_leave()
    local app = self.app
    self.left = true
    if self.queue_listener then
        app.ctx.queue:off_change(self.queue_listener)
        self.queue_listener = nil
    end
    -- closing Tascabile (or opening the reader): App:close saves once for everyone
    if app.closing then return end
    app:save_ctx()
end

function Series:on_enter()
    if not self.queue_listener then
        self.queue_listener = self.app.ctx.queue:on_change(function() self.app:refresh_soon(self) end)
    end
    local data = self.app.ctx.library:chapter_data(self.key)
    local stale = not data.fetched_at or (os.time() - data.fetched_at) > STALE_SECONDS
    if self.source and (#data.chapters == 0 or stale or not self.entry.description) then
        -- with chapters already saved the refresh is silent offline (no Wi-Fi prompt)
        self:fetch({ quiet = #data.chapters > 0 })
    end
end

--- Ritorno dalla lettura (App:restore): stessa pagina, filtro e selezione; i
-- progressi nuovi si vedono al disegno. Una richiesta alla fonte annullata alla
-- chiusura riparte solo se serve (on_enter).
function Series:on_restore()
    self.loading = false
    self.header_cache = nil
    -- back from the reader on the opening page: it starts at the chapter to read now
    if self.at_home then self.home_id = nil end
    self:on_enter()
end

function Series:fetch(opts)
    if not self.source or self.loading then return end
    -- the answer belongs to this source, even if the page shows another one by then
    local app, source, id, key = self.app, self.source, self.entry.id, self.key
    self.loading = true
    self.error = nil
    self.wait_since = os.time()
    local gen = (self.net_gen or 0) + 1
    self.net_gen = gen
    app:online(function()
        if self.left or self.net_gen ~= gen then self.loading = false return end
        self.loading, self.error = true, nil
        app:task(self, function() return source:series(id) end, function(result, err)
            if self.net_gen ~= gen or self.key ~= key then return end -- another source, or «Annulla»
            self.loading = false
            if not result then
                self.error = err
            else
                local lib = app.ctx.library
                local chapters = result.chapters
                -- the count comes from the saved list (set_chapters): an empty list
                -- from the source must not zero it next to the chapters kept (T-10)
                result.chapters, result.chapter_count = nil, nil
                lib:upsert(result)
                local _, why = lib:set_chapters(key, chapters or {})
                if app:save_data(lib) and why == "empty" then
                    app:notice("La fonte non ha restituito " .. self:unit() .. ": resta l'elenco salvato.", 4)
                end
                self.entry = lib:get(key)
                self.title = self.entry.title
            end
            self.header_cache = nil
            app:refresh_if_current(self)
        end)
    end, function(err)
        -- offline: the library's data stays on screen, with a way to retry
        self.loading, self.error = false, err
    end, opts)
end

--- X-2: «Annulla» sull'aggiornamento: resta l'elenco salvato; senza capitoli lo dice,
-- con «Riprova».
function Series:cancel_fetch()
    self.app:cancel_tasks(self)
    self.net_gen = (self.net_gen or 0) + 1
    self.loading = false
    if #self.app.ctx.library:chapter_data(self.key).chapters == 0 then self.error = C.cancelled() end
    self.header_cache = nil
    self.app:refresh_if_current(self)
end

function Series:top_bar()
    if self.selecting then
        -- A-9: the name under each button (S-14), and «Non letti» for a group too
        return {
            title = self:selected_count() .. " selezionati",
            keep_height = true,
            actions = {
                { icon = "download", label = "Scarica", callback = function() self:download_selected() end },
                { icon = "delete", label = "Elimina", callback = function() self:delete_selected() end },
                { icon = "check", label = "Letti", callback = function() self:mark_selected(true) end },
                { icon = "book", label = "Non letti", callback = function() self:mark_selected(false) end },
                { icon = "close", label = "Fine", callback = function() self.selecting = false self.selected = {} self.app:refresh() end },
            },
        }
    end
    -- one secondary entry point ("…"). 0.45.0: the series title in the bar on every
    -- page, large (page 1 had an empty bar over a title of its own: white space)
    -- keep_height: the bar is as tall on page 1 as on the others, so the rows per
    -- page never depend on the page (N-01/N-02)
    -- G-2 (0.46.0): inside LibriMela the head of its other pages (components.lm_series_head:
    -- title 42 down to 30, then «…»); outside, 30 down to 24, then «…»
    return { title = self.entry.title, title_size = Series.TITLE_SIZE, min_title_size = 24, keep_height = true,
             -- T-3 (0.48.0): on the opening page the title is beside the cover, the bar
             -- says where one came from and the source
             crumb = self:on_home_page() and { back = self:back_label(), tag = self:source_tag() } or nil,
             actions = { { icon = "more", callback = function() self:more_menu() end } } }
end

local CHAPTER_WORDS = { [""] = true, cap = true, capitolo = true, ch = true, chapter = true, issue = true, n = true }

--- Capitolo cercato: numero esatto, altrimenti il più vicino; un testo si confronta prima
-- con etichetta e titolo. Restituisce la posizione nell'elenco mostrato.
function Series.find_chapter(list, query)
    query = text.trim(tostring(query or "")):lower():gsub(",", ".")
    if query == "" then return nil end
    -- «12», «#12», «cap. 12»: a number; «annual 2025»: the words first, then the number
    local word, digits = query:match("^(%a*)%.?%s*#?%s*(%d+%.?%d*)$")
    local n = digits and CHAPTER_WORDS[word] and tonumber(digits)
    if not n then
        for i, ch in ipairs(list) do
            local hay = ((ch.label or "") .. " " .. (ch.title or "")):lower()
            if hay:find(query, 1, true) then return i, true end
        end
        n = text.first_number(query)
    end
    if n then
        local best, best_d
        for i, ch in ipairs(list) do
            if ch.number then
                local d = math.abs(ch.number - n)
                if not best_d or d < best_d then best, best_d = i, d end
                if d == 0 then return i, true end
            end
        end
        if best then return best, false end
        -- no numbered chapter at all: «12» finds «Prologue 12»
        for i, ch in ipairs(list) do
            local hay = " " .. ((ch.label or "") .. " " .. (ch.title or "")) .. " "
            if digits and hay:find("%D" .. digits:gsub("%.", "%%.") .. "%D") then return i, true end
        end
    end
    return nil
end

-- T-2 (0.48.0): the list opens at the chapter being read. The opening page (the one with
-- the magazine top, `first_rows` rows) starts there; the pages before and after it have
-- `rest_rows` rows each (the very first one may be shorter).

--- Posizione del capitolo da cui parte la pagina d'apertura: quello proposto da
-- «Continua»; 1 per una serie mai iniziata. Si sceglie all'apertura (e al ritorno dalla
-- lettura) e resta quello, così le pagine non si spostano mentre si sfoglia.
function Series:home_index(list)
    if self.home_id == nil and #list > 0 then
        local r = self.app.ctx.library:resume(self.key)
        self.home_id = r and r.chapter and r.action ~= "start" and r.chapter.id or false
    end
    if self.home_id then
        for i, ch in ipairs(list) do if ch.id == self.home_id then return i end end
    end
    return 1
end

--- Prima riga della pagina d'apertura (mai mezza vuota in fondo all'elenco) e il suo
-- numero di pagina, con `n` capitoli mostrati.
function Series:home_start(n)
    return math.max(1, math.min(self._home_index or 1, n - (self.first_rows or 3) + 1))
end

function Series:home_page(n)
    return 1 + math.ceil((self:home_start(n) - 1) / (self.rest_rows or 10))
end

--- Pagina che contiene la posizione `index` dell'elenco di `n` capitoli.
function Series:page_of(index, n)
    n = n or #(self:chapters())
    local first, rest = self.first_rows or 3, self.rest_rows or 10
    local start, home = self:home_start(n), self:home_page(n)
    if index < start then return home - math.ceil((start - index) / rest) end
    if index < start + first then return home end
    return home + 1 + math.floor((index - start - first) / rest)
end

--- La pagina mostrata è quella d'apertura (con la parte alta da rivista)?
function Series:on_home_page()
    return self.at_home or self._side or self.page == self._home_page
end

--- Torna alla pagina d'apertura, scelta di nuovo dal capitolo in lettura.
function Series:reset_home()
    self.at_home, self.home_id = true, nil
    self.page, self.anchor_id = 1, nil
end

--- "Vai al capitolo": porta alla pagina del capitolo e lo evidenzia (▶).
function Series:ask_chapter()
    local list = self:chapters()
    if #list == 0 then return self.app:notice("Nessun " .. self:unit(1) .. " da cercare") end
    local nums = {}
    for _, ch in ipairs(list) do if ch.number then nums[#nums + 1] = ch.number end end
    table.sort(nums)
    -- N-15: the range of the numbers, and how many chapters have none (an extra, a
    -- oneshot): «da 1 a 358» for 359 chapters looked like a chapter was missing
    local hint = "Numero o titolo"
    if #nums > 0 then
        -- the count says it all: «da 1 a 358 · 359 capitoli» (an extra, a repeated number)
        hint = string.format("Numero da %s a %s · %d %s", text.number_label(nums[1]), text.number_label(nums[#nums]),
            #list, text.units(self.entry.kind, #list))
        local unnumbered = #list - #nums
        if unnumbered > 0 then hint = hint .. string.format(", %d senza numero", unnumbered) end
    end
    C.ask("Vai al " .. self:unit(1), hint, "Vai", function(value)
        local index, exact = Series.find_chapter(list, value)
        if not index then return self.app:notice("Nessun " .. self:unit(1) .. " trovato") end
        self:go_to(list[index].id)
        if not exact then self.app:notice(text.unit_word(self.entry.kind) .. " più vicino: " .. text.chapter_label(list[index].label or "")) end
    end)
end

--- Porta alla pagina del capitolo `id` e lo evidenzia (▶). La pagina si calcola
-- in build(), con le righe per pagina appena misurate.
function Series:go_to(id)
    local list = self:chapters()
    local visible = false
    for _, ch in ipairs(list) do if ch.id == id then visible = true break end end
    if not visible then self.filter = "all" end
    self.highlight = id
    self.goto_id = id
    self.app:refresh("flip")
end

--- "In lettura": il capitolo proposto da Continua (o l'ultimo aperto).
function Series:show_current()
    local info = self:resume_info()
    local id = info.chapter and info.chapter.id or (self.entry.last_chapter and self.entry.last_chapter.id)
    if not id or not self.app.ctx.library:find_chapter(self.key, id) then
        return self.app:notice("Nessun " .. self:unit(1) .. " in lettura")
    end
    self:go_to(id)
end

--- Ordine "Recenti" (dal più recente) / "Dal primo"; resta visibile il capitolo in lettura.
function Series:toggle_order()
    local s = self.app.ctx.settings
    s:set("chapter_order", s:get("chapter_order") == "desc" and "asc" or "desc")
    self.app:save_data(s)
    local info = self:resume_info()
    if info.chapter then
        self.goto_id = info.chapter.id
    else
        self:reset_home()
    end
    self.app:refresh("flip")
end

--- Elimina CBZ della serie: già letti, tutti, oppure una selezione (conferme con
-- numero e spazio liberato: ui/bulk.lua). La cache della lettura online è a parte.
function Series:delete_menu()
    local app, lib, queue = self.app, self.app.ctx.library, self.app.ctx.queue
    local function is_read(_, id) return lib:is_read(self.key, id) end
    local read_n = queue:count_downloads(self.key, is_read)
    local all_n = queue:count_downloads(self.key)
    if all_n == 0 then return app:notice("Nessun " .. self:unit(1) .. " scaricato in questa serie") end
    app:menu("Elimina " .. self:unit() .. " scaricati", {
        { text = "Già letti (" .. read_n .. ")", enabled = read_n > 0, callback = function()
            Bulk.delete_downloads(app, self.key, is_read, self:unit(read_n) .. (read_n == 1 and " già letto" or " già letti"))
        end },
        { text = "Tutti gli scaricati (" .. all_n .. ")", callback = function()
            Bulk.delete_downloads(app, self.key, nil)
        end },
        { text = "Seleziona " .. self:unit() .. "…", callback = function() self.selecting = true app:refresh() end },
    })
end

function Series:delete_selected()
    local selected = self.selected
    Bulk.delete_downloads(self.app, self.key, function(_, id) return selected[id] ~= nil end, nil, function()
        self.selecting, self.selected = false, {}
    end)
end

-- ----------------------------------------------------------------- dati --

Series.FILTERS = { "all", "unread", "downloaded", "new" }
Series.FILTER_LABELS = { all = "Tutti", unread = "Non letti", downloaded = "Scaricati", new = "Nuovi" }

--- Il capitolo passa il filtro? "downloaded" vuol dire un file che c'è davvero.
function Series:passes(ch, data)
    local f = self.filter or "all"
    if f == "all" then return true end
    if f == "unread" then return not data.read[ch.id] end
    if f == "new" then return data.new and data.new[ch.id] and true or false end
    if f == "downloaded" then return self.app.ctx.library:download(self.key, ch.id) ~= nil end
    return true
end

--- Capitoli mostrati (filtro e ordine applicati) e dati dei capitoli. Il secondo
-- valore è il numero totale, senza filtro.
function Series:chapters()
    local data = self.app.ctx.library:chapter_data(self.key)
    local list = {}
    for _, ch in ipairs(data.chapters) do
        if self:passes(ch, data) then list[#list + 1] = ch end
    end
    if self.app.ctx.settings:get("chapter_order") == "desc" then
        local n = #list
        for i = 1, math.floor(n / 2) do list[i], list[n - i + 1] = list[n - i + 1], list[i] end
    end
    return list, data, #data.chapters
end

--- Cambia filtro dei capitoli; resta visibile il capitolo in lettura se è nel filtro.
function Series:set_filter(f)
    if f == self.filter then return end
    self.filter = f
    self:reset_home()
    self.app:refresh("flip")
end

--- "Dettagli": trama e metadati estesi in una pagina propria (screens/details.lua),
-- fuori dalla scheda per lasciare posto ai capitoli.
function Series:show_details()
    local Details = require("tascabile/ui/screens/details")
    self.app:push(Details.new(self.app, self.entry, self.source))
end

function Series:selected_count()
    local n = 0
    for _ in pairs(self.selected) do n = n + 1 end
    return n
end

--- Dove riprendere (regola unica di Library:resume, testi di ui/resume).
function Series:resume_info()
    return Resume.describe(self.app.ctx.library:resume(self.key), self.entry)
end

--- Capitolo da cui partire per "Prossimi N": quello proposto da Continua.
function Series:next_to_read()
    local info = self:resume_info()
    return info.enabled and info.chapter or nil
end

-- -------------------------------------------------------------- azioni --

function Series:read(chapter)
    local ok, err = Bridge.read(self.app.ctx, self.key, chapter.id, { app = self.app })
    if not ok and err then self.app:alert(err) end
end

function Series:toggle_library()
    local lib = self.app.ctx.library
    if self.entry.in_library then
        Bulk.remove_from_library(self.app, self.key)
    else
        lib:add(self.key)
        if self.app:save_data(lib) then self.app:notice("Aggiunta alla Libreria") end
        self.app:refresh()
    end
end

--- «1 capitolo in coda», «3 capitoli in coda» (U-17: era «1 capitoli»); per un
-- fumetto «1 numero», «3 numeri» (S-07).
function Series.queued_text(n, kind)
    return n .. " " .. text.units(kind, n) .. " in coda"
end

--- S-07: «capitoli» o «numeri» (`n` 1: al singolare) per il tipo di questa serie.
function Series:unit(n)
    return text.units(self.entry and self.entry.kind, n or 2)
end

function Series:enqueue(ids)
    if #ids == 0 then return self.app:notice("Nessun " .. self:unit(1) .. " da scaricare") end
    local ctx = self.app.ctx
    self.app:online(function()
        local added, err = ctx.queue:enqueue(self.key, ids)
        if err then
            self.app:notice(err)
        elseif ctx.queue.paused then
            self.app:notice(Series.queued_text(added, self.entry.kind) .. " (coda in pausa: riprendila da Download)", 3)
        else
            self.app:notice(Series.queued_text(added, self.entry.kind))
        end
        self.app:refresh()
    end)
end

function Series:download_menu()
    if self.gone then return self.app:notice(Registry.gone_message(self.entry.source)) end
    if not self.source then return self.app:notice("Serie locale: i file sono già sul dispositivo") end
    local lib = self.app.ctx.library
    local data = lib:chapter_data(self.key)
    local function pick(filter, limit, from_id)
        local ids = {}
        local start = false
        local next_ch = self:next_to_read()
        from_id = from_id or (next_ch and next_ch.id)
        for _, ch in ipairs(data.chapters) do
            if ch.id == from_id then start = true end
            if filter(ch, start) and not lib:download(self.key, ch.id) then ids[#ids + 1] = ch.id end
            if limit and #ids >= limit then break end
        end
        return ids
    end
    local items = {}
    -- after "Vai al capitolo": download from the chapter that was found
    local marked = self.highlight and lib:find_chapter(self.key, self.highlight)
    if marked then
        for _, n in ipairs({ 5, 10, 25 }) do
            items[#items + 1] = { text = string.format("%d da %s", n, marked.label or ""), callback = function()
                self:enqueue(pick(function(_, s) return s end, n, marked.id))
            end }
        end
    end
    items[#items + 1] = { text = "Prossimi 5 da leggere", callback = function() self:enqueue(pick(function(ch, s) return s and not data.read[ch.id] end, 5)) end }
    items[#items + 1] = { text = "Prossimi 10 da leggere", callback = function() self:enqueue(pick(function(ch, s) return s and not data.read[ch.id] end, 10)) end }
    for _, it in ipairs({
        { text = "Tutti i non letti", callback = function() self:enqueue(pick(function(ch) return not data.read[ch.id] end)) end },
        -- S-03: deletes nothing, so at once; the notice says how many went in the queue
        { text = "Tutti (" .. #data.chapters .. ")", callback = function() self:enqueue(pick(function() return true end)) end },
        { text = "Seleziona " .. self:unit() .. "…", callback = function() self.selecting = true self.app:refresh() end },
    }) do items[#items + 1] = it end
    self.app:menu("Scarica " .. text.units(self.entry.kind, 2), items)
end

function Series:download_selected()
    local ids = {}
    for _, ch in ipairs(self.app.ctx.library:chapter_data(self.key).chapters) do
        if self.selected[ch.id] then ids[#ids + 1] = ch.id end
    end
    self.selecting, self.selected = false, {}
    self:enqueue(ids)
end

--- A-8: un cambio di letture in blocco, subito (S-03) e con «Annulla» nell'avviso
-- (ui/undo.lua): Libreria e coda AniList tornano come prima.
function Series:mark_reads(change, message)
    local app, lib = self.app, self.app.ctx.library
    require("tascabile/ui/undo").reads(app.ctx, self.key, change, message, {
        app = app, save = function() return app:save_data(lib) end,
        on_change = function() app:refresh() end,
    })
    app:refresh()
end

function Series:mark_all(value)
    local lib = self.app.ctx.library
    self:mark_reads(function() lib:set_read_upto(self.key, nil, value) end,
        "Tutti i " .. self:unit() .. " segnati come " .. (value and "letti" or "non letti"))
end

function Series:mark_selected(value)
    local lib = self.app.ctx.library
    local ids = {}
    for id in pairs(self.selected) do ids[#ids + 1] = id end
    self.selecting, self.selected = false, {}
    if #ids == 0 then return self.app:refresh() end
    self:mark_reads(function() lib:set_read_many(self.key, ids, value) end, #ids .. " " .. self:unit(#ids) .. " segnat" .. (#ids == 1 and "o" or "i") .. " come "
        .. (value and "lett" or "non lett") .. (#ids == 1 and "o" or "i"))
end

--- Stato di lettura; per una serie fuori dalla Libreria è anche il modo di
-- aggiungerla (N-10: «+ Libreria» apre questa scelta invece di aggiungere senza
-- dire nulla, e un avviso conferma dove è finita).
function Series:status_menu()
    local lib = self.app.ctx.library
    local adding = not self.entry.in_library
    local items = {}
    for _, status in ipairs(Library.STATUSES) do
        local mark = (not adding and self.entry.reading_status == status) and "✓ " or ""
        items[#items + 1] = { text = mark .. Library.STATUS_LABELS[status], callback = function()
            lib:set_status(self.key, status)
            if self.app:save_data(lib) and adding then self.app:notice("Aggiunta alla Libreria · " .. Library.STATUS_LABELS[status]) end
            self.app:refresh()
        end }
    end
    if not adding then
        items[#items + 1] = { text = "Togli dalla Libreria", callback = function() self:toggle_library() end }
    end
    self.app:menu(adding and "Aggiungi alla Libreria come…" or "Stato di lettura", items)
end

function Series:collections_menu()
    local app, lib = self.app, self.app.ctx.library
    local items = {}
    for _, name in ipairs(lib:collections()) do
        local inside = self.entry.collections and self.entry.collections[name]
        items[#items + 1] = { text = (inside and "✓ " or "") .. name, callback = function()
            lib:set_in_collection(self.key, name, not inside)
            app:save_data(lib)
            app:refresh()
        end }
    end
    items[#items + 1] = { text = "+ Nuova raccolta…", callback = function()
        app:prompt("Nuova raccolta", "", "Nome", "Crea", function(name)
            local ok, err = lib:create_collection(name)
            if not ok then return app:notice("Raccolta non creata: " .. tostring(err)) end
            lib:set_in_collection(self.key, require("tascabile/util/text").trim(name), true)
            app:save_data(lib)
            app:refresh()
        end)
    end }
    app:menu("Raccolte", items)
end

--- Menu «…» della scheda: un foglio (Mela o di LibriMela) con le sole voci che
-- valgono per questa serie; quelle che non entrano vanno in «Altre azioni…».
function Series:more_menu()
    local app, lib = self.app, self.app.ctx.library
    local entry = self.entry
    local chapters = lib:chapter_data(self.key).chapters
    local total, done = tonumber(entry.chapter_count) or #chapters, tonumber(entry.completed_count) or 0
    local items = {}
    local function add(label, callback, when)
        if when ~= false then items[#items + 1] = { text = label, callback = callback } end
    end
    add("Scarica " .. self:unit() .. "…", function() self:download_menu() end, self.source ~= nil)
    add("Aggiorna informazioni", function() self:fetch() app:refresh() end, self.source ~= nil)
    add("Fonti e Tracking…", function() self:sources_menu() end, Works.linkable(entry) and true or false)
    add("Ricontrolla la cartella", function() self:rescan() end, self.source == nil and entry.source == "local")
    add("Rileggi dal primo " .. self:unit(1), function()
        -- re-reading is explicit: nothing is marked unread, Continua follows the new position
        self:read(lib:chapter_data(self.key).chapters[1])
    end, chapters[1] ~= nil)
    add("Segna le novità come viste (" .. (entry.new_chapters or 0) .. ")", function()
        lib:mark_new_seen(self.key)
        app:save_data(lib)
        app:refresh()
    end, (entry.new_chapters or 0) > 0)
    add("Stato di lettura…", function() self:status_menu() end)
    add(entry.favorite and "Togli dai preferiti" or "Aggiungi ai preferiti", function()
        lib:set_favorite(self.key, not entry.favorite)
        app:save_data(lib)
        app:refresh()
    end)
    add("Raccolte…", function() self:collections_menu() end)
    -- A-8: at once (S-03), with «Annulla» in the notice
    add("Segna tutto come letto", function() self:mark_all(true) end, total > 0 and done < total)
    add("Segna tutto come non letto", function() self:mark_all(false) end, done > 0)
    add("Elimina " .. self:unit() .. " scaricati…", function() self:delete_menu() end, self.source ~= nil)
    add("Seleziona " .. self:unit() .. "…", function() self.selecting = true app:refresh() end)
    add("Riferimento alla fonte (QR)", function()
        require("tascabile/ui/sheet").qr("Pagina della serie sulla fonte", entry.url, { app = app })
    end, entry.url ~= nil)
    add(entry.in_library and "Togli dalla Libreria" or "Aggiungi alla Libreria", function() self:toggle_library() end)
    app:menu(entry.title, items, { split = true })
end

--- Menu del capitolo (pressione lunga): le azioni dipendono dallo stato del file
-- (N-04/N-05/N-06), e il titolo lo dice.
function Series:chapter_menu(ch)
    local app, lib, queue = self.app, self.app.ctx.library, self.app.ctx.queue
    local read = lib:is_read(self.key, ch.id)
    local state, info = ChapterStatus.get(app.ctx, self.key, ch.id)
    local function done(ok, err)
        if not ok and err then app:notice(err) end
        app:refresh()
    end
    local items = {
        { text = "Leggi", callback = function() self:read(ch) end },
        { text = read and "Segna come non letto" or "Segna come letto", callback = function()
            lib:set_read(self.key, ch.id, not read) app:save_data(lib) app:refresh()
        end },
        { text = "Segna letti fino a qui", callback = function()
            self:mark_reads(function() lib:set_read_upto(self.key, ch.order, true) end,
                "Segnati come letti fino a «" .. text.chapter_label(ch.label or tostring(ch.id)) .. "»")
        end },
    }
    local function add(label, cb) items[#items + 1] = { text = label, callback = cb } end
    if state == "running" or state == "queued" or state == "paused" then
        add("Annulla download", function() queue:cancel(self.key, ch.id) app:refresh() end)
    elseif state == "failed" then
        add("Riprova il download", function() self:enqueue({ ch.id }) end)
        add("Togli dalla coda", function() queue:cancel(self.key, ch.id) app:refresh() end)
    elseif state == "downloaded" then
        add("Elimina il file scaricato", function()
            app:confirm("Eliminare il CBZ di “" .. text.chapter_label(ch.label) .. "”?\nSi libera " .. text.bytes(fs.size(info.path)) ..
                ". Il progresso di lettura resta salvato.", "Elimina", function()
                done(queue:delete_download(self.key, ch.id))
            end, { title = "Elimina download" })
        end)
    elseif state == "cached" then
        -- a copy of the cache becomes a download: no network needed
        add("Conserva sul dispositivo", function()
            local _, err = queue:enqueue(self.key, { ch.id })
            done(err == nil, err)
        end)
        -- S-03: it deletes a file, so it asks
        add("Togli dalla cache", function()
            app:confirm("Togliere dalla cache “" .. text.chapter_label(ch.label) .. "”?\nSi libera " .. text.bytes(fs.size(info.path)) ..
                ". Il progresso di lettura resta salvato; il " .. self:unit(1) .. " si può riaprire online.", "Togli", function()
                done(queue:delete_download(self.key, ch.id))
            end, { title = "Togli dalla cache" })
        end)
    elseif state == "imported" then
        add("Elimina il file importato…", function() self:confirm_delete_imported(ch, info) end)
    elseif state == "missing" or state == "damaged" then
        if self.source then add("Scarica di nuovo", function() Bridge.redownload(app.ctx, self.key, ch.id, { app = app }) end) end
        -- S-03: deletes no file (letture e progressi restano): at once, with a notice
        add("Dimentica il file", function()
            local ok, err = lib:forget_file(self.key, ch.id)
            if ok then app:notice("File dimenticato: il " .. self:unit(1) .. " resta nella serie") end
            done(ok, err or (not ok and "File non dimenticato") or nil)
        end)
    elseif self.source then
        add("Scarica", function() self:enqueue({ ch.id }) end)
    end
    add("Seleziona più " .. self:unit(), function()
        self.selecting = true
        self.selected[ch.id] = true
        app:refresh()
    end)
    local label = ChapterStatus.short(state, { offline = NetStatus.offline(), local_series = self.source == nil and not self.gone,
        gone = self.gone ~= nil })
    -- the menu says the chapter's title, volume and date in full
    local name = text.chapter_label(ch.label)
    if tonumber(ch.volume) then name = name .. " · Vol. " .. text.number_label(tonumber(ch.volume)) end
    if ch.title and ch.title ~= "" and ch.title ~= ch.label then name = name .. " · " .. ch.title end
    if ch.date then name = name .. " · " .. os.date("%d/%m/%Y", ch.date) end
    app:menu(name .. (label and (" · " .. label) or ""), items, { split = true })
end

--- Serie importata: rilegge la cartella (file spostati, aggiunti, dimenticati).
function Series:rescan()
    local n, err = require("tascabile/storage/importer").rescan(self.app.ctx.library, self.key)
    if not n then return self.app:alert(err, "Ricontrolla la cartella") end
    self.entry = self.app.ctx.library:get(self.key)
    self.header_cache = nil
    self.app:notice(n .. (n == 1 and " file trovato" or " file trovati"))
    self.app:refresh()
end

--- Eliminare il file originale di un capitolo importato: conferma specifica, con
-- il nome del file e la cartella, perché non è una copia di Tascabile.
function Series:confirm_delete_imported(ch, info)
    local app = self.app
    local name = info.path:match("([^/]+)$") or info.path
    local folder = info.path:match("^(.*)/[^/]+$") or ""
    app:confirm("Eliminare dal dispositivo il file importato “" .. name .. "”?\n\nCartella: " .. folder ..
        "\nÈ il file originale, non una copia: l'eliminazione non si può annullare (" .. text.bytes(fs.size(info.path)) ..
        "). Il " .. self:unit(1) .. " resta nella serie come file mancante; letture e progressi restano salvati.",
        "Elimina il file", function()
            local ok, err = app.ctx.queue:delete_imported(self.key, ch.id)
            if not ok and err then app:notice(err) end
            app:refresh()
        end, { title = "File importato" })
end

function Series:on_page(delta)
    local total = self:page_count()
    local target = math.max(1, math.min(total, self.page + delta))
    if target ~= self.page then
        self.page = target
        self.at_home = target == self._home_page
        self.anchor_id = nil
        self.app:refresh("page")
    end
end

--- Numero di pagine per `n` capitoli (senza `n`, quelli mostrati).
function Series:page_count(n)
    n = n or #(self:chapters())
    return self:page_of(math.max(1, n), n)
end

--- Prima e ultima posizione della pagina `page` su `total` capitoli.
function Series:page_range(page, total)
    local first, rest = self.first_rows or 3, self.rest_rows or 10
    local start, home = self:home_start(total), self:home_page(total)
    if page == home then return start, math.min(total, start + first - 1) end
    if page < home then
        local e = start - 1 - (home - 1 - page) * rest
        return math.max(1, e - rest + 1), e
    end
    local s = start + first + (page - home - 1) * rest
    return s, math.min(total, s + rest - 1)
end

-- -------------------------------------------------------------- layout --

--- Dati comuni alle intestazioni dei tre stili.
function Series:header_data()
    local app, entry = self.app, self.entry
    local d = { entry = entry }
    d.cover_path = app:cover_path(self, entry.cover_url, Grid.referer_for(entry.source), entry.source)
    d.source_name = self.source and self.source.name
        or (self.gone and (self.gone.name .. " · " .. self.gone.status)) or "File locali"
    d.meta = {}
    if entry.author and entry.author ~= "" then d.meta[#d.meta + 1] = entry.author end
    if entry.artist and entry.artist ~= "" and entry.artist ~= entry.author then d.meta[#d.meta + 1] = "Disegni: " .. entry.artist end
    d.lang = entry.lang == "it" and "Italiano" or (entry.lang == "en" and "Inglese" or nil)
    d.unit = " " .. text.units(entry.kind, entry.chapter_count)
    d.resume = self:resume_info()
    d.next_ch = d.resume.enabled and d.resume.chapter or nil
    d.read_label = d.resume.text
    d.status_label = entry.in_library and ("✓ " .. (Library.STATUS_LABELS[entry.reading_status] or "In libreria")) or "+ Aggiungi alla libreria"
    d.read = function() if d.next_ch then self:read(d.next_ch) end end
    -- no chapter in an imported series: the main button rereads the folder (a
    -- black button that did nothing was there); for an online series it reloads
    -- a source taken out of Tascabile: only downloaded chapters open, so a chapter
    -- to read that is not on the device sends to «Gestisci fonti» instead
    local gone_blocked = self.gone and d.resume.enabled and d.next_ch
        and not self.app.ctx.library:download(self.key, d.next_ch.id)
    if (not d.resume.enabled or gone_blocked) and not self.loading then
        if entry.source == "local" then
            d.read_label, d.read = "Ricontrolla la cartella", function() self:rescan() end
            d.resume = { text = d.read_label, short = d.read_label, enabled = true }
        elseif self.gone and self.gone.unloaded then
            -- 0.40.0: a source that did not load (broken file) comes back with a restart:
            -- nothing to link, the button says why
            d.read_label = "Fonte non caricata"
            d.read = function() self.app:notice(Registry.gone_message(entry.source)) end
            d.resume = { text = d.read_label, short = d.read_label, enabled = true }
        elseif self.gone then
            d.read_label, d.read = "Collega una fonte", function() self:manage_sources() end
            d.resume = { text = d.read_label, short = d.read_label, enabled = true }
        elseif self.source and #self.app.ctx.library:chapter_data(self.key).chapters == 0 then
            d.read_label, d.read = "Carica i " .. self:unit(), function() self:fetch() self.app:refresh() end
            d.resume = { text = d.read_label, short = d.read_label, enabled = true }
        end
    end
    d.status = function() self:status_menu() end
    d.toggle = function() self:toggle_library() end
    return d
end

-- T-3 (0.48.0, interview of 18/12/2026, mockup approved): the top of a series page
-- like a magazine: a medium cover, the large serif title beside it, author · status ·
-- genre, three big numbers and the black «Continua»; a heavy rule; three lines of plot.
-- Only on the opening page (see home_index): the others have the title in the bar.
Series.COVER_SHARE = 0.217 -- 92 of 424 in the mockup
Series.TITLE_SIZE = 30 -- in the top bar of the other pages
Series.HEAD_TITLES = { 28, 25, 22 } -- title beside the cover: two lines at most

--- I tre numeri grandi (T-3): quanti capitoli, quanto si è letto, quanti nuovi (nel
-- colore di richiamo). nil finché non c'è nessun capitolo.
function Series:stats_row(theme, max_w)
    local entry = self.entry
    local data = self.app.ctx.library:chapter_data(self.key)
    local listed = #data.chapters
    local n = (listed > 0 or not self.source) and listed or (tonumber(entry.chapter_count) or 0)
    if n <= 0 then return nil end
    local read = 0
    for _, ch in ipairs(data.chapters) do if data.read[ch.id] then read = read + 1 end end
    -- never «0%» with something read, never «100%» with something left
    local pct = math.floor(read / n * 100)
    if read > 0 then pct = math.max(1, pct) end
    if read < n then pct = math.min(99, pct) end
    local new = tonumber(entry.new_chapters) or 0
    local comic = entry.kind == "comic"
    local cells = {
        { text.thousands(n), comic and (n == 1 and "Numero" or "Numeri") or (n == 1 and "Capitolo" or "Capitoli") },
        { pct .. "%", "Letto" },
    }
    if self.source then cells[3] = { text.thousands(new), new == 1 and "Nuovo" or "Nuovi", new > 0 } end
    local cw = math.floor(max_w / 3)
    local function build(size)
        local row, fits = {}, true
        for i, c in ipairs(cells) do
            local stat = C.stat(theme, c[1], c[2], { size = size, highlight = c[3] })
            local s = stat:getSize()
            if s.w > cw - C.px(4) then fits = false end
            row[i] = C.left(cw, s.h, stat)
        end
        return C.hgroup(row, "top"), fits
    end
    for _, size in ipairs({ 23, 18 }) do
        local row, fits = build(size)
        if fits then return row end
    end
    return nil
end

--- Titolo accanto alla copertina: al massimo due righe, prima più piccolo, poi «…».
function Series:head_title(theme, w)
    local font = C.style.title_font
    local box, two
    for _, size in ipairs(Series.HEAD_TITLES) do
        local opts = { font = font, line_height = 0.05 }
        two = C.textbox(theme, "A\nA", w, size, opts):getSize().h
        box = C.textbox(theme, self.entry.title, w, size, opts)
        if box:getSize().h <= two then return box end
        if box.free then box:free() end
        box = size
    end
    return C.textbox(theme, self.entry.title, w, box, { font = font, line_height = 0.05, height = two })
end

--- «Autore · In corso · Seinen»: l'autore in grassetto. Per una fonte tolta il motivo,
-- a capo se serve («MangaDot · non più disponibile»).
function Series:facts_line(theme, w)
    local entry = self.entry
    if self.gone then
        return C.textbox(theme, self.gone.name .. " · " .. self.gone.status, w, 14, { color = theme.text2 })
    end
    local rest = {}
    if entry.status and entry.status ~= "" then rest[#rest + 1] = text.status_label(entry.status) end
    local genre = type(entry.genres) == "table" and entry.genres[1]
    if type(genre) == "string" and genre ~= "" then rest[#rest + 1] = genre end
    if #rest == 0 and entry.source == "local" then rest[1] = "File locali" end
    local author = entry.author and entry.author ~= "" and entry.author or nil
    local tail = table.concat(rest, " · ")
    if not author then return C.text(theme, tail, 14, { max_width = w }) end
    if tail ~= "" then tail = " · " .. tail end
    local a = C.text(theme, author, 14, { bold = true, max_width = tail ~= "" and math.floor(w * 0.6) or w })
    if tail == "" then return a end
    return C.hgroup({ a, C.text(theme, tail, 14, { max_width = math.max(C.px(40), w - a:getSize().w) }) }, "center")
end

--- Testo del pulsante nero: «Continua · Cap. 12» per il capitolo iniziato e per il
-- successivo; gli altri casi («Inizia», «Sei in pari», «Collega una fonte»…) com'erano.
function Series:continue_label(d)
    local r = d.resume
    if d.next_ch and d.read_label == r.text and (r.action == "resume" or r.action == "next") then
        return "Continua · " .. Resume.short_label(r.chapter.label)
    end
    return d.read_label
end

--- Tre righe di trama con le grazie e «Trama e dettagli ›» in coda all'ultima; tutto il
-- blocco apre la pagina dei dettagli.
Series.PLOT_LINES = 3
function Series:plot(w)
    local theme = self.app.theme
    local open = function() self:show_details() end
    local plain = text.trim(tostring(self.entry.description or ""):gsub("%s+", " "))
    local link = C.text(theme, "Trama e dettagli ›", 14, { bold = true })
    local min_h = C.px(44) -- a touch area
    if plain == "" then return C.tap(C.left(w, min_h, link), open, nil, w, min_h) end
    local opts = { font = Style.FONTS.serif, line_height = 0.2 }
    local size = 15
    local function lines_h(n) return C.textbox(theme, "A" .. string.rep("\nA", n - 1), w, size, opts):getSize().h end
    local full, line = lines_h(Series.PLOT_LINES), lines_h(1)
    local box = C.textbox(theme, plain, w, size, opts)
    local h = box:getSize().h
    local cut = h > full
    if cut then
        if box.free then box:free() end
        opts.height = full
        box = C.textbox(theme, plain, w, size, opts)
        h = full
    elseif h < full then
        -- a short plot: the link on a line of its own
        local group = C.vgroup({ box, C.left(w, line, link) })
        h = math.max(min_h, group:getSize().h)
        return C.tap(C.top(w, h, group), open, nil, w, h)
    end
    -- the link over the end of the last line, on white
    local lead = C.text(theme, cut and "… " or "  ", size, { font = Style.FONTS.serif })
    local lw = lead:getSize().w + link:getSize().w
    local FrameContainer = require("ui/widget/container/framecontainer")
    local tail = FrameContainer:new({ bordersize = 0, padding = 0, margin = 0, background = theme.bg,
        width = lw, height = line, C.left(lw, line, C.hgroup({ lead, link }, "center")) })
    local body = C.overlap(w, h, { box, C.vgroup({ C.vspace(math.max(0, h - line)),
        C.hgroup({ C.hspace(math.max(0, w - lw)), tail }) }) })
    h = math.max(min_h, h)
    return C.tap(C.top(w, h, body), open, nil, w, h)
end

function Series:magazine(w)
    local theme = self.app.theme
    local d = self:header_data()
    local entry = d.entry
    local pad = C.page_pad(C.px(18))
    local inner = w - pad * 2
    -- side by side (landscape): a column of its own, larger cover
    local cover_w = math.floor(w * (self.in_column and 0.3 or Series.COVER_SHARE))
    local cover_h = math.floor(cover_w * 1.46)
    local gap = C.px(16)
    local info_w = inner - cover_w - gap
    local info = { self:head_title(theme, info_w), C.vspace(C.px(3)), self:facts_line(theme, info_w) }
    local stats = self:part("stats", nil, self.stats_row, self, theme, info_w)
    if stats then
        info[#info + 1] = C.vspace(C.px(8))
        info[#info + 1] = stats
    end
    info[#info + 1] = C.vspace(C.px(10))
    local button = { primary = true, disabled = not d.resume.enabled, height = C.px(44), size = 16 }
    local label = self:continue_label(d)
    if entry.in_library then
        info[#info + 1] = C.button(theme, label, info_w, d.read, button)
    else
        -- a series not kept yet: the way to add it stays in sight (then in «⋯»)
        local add = C.px(106)
        info[#info + 1] = C.hgroup({ C.button(theme, label, info_w - add - C.px(8), d.read, button), C.hspace(C.px(8)),
            C.button(theme, "+ Libreria", add, d.status, { outline = true, height = C.px(44), size = 15, hold = d.toggle }) })
    end
    local cover = C.tap(C.cover(theme, d.cover_path, cover_w, cover_h, entry.title),
        function() self:show_details() end, nil, cover_w, cover_h)
    local rows = {
        C.hgroup({ C.hspace(pad), cover, C.hspace(gap), C.vgroup(info) }, "top"),
        C.vspace(C.px(10)),
        C.hgroup({ C.hspace(pad), C.box(inner, math.max(2, C.px(3)), theme.text) }),
        C.vspace(C.px(6)),
    }
    local plot = self:part("plot", nil, self.plot, self, inner)
    if plot then rows[#rows + 1] = C.hgroup({ C.hspace(pad), plot }) end
    local group = C.vgroup(rows)
    return group, group:getSize().h
end

--- Passa a un'altra fonte della stessa opera: la scheda mostra i suoi capitoli
-- (le letture sono già comuni a tutte le fonti, per numero).
function Series:switch_source(key)
    if key == self.key then return end
    local ctx = self.app.ctx
    local entry = ctx.library:get(key)
    if not entry then return end
    self.app:cancel_tasks(self) -- the update of the source left behind
    self.key, self.entry, self.title = key, entry, entry.title
    self.source = entry.source ~= "local" and ctx:source(entry.source) or nil
    self.gone = ctx:gone(entry.source)
    self:reset_home()
    self.goto_id, self.highlight = nil, nil
    self.selecting, self.selected = false, {}
    self.header_cache, self.error, self.loading = nil, nil, false
    self.net_gen = (self.net_gen or 0) + 1
    self:on_enter()
    self.app:refresh("flip")
end

--- «Gestisci»: fonti collegate, principale, altre fonti dove c'è la serie.
function Series:manage_sources()
    local SeriesSources = require("tascabile/ui/screens/series_sources")
    self.app:push(SeriesSources.new(self.app, self))
end

--- Tracciamento AniList della serie (schermata Tracking).
function Series:open_tracking()
    local Tracking = require("tascabile/ui/screens/tracking")
    self.app:push(Tracking.new(self.app, self.key))
end

--- Fonti e Tracking (0.48.0: dal nome della fonte in alto e da «⋯», non più capsule in
-- una riga della scheda): le fonti della stessa opera (✓ quella mostrata), «Gestisci
-- fonti…» e AniList. Solo manga online.
function Series:sources_menu()
    local ctx = self.app.ctx
    local lib = ctx.library
    local items = {}
    for _, k in ipairs(lib:members(self.key)) do
        local e = lib:get(k)
        local src = ctx:source(e.source)
        local name = src and src.name or Logos.info(e.source).name
        local lang = Logos.lang(e.lang)
        items[#items + 1] = { text = (k == self.key and "✓ " or "") .. name .. (lang and (" · " .. lang) or ""),
            callback = function() self:switch_source(k) end }
    end
    items[#items + 1] = { text = "Gestisci fonti…", callback = function() self:manage_sources() end }
    items[#items + 1] = { text = self:tracking_label(), callback = function() self:open_tracking() end }
    self.app:menu("Fonti e Tracking", items)
end

--- «AniList · Cap. 12» se la serie è collegata, altrimenti l'invito a collegarla.
function Series:tracking_label()
    local tracker = self.app.ctx.tracker
    local info = tracker and tracker:describe(self.key) or nil
    return info and info.title_short or "Tracking AniList…"
end

--- Il nome della fonte nella barra in alto e che cosa apre: «MANGAWORLD +1 ⌄».
function Series:source_tag()
    local name = self.source and self.source.name or (self.gone and self.gone.name) or "File locali"
    if not Works.linkable(self.entry) then return { text = name } end
    local others = #self.app.ctx.library:members(self.key) - 1
    if others > 0 then name = name .. " +" .. others end
    return { text = name, callback = function() self:sources_menu() end }
end

--- Da dove si è arrivati, per «‹ Esplora»: la schermata sotto, o la scheda di LibriMela.
local LM_TABS = { home = "Home", library = "Libreria", search = "Cerca", more = "Altro", explore = "Esplora" }
function Series:back_label()
    local app = self.app
    if app.is_entry_screen and app:is_entry_screen() then return LM_TABS[app.lm_tab or app.origin or ""] or "Indietro" end
    local stack = app.stack and app:stack() or {}
    local below = stack[#stack - 1]
    return below and below.title or "Esplora"
end

--- Stato di un capitolo, a parole e con un segno grafico (mai solo con il colore,
-- vedi C.state_mark): letto · iniziato (con %) · nuovo · non letto; a destra
-- scaricato, in coda, in download, errore, ognuno con la sua icona
-- (ChapterStatus.ICONS). `right` è la stessa cosa in un testo solo; `parts` i
-- pezzi per la riga: { text, icon, highlight }.
function Series:chapter_state(ch, data)
    local queue = self.app.ctx.queue
    local read = data.read[ch.id]
    local progress = data.progress[ch.id]
    local state = ChapterStatus.get(self.app.ctx, self.key, ch.id)
    local is_new = data.new and data.new[ch.id]
    local mark
    if read then
        mark = "read"
    elseif progress and (progress.percent or 0) > 0 then
        mark = "started"
    elseif is_new then
        mark = "new"
    else
        mark = "unread"
    end
    local parts = {}
    if is_new and not read then parts[#parts + 1] = { text = "Nuovo", highlight = true } end
    if progress and not read and (progress.percent or 0) > 0 then
        parts[#parts + 1] = { text = Resume.percent(progress) .. "%" }
    end
    -- N-14: without network a chapter that is only online cannot be opened
    local offline = state == "online" and self.source ~= nil and NetStatus.offline()
    if state == "running" then
        local p = queue:progress()
        parts[#parts + 1] = { icon = "download",
            text = p and p.total and string.format("%d/%d", p.done, p.total) or "In download" }
    else
        local label = ChapterStatus.short(state, { offline = offline, local_series = self.source == nil and not self.gone,
        gone = self.gone ~= nil })
        if label then parts[#parts + 1] = { text = label, icon = ChapterStatus.ICONS[state] } end
    end
    if state == "missing" or state == "damaged" or state == "failed" then mark = read and mark or "error" end
    local words = {}
    for _, p in ipairs(parts) do
        -- the words alone (no icon): say it is downloading, not «↓»
        local running = p.icon == "download" and state == "running" and p.text ~= "In download"
        words[#words + 1] = running and ("In download " .. p.text) or p.text
    end
    return { read = read, mark = mark, state = state, unavailable = offline, parts = parts,
             right = #words > 0 and table.concat(words, " · ") or nil }
end

-- ------------------------------------------ capitoli in righe da giornale --
-- T-2 (0.48.0, interview of 18/12/2026, replaces the «D» tiles of 0.45): a row per
-- chapter: big serif number, title, date, the state in words on the right, «⋯» for the
-- actions (a long press does the same). No legend: the words say it.

Series.ROW_MIN_H = 46 -- dp: over the 44 of a touch area
Series.ROW_MAX_H = 58

--- Il numero del capitolo per la riga (nil: un extra senza numero, resta il titolo).
function Series.row_number(ch)
    return ch.number and text.number_label(ch.number) or nil
end

--- Il titolo della riga: quello del capitolo, altrimenti la sua etichetta.
function Series.row_title(ch)
    if ch.title and ch.title ~= "" and ch.title ~= ch.label then return ch.title end
    return text.chapter_label(ch.label or "")
end

--- La parola a destra della riga e il suo aspetto: { text, kind, more } — `kind`
-- "reading" (richiamo), "new" (capsula di richiamo), "error" (capsula nera), "queued"
-- (sottolineato a puntini), "file" (nero), "online" (grigio); `more` è lo stato del file
-- in minuscolo quando la parola dice altro («IN LETTURA», «NUOVO»).
function Series:row_state(ch, data, st)
    st = st or self:chapter_state(ch, data)
    local state = st.state
    local progress = data.progress[ch.id]
    local is_local = self.source == nil and not self.gone
    if state == "failed" then return { text = "Errore", kind = "error" } end
    if state == "missing" then return { text = "File mancante", kind = "error" } end
    if state == "damaged" then return { text = "Danneggiato", kind = "error" } end
    local file
    if state == "running" then
        local p = self.app.ctx.queue:progress()
        file = { text = p and p.total and string.format("In download %d/%d", p.done, p.total) or "In download", kind = "queued" }
    elseif state == "queued" or state == "paused" then
        file = { text = ChapterStatus.LABELS[state], kind = "queued" }
    elseif state == "online" then
        local word = (is_local and "Nessun file") or (self.gone and "Non scaricato") or (st.unavailable and "Solo online") or "Online"
        file = { text = word, kind = "online" }
    elseif not (state == "imported" and is_local) then
        file = { text = ChapterStatus.LABELS[state], kind = "file" }
    end
    if file and file.kind == "queued" then return file end
    -- with the word taken by the reading, what is on the device goes beside the date
    local more = file and file.kind == "file" and file.text:lower() or nil
    if (self.gone or st.unavailable) and state == "online" then more = file.text:lower() end
    if st.mark == "started" then
        return { text = "In lettura · " .. (Resume.percent(progress) or 1) .. "%", kind = "reading", more = more }
    elseif st.mark == "new" then
        return { text = "Nuovo", kind = "new", more = more }
    end
    return file
end

--- Capsula piena con la parola in bianco (ERRORE nera, NUOVO nel colore di richiamo).
function Series:word_capsule(word, highlight)
    local theme = self.app.theme
    local t = C.label_text(theme, C.upper(word), 11, { color = theme.bg })
    local w, h = t:getSize().w + C.px(16), t:getSize().h + C.px(6)
    local FrameContainer = require("ui/widget/container/framecontainer")
    local frame = FrameContainer:new({ bordersize = 0, padding = 0, margin = 0, radius = math.floor(h / 2),
        background = theme.text, width = w, height = h, C.center(w, h, t) })
    return highlight and C.tint(theme, frame) or frame
end

--- La parola dello stato disegnata.
function Series:state_word(s, max_w)
    local theme = self.app.theme
    if s.kind == "error" then return self:word_capsule(s.text) end
    if s.kind == "new" then return self:word_capsule(s.text, true) end
    local t = C.label_text(theme, C.upper(s.text), 11,
        { color = s.kind == "online" and theme.text2 or theme.text, max_width = max_w })
    if s.kind == "reading" then return C.tint(theme, t) end
    if s.kind == "queued" then
        local tw, dot, dots, x = t:getSize().w, C.px(2), {}, 0
        while x + dot <= tw do
            dots[#dots + 1] = C.box(dot, dot, theme.text)
            dots[#dots + 1] = C.hspace(dot)
            x = x + dot * 2
        end
        return C.vgroup({ t, C.vspace(C.px(2)), C.hgroup(dots) })
    end
    return t
end

--- Tocco su una riga: legge il capitolo, o lo sceglie durante la selezione.
function Series:row_tap(ch)
    if self.selecting then
        self.selected[ch.id] = not self.selected[ch.id] or nil
        self.app:refresh()
    else
        self:read(ch)
    end
end

--- Misure delle colonne di una pagina larga `w` con i capitoli `s`..`e` di `list`: la
-- colonna del numero è larga quanto il numero più largo della pagina.
function Series:row_layout(w, list, s, e)
    local theme = self.app.theme
    local pad = C.page_pad(C.px(18))
    local num_w = C.px(36)
    for i = s, e do
        local n = Series.row_number(list[i])
        if n then num_w = math.max(num_w, C.title_text(theme, n, 20):getSize().w) end
    end
    return { w = w, pad = pad, inner = w - pad * 2, num_w = math.min(num_w, C.px(92)) }
end

function Series:chapter_row(ch, data, L, h)
    local theme = self.app.theme
    local st = self:chapter_state(ch, data)
    local s = self:row_state(ch, data, st)
    local blocked = st.unavailable or (self.gone ~= nil and st.state == "online")
    local faded = st.read or blocked
    local color = faded and theme.text2 or theme.text
    local line = math.max(1, C.px(1))
    local rh = h - line
    -- the bar in the margin: orange for the chapter in reading, black for the one found
    local found = self.highlight == ch.id
    local bar_w = C.px(5)
    local lead = { C.hspace(L.pad) }
    if st.mark == "started" or found then
        local bar = C.box(bar_w, rh, theme.text)
        if not found then bar = C.tint(theme, bar) end
        local before = math.max(0, L.pad - bar_w - C.px(7))
        lead = { C.hspace(before), bar, C.hspace(math.max(0, L.pad - before - bar_w)) }
    end
    -- «⋯», or the box while choosing: as wide as a finger, up to the screen's edge
    local more_w = C.px(34) + L.pad
    local mark = self.selecting and C.state_mark(theme, self.selected[ch.id] and "selected" or "unselected", C.px(18))
        or C.icon(theme, "more", C.px(20))
    local right = C.tap(C.hgroup({ C.right(C.px(34), rh, mark), C.hspace(L.pad) }), function()
        if self.selecting then self:row_tap(ch) else self:chapter_menu(ch) end
    end, function() self:chapter_menu(ch) end, more_w, rh)
    local main_w = L.w - more_w
    local gap = C.px(12)
    local word = s and self:state_word(s, math.floor(L.inner * 0.4)) or C.hspace(0)
    local word_w = word:getSize().w
    local text_w = math.max(C.px(60), main_w - L.pad - L.num_w - gap - word_w - C.px(10))
    local n = Series.row_number(ch)
    local num = n and C.title_text(theme, n, 20, { color = color, max_width = L.num_w }) or C.hspace(0)
    local title = C.text(theme, (found and "▶ " or "") .. Series.row_title(ch), 15, { bold = true, color = color, max_width = text_w })
    local facts = {}
    if tonumber(ch.volume) then facts[#facts + 1] = "Vol. " .. text.number_label(tonumber(ch.volume)) end
    if ch.date then facts[#facts + 1] = text.short_date(ch.date) end
    if st.read then facts[#facts + 1] = "letto" end
    if s and s.more then facts[#facts + 1] = s.more end
    local lines = title
    if #facts > 0 then
        lines = C.vgroup({ title, C.text(theme, table.concat(facts, " · "), 12, { color = theme.text2, max_width = text_w }) })
    end
    local cells = {}
    for _, it in ipairs(lead) do cells[#cells + 1] = it end
    cells[#cells + 1] = C.left(L.num_w, rh, num)
    cells[#cells + 1] = C.hspace(gap)
    cells[#cells + 1] = C.left(text_w, rh, lines)
    cells[#cells + 1] = C.right(math.max(0, main_w - L.pad - L.num_w - gap - text_w), rh, word)
    local main = C.tap(C.hgroup(cells, "center"), function() self:row_tap(ch) end,
        function() self:chapter_menu(ch) end, main_w, rh)
    main.chapter_row = ch.id
    return C.vgroup({ C.hgroup({ main, right }), C.hgroup({ C.hspace(L.pad), C.box(L.inner, line, theme.border) }) })
end

--- Una parte della scheda che va in errore ricade sul suo ripiego (0.46.0, revisione
-- della 0.45.1 §4): solo quella parte, il dettaglio nel registro; il resto della scheda
-- si disegna (prima l'errore di una parte faceva cadere tutta la schermata).
-- `fallback`: valore, o funzione che lo dà.
function Series:part(name, fallback, fn, ...)
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
    require("logger").warn("Tascabile: scheda della serie, parte non disegnata:", name, a)
    if type(fallback) == "function" then return fallback() end
    return fallback
end

--- Ripiego di una riga: l'etichetta e il tocco (leggi o scegli).
function Series:plain_row(ch, L, h)
    local theme = self.app.theme
    local label = tostring(ch.label or ch.number or "?")
    local row = C.tap(C.left(L.w, h, C.hgroup({ C.hspace(L.pad), C.text(theme, label, 16, { max_width = L.inner }) })),
        function() self:row_tap(ch) end, function() self:chapter_menu(ch) end, L.w, h)
    row.chapter_row = ch.id
    return row
end

--- Quante righe entrano in `room` e quanto alte: almeno ROW_MIN_H, poi allungate fino a
-- ROW_MAX_H per riempire lo spazio.
function Series:fit_rows(room)
    local min_h = C.px(Series.ROW_MIN_H)
    local rows = math.max(1, math.floor(room / min_h))
    return rows, math.max(min_h, math.min(math.floor(room / rows), C.px(Series.ROW_MAX_H)))
end

--- Lavori della coda di questa serie: in coda (o in download) e non riusciti.
function Series:queue_counts()
    local queued, failed = 0, 0
    local queue = self.app.ctx.queue
    for _, job in ipairs(queue and queue.jobs and queue:jobs() or {}) do
        if job.key == self.key then
            if job.state == "failed" then failed = failed + 1 else queued = queued + 1 end
        end
    end
    return queued, failed
end

--- «9 scaricati · 3 in coda · 1 errore» sopra l'elenco (T-2); nil: niente da dire.
function Series:summary()
    local e = self.entry
    local parts = {}
    local files = (tonumber(e.downloaded_count) or 0) + (tonumber(e.imported_count) or 0)
    local queued, failed = self:queue_counts()
    failed = failed + (tonumber(e.missing_count) or 0)
    if files > 0 then
        parts[#parts + 1] = files .. (e.source == "local" and " file" or (files == 1 and " scaricato" or " scaricati"))
    end
    if queued > 0 then parts[#parts + 1] = queued .. " in coda" end
    if failed > 0 then parts[#parts + 1] = failed .. (failed == 1 and " errore" or " errori") end
    return #parts > 0 and table.concat(parts, " · ") or nil
end

--- Ordine, filtro, capitolo in lettura e selezione: il tocco su «CAPITOLI ⌄».
function Series:list_menu()
    local desc = self.app.ctx.settings:get("chapter_order") == "desc"
    local items = {}
    local function add(label, active, cb) items[#items + 1] = { text = (active and "✓ " or "") .. label, callback = cb } end
    add("Prima i più recenti", desc, function() if not desc then self:toggle_order() end end)
    add("Prima i più vecchi", not desc, function() if desc then self:toggle_order() end end)
    for _, f in ipairs(Series.FILTERS) do
        add("Mostra: " .. Series.FILTER_LABELS[f]:lower(), f == (self.filter or "all"), function() self:set_filter(f) end)
    end
    add("Vai al " .. self:unit(1) .. " in lettura", false, function() self:show_current() end)
    add("Seleziona " .. self:unit() .. "…", false, function() self.selecting = true self.app:refresh() end)
    self.app:menu("Elenco dei " .. self:unit(), items)
end

--- Sopra l'elenco, uguale su ogni pagina (così le righe per pagina non cambiano,
-- N-01/N-02): «■ CAPITOLI ⌄» (ordine e filtro), al centro il riepilogo dei download
-- (o l'aggiornamento in corso, o l'errore con «Riprova»), a destra «Vai al n.…».
function Series:chapters_head(w, list)
    local theme = self.app.theme
    local pad = C.page_pad(C.px(18))
    local inner = w - pad * 2
    local h = C.px(44)
    local name = self:unit()
    if (self.filter or "all") ~= "all" then name = Series.FILTER_LABELS[self.filter] .. " · " .. text.thousands(#list) end
    local sq = C.px(theme.highlight and 12 or 11)
    local label = C.hgroup({ C.tint(theme, C.box(sq, sq, theme.text)), C.hspace(C.px(8)),
        C.label_text(theme, C.upper(name), 12, { color = theme.text }), C.hspace(C.px(3)), C.icon(theme, "down", C.px(12)) }, "center")
    local lw = label:getSize().w + C.px(8)
    local left = C.tap(C.left(lw, h, label), function() self:list_menu() end, nil, lw, h)
    -- «Vai al n.…» for a list longer than a page
    local go, gw = nil, 0
    if #list > 8 then
        local t = C.text(theme, "Vai al n. …", 13, { bold = true })
        gw = t:getSize().w + C.px(24)
        local ph, line = C.px(32), math.max(1, C.px(1))
        local FrameContainer = require("ui/widget/container/framecontainer")
        local pill = FrameContainer:new({ bordersize = line, color = theme.text, padding = 0, margin = 0,
            radius = math.floor(ph / 2), background = theme.bg, width = gw, height = ph, C.center(gw - line * 2, ph - line * 2, t) })
        go = C.tap(C.center(gw, h, pill), function() self:ask_chapter() end, nil, gw, h)
    end
    local mw = math.max(0, inner - lw - gw - C.px(10))
    local words, action = self:summary(), nil
    if self.loading then
        -- X-2: what goes on, and a way to stop it; the short form where the room is small
        words, action = "Aggiornamento… · Annulla", function() self:cancel_fetch() end
        local long = "Aggiornamento dalla fonte… · Annulla"
        if C.text(theme, long, 13, { bold = true }):getSize().w <= mw then words = long end
    elseif self.error then
        words, action = C.error_title(self.error) .. " · Riprova", function() self:fetch() self.app:refresh() end
    elseif words and self.source then
        words = words .. " ›"
        action = function() self.app:push(require("tascabile/ui/screens/downloads").new(self.app)) end
    elseif self.source then
        words, action = "Scarica… ›", function() self:download_menu() end
    end
    local middle = C.hspace(mw)
    if words then
        local t = C.text(theme, words, 13, { bold = action ~= nil, color = theme.text })
        if t:getSize().w > mw then t = C.text(theme, words, 12, { bold = action ~= nil, max_width = mw }) end
        middle = C.center(mw, h, t)
        if action then middle = C.tap(middle, action, nil, mw, h) end
    end
    local row = { left, middle, C.hspace(C.px(10)) }
    if go then row[#row + 1] = go end
    return C.vgroup({ C.hgroup({ C.hspace(pad), C.hgroup(row, "center") }),
        C.hgroup({ C.hspace(pad), C.box(inner, math.max(1, C.px(1)), theme.text2) }) })
end

--- Parte alta della pagina d'apertura: copertina, titolo, numeri, «Continua», trama.
function Series:first_page_top(w)
    return C.vgroup({ C.vspace(C.px(4)), (self:magazine(w)) })
end

--- Righe per pagina, misurate sulle intestazioni vere: pagina d'apertura (scheda) e
-- altre pagine (solo la riga sopra l'elenco). L'altezza della scheda si rimisura quando
-- cambiano i dati o lo spazio.
function Series:measure(w, h, list, first_top, side)
    local bar_h = self:chapters_head(w, list):getSize().h
    -- everything that changes the height of the opening page's top (a stale height gave
    -- other pages a different number of rows than that page expected)
    local e = self.entry
    local sig = table.concat({ w, h, C.style.id, tostring(e.description and #e.description or 0),
        tostring(e.in_library), tostring(self.app.theme and self.app.theme.id), e.title or "",
        e.author or "", e.status or "", tostring(#list > 0), tostring(self.gone ~= nil) }, "|")
    local cache = self.header_cache
    if first_top then
        cache = { sig = sig, h = first_top:getSize().h }
        self.header_cache = cache
    elseif not cache or cache.sig ~= sig then
        cache = { sig = sig, h = self:first_page_top(w):getSize().h }
        self.header_cache = cache
    end
    self.rest_rows, self.rest_h = self:fit_rows(h - bar_h)
    -- side by side (landscape): the header is in its own column, every page alike
    if side then
        self.first_rows, self.first_h = self.rest_rows, self.rest_h
    else
        self.first_rows, self.first_h = self:fit_rows(h - cache.h - bar_h)
    end
end

--- Orizzontale: intestazione a sinistra e capitoli a destra, se lo schermo è largo
-- e l'intestazione sopra l'elenco lascerebbe meno di tre capitoli.
function Series:side_by_side(w, h)
    if w <= h * 1.15 or w < C.px(800) then return nil end
    local lw = math.floor(w * 0.42)
    local top_h = self:first_page_top(w):getSize().h
    if h - top_h - C.px(48) - C.px(46) >= C.px(Series.ROW_MIN_H) * 3 then return nil end
    return lw
end

function Series:build(w, h)
    local list, data, total = self:chapters()
    self._total = total

    -- landscape: the header becomes a column on the left, the list fills the right
    local side = self:side_by_side(w, h)
    self._side = side ~= nil
    if side then
        local lw = side
        local rw = w - lw
        self.in_column = true
        local ok, header = pcall(self.first_page_top, self, lw)
        self.in_column = nil
        if not ok then error(header, 0) end
        return C.hgroup({ C.top(lw, h, header), C.top(rw, h, self:build_list(rw, h, list, data, nil, true)) }, "top")
    end
    return self:build_list(w, h, list, data, self.at_home and not self.goto_id and self:first_page_top(w) or nil)
end

--- Elenco dei capitoli (con la scheda sopra nella pagina d'apertura, se `first_top`;
-- `side`: la scheda è in un'altra colonna).
function Series:build_list(w, h, list, data, first_top, side)
    local theme = self.app.theme
    local pager_h = C.px(48)
    local total = self._total or #list
    if #list == 0 then
        self.at_home = true
        if not side then first_top = first_top or self:first_page_top(w) end
        local empty
        if total > 0 and self.filter ~= "all" then
            -- nothing in this filter: say so and offer all chapters
            empty = C.vgroup({
                C.center(w, C.px(70), C.text(theme, "Nessun " .. self:unit(1) .. ": " .. Series.FILTER_LABELS[self.filter]:lower(), 17, { color = theme.text2 })),
                C.center(w, C.px(56), C.button(theme, "Mostra tutti", math.floor(w / 2), function() self:set_filter("all") end, { height = C.px(44), size = 16 })),
            })
        elseif self.error and not self.loading then
            -- no chapters and the source failed: reason, «Riprova», downloaded chapters
            -- (without chapters no head over the list, the error has its room)
            local used = first_top and first_top:getSize().h or 0
            empty = C.error_state(theme, w, math.max(C.px(240), h - used - C.px(8)), self.error, {
                retry = function() self:fetch() self.app:refresh() end,
                downloaded = function() self.app:push(require("tascabile/ui/screens/downloads").new(self.app)) end,
            })
        elseif self.loading then
            empty = C.wait_state(theme, w, C.px(200), { title = "Carico i " .. self:unit(),
                text = self.source and self.source.name or nil, since = self.wait_since,
                on_cancel = function() self:cancel_fetch() end })
        else
            empty = C.center(w, C.px(120), C.text(theme, "Nessun " .. self:unit(1) .. " disponibile", 17, { color = theme.text2 }))
        end
        local parts = {}
        if first_top then parts[#parts + 1] = first_top end
        -- the head only when there are chapters to show again (another filter)
        if total > 0 then parts[#parts + 1] = self:chapters_head(w, list) end
        parts[#parts + 1] = empty
        return C.vgroup(parts)
    end

    -- rows per page with the pager; without it (a single page) the list just has more room
    self:measure(w, h - pager_h, list, first_top, side)
    self._home_index = self:home_index(list)
    -- where to be: a requested chapter, the opening page, else the chapter that was first
    -- on screen (so new data, a new order or a new size never skip or repeat chapters)
    -- The anchor changes only when the user changes page (on_page clears it) or asks
    -- for a chapter: a build at another size (LibriMela attaching its bars after a
    -- return from the reader) must not move it to the first row of another page.
    local target_id = self.goto_id or (not self.at_home and self.anchor_id) or nil
    if self.goto_id then self.at_home = false end
    self.goto_id = nil
    local found = false
    if target_id then
        for i, ch in ipairs(list) do
            if ch.id == target_id then self.page, found = self:page_of(i, #list), true break end
        end
    end
    local home = self:home_page(#list)
    if self.at_home then self.page = home end
    local pages = self:page_count(#list)
    self.page = math.max(1, math.min(self.page, pages))
    local on_home = self.page == home
    self._home_page = home
    if on_home and not first_top and not side then first_top = self:first_page_top(w) end
    local s, e = self:page_range(self.page, #list)
    if found then
        self.anchor_id = target_id
    else
        self.anchor_id = list[s] and list[s].id or nil
    end

    local items = {}
    if on_home and first_top then items[#items + 1] = first_top end
    items[#items + 1] = self:chapters_head(w, list)
    local L = self:row_layout(w, list, s, e)
    local row_h = on_home and self.first_h or self.rest_h
    for i = s, e do
        local ch = list[i]
        items[#items + 1] = self:part("row", function() return self:plain_row(ch, L, row_h) end,
            self.chapter_row, self, ch, data, L, row_h)
    end
    if pages <= 1 then return C.top(w, h, C.vgroup(items)) end
    return C.vgroup({
        C.top(w, h - pager_h, C.vgroup(items)),
        C.pager(theme, w, self.page, pages, function(p) self:on_page(p - self.page) end,
            { label = self:range_label(list, s, e) }),
    })
end

--- «Capitoli 12–16 di 403» sotto l'elenco: i numeri della pagina; con un filtro, o con
-- capitoli senza numero, le posizioni nell'elenco («1–9 di 23»).
function Series:range_label(list, s, e)
    local a, b = Series.row_number(list[s]), Series.row_number(list[e])
    local n = text.thousands(#list)
    if a and b and (self.filter or "all") == "all" then
        local word = self.entry.kind == "comic" and "Numeri " or "Capitoli "
        return word .. (a == b and a or (a .. "–" .. b)) .. " di " .. n
    end
    return s .. (s == e and "" or ("–" .. e)) .. " di " .. n
end

return Series
