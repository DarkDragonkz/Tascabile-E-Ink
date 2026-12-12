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
                    app:notice("La fonte non ha restituito capitoli: resta l'elenco salvato.", 4)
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
        return {
            title = self:selected_count() .. " selezionati",
            actions = {
                { icon = "download", callback = function() self:download_selected() end },
                { icon = "delete", callback = function() self:delete_selected() end },
                { icon = "check", callback = function() self:mark_selected(true) end },
                { icon = "close", callback = function() self.selecting = false self.selected = {} self.app:refresh() end },
            },
        }
    end
    -- one secondary entry point ("…"); the title is in the header on page 1
    -- keep_height: the bar is as tall on page 1 as on the others, so the rows per
    -- page never depend on the page (N-01/N-02)
    return { title = self.page == 1 and "" or self.entry.title, keep_height = true,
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
    if #list == 0 then return self.app:notice("Nessun capitolo da cercare") end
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
    C.ask("Vai al capitolo", hint, "Vai", function(value)
        local index, exact = Series.find_chapter(list, value)
        if not index then return self.app:notice("Nessun capitolo trovato") end
        self:go_to(list[index].id)
        if not exact then self.app:notice("Capitolo più vicino: " .. (list[index].label or "")) end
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
        return self.app:notice("Nessun capitolo in lettura")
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
    if all_n == 0 then return app:notice("Nessun capitolo scaricato in questa serie") end
    app:menu("Elimina capitoli scaricati", {
        { text = "Già letti (" .. read_n .. ")", enabled = read_n > 0, callback = function()
            Bulk.delete_downloads(app, self.key, is_read, read_n == 1 and "capitolo già letto" or "capitoli già letti")
        end },
        { text = "Tutti gli scaricati (" .. all_n .. ")", callback = function()
            Bulk.delete_downloads(app, self.key, nil)
        end },
        { text = "Seleziona capitoli…", callback = function() self.selecting = true app:refresh() end },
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
    self.app:menu("Mostra capitoli", buttons)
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
        if self.app:save_data(lib) then self.app:notice("Aggiunto alla libreria") end
        self.app:refresh()
    end
end

function Series:enqueue(ids)
    if #ids == 0 then return self.app:notice("Nessun capitolo da scaricare") end
    local ctx = self.app.ctx
    self.app:online(function()
        local added, err = ctx.queue:enqueue(self.key, ids)
        if err then
            self.app:notice(err)
        elseif ctx.queue.paused then
            self.app:notice(added .. " capitoli in coda (coda in pausa: riprendila da Download)", 3)
        else
            self.app:notice(added .. " capitoli in coda")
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
        { text = "Tutti (" .. #data.chapters .. ")", callback = function()
            -- asks only when something is left to download, saying how much
            local ids = pick(function() return true end)
            if #ids == 0 then return self:enqueue(ids) end
            self.app:confirm("Scaricare " .. (#ids == 1 and "1 capitolo" or (#ids .. " capitoli")) .. " di «"
                .. (self.entry.title or "") .. "»?\nOccupano spazio sul Kindle; si possono eliminare quando vuoi "
                .. "da Download o dalla scheda.", "Scarica", function() self:enqueue(ids) end,
                { title = "Scarica tutti" })
        end },
        { text = "Seleziona capitoli…", callback = function() self.selecting = true self.app:refresh() end },
    }) do items[#items + 1] = it end
    self.app:menu("Scarica capitoli", items)
end

function Series:download_selected()
    local ids = {}
    for _, ch in ipairs(self.app.ctx.library:chapter_data(self.key).chapters) do
        if self.selected[ch.id] then ids[#ids + 1] = ch.id end
    end
    self.selecting, self.selected = false, {}
    self:enqueue(ids)
end

function Series:mark_selected(value)
    local lib = self.app.ctx.library
    for id in pairs(self.selected) do lib:set_read(self.key, id, value) end
    self.app:save_data(lib)
    self.selecting, self.selected = false, {}
    self.app:refresh()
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
        items[#items + 1] = { text = "Rimuovi dalla Libreria…", callback = function() self:toggle_library() end }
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
    add("Rileggi dal primo capitolo", function()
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
    add("Segna tutto come letto", function() lib:set_read_upto(self.key, nil, true) app:save_data(lib) app:refresh() end,
        total > 0 and done < total)
    add("Segna tutto come non letto", function() lib:set_read_upto(self.key, nil, false) app:save_data(lib) app:refresh() end,
        done > 0)
    add("Elimina capitoli scaricati…", function() self:delete_menu() end, self.source ~= nil)
    add("Seleziona capitoli…", function() self.selecting = true app:refresh() end)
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
        { text = "Segna letti fino a qui", callback = function() lib:set_read_upto(self.key, ch.order, true) app:save_data(lib) app:refresh() end },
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
        add("Togli dalla cache", function() done(queue:delete_download(self.key, ch.id)) end)
    elseif state == "imported" then
        add("Elimina il file importato…", function() self:confirm_delete_imported(ch, info) end)
    elseif state == "missing" or state == "damaged" then
        if self.source then add("Scarica di nuovo", function() Bridge.redownload(app.ctx, self.key, ch.id, { app = app }) end) end
        add("Dimentica il file", function()
            app:confirm("Dimenticare il file di “" .. text.chapter_label(ch.label) .. "”?\nIl capitolo resta nella serie; letture e progressi restano salvati."
                .. ((state == "damaged") and "\nIl file non viene cancellato." or ""), "Dimentica", function()
                done(lib:forget_file(self.key, ch.id))
            end, { title = "Dimentica il file" })
        end)
    elseif self.source then
        add("Scarica", function() self:enqueue({ ch.id }) end)
    end
    add("Seleziona più capitoli", function()
        self.selecting = true
        self.selected[ch.id] = true
        app:refresh()
    end)
    local label = ChapterStatus.short(state, { offline = NetStatus.offline(), local_series = self.source == nil and not self.gone,
        gone = self.gone ~= nil })
    app:menu(text.chapter_label(ch.label) .. (label and (" · " .. label) or ""), items, { split = true })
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
        "). Il capitolo resta nella serie come file mancante; letture e progressi restano salvati.",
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
        self.app:refresh("flip")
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
    d.cover_path = app:cover_path(self, entry.cover_url, Grid.referer_for(entry.source))
    d.source_name = self.source and self.source.name
        or (self.gone and (self.gone.name .. " · non più disponibile")) or "File locali"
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
        elseif self.gone then
            d.read_label, d.read = "Collega una fonte", function() self:manage_sources() end
            d.resume = { text = d.read_label, short = d.read_label, enabled = true }
        elseif self.source and #self.app.ctx.library:chapter_data(self.key).chapters == 0 then
            d.read_label, d.read = "Carica i capitoli", function() self:fetch() self.app:refresh() end
            d.resume = { text = d.read_label, short = d.read_label, enabled = true }
        end
    end
    d.status = function() self:status_menu() end
    d.toggle = function() self:toggle_library() end
    return d
end

function Series:header(w)
    self._links_inline = false
    local id = C.style.id
    if C.style.mela then return self:header_mela(w) end -- style A and inside LibriMela
    if id == "scaffale" then return self:header_shelf(w) end
    if id == "indice" then return self:header_index(w) end
    if C.style.integrated then return self:header_simpleui(w) end -- SimpleUI
    return self:header_library(w)
end

--- Mela (LibriMela / Apple Books), mockup Colorsoft approvato: copertina a
-- sinistra; titolo serif, autore, fonte e stato, il numero dei capitoli (e dei
-- nuovi) nel colore di richiamo e «Riprendi» nero a destra; sotto, a tutta
-- larghezza, tre capsule grigie. La trama non è più nella scheda: «Trama e
-- dettagli» apre la sua pagina, e la scheda lascia il posto ai capitoli.
function Series:header_mela(w)
    local theme = self.app.theme
    local d = self:header_data()
    local entry = d.entry
    local pad = C.px(18)
    local inner = w - pad * 2
    -- side by side (landscape): a column of its own, larger cover, capsules stacked
    local column = self.in_column
    local cover_w = math.floor(w * (column and 0.3 or 0.18))
    local cover_h = math.floor(cover_w * 1.5)
    local gap = C.px(16)
    local info_w = inner - cover_w - gap
    -- measured without max_width: a cut title is never wider than the column
    local title = C.title_text(theme, entry.title or "", 28)
    if title:getSize().w > info_w then
        -- long titles on two lines (KOReader's TextBoxWidget cuts the rest with "…")
        title = C.textbox(theme, entry.title or "", info_w, 22, { font = C.style.title_font, height = C.px(62) })
    end
    local info = { title, C.vspace(C.px(4)) }
    if #d.meta > 0 then
        info[#info + 1] = C.text(theme, table.concat(d.meta, " · "), 17, { max_width = info_w })
        info[#info + 1] = C.vspace(C.px(2))
    end
    local facts = { d.source_name }
    if entry.status and entry.status ~= "" then facts[#facts + 1] = text.status_label(entry.status) end
    if self.gone then
        -- «… · non più disponibile» wraps instead of being cut (landscape column)
        info[#info + 1] = C.textbox(theme, table.concat(facts, " · "), info_w, 15, { color = theme.text2 })
    else
        info[#info + 1] = C.text(theme, table.concat(facts, " · "), 15, { color = theme.text2, max_width = info_w })
    end
    info[#info + 1] = C.vspace(C.px(2))
    -- the size of the series and its news, in the highlight colour (bold ink in grey)
    -- the chapters really listed (a local folder: only those), else the source's count
    local listed = #self.app.ctx.library:chapter_data(self.key).chapters
    local n = (listed > 0 or not self.source) and listed or (entry.chapter_count or 0)
    local count = text.thousands(n) .. d.unit
    local new = tonumber(entry.new_chapters) or 0
    if new > 0 then count = count .. " · " .. new .. (new == 1 and " nuovo" or " nuovi") end
    info[#info + 1] = C.highlight_text(theme, count, 16, { max_width = info_w })
    info[#info + 1] = C.vspace(C.px(10))
    info[#info + 1] = C.button(theme, d.read_label, info_w, d.read,
        { primary = true, disabled = not d.resume.enabled, height = C.px(44), size = 17 })
    local top = C.hgroup({ C.hspace(pad), C.cover(theme, d.cover_path, cover_w, cover_h, entry.title),
        C.hspace(gap), C.vgroup(info) }, "top")
    -- library state (tap: reading status; long press: add/remove), download (a
    -- local series has its files already: «Ricontrolla» rereads the folder), plot
    -- (two capsules when the black button already rereads the folder)
    local pill_gap = C.px(10)
    local small = { height = C.px(36), size = 15 }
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
    if column then
        local rows = { top, C.vspace(C.px(14)) }
        local function add(label, cb, opts)
            rows[#rows + 1] = C.hgroup({ C.hspace(pad), C.button(theme, label, inner, cb, opts) })
            rows[#rows + 1] = C.vspace(C.px(8))
        end
        add(entry.in_library and "In Libreria" or "+ Libreria", d.status, { height = small.height, size = small.size, hold = d.toggle })
        if second then add(second[1], second[2], small) end
        add("Trama e dettagli", function() self:show_details() end, small)
        local group = C.vgroup(rows)
        return group, group:getSize().h
    end
    local pills = { C.hspace(pad),
        C.button(theme, entry.in_library and "In Libreria" or "+ Libreria", pill_w, d.status,
            { height = small.height, size = small.size, hold = d.toggle }) }
    if second then
        pills[#pills + 1] = C.hspace(pill_gap)
        pills[#pills + 1] = C.button(theme, second[1], pill_w, second[2], small)
    end
    pills[#pills + 1] = C.hspace(pill_gap)
    pills[#pills + 1] = C.button(theme, "Trama e dettagli", inner - pill_w * (n_pills - 1) - pill_gap * (n_pills - 1),
        function() self:show_details() end, small)
    pills = C.hgroup(pills)
    local group = C.vgroup({ top, C.vspace(C.px(12)), pills })
    return group, group:getSize().h
end

--- Dentro SimpleUI: copertina con ombra a sinistra, dati a destra, pulsante nero
-- e due grigi come nelle finestre di SimpleUI.
function Series:header_simpleui(w)
    local theme = self.app.theme
    local d = self:header_data()
    local entry = d.entry
    local pad = C.px(20)
    -- compact cover: the chapter list is the main content of the page
    local cover_w = math.floor(w * 0.2)
    local cover_h = math.floor(cover_w * 1.5)
    local info_w = w - cover_w - pad * 3
    local facts = {}
    if entry.status and entry.status ~= "" then facts[#facts + 1] = text.status_label(entry.status) end
    facts[#facts + 1] = (entry.chapter_count or 0) .. d.unit
    local info = {
        C.textbox(theme, entry.title or "", info_w, 22, { bold = true, height = C.px(34) }),
    }
    if #d.meta > 0 then info[#info + 1] = C.text(theme, d.meta[1], 16, { max_width = info_w }) end
    info[#info + 1] = C.text(theme, table.concat(facts, " · "), 15, { color = theme.text2, max_width = info_w })
    info[#info + 1] = C.vspace(C.px(10))
    info[#info + 1] = C.button(theme, d.read_label, info_w, d.read, { primary = true, disabled = not d.resume.enabled, height = C.px(44), size = 17 })
    info[#info + 1] = C.vspace(C.px(8))
    -- secondary actions, compact: library state, download, details (plot and metadata)
    local gap = C.px(8)
    local third = math.floor((info_w - gap * 2) / 3)
    local small = { height = C.px(40), size = 15 }
    info[#info + 1] = C.hgroup({
        C.button(theme, entry.in_library and "In libreria" or "+ Libreria", third, d.status,
            { height = small.height, size = small.size, hold = d.toggle, dropdown = entry.in_library }),
        C.hspace(gap),
        C.button(theme, "Scarica", third, function() self:download_menu() end,
            { height = small.height, size = small.size, dropdown = true, disabled = self.gone ~= nil }),
        C.hspace(gap),
        C.button(theme, "Dettagli ›", third, function() self:show_details() end, small),
    })
    local group = C.hgroup({ C.hspace(pad), C.cover(theme, d.cover_path, cover_w, cover_h, entry.title), C.hspace(pad), C.vgroup(info) }, "top")
    return group, group:getSize().h
end

--- A · Libreria: copertina centrata, titolo con grazie, un pulsante grande.
function Series:header_library(w)
    local theme = self.app.theme
    local d = self:header_data()
    local entry = d.entry
    local pad = C.px(20)
    local inner = w - pad * 2
    local cover_w = math.floor(w * 0.16)
    local cover_h = math.floor(cover_w * 1.5)
    local facts = {}
    for _, m in ipairs(d.meta) do facts[#facts + 1] = m end
    if entry.status then facts[#facts + 1] = text.status_label(entry.status) end
    facts[#facts + 1] = (entry.chapter_count or 0) .. d.unit
    facts[#facts + 1] = d.source_name
    local items = {
        C.center(w, cover_h, C.cover(theme, d.cover_path, cover_w, cover_h, entry.title)),
        C.vspace(C.px(6)),
        C.center(w, C.px(36), C.title_text(theme, entry.title or "", 26, { max_width = inner })),
        C.center(w, C.px(22), C.text(theme, table.concat(facts, " · "), 14, { color = theme.text2, max_width = inner })),
        C.vspace(C.px(10)),
    }
    -- one evident primary action; download and library state as square buttons beside it
    local sq = C.px(50)
    items[#items + 1] = C.hgroup({ C.hspace(pad),
        C.button(theme, d.read_label, inner - (sq + C.px(8)) * 2, d.read, { primary = true, disabled = not d.resume.enabled, height = sq }),
        C.hspace(C.px(8)),
        C.button(theme, "Scarica", sq, function() self:download_menu() end,
            { height = sq, size = 22, icon = "download", disabled = self.gone ~= nil }),
        C.hspace(C.px(8)),
        C.button(theme, entry.in_library and "✓" or "+", sq, d.status, { height = sq, size = 22, hold = d.toggle, icon = entry.in_library and "check" or nil }),
    })
    local group = C.vgroup(items)
    return group, group:getSize().h
end

--- B · Scaffale: copertina piccola a sinistra, etichette, "Riprendi" e due tasti quadrati.
function Series:header_shelf(w)
    local theme = self.app.theme
    local d = self:header_data()
    local entry = d.entry
    local pad = C.px(16)
    local cover_w = math.floor(w * 0.22)
    local cover_h = math.floor(cover_w * 1.5)
    local info_w = w - cover_w - pad * 3
    local chips = {}
    for _, label in ipairs({ text.status_label(entry.status), d.source_name, d.lang }) do
        if label then
            if #chips > 0 then chips[#chips + 1] = C.hspace(C.px(6)) end
            chips[#chips + 1] = C.chip(theme, label, { size = 13 })
        end
    end
    local count = (entry.chapter_count or 0) .. d.unit
    local function plural(n, one, many) return n .. " " .. (n == 1 and one or many) end
    if (entry.new_chapters or 0) > 0 then count = count .. " · " .. plural(entry.new_chapters, "nuovo", "nuovi") end
    local on_device = Library.on_device(entry)
    if on_device > 0 then count = count .. " · " .. plural(on_device, self.source and "scaricato" or "sul dispositivo", self.source and "scaricati" or "sul dispositivo") end
    local info = { C.textbox(theme, entry.title or "", info_w, 22, { bold = true, height = C.px(60) }) }
    if #d.meta > 0 then info[#info + 1] = C.text(theme, table.concat(d.meta, " · "), 15, { color = theme.text2, max_width = info_w }) end
    info[#info + 1] = C.vspace(C.px(6))
    if Works.linkable(entry) then
        -- the sources and AniList where the source chip was: no extra row in this dense style
        self._links_inline = true
        info[#info + 1] = self:links_row(info_w, C.px(30))
        -- the source chips only name it: a source taken out of Tascabile says so
        if self.gone then
            info[#info + 1] = C.vspace(C.px(4))
            info[#info + 1] = C.text(theme, d.source_name, 14, { color = theme.text2, max_width = info_w })
        end
    else
        info[#info + 1] = C.hgroup(chips)
    end
    info[#info + 1] = C.vspace(C.px(6))
    info[#info + 1] = C.text(theme, count, 14, { bold = true, max_width = info_w })
    local top = C.hgroup({ C.hspace(pad), C.cover(theme, d.cover_path, cover_w, cover_h, entry.title), C.hspace(pad), C.vgroup(info) }, "top")
    local sq = C.px(50)
    local main_w = w - pad * 2 - (sq + C.px(8)) * 2
    local actions = C.hgroup({
        C.hspace(pad),
        C.button(theme, d.read_label, main_w, d.read, { primary = true, disabled = not d.resume.enabled, height = sq }),
        C.hspace(C.px(8)),
        C.button(theme, entry.in_library and "✓" or "+", sq, d.status, { height = sq, size = 22, hold = d.toggle, icon = entry.in_library and "check" or nil }),
        C.hspace(C.px(8)),
        C.button(theme, "Scarica", sq, function() self:download_menu() end,
            { height = sq, size = 22, icon = "download", disabled = self.gone ~= nil }),
    })
    local group = C.vgroup({ top, C.vspace(C.px(12)), actions })
    return group, group:getSize().h
end

--- C · Indice: titolo grande, tabella dei dati, pulsante nero e due collegamenti.
function Series:header_index(w)
    local theme = self.app.theme
    local d = self:header_data()
    local entry = d.entry
    local pad = C.px(20)
    local inner = w - pad * 2
    local thumb_w, thumb_h = C.px(64), C.px(96)
    local title_w = inner - thumb_w - C.px(14)
    local head = C.hgroup({
        C.hspace(pad),
        C.vgroup({
            C.vspace(C.px(8)),
            C.title_text(theme, entry.title or "", 32, { max_width = title_w }),
            C.vspace(C.px(4)),
            C.text(theme, table.concat(d.meta, " · "), 16, { max_width = title_w }),
        }),
        C.hspace(C.px(14)),
        C.cover(theme, d.cover_path, thumb_w, thumb_h, ""),
    }, "top")
    local count = tostring(entry.chapter_count or 0)
    if (entry.new_chapters or 0) > 0 then count = count .. " · " .. entry.new_chapters .. (entry.new_chapters == 1 and " nuovo" or " nuovi") end
    if Library.on_device(entry) > 0 then count = count .. " · " .. Library.on_device(entry) .. " sul Kindle" end
    local key_w = C.px(130)
    local facts = {
        { "Stato", entry.status or "—" },
        { "Fonte", d.source_name .. (d.lang and (" · " .. d.lang:lower()) or "") },
        { "Capitoli", count },
    }
    if Works.linkable(entry) then
        -- sources and AniList in the «Fonte» line: no extra row in this style
        self._links_inline = true
        facts[2] = { "Fonti", self:links_row(inner - key_w, C.px(30)), widget = true }
        -- a source taken out of Tascabile: said in a line of its own
        if self.gone then table.insert(facts, 3, { "Stato fonte", "non più disponibile" }) end
    end
    -- the plot is one tap away from "Mostra trama" under the header
    local items = { head, C.vspace(C.px(12)), C.hgroup({ C.hspace(pad), C.separator(theme, inner) }) }
    local fact_h = C.px(32)
    for _, f in ipairs(facts) do
        local value = f.widget and f[2] or C.text(theme, f[2], 16, { max_width = inner - key_w, bold = f[3] })
        local fh = f.widget and C.px(38) or fact_h
        local line = C.hgroup({ C.hspace(pad),
            C.left(key_w, fh, C.label_text(theme, f[1], 12)),
            C.left(inner - key_w, fh, value) })
        items[#items + 1] = f[3] and C.tap(line, function() self:show_description() end, nil, w, fh) or line
        items[#items + 1] = C.hgroup({ C.hspace(pad), C.separator(theme, inner) })
    end
    items[#items + 1] = C.vspace(C.px(12))
    items[#items + 1] = C.hgroup({ C.hspace(pad), C.button(theme, d.read_label, inner, d.read,
        { primary = true, disabled = not d.resume.enabled, height = C.px(52) }) })
    local link_h = C.px(44)
    local dl = C.text(theme, "Scarica…", 16, { bold = true })
    local st = C.text(theme, d.status_label, 16, { bold = true })
    local links = { C.hspace(pad) }
    -- a source taken out of Tascabile: nothing to download, only the library state
    if not self.gone then
        links[#links + 1] = C.tap(C.left(dl:getSize().w, link_h, dl), function() self:download_menu() end, nil, dl:getSize().w, link_h)
        links[#links + 1] = C.hspace(C.px(28))
    end
    links[#links + 1] = C.tap(C.left(st:getSize().w, link_h, st), d.status, d.toggle, st:getSize().w, link_h)
    items[#items + 1] = C.hgroup(links)
    local group = C.vgroup(items)
    return group, group:getSize().h
end

-- ------------------------------------------------------- fonti e tracking --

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
    local h = self._chip_h or C.px(36)
    local content = { Logos.widget(theme, source_id, self._chip_h and 18 or 20) }
    if label then
        content[#content + 1] = C.hspace(C.px(8))
        content[#content + 1] = C.text(theme, label, 15, { bold = active or strong or not C.style.mela, color = theme.text })
    end
    local inner = C.hgroup(content, "center")
    local border = math.max(1, C.px(active and 2.5 or (C.style.mela and 0 or 1)))
    if C.style.mela and not active then border = 0 end
    local w = inner:getSize().w + C.px((label and label ~= "+") and 26 or 16)
    local frame = FrameContainer:new({
        bordersize = border, color = theme.text, padding = 0, margin = 0,
        radius = math.floor(h / 2), background = (C.style.mela and not active) and theme.surface or theme.bg,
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
    local pad = C.px(C.style.mela and 18 or 16)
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
        local mw, mh = t:getSize().w + C.px(20), self._chip_h or C.px(36)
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

--- Parte destra della riga: «Nuovo» nel colore di richiamo, poi avanzamento e
-- stato del file (icona piccola e parola, in grigio).
function Series:row_trailing(parts, max_w)
    local theme = self.app.theme
    local items = {}
    local icon = C.px(18)
    local caps = C.style.id == "indice"
    for i, p in ipairs(parts) do
        if i > 1 then items[#items + 1] = C.hspace(C.px(10)) end
        local label = caps and C.upper(p.text) or p.text
        if p.highlight then
            items[#items + 1] = C.highlight_text(theme, label, 15)
        else
            if p.icon then
                items[#items + 1] = C.icon(theme, p.icon, icon)
                items[#items + 1] = C.hspace(C.px(4))
            end
            items[#items + 1] = C.text(theme, label, 15, { color = theme.text2 })
        end
    end
    local row = C.hgroup(items, "center")
    if row:getSize().w > max_w then
        -- too long (rare: new, started and a file state together): the words only
        local words = {}
        for _, p in ipairs(parts) do words[#words + 1] = p.text end
        row = C.text(theme, table.concat(words, " · "), 14, { color = theme.text2, max_width = max_w })
    end
    return row
end

function Series:chapter_row(ch, data, w)
    local app, theme = self.app, self.app.theme
    local st = self:chapter_state(ch, data)
    local mark = st.mark
    if self.selecting then
        mark = self.selected[ch.id] and "selected" or "unselected"
    elseif self.highlight == ch.id then
        mark = "current"
    end
    local sub = {}
    if ch.volume then sub[#sub + 1] = "Vol. " .. text.number_label(ch.volume) end
    if ch.title and ch.title ~= "" and ch.title ~= ch.label then sub[#sub + 1] = ch.title end
    if ch.date then sub[#sub + 1] = os.date("%d/%m/%Y", ch.date) end
    local leading = C.state_mark(theme, mark)
    -- a new chapter: the dot in the highlight colour too (in grey mode the filled ink dot)
    if mark == "new" then leading = C.tint(theme, leading) end
    return C.row(theme, w, {
        title = text.chapter_label(ch.label),
        subtitle = #sub > 0 and table.concat(sub, " · ") or nil,
        bold = not st.read and not st.unavailable,
        title_color = st.unavailable and theme.text2 or nil,
        size = C.style.mela and 18 or nil,
        trailing = #st.parts > 0 and self:row_trailing(st.parts, math.floor(w * 0.45)) or nil,
        chevron = false,
        height = self:row_height(),
        leading = leading,
        leading_w = C.px(32),
        callback = function()
            if self.selecting then
                self.selected[ch.id] = not self.selected[ch.id] or nil
                app:refresh()
            else
                self:read(ch)
            end
        end,
        hold = function() self:chapter_menu(ch) end,
    })
end


--- Altezza di una riga di capitolo: più fitta nello stile Scaffale; nello stile
-- Mela titolo e «Vol. · data» su due righe ariose, come nel mockup.
function Series:row_height()
    if C.style.mela then return C.px(56) end
    return C.px(C.style.row_dense and 54 or 60)
end

--- Riga d'accesso ai capitoli, uguale su ogni pagina: vai al capitolo, quello in
-- lettura, ordine. Sotto, una riga d'informazioni ad altezza fissa (conteggi e
-- stato dell'aggiornamento), così le righe per pagina non cambiano.
function Series:access_bar(w, list, first_page)
    local theme = self.app.theme
    if C.style.mela then return self:chapters_head(w, list) end
    local pad, gap = C.px(16), C.px(8)
    local desc = self.app.ctx.settings:get("chapter_order") == "desc"
    local opts = { height = C.px(42), size = 15 }
    local bw = math.floor((w - pad * 2 - gap * 3) / 4)
    local buttons = C.hgroup({
        C.hspace(pad),
        C.button(theme, Series.FILTER_LABELS[self.filter or "all"], bw, function() self:filter_menu() end, { height = opts.height, size = opts.size, dropdown = true }),
        C.hspace(gap),
        -- the label says the order in use; a tap switches it (no arrow: it opens nothing)
        C.button(theme, desc and "Recenti" or "Dal primo", bw, function() self:toggle_order() end, opts),
        C.hspace(gap),
        C.button(theme, "In lettura", bw, function() self:show_current() end, opts),
        C.hspace(gap),
        C.button(theme, "Vai a…", bw, function() self:ask_chapter() end, opts),
    })
    local unit = " " .. text.units(self.entry.kind, self._total or #list)
    local total = self._total or #list
    local info = { (self.filter ~= "all") and (#list .. " di " .. total .. unit) or (#list .. unit) }
    local new = self.entry.new_chapters or 0
    if new > 0 then info[#info + 1] = new .. (new == 1 and " nuovo" or " nuovi") end
    if self.loading then
        info[#info + 1] = "aggiornamento dalla fonte…"
    elseif self.error then
        -- a short reason, tappable to retry: the full message is on the empty list
        info[#info + 1] = C.error_title(self.error) .. " · Riprova"
    end
    local line_h = C.px(34)
    local more_w = 0
    local more
    if first_page and not C.style.integrated and self.entry.description and self.entry.description ~= "" then
        -- page 1: explicit "Mostra trama" (full text and genres) on the same line
        local t = C.text(theme, "Mostra trama ›", 15, { bold = true })
        more_w = t:getSize().w + pad * 2
        more = C.tap(C.center(more_w, line_h, t), function() self:show_description() end, nil, more_w, line_h)
    end
    local info_w = C.left(w - more_w, line_h, C.hgroup({ C.hspace(pad),
        C.text(theme, table.concat(info, " · "), 14, { color = theme.text2, max_width = w - more_w - pad * 2 }) }))
    if self.error and not self.loading then
        info_w = C.tap(info_w, function() self:fetch() end, nil, w - more_w, line_h)
    end
    local line = C.hgroup({ info_w, more })
    return C.vgroup({ C.vspace(C.px(4)), buttons, line, C.separator(theme, w) })
end

--- Mela (mockup): «Capitoli» grande con il conteggio a destra («1.203
-- disponibili», «12 di 1.203» con un filtro, l'aggiornamento o l'errore con
-- «Riprova»), poi quattro capsule: il filtro attivo in nero (tocco: scelta del
-- filtro), l'ordine, il capitolo in lettura, «Vai al capitolo». Uguale su ogni
-- pagina, così il titolo della serie in alto e questa intestazione restano
-- anche dalla seconda pagina e le righe per pagina non cambiano (N-01/N-02).
function Series:chapters_head(w, list)
    local theme = self.app.theme
    local pad = C.px(18)
    local inner = w - pad * 2
    local comic = self.entry.kind == "comic"
    local total = self._total or #list
    local info
    if self.loading then
        info = "Aggiornamento dalla fonte…"
    elseif self.error then
        info = C.error_title(self.error) .. " · Riprova"
    elseif (self.filter or "all") ~= "all" then
        info = text.thousands(#list) .. " di " .. text.thousands(total)
    else
        info = text.thousands(total) .. (total == 1 and " disponibile" or " disponibili")
    end
    local head_h = C.px(50)
    local heading = C.title_text(theme, comic and "Numeri" or "Capitoli", 26)
    local info_w = math.max(C.px(80), inner - heading:getSize().w - C.px(16))
    local right = C.right(info_w, head_h, C.text(theme, info, 15, { color = theme.text2, max_width = info_w }))
    if self.error and not self.loading then right = C.tap(right, function() self:fetch() end, nil, info_w, head_h) end
    local head = C.hgroup({ C.hspace(pad), C.left(inner - info_w, head_h, heading), right, C.hspace(pad) })
    -- capsules as wide as their words, the space left shared out (as in the mockup)
    local desc = self.app.ctx.settings:get("chapter_order") == "desc"
    local segs = {
        { label = Series.FILTER_LABELS[self.filter or "all"], primary = true, callback = function() self:filter_menu() end },
        { label = desc and "Recenti" or "Dal primo", callback = function() self:toggle_order() end },
        { label = "In lettura", callback = function() self:show_current() end },
        { label = comic and "Vai al numero" or "Vai al capitolo", callback = function() self:ask_chapter() end },
    }
    local gap, size, seg_h = C.px(8), 15, C.px(38)
    local natural, sum = {}, 0
    for i, sg in ipairs(segs) do
        natural[i] = C.text(theme, sg.label, size, { bold = true }):getSize().w + C.px(28)
        sum = sum + natural[i]
    end
    local spare = inner - gap * (#segs - 1) - sum
    local row = { C.hspace(pad) }
    local used = 0
    for i, sg in ipairs(segs) do
        local bw
        if spare >= 0 then
            bw = natural[i] + math.floor(spare / #segs)
        else
            bw = math.floor((inner - gap * (#segs - 1)) / #segs)
        end
        if i == #segs then bw = inner - gap * (#segs - 1) - used end
        used = used + bw
        if i > 1 then row[#row + 1] = C.hspace(gap) end
        row[#row + 1] = C.button(theme, sg.label, bw, sg.callback, { primary = sg.primary, height = seg_h, size = size })
    end
    return C.vgroup({ C.vspace(C.px(4)), head, C.hgroup(row), C.vspace(C.px(10)) })
end

--- Separatore tra le righe: nello stile Mela rientrato fino al testo, come nel
-- mockup e nelle righe di LibriMela; altrimenti a tutta larghezza.
function Series:rule(w)
    local theme = self.app.theme
    if not C.style.mela then return C.separator(theme, w) end
    local left = C.px(18) + C.px(16) + C.px(32)
    return C.hgroup({ C.hspace(left), C.separator(theme, w - left - C.px(18)) })
end

--- Intestazione della pagina 1: dati, pulsante principale, trama in due righe con
-- "Mostra trama" esplicito.
function Series:first_page_top(w)
    local theme = self.app.theme
    local top = { C.vspace(C.px(C.style.mela and 4 or 12)), (self:header(w)) }
    local links = self:links_block(w)
    if links then top[#top + 1] = links end
    -- inside SimpleUI the plot is in "Dettagli": more chapters on page 1 (Mela: in its header)
    local desc = C.style.id ~= "indice" and not C.style.integrated and not C.style.mela and self.entry.description
    if desc and desc ~= "" then
        top[#top + 1] = C.vspace(C.px(10))
        local box = C.textbox(theme, desc, w - C.px(32), 15, { color = theme.text2, height = C.px(44) })
        top[#top + 1] = C.tap(C.hgroup({ C.hspace(C.px(16)), box }), function() self:show_description() end)
    end
    return C.vgroup(top)
end

--- Righe per pagina, misurate sulle intestazioni vere: pagina 1 (scheda) e pagine
-- successive (solo riga d'accesso). L'altezza dell'intestazione si rimisura quando
-- cambiano i dati o lo spazio.
function Series:measure(w, h, list, first_top, side)
    local row_h = self:row_height() + math.max(1, C.px(C.style.rule_px or 1))
    local bar_h = self:access_bar(w, list, true):getSize().h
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
    self.rest_rows = math.max(1, math.floor((h - bar_h) / row_h))
    -- side by side (landscape): the header is in its own column, every page alike
    self.first_rows = side and self.rest_rows or math.max(1, math.floor((h - cache.h - bar_h) / row_h))
end

--- Orizzontale: intestazione a sinistra e capitoli a destra, se lo schermo è largo
-- e l'intestazione sopra l'elenco lascerebbe meno di tre capitoli.
function Series:side_by_side(w, h)
    if w <= h * 1.15 or w < C.px(800) then return nil end
    local lw = math.floor(w * 0.42)
    local row_h = self:row_height() + math.max(1, C.px(C.style.rule_px or 1))
    local top_h = self:first_page_top(w):getSize().h
    if h - top_h - C.px(48) - C.px(60) >= row_h * 3 then return nil end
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
        local column = { C.vspace(C.px(C.style.mela and 4 or 12)), header }
        local links = self:links_block(lw)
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
                C.center(w, C.px(70), C.text(theme, "Nessun capitolo: " .. Series.FILTER_LABELS[self.filter]:lower(), 17, { color = theme.text2 })),
                C.center(w, C.px(56), C.button(theme, "Mostra tutti", math.floor(w / 2), function() self:set_filter("all") end, { height = C.px(44), size = 16 })),
            })
        elseif self.error and not self.loading then
            -- no chapters and the source failed: reason, «Riprova», downloaded chapters
            local used = (first_top and first_top:getSize().h or 0) + self:access_bar(w, list, true):getSize().h
            empty = C.error_state(theme, w, math.max(C.px(240), h - used - C.px(8)), self.error, {
                retry = function() self:fetch() end,
                library = function() self.app:open_section("library") end,
            })
        else
            empty = C.center(w, C.px(120), C.text(theme,
                self.loading and "Caricamento dei capitoli…" or "Nessun capitolo disponibile", 17, { color = theme.text2 }))
        end
        local parts = {}
        if first_top then parts[#parts + 1] = first_top end
        parts[#parts + 1] = self:access_bar(w, list, true)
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
    items[#items + 1] = self:access_bar(w, list, side or self.page == 1)
    for i = s, e do
        items[#items + 1] = self:chapter_row(list[i], data, w)
        items[#items + 1] = self:rule(w)
    end
    if pages <= 1 then return C.top(w, h, C.vgroup(items)) end
    return C.vgroup({
        C.top(w, h - pager_h, C.vgroup(items)),
        C.pager(theme, w, self.page, pages, function(p) self:on_page(p - self.page) end),
    })
end

return Series
