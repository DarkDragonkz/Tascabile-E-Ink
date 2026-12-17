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
        app = app, key = key, entry = entry, page = 1,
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
    self:on_enter()
end

function Series:fetch(opts)
    if not self.source or self.loading then return end
    local app, source, id = self.app, self.source, self.entry.id
    self.loading = true
    self.error = nil
    local gen = (self.net_gen or 0) + 1
    self.net_gen = gen
    app:online(function()
        if self.left or self.net_gen ~= gen then self.loading = false return end
        self.loading, self.error = true, nil
        app:task(self, function() return source:series(id) end, function(result, err)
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
                local _, why = lib:set_chapters(self.key, chapters or {})
                if app:save_data(lib) and why == "empty" then
                    app:notice("La fonte non ha restituito " .. self:unit() .. ": resta l'elenco salvato.", 4)
                end
                self.entry = lib:get(self.key)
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
             actions = { { icon = "more", callback = function() self:more_menu() end } } }
end

--- Capitolo cercato: numero esatto, altrimenti il più vicino; testo non numerico
-- confrontato con etichetta e titolo. Restituisce la posizione nell'elenco mostrato.
function Series.find_chapter(list, query)
    query = text.trim(tostring(query or "")):lower():gsub(",", ".")
    if query == "" then return nil end
    local n = tonumber(query) or text.first_number(query)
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
    end
    for i, ch in ipairs(list) do
        local hay = ((ch.label or "") .. " " .. (ch.title or "")):lower()
        if hay:find(query, 1, true) then return i, true end
    end
    return nil
end

--- Pagina che contiene la posizione `index` dell'elenco.
function Series:page_of(index)
    local first, rest = self.first_rows or 3, self.rest_rows or 10
    if index <= first then return 1 end
    return 2 + math.floor((index - first - 1) / rest)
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
        self.page, self.anchor_id = 1, nil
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
    self.anchor_id, self.page = nil, 1
    self.app:refresh("flip")
end

function Series:filter_menu()
    local buttons = {}
    for _, f in ipairs(Series.FILTERS) do
        buttons[#buttons + 1] = { text = (f == self.filter and "✓ " or "") .. Series.FILTER_LABELS[f],
            callback = function() self:set_filter(f) end }
    end
    self.app:menu("Mostra " .. self:unit(), buttons)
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
    self:mark_reads(function()
        for _, id in ipairs(ids) do lib:set_read(self.key, id, value) end
    end, #ids .. " " .. self:unit(#ids) .. " segnat" .. (#ids == 1 and "o" or "i") .. " come "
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
    add("Aggiorna informazioni", function() self:fetch() app:refresh() end, self.source ~= nil)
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
    -- D: the tiles show only the number, the menu says the chapter's title and date
    local name = text.chapter_label(ch.label)
    -- 0.46.0: the volume too (the row «Vol. N · titolo · data» of 0.44 is gone with the tiles)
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
        self.anchor_id = nil
        self.app:refresh("page")
    end
end

--- Pagina 1: intestazione + `first_rows` capitoli; dalle successive solo elenco.
function Series:page_count()
    local list = self:chapters()
    local first, rest = self.first_rows or 3, self.rest_rows or 10
    if #list <= first then return 1 end
    return 1 + math.ceil((#list - first) / rest)
end

function Series:page_range(page, total)
    local first, rest = self.first_rows or 3, self.rest_rows or 10
    if page == 1 then return 1, math.min(total, first) end
    local s = first + (page - 2) * rest + 1
    return s, math.min(total, s + rest - 1)
end

-- -------------------------------------------------------------- layout --

--- Trama completa: la stessa pagina dei dettagli.
function Series:show_description()
    self:show_details()
end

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

function Series:header(w)
    self._links_inline = false
    return self:header_mela(w) -- 0.40.0: the only style (Scaffale and Indice are gone)
end

--- 0.45.0 (D, scelta dell'utente il 16/12/2026): titolo della serie grande con le grazie
-- e la riga nera, come le altre schermate; accanto alla copertina autore, fonte · lingua
-- · stato, i numeri grandi (letti, nuovi, scaricati) e «Riprendi» nero; sotto le tre
-- capsule. Prima (S-18): copertina al 13%, titolo 24 accanto alla copertina.
Series.COVER_SHARE = 0.15
Series.TITLE_SIZE = 30 -- in the top bar (68 high on every page)

--- Numeri della serie: letti sul totale, nuovi (nel colore di richiamo), scaricati.
-- nil finché non c'è nessun capitolo.
function Series:stats_row(theme, max_w)
    local entry = self.entry
    local data = self.app.ctx.library:chapter_data(self.key)
    local listed = #data.chapters
    local n = (listed > 0 or not self.source) and listed or (tonumber(entry.chapter_count) or 0)
    if n <= 0 then return nil end
    local read = 0
    for _, ch in ipairs(data.chapters) do if data.read[ch.id] then read = read + 1 end end
    local new = tonumber(entry.new_chapters) or 0
    local downloaded = (tonumber(entry.downloaded_count) or 0) + (tonumber(entry.imported_count) or 0)
    local function build(size)
        local parts = { C.stat(theme, text.thousands(read), read == 1 and "Letto" or "Letti", { small = "/" .. text.thousands(n), size = size }) }
        local function add(widget)
            parts[#parts + 1] = C.hspace(C.px(26))
            parts[#parts + 1] = widget
        end
        if new > 0 then add(C.stat(theme, "+" .. text.thousands(new), new == 1 and "Nuovo" or "Nuovi", { highlight = true, size = size })) end
        if downloaded > 0 then add(C.stat(theme, text.thousands(downloaded), entry.source == "local" and "File" or (downloaded == 1 and "Scaricato" or "Scaricati"), { size = size })) end
        return C.hgroup(parts, "top")
    end
    local row = build(30)
    if row:getSize().w > max_w then row = build(22) end
    if row:getSize().w > max_w then return nil end
    return row
end

--- La riga nera sotto il titolo, che è nella barra in alto (top_bar) su ogni pagina e
-- anche in orizzontale (la barra è larga tutto lo schermo).
function Series:big_title(theme, inner)
    -- 0.46.0: LibriMela's head (G-2) has its rule already: no second one under it
    if C.lm_series_ruled() then return C.vspace(0) end
    return C.box(inner, math.max(2, C.px(3)), theme.text)
end

function Series:header_mela(w)
    local theme = self.app.theme
    local d = self:header_data()
    local entry = d.entry
    local pad = C.page_pad(C.px(18))
    local inner = w - pad * 2
    -- side by side (landscape): a column of its own, larger cover, capsules stacked
    local column = self.in_column
    local cover_w = math.floor(w * (column and 0.3 or Series.COVER_SHARE))
    local cover_h = math.floor(cover_w * 1.5)
    local gap = C.px(16)
    local info_w = inner - cover_w - gap
    local info = {}
    if #d.meta > 0 then
        info[#info + 1] = C.text(theme, table.concat(d.meta, " · "), 17, { bold = true, max_width = info_w })
        info[#info + 1] = C.vspace(C.px(2))
    end
    local facts = { d.source_name }
    if d.lang and not self.gone then facts[#facts + 1] = d.lang end
    if entry.status and entry.status ~= "" then facts[#facts + 1] = text.status_label(entry.status) end
    if self.gone then
        -- «… · non più disponibile» wraps instead of being cut (landscape column)
        info[#info + 1] = C.textbox(theme, table.concat(facts, " · "), info_w, 15, { color = theme.text2 })
    else
        info[#info + 1] = C.text(theme, table.concat(facts, " · "), 15, { color = theme.text2, max_width = info_w })
    end
    local stats = self:part("stats", nil, self.stats_row, self, theme, info_w)
    if stats then
        info[#info + 1] = C.vspace(C.px(10))
        info[#info + 1] = stats
    end
    info[#info + 1] = C.vspace(C.px(12))
    info[#info + 1] = C.button(theme, d.read_label, info_w, d.read,
        { primary = true, disabled = not d.resume.enabled, height = C.px(46), size = 17 })
    local top = C.vgroup({
        C.hgroup({ C.hspace(pad), self:big_title(theme, inner) }),
        C.vspace(C.px(14)),
        C.hgroup({ C.hspace(pad), C.cover(theme, d.cover_path, cover_w, cover_h, entry.title),
            C.hspace(gap), C.vgroup(info) }, "top"),
    })
    -- library state (tap: reading status; long press: add/remove), download (a
    -- local series has its files already: «Ricontrolla» rereads the folder), plot
    -- (two capsules when the black button already rereads the folder)
    local pill_gap = C.px(10)
    local small = { height = C.px(44), size = 15, outline = true } -- S-11: touch areas of at least 44
    local second
    if self.source then
        second = { "Scarica…", function() self:download_menu() end }
    elseif self.gone then
        second = nil -- a source taken out of Tascabile: nothing to download (two capsules)
    elseif d.read_label ~= "Ricontrolla la cartella" then
        second = { "Ricontrolla", function() self:rescan() end }
    end
    local n_pills = second and 3 or 2
    local pill_w = math.floor((inner - pill_gap * (n_pills - 1)) / n_pills)
    local library_opts = { height = small.height, size = small.size, outline = true, hold = d.toggle }
    if column then
        local rows = { top, C.vspace(C.px(14)) }
        local function add(label, cb, opts)
            rows[#rows + 1] = C.hgroup({ C.hspace(pad), C.button(theme, label, inner, cb, opts) })
            rows[#rows + 1] = C.vspace(C.px(8))
        end
        add(entry.in_library and "In Libreria" or "+ Libreria", d.status, library_opts)
        if second then add(second[1], second[2], small) end
        add("Trama e dettagli", function() self:show_details() end, small)
        local group = C.vgroup(rows)
        return group, group:getSize().h
    end
    local pills = { C.hspace(pad),
        C.button(theme, entry.in_library and "In Libreria" or "+ Libreria", pill_w, d.status, library_opts) }
    if second then
        pills[#pills + 1] = C.hspace(pill_gap)
        pills[#pills + 1] = C.button(theme, second[1], pill_w, second[2], small)
    end
    pills[#pills + 1] = C.hspace(pill_gap)
    pills[#pills + 1] = C.button(theme, "Trama e dettagli", inner - pill_w * (n_pills - 1) - pill_gap * (n_pills - 1),
        function() self:show_details() end, small)
    pills = C.hgroup(pills)
    local group = C.vgroup({ top, C.vspace(C.px(14)), pills })
    return group, group:getSize().h
end

--- Passa a un'altra fonte della stessa opera: la scheda mostra i suoi capitoli
-- (le letture sono già comuni a tutte le fonti, per numero).
function Series:switch_source(key)
    if key == self.key then return end
    local ctx = self.app.ctx
    local entry = ctx.library:get(key)
    if not entry then return end
    self.key, self.entry, self.title = key, entry, entry.title
    self.source = entry.source ~= "local" and ctx:source(entry.source) or nil
    self.gone = ctx:gone(entry.source)
    self.page, self.anchor_id, self.goto_id, self.highlight = 1, nil, nil, nil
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

--- Capsula di una fonte: logo e nome; quella mostrata ha il bordo spesso.
function Series:source_chip(source_id, label, active, callback, strong)
    local theme = self.app.theme
    local FrameContainer = require("ui/widget/container/framecontainer")
    local h = self._chip_h or C.px(44)
    local content = { Logos.widget(theme, source_id, self._chip_h and 18 or 20) }
    if label then
        content[#content + 1] = C.hspace(C.px(8))
        content[#content + 1] = C.text(theme, label, 15, { bold = active or strong, color = theme.text })
    end
    local inner = C.hgroup(content, "center")
    local border = active and math.max(1, C.px(2.5)) or 0
    local w = inner:getSize().w + C.px((label and label ~= "+") and 26 or 16)
    local frame = FrameContainer:new({
        bordersize = border, color = theme.text, padding = 0, margin = 0,
        radius = math.floor(h / 2), background = active and theme.bg or theme.surface,
        width = w, height = h,
        C.center(w - border * 2, h - border * 2, inner),
    })
    return C.tap(frame, callback, nil, w, h), w
end

--- Capsula del Tracking: logo AniList e capitolo, oppure «+ Tracking».
function Series:tracking_chip(compact)
    local tracker = self.app.ctx.tracker
    local info = tracker and tracker:describe(self.key) or nil
    local label
    if info then
        label = compact and info.short or info.title_short
    else
        label = compact and "+" or "+ Tracking"
    end
    return self:source_chip("anilist", label, false, function() self:open_tracking() end, info ~= nil)
end

--- Firma di fonti e tracciamento (l'altezza dell'intestazione cambia con loro).
function Series:links_signature()
    if not Works.linkable(self.entry) then return "" end
    local tracker = self.app.ctx.tracker
    local info = tracker and tracker:describe(self.key)
    return table.concat(self.app.ctx.library:members(self.key), ",") .. "|" .. (info and info.title_short or "-")
end

--- Fonti e Tracking (mockup approvato l'08/12/2026) in una riga sola, per lasciare
-- i capitoli in prima pagina: le fonti come capsule con il logo (quella mostrata
-- con il bordo; un tocco passa all'altra), «+ Gestisci», e a destra AniList con il
-- capitolo (o «+ Tracking»). Solo manga online.
function Series:links_block(w)
    if not Works.linkable(self.entry) or self._links_inline then return nil end
    local pad = C.page_pad(C.px(18))
    local row = self:links_row(w - pad * 2)
    return C.vgroup({ C.vspace(C.px(8)), C.hgroup({ C.hspace(pad), row }), C.vspace(C.px(2)) })
end

--- La riga delle fonti e del Tracking, larga `inner` (`chip_h`: capsule più basse
-- dentro un'intestazione fitta).
function Series:links_row(inner, chip_h)
    self._chip_h = chip_h
    local ok, row = pcall(self._links_row, self, inner)
    self._chip_h = nil
    if not ok then error(row, 0) end
    return row
end

function Series:_links_row(inner)
    local app, theme, lib = self.app, self.app.theme, self.app.ctx.library
    local gap = C.px(8)
    local members = lib:members(self.key)
    -- from the widest to the narrowest: names with the language, names, names with the
    -- short Tracking chip, logos only
    local function build(mode, compact_track)
        local row, used = {}, 0
        for _, k in ipairs(members) do
            local e = lib:get(k)
            local src = app.ctx:source(e.source)
            local name = src and src.name or Logos.info(e.source).name
            local label
            if mode == "full" then
                label = Logos.lang(e.lang) and (name .. " · " .. Logos.lang(e.lang)) or name
            elseif mode == "name" then
                label = name
            end
            local chip, cw = self:source_chip(e.source, label, k == self.key, function() self:switch_source(k) end)
            if used > 0 then row[#row + 1] = C.hspace(gap) used = used + gap end
            row[#row + 1] = chip
            used = used + cw
        end
        local t = C.text(theme, mode == "logo" and "+" or "+ Gestisci", 15, { bold = true })
        local mw, mh = t:getSize().w + C.px(20), self._chip_h or C.px(44)
        row[#row + 1] = C.hspace(gap)
        row[#row + 1] = C.tap(C.center(mw, mh, t), function() self:manage_sources() end, nil, mw, mh)
        used = used + gap + mw
        local track, tw = self:tracking_chip(compact_track or mode == "logo")
        return row, used, track, tw
    end
    local row, used, track, tw
    for _, m in ipairs({ { "full" }, { "name" }, { "name", true }, { "logo" } }) do
        row, used, track, tw = build(m[1], m[2])
        if used + gap + tw <= inner or m[1] == "logo" then break end
    end
    local items = {}
    for _, it in ipairs(row) do items[#items + 1] = it end
    items[#items + 1] = C.hspace(math.max(gap, inner - used - tw))
    items[#items + 1] = track
    return C.hgroup(items, "center")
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

-- ------------------------------------------------- capitoli a riquadri (D) --
-- 0.45.0 (D, scelta dell'utente il 16/12/2026): i capitoli sono riquadri numerati,
-- 6 per riga nel Colorsoft verticale: neri i nuovi, bordo nel colore di richiamo
-- quello iniziato (con la percentuale), bordo nero da leggere, grigi i letti; nell'angolo
-- l'icona del file (scaricato, in coda, errore…). Tocco: leggi (in selezione: scegli);
-- pressione lunga: le azioni del capitolo, con il suo titolo. Prima: 3 righe per pagina.

Series.TILE_MIN = 76  -- dp: larghezza minima di un riquadro
Series.TILE_H = 52    -- dp: altezza di un riquadro (sopra le 44 di un'area di tocco)
Series.TILE_GAP = 10  -- dp

--- Colonne e misure dei riquadri per una pagina larga `w`.
function Series:tile_layout(w)
    local pad = C.page_pad(C.px(18))
    local inner = w - pad * 2
    local gap = C.px(Series.TILE_GAP)
    local cols = math.max(3, math.min(10, math.floor((inner + gap) / (C.px(Series.TILE_MIN) + gap))))
    return { pad = pad, inner = inner, gap = gap, cols = cols,
             tw = math.floor((inner - gap * (cols - 1)) / cols), th = C.px(Series.TILE_H) }
end

--- Icona su un riquadro nero: le icone sono in inchiostro, quindi in un tondo bianco.
function Series:light_icon(name, d)
    local theme = self.app.theme
    local FrameContainer = require("ui/widget/container/framecontainer")
    return FrameContainer:new({
        bordersize = 0, padding = 0, margin = 0, radius = math.floor(d / 2), background = theme.bg,
        width = d, height = d, C.center(d, d, C.icon(theme, name, math.floor(d * 0.72))),
    })
end

--- Numero sul riquadro: il numero del capitolo, altrimenti la sua etichetta (accorciata).
function Series.tile_label(ch)
    if ch.number then return text.number_label(ch.number), true end
    return text.chapter_label(ch.label or ""), false
end

function Series:chapter_tile(ch, data, tw, th)
    local app, theme = self.app, self.app.theme
    local st = self:chapter_state(ch, data)
    local mark = st.mark
    if self.selecting then
        mark = self.selected[ch.id] and "selected" or "unselected"
    elseif self.highlight == ch.id then
        mark = "current"
    end
    -- not readable now: offline, or a source taken out of Tascabile and no file here
    local blocked = st.unavailable or (self.gone ~= nil and st.state == "online")
    local dark = mark == "new" or mark == "selected"
    local bg = dark and theme.text or (mark == "read" and theme.surface) or theme.bg
    local fg = dark and theme.bg or ((mark == "read" or blocked) and theme.text2) or theme.text
    local line = math.max(1, C.px(1.5))
    local border, bcolor = 0, theme.text
    if mark == "started" then
        border, bcolor = math.max(2, C.px(2.5)), theme.highlight or theme.text
    elseif mark == "current" then
        border = math.max(2, C.px(3.5))
    elseif mark == "unread" or mark == "unselected" or mark == "error" then
        border = line
    end
    local label, numeric = Series.tile_label(ch)
    local num = C.title_text(theme, label, numeric and 20 or 14, { color = fg, max_width = tw - C.px(10) })
    local sub
    if mark == "selected" then
        sub = self:light_icon("check", C.px(16))
    elseif mark == "current" then
        -- the chapter found (or in reading): ▶, and how far it was read
        local p = not st.read and data.progress[ch.id]
        local pct = p and (p.percent or 0) > 0 and (" " .. Resume.percent(p) .. "%") or ""
        sub = C.text(theme, "▶" .. pct, 10, { bold = true, color = fg })
    elseif mark == "new" then
        -- with colours the label is painted orange through its ink (Tint colours the
        -- dark pixels: a white label would vanish); in grey, white on the black tile
        if theme.highlight then
            sub = C.tint(theme, C.label_text(theme, "NUOVO", 9, { color = theme.text }))
        else
            sub = C.label_text(theme, "NUOVO", 9, { color = fg })
        end
    elseif mark == "started" then
        local p = data.progress[ch.id]
        sub = C.label_text(theme, Resume.percent(p) .. "%", 10, { color = fg })
    elseif mark == "error" then
        sub = C.label_text(theme, "!", 11, { color = fg })
    elseif st.state == "running" then
        for _, part in ipairs(st.parts) do
            if part.icon == "download" then sub = C.label_text(theme, part.text, 10, { color = fg }) end
        end
    end
    local iw, ih = tw - border * 2, th - border * 2
    local middle = sub and C.vgroup({ num, sub }) or num
    local layers = { C.center(iw, ih, middle) }
    -- the file's state in the corner (never on the number)
    local corner
    local file_state = st.state ~= "online" and ChapterStatus.ICONS[st.state] and st.state
    if blocked then file_state = "online" end
    if file_state then
        if dark then
            corner = self:light_icon(ChapterStatus.ICONS[file_state], C.px(15))
        else
            corner = C.icon(theme, ChapterStatus.ICONS[file_state], C.px(13))
        end
    end
    if corner then
        local cw = corner:getSize().w
        layers[#layers + 1] = C.hgroup({ C.hspace(math.max(0, iw - cw - C.px(4))),
            C.vgroup({ C.vspace(C.px(3)), corner }) })
    end
    local FrameContainer = require("ui/widget/container/framecontainer")
    local frame = FrameContainer:new({
        bordersize = border, color = bcolor, padding = 0, margin = 0,
        radius = C.px(8), background = bg, width = tw, height = th,
        C.overlap(iw, ih, layers),
    })
    local tile = C.tap(frame, function()
        if self.selecting then
            self.selected[ch.id] = not self.selected[ch.id] or nil
            app:refresh()
        else
            self:read(ch)
        end
    end, function() self:chapter_menu(ch) end, tw, th)
    tile.chapter_tile = ch.id
    return tile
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

--- Ripiego di un riquadro: il numero, bordo nero, e il tocco (leggi o scegli).
function Series:plain_tile(ch, tw, th)
    local theme = self.app.theme
    local label = Series.tile_label(ch)
    local FrameContainer = require("ui/widget/container/framecontainer")
    local border = math.max(1, C.px(1.5))
    local frame = FrameContainer:new({
        bordersize = border, color = theme.text, padding = 0, margin = 0, radius = C.px(8),
        background = theme.bg, width = tw, height = th,
        C.center(tw - border * 2, th - border * 2, C.text(theme, tostring(label or "?"), 16, { max_width = tw - C.px(10) })),
    })
    local tile = C.tap(frame, function()
        if self.selecting then
            self.selected[ch.id] = not self.selected[ch.id] or nil
            self.app:refresh()
        else
            self:read(ch)
        end
    end, function() self:chapter_menu(ch) end, tw, th)
    tile.chapter_tile = ch.id
    return tile
end

--- Righe di riquadri per i capitoli `s`..`e` di `list`.
function Series:tile_rows(list, data, s, e, L)
    local out, row = {}, {}
    for i = s, e do
        if #row > 0 then row[#row + 1] = C.hspace(L.gap) end
        local ch = list[i]
        row[#row + 1] = self:part("tile", function() return self:plain_tile(ch, L.tw, L.th) end,
            self.chapter_tile, self, ch, data, L.tw, L.th)
        if (i - s + 1) % L.cols == 0 or i == e then
            -- the gap between rows only: none after the last (measure counts it so)
            if #out > 0 then out[#out + 1] = C.vspace(L.gap) end
            out[#out + 1] = C.hgroup({ C.hspace(L.pad), C.hgroup(row, "top") }, "top")
            row = {}
        end
    end
    return out
end

--- Altezza di una riga di riquadri, spazio compreso.
function Series:tile_row_h(w)
    local L = self:tile_layout(w)
    return L.th + L.gap
end

--- Quante righe di riquadri entrano in `room` e quanto alti: righe di almeno
-- TILE_MIN_H (S-11: aree di tocco da 44), poi allungate fino a TILE_MAX_H per riempire lo
-- spazio (n righe: n riquadri e n - 1 spazi).
Series.TILE_MIN_H = 44
Series.TILE_MAX_H = 64
function Series:fit_rows(w, room)
    local gap = self:tile_layout(w).gap
    local min_h = C.px(Series.TILE_MIN_H)
    local rows = math.max(1, math.floor((room + gap) / (min_h + gap)))
    local th = math.floor((room + gap) / rows) - gap
    return rows, math.max(min_h, math.min(th, C.px(Series.TILE_MAX_H)))
end

--- Riga d'accesso ai capitoli, uguale su ogni pagina (vedi chapters_head).
function Series:access_bar(w, list)
    return self:chapters_head(w, list)
end

--- Quadratino della legenda (o l'icona d'angolo di uno stato del file).
function Series:swatch(kind)
    local theme = self.app.theme
    local d = C.px(14)
    local FrameContainer = require("ui/widget/container/framecontainer")
    if ChapterStatus.ICONS[kind] then return C.icon(theme, ChapterStatus.ICONS[kind], d) end
    local border = (kind == "started" and math.max(2, C.px(2.5))) or (kind == "unread" and math.max(1, C.px(1.5))) or 0
    return FrameContainer:new({
        bordersize = border, color = kind == "started" and (theme.highlight or theme.text) or theme.text,
        padding = 0, margin = 0, radius = C.px(3), width = d, height = d,
        background = (kind == "new" and theme.text) or (kind == "read" and theme.surface) or theme.bg,
        C.center(d - border * 2, d - border * 2, C.hspace(1)),
    })
end

--- A-10: il gesto che la legenda dei colori non dice (scaricare un solo capitolo sta
-- nel tocco lungo, scelta «D» del 16/12/2026).
Series.HOLD_HINT = "tocco lungo: scarica, segna…"

--- B-7: le icone d'angolo che i riquadri di questa serie possono avere adesso, dalla
-- più utile da spiegare (errore, coda, cache, solo online) a «scaricato». Dai conteggi
-- della serie e dalla coda, senza guardare i file.
function Series:corner_keys()
    local e = self.entry
    local keys = {}
    local queued, paused, failed = false, false, false
    local queue = self.app.ctx.queue
    for _, job in ipairs(queue and queue.jobs and queue:jobs() or {}) do
        if job.key == self.key then
            if job.state == "failed" then failed = true
            elseif queue.paused and not job.interactive and job.state ~= "running" then paused = true
            else queued = true end
        end
    end
    if failed or (tonumber(e.missing_count) or 0) > 0 then keys[#keys + 1] = { "failed", "errore" } end
    if queued then keys[#keys + 1] = { "queued", "in coda" } end
    if paused then keys[#keys + 1] = { "paused", "in pausa" } end
    if (tonumber(e.cached_count) or 0) > 0 then keys[#keys + 1] = { "cached", "in cache" } end
    if self.source and NetStatus.offline() then keys[#keys + 1] = { "online", "solo online" } end
    keys[#keys + 1] = { "downloaded", "scaricato" }
    return keys
end

--- Legenda dei riquadri, larga al massimo `max_w` (nil se non entra), sempre su una
-- riga alta 30 (chapters_head): i colori, le icone d'angolo presenti (B-7) e il tocco
-- lungo (A-10). Quello che non entra si toglie, dal meno utile; la riga non cresce
-- mai, così le righe di riquadri per pagina restano quelle (fit_rows).
function Series:legend(max_w)
    local theme = self.app.theme
    local base = { { "new", "nuovo" }, { "started", "in lettura" }, { "unread", "da leggere" }, { "read", "letto" } }
    local corners = self:corner_keys()
    local function build(size, n_corners, hint)
        local keys = {}
        for _, k in ipairs(base) do keys[#keys + 1] = k end
        for i = 1, n_corners do keys[#keys + 1] = corners[i] end
        local gap = C.px(size == 13 and 16 or 10)
        local parts = {}
        for i, k in ipairs(keys) do
            if i > 1 then parts[#parts + 1] = C.hspace(gap) end
            parts[#parts + 1] = self:swatch(k[1])
            parts[#parts + 1] = C.hspace(C.px(6))
            parts[#parts + 1] = C.text(theme, k[2], size, { color = theme.text2 })
        end
        if hint then
            parts[#parts + 1] = C.hspace(gap)
            parts[#parts + 1] = C.text(theme, "·", size, { color = theme.text2 })
            parts[#parts + 1] = C.hspace(gap)
            parts[#parts + 1] = C.text(theme, Series.HOLD_HINT, size, { color = theme.text2 })
        end
        return C.hgroup(parts, "center")
    end
    local tries = {}
    for _, size in ipairs({ 13, 11 }) do
        for n = #corners, 1, -1 do tries[#tries + 1] = { size, n, true } end
    end
    tries[#tries + 1] = { 11, 0, true }
    for _, size in ipairs({ 13, 11 }) do
        for n = #corners, 0, -1 do tries[#tries + 1] = { size, n, false } end
    end
    for _, t in ipairs(tries) do
        local row = build(t[1], t[2], t[3])
        if row:getSize().w <= max_w then return row end
    end
    return nil
end

--- D: l'etichetta «CAPITOLI · 403» e a destra ordine, filtro, «In lettura» e «Vai al
-- capitolo» (stesse funzioni delle capsule di prima); sotto una riga ad altezza fissa con
-- la legenda, oppure l'aggiornamento in corso o l'errore con «Riprova». Uguale su ogni
-- pagina, così le righe per pagina non cambiano (N-01/N-02).
function Series:chapters_head(w, list)
    local theme = self.app.theme
    local pad = C.page_pad(C.px(18))
    local inner = w - pad * 2
    local comic = self.entry.kind == "comic"
    local total = self._total or #list
    local count = (self.filter or "all") ~= "all" and (text.thousands(#list) .. " di " .. text.thousands(total))
        or text.thousands(total)
    local label = (comic and "Numeri" or "Capitoli") .. " · " .. count
    local h = C.px(44)
    local desc = self.app.ctx.settings:get("chapter_order") == "desc"
    local links = {
        { desc and "Recenti" or "Dal primo", function() self:toggle_order() end },
        { Series.FILTER_LABELS[self.filter or "all"], function() self:filter_menu() end, true },
        { "In lettura", function() self:show_current() end },
        { comic and "Vai al numero" or "Vai al capitolo", function() self:ask_chapter() end, nil, "Vai a…" },
    }
    local label_w = C.label_text(theme, C.upper(label), 13):getSize().w + C.px(9 + 8 + 16)
    local right
    for _, try in ipairs({ { 13, false }, { 13, true }, { 12, true } }) do
        local size, short = try[1], try[2]
        local parts = {}
        for i, l in ipairs(links) do
            local t = C.text(theme, (short and l[4]) or l[1], size, { bold = true })
            if l[3] then t = C.hgroup({ t, C.hspace(C.px(2)), C.icon(theme, "down", C.px(size)) }, "center") end
            -- the same room on both sides of each «·»; the last link ends on the rule's edge
            local lead, trail = i > 1 and C.px(6) or 0, i < #links and C.px(6) or 0
            local pw = t:getSize().w + lead + trail
            if i > 1 then parts[#parts + 1] = C.text(theme, "·", size, { color = theme.text2 }) end
            parts[#parts + 1] = C.tap(C.left(pw, h, C.hgroup({ C.hspace(lead), t }, "center")), l[2], nil, pw, h)
        end
        right = C.hgroup(parts, "center")
        if right:getSize().w + label_w <= inner then break end
    end
    local head = C.section_label(theme, inner, label, right, nil, h)
    -- an error line is a touch area: 44 high (S-11); the legend only needs 30
    local status_h = C.px(self.error and not self.loading and 44 or 30)
    local status
    if self.loading then
        status = C.text(theme, "Aggiornamento dalla fonte…", 14, { color = theme.text2, max_width = inner })
    elseif self.error then
        status = C.tap(C.left(inner, status_h, C.text(theme, C.error_title(self.error) .. " · Riprova", 14,
            { bold = true, max_width = inner })), function() self:fetch() end, nil, inner, status_h)
    else
        status = self:part("legend", nil, self.legend, self, inner) or C.hspace(1)
    end
    return C.vgroup({ C.vspace(C.px(6)), C.hgroup({ C.hspace(pad), head }),
        C.hgroup({ C.hspace(pad), C.left(inner, status_h, status) }), C.vspace(C.px(6)) })
end

--- Intestazione della pagina 1: dati, pulsante principale, trama in due righe con
-- "Mostra trama" esplicito.
function Series:first_page_top(w)
    local top = { C.vspace(C.px(4)), (self:header(w)) }
    local links = self:part("links", nil, self.links_block, self, w)
    if links then top[#top + 1] = links end
    -- the plot is in «Trama e dettagli» (Mela header)
    return C.vgroup(top)
end

--- Righe per pagina, misurate sulle intestazioni vere: pagina 1 (scheda) e pagine
-- successive (solo riga d'accesso). L'altezza dell'intestazione si rimisura quando
-- cambiano i dati o lo spazio.
function Series:measure(w, h, list, first_top, side)
    -- D: «rows» are chapters, a page holds whole rows of tiles
    local cols = self:tile_layout(w).cols
    local bar_h = self:access_bar(w, list):getSize().h
    -- everything that changes the height of the page-1 header (a stale height gave
    -- other pages a different number of rows than page 1 expected)
    local e = self.entry
    local sig = table.concat({ w, h, C.style.id, tostring(e.description and #e.description or 0),
        tostring(e.in_library), tostring(self.app.theme and self.app.theme.id), e.title or "",
        e.author or "", e.artist or "", e.status or "", tostring((tonumber(e.new_chapters) or 0) > 0),
        self:links_signature() }, "|")
    local cache = self.header_cache
    if first_top then
        cache = { sig = sig, h = first_top:getSize().h }
        self.header_cache = cache
    elseif not cache or cache.sig ~= sig then
        cache = { sig = sig, h = self:first_page_top(w):getSize().h }
        self.header_cache = cache
    end
    local rest, rest_th = self:fit_rows(w, h - bar_h)
    self.rest_rows, self.rest_th = rest * cols, rest_th
    -- side by side (landscape): the header is in its own column, every page alike
    if side then
        self.first_rows, self.first_th = self.rest_rows, rest_th
    else
        local first, first_th = self:fit_rows(w, h - cache.h - bar_h)
        self.first_rows, self.first_th = first * cols, first_th
    end
end

--- Orizzontale: intestazione a sinistra e capitoli a destra, se lo schermo è largo
-- e l'intestazione sopra l'elenco lascerebbe meno di tre capitoli.
function Series:side_by_side(w, h)
    if w <= h * 1.15 or w < C.px(800) then return nil end
    local lw = math.floor(w * 0.42)
    local row_h = self:tile_row_h(w)
    local top_h = self:first_page_top(w):getSize().h
    if h - top_h - C.px(48) - C.px(90) >= row_h * 2 then return nil end
    return lw
end

function Series:build(w, h)
    local list, data, total = self:chapters()
    self._total = total

    -- landscape: the header becomes a column on the left, the list fills the right
    local side = self:side_by_side(w, h)
    if side then
        local lw = side
        local rw = w - lw
        self.in_column = true
        local ok, header = pcall(self.header, self, lw)
        self.in_column = nil
        if not ok then error(header, 0) end
        local column = { C.vspace(C.px(4)), header }
        local links = self:part("links", nil, self.links_block, self, lw)
        if links then column[#column + 1] = links end
        local left = C.top(lw, h, C.vgroup(column))
        local right = self:build_list(rw, h, list, data, nil, true)
        return C.hgroup({ left, C.top(rw, h, right) }, "top")
    end
    return self:build_list(w, h, list, data, self.page == 1 and not self.goto_id and self:first_page_top(w) or nil)
end

--- Elenco dei capitoli (con l'intestazione sopra a pagina 1, se `first_top`; `side`:
-- l'intestazione è in un'altra colonna e ogni pagina ha i filtri).
function Series:build_list(w, h, list, data, first_top, side)
    local theme = self.app.theme
    local pager_h = C.px(48)
    local total = self._total or #list
    if #list == 0 then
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
            -- (D: without chapters no chapter head, the error has its room)
            local used = first_top and first_top:getSize().h or 0
            empty = C.error_state(theme, w, math.max(C.px(240), h - used - C.px(8)), self.error, {
                retry = function() self:fetch() end,
                downloaded = function() self.app:push(require("tascabile/ui/screens/downloads").new(self.app)) end,
            })
        else
            empty = C.center(w, C.px(120), C.text(theme,
                self.loading and ("Caricamento dei " .. self:unit() .. "…") or ("Nessun " .. self:unit(1) .. " disponibile"), 17, { color = theme.text2 }))
        end
        local parts = {}
        if first_top then parts[#parts + 1] = first_top end
        -- the head only when there are chapters to show again (another filter)
        if total > 0 then parts[#parts + 1] = self:access_bar(w, list) end
        parts[#parts + 1] = empty
        return C.vgroup(parts)
    end

    -- rows per page with the pager; without it (a single page) the list just has more room
    self:measure(w, h - pager_h, list, first_top, side)
    -- where to be: a requested chapter, else the chapter that was first on screen
    -- (so new data, a new order or a new size never skip or repeat chapters)
    -- The anchor changes only when the user changes page (on_page clears it) or asks
    -- for a chapter: a build at another size (LibriMela attaching its bars after a
    -- return from the reader) must not move it to the first row of another page.
    local target_id = self.goto_id or self.anchor_id
    self.goto_id = nil
    local found = false
    if target_id then
        for i, ch in ipairs(list) do
            if ch.id == target_id then self.page, found = self:page_of(i), true break end
        end
    end
    local pages = self:page_count()
    self.page = math.max(1, math.min(self.page, pages))
    if self.page == 1 and not first_top and not side then first_top = self:first_page_top(w) end
    local s, e = self:page_range(self.page, #list)
    if found then
        self.anchor_id = target_id
    else
        self.anchor_id = list[s] and list[s].id or nil
    end

    local items = {}
    if self.page == 1 and first_top then items[#items + 1] = first_top end
    items[#items + 1] = self:access_bar(w, list)
    local L = self:tile_layout(w)
    -- the tiles as high as this page's rows need to fill it (fit_rows)
    L.th = ((self.page == 1 and first_top) and self.first_th or self.rest_th) or L.th
    for _, row in ipairs(self:tile_rows(list, data, s, e, L)) do items[#items + 1] = row end
    if pages <= 1 then return C.top(w, h, C.vgroup(items)) end
    return C.vgroup({
        C.top(w, h - pager_h, C.vgroup(items)),
        C.pager(theme, w, self.page, pages, function(p) self:on_page(p - self.page) end),
    })
end

return Series
