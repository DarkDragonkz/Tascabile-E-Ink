--[[--
Ponte tra Tascabile e il lettore nativo di KOReader.

Decisione (vedi docs/ARCHITETTURA.md, ADR-003): la lettura usa sempre il
motore di KOReader sul CBZ del capitolo. Per la lettura "online" il capitolo
va nella cache interna (temporaneo) e si apre appena ci sono le prime pagine
(T-7, `downloads/early`); le altre arrivano mentre si legge: così
zoom, ritaglio dei bordi, doppia pagina, rotazione, contrasto, colore/grigi,
refresh e luce restano quelli di KOReader, e i progressi sono affidabili.

Prima di aprire un capitolo:
- `inverse_reading_order` (destra→sinistra) viene impostato per i manga, solo
  se il file non ha già una preferenza dell'utente;
- `last_page` viene impostato dalla libreria se KOReader non ha ancora una
  posizione salvata per quel file (es. CBZ riscaricato).
]]

local fs = require("tascabile/util/fs")
local Bridge = {}

--- Stato condiviso tra l'istanza del plugin nel FileManager e quella nel lettore.
Bridge.state = {
    reopen = false,     -- riaprire Tascabile quando torna il FileManager
    switching = false,  -- passaggio diretto a un altro capitolo
    reopen_series = nil,
    origin = nil,       -- { origin = "library", host_origin } della lettura in corso
    saved_ui = nil,     -- App:snapshot() della finestra chiusa per leggere (ritorno nello stesso punto)
    reading = nil,      -- { path, key, chapter } del capitolo aperto nel lettore (describe dei fornitori)
}

local opening

local function release_opening()
    local request = opening
    opening = nil
    if request then request.ctx.queue:unpin_file(request.path) end
end

--- Il lettore assume la protezione del file alla ricezione di ReaderReady.
function Bridge.take_opening(path)
    if opening and opening.path == path then
        local request = opening
        opening = nil
        return request
    end
end

--- Si sta aprendo o ricaricando un capitolo: le schermate che KOReader chiude nel
-- frattempo non sono un'uscita, e il salvataggio rimandato resta rimandato.
function Bridge.in_transition()
    return opening ~= nil
end

--- KOReader torna al FileManager se l'apertura del CBZ fallisce: restituisce la
-- richiesta non riuscita (serie e capitolo), così la finestra torna con l'errore.
function Bridge.file_manager_ready()
    if opening and opening.started then
        local failed = opening
        release_opening()
        Bridge.state.switching = false
        return failed
    end
end

--- Preferenze iniziali del lettore per un capitolo, solo se il file non ne ha già:
-- direzione, pagina e modo di visualizzazione (`kopt_page_scroll`: 0 = una pagina
-- per schermata, 1 = scorrimento continuo, scelto solo per le strisce verticali).
-- Senza questo un capitolo eredita la modalità continua globale e le tavole
-- risultano tagliate tra una schermata e l'altra.
local function seed_doc_settings(path, rtl, page, strip)
    local ok, DocSettings = pcall(require, "docsettings")
    if not ok then return end
    local ds = DocSettings:open(path)
    local changed = false
    if rtl ~= nil and ds:readSetting("inverse_reading_order") == nil then
        ds:saveSetting("inverse_reading_order", rtl)
        changed = true
    end
    if ds:readSetting("kopt_page_scroll") == nil then
        ds:saveSetting("kopt_page_scroll", strip and 1 or 0)
        changed = true
    end
    -- KOReader's default zoom for paged documents is "page width" (genus 3): a manga
    -- page taller than the screen ratio loses its bottom (seen in the emulator on
    -- 30/11/2026). Whole page for normal pages, width for vertical strips.
    if ds:readSetting("zoom_mode") == nil and ds:readSetting("kopt_zoom_mode_genus") == nil then
        ds:saveSetting("zoom_mode", strip and "pagewidth" or "page")
        changed = true
    end
    if page and page > 1 and ds:readSetting("last_page") == nil then
        ds:saveSetting("last_page", page)
        changed = true
    end
    if changed then ds:flush() end
end

--- S-07: «capitolo» o «numero» (fumetti) per la serie `key`; `n` 1 se omesso.
local function unit(ctx, key, n)
    local entry = key and ctx.library:get(key)
    return require("tascabile/util/text").units(entry and entry.kind, n or 1)
end

local function reader_is_current(reader, document)
    return not reader or (require("apps/reader/readerui").instance == reader and reader.document == document)
end

--- Apre un file già presente sul dispositivo.
function Bridge.open_file(ctx, path, key, chapter_id, opts)
    opts = opts or {}
    if not fs.is_file(path) then return nil, "Il file di questo " .. unit(ctx, key) .. " non è più sul dispositivo." end
    local entry = key and ctx.library:get(key)
    local source = entry and ctx:source(entry.source)
    local rtl
    if source then
        rtl = source.reading_direction == "rtl" and ctx.settings:get("manga_rtl") or false
    elseif entry and entry.kind == "manga" then
        rtl = ctx.settings:get("manga_rtl")
    end
    local progress = key and chapter_id and ctx.library:progress(key, chapter_id)
    local info = key and chapter_id and ctx.library:download(key, chapter_id)
        or ctx.queue.early and ctx.queue:early(path)
    seed_doc_settings(path, rtl, progress and progress.page, info and info.strip)
    if key and chapter_id then
        -- record the opening so "Continua a leggere" is right even if KOReader crashes
        local p = progress or {}
        ctx.library:set_progress(key, chapter_id, p.page or 1, p.pages)
        -- saved once the page is on screen (ReaderReady); 5 s if the reader does not open
        ctx:save_later(5, nil, true)
    end
    local reader = opts.reader_ui
    local document = reader and reader.document
    local UIManager = require("ui/uimanager")
    local ReaderUI = require("apps/reader/readerui")
    local request = { ctx = ctx, path = path, key = key, chapter = chapter_id }
    ctx.queue:pin_file(path)
    release_opening()
    opening = request
    Bridge.state.reopen_series = key
    -- where the reader returns: the series page, with LibriMela's lit tab when the
    -- window was opened from its Home or Libreria; without a window the caller set it
    if opts.app then
        -- host_origin: the host's lit tab (LibriMela) when the series page comes back
        Bridge.state.origin = (opts.app.origin or opts.app.host_origin)
            and { origin = opts.app.origin, host_origin = opts.app.host_origin } or nil
    end
    -- the navigation to find again after reading (N-03): kept while the reader moves
    -- to the next chapter (reader_ui), dropped for a reading started elsewhere
    if opts.app then
        Bridge.state.saved_ui = opts.app:snapshot()
        opts.app:close(true)
    elseif not reader then
        Bridge.state.saved_ui = nil
    end
    UIManager:nextTick(function()
        if opening ~= request then return end
        if not fs.is_file(path) or not reader_is_current(reader, document) then
            release_opening()
            return
        end
        request.started = true
        -- from an open chapter: switch document inside the same reader (like
        -- KOReader's "Open next file"), so the screen is not rebuilt twice
        Bridge.state.switching = ReaderUI.instance ~= nil
        local ok, err
        if reader and reader.switchDocument then
            ok, err = pcall(reader.switchDocument, reader, path, true)
        else
            ok, err = pcall(ReaderUI.showReader, ReaderUI, path)
        end
        if not ok then
            if opening == request then release_opening() end
            Bridge.state.switching = false
            require("logger").warn("Tascabile: apertura del capitolo non riuscita:", err)
            -- N-06: back to the window left for the reader, with the reasons and the ways out
            if Bridge.on_open_failed then
                Bridge.on_open_failed(request)
            else
                local InfoMessage = require("ui/widget/infomessage")
                UIManager:show(InfoMessage:new({ text = "Impossibile aprire il " .. unit(ctx, key) .. " nel lettore." }))
            end
        end
    end)
    return true
end

--- A che punto è il download di un capitolo: «Pagina 7 di 24» e la frazione, o che cosa
-- aspetta la coda; nil se non è ancora partito. Poi le pagine arrivate e il totale.
function Bridge.download_line(queue, key, chapter_id)
    local current = queue.current and queue.current.job
    if current and current.key == key and current.chapter == chapter_id and queue.progress then
        local p = queue:progress()
        if type(p) == "table" and tonumber(p.total) and p.total > 0 and tonumber(p.done) then
            -- X-2: a bar under it
            return "Pagina " .. math.floor(p.done) .. " di " .. math.floor(p.total), math.max(0, math.min(1, p.done / p.total)),
                math.floor(p.done), math.floor(p.total)
        end
    end
    local waiting = not queue.current and queue.waiting
    if type(waiting) == "table" then
        return waiting.gateway and "In attesa del Network Gateway…"
            or (waiting.network or not waiting.name) and "In attesa della rete…"
            or ("In attesa di " .. waiting.name .. "…")
    end
end

--- Ricarica l'anteprima aperta in `reader` (cresciuta, o sostituita dal capitolo completo)
-- alla pagina `orig` della fonte; senza `orig` resta dov'era. Le impostazioni del file
-- (zoom, ritaglio, direzione) sono le stesse: il percorso non cambia. `ready`: le pagine
-- vere del documento aperto.
function Bridge.reload_early(ctx, reader, path, orig, ready)
    local early = ctx.queue:early(path)
    if not early or not reader.reloadDocument then return false end
    local DocSettings = require("docsettings")
    local request = { ctx = ctx, path = path, key = early.key, chapter = early.chapter, started = true }
    -- continuous scroll: KOReader remembers the page, not the point inside it
    local paging = reader.view and reader.view.page_scroll and reader.paging
    if not orig and ready and paging and paging.getBookLocation then
        local location = paging:getBookLocation()
        -- with a placeholder in sight the measures are its own, not those of the page that comes
        for _, shown in ipairs(location or {}) do
            if shown.page and shown.page > ready then location = nil break end
        end
        request.location = location
    end
    ctx.queue:pin_file(path)
    release_opening()
    opening = request
    Bridge.state.switching = true
    local before = reader.doc_settings and reader.doc_settings.data or {}
    local ok, err = pcall(reader.reloadDocument, reader, function()
        local ds = DocSettings:open(path)
        local page = orig and early:page_of(orig)
        if ds:readSetting("last_page") == nil then
            -- KOReader set to keep its settings by the file's content: it has changed
            for k, v in pairs(before) do
                if k ~= "doc_path" and ds:readSetting(k) == nil then ds:saveSetting(k, v) end
            end
            page = page or before.last_page
        end
        if page then
            ds:saveSetting("last_page", page)
            ds:flush()
        end
    end, true)
    if ok then return true end
    if opening == request then release_opening() end
    Bridge.state.switching = false
    require("logger").warn("Tascabile: ricarica del capitolo non riuscita:", err)
    return false
end

-- «Riprova»: reads again and says why when it cannot even start.
local function read_again(ctx, key, chapter_id, opts)
    local ok, why = Bridge.read(ctx, key, chapter_id, opts)
    if not ok and why then require("tascabile/ui/sheet").message(why, nil, { settings = ctx.settings }) end
end

--- Il lettore è su una pagina non ancora arrivata (T-7): appena c'è il documento si
-- ricarica lì. opts = { reader, early = l'anteprima aperta (anche se il download è stato
-- annullato), orig = pagina della fonte, back = torna all'ultima pagina pronta }.
function Bridge.wait_page(ctx, opts)
    local queue, reader, path, orig = ctx.queue, opts.reader, opts.early.path, opts.orig
    local early = opts.early
    local key, chapter_id, document = early.key, early.chapter, reader.document
    local function reload()
        if not Bridge.reload_early(ctx, reader, path, orig) then opts.back() end
    end
    if queue:extend_early(path, orig) then return reload() end
    local Sheet = require("tascabile/ui/sheet")
    local message
    local function stopped()
        local job = queue:find(key, chapter_id)
        if job and job.state ~= "failed" or early.complete then return nil end
        return job and job.error or "Il download è stato annullato."
    end
    local function problem(reason)
        Sheet.choice("Le altre pagine non sono arrivate", reason .. "\nQuelle già lette restano.", {
            { text = "Riprova", bold = true, callback = function()
                opts.back()
                read_again(ctx, key, chapter_id, { reader_ui = reader })
            end },
            { text = "Torna all'ultima pagina pronta", callback = opts.back },
        }, { settings = ctx.settings, on_cancel = opts.back })
    end
    if stopped() then return problem(stopped()) end
    local function tick()
        if not reader_is_current(reader, document) then return message:dismiss() end
        -- one more than the page asked, so the next one is there too; never less than the
        -- page itself (the last one comes with the finished chapter)
        if queue:extend_early(path, math.max(orig, math.min(orig + 1, early.total - 1))) then
            message:dismiss()
            return reload()
        end
        local reason = stopped()
        if reason then
            message:dismiss()
            problem(reason)
        end
    end
    message = Sheet.wait("Pagina in arrivo", function()
        local line, fraction, done, total = Bridge.download_line(queue, key, chapter_id)
        if done then line = "Arrivate " .. done .. " pagine di " .. total .. ": il " .. unit(ctx, key) .. " si sta scaricando." end
        return (line or "Avvio del download…") .. "\nIl " .. unit(ctx, key) .. " prosegue da solo appena c'è.", fraction
    end, { settings = ctx.settings, cancel_text = "Torna indietro", on_cancel = opts.back, on_tick = tick, every = 1 })
end

--- Legge un capitolo: apre il CBZ se c'è, altrimenti lo scarica nella cache
-- (o in modo permanente con `permanent`) e lo apre appena ci sono le prime pagine.
function Bridge.read(ctx, key, chapter_id, opts)
    opts = opts or {}
    local state, info, reason = ctx.library:file_state(key, chapter_id)
    if state == "missing" and info and info.temporary and not info.local_file then
        -- a copy of the cache that went away: the cache is disposable, read online again
        state = "online"
    end
    if state == "missing" or state == "damaged" then
        -- N-06: what happened and the ways out; nothing is deleted on its own, and the
        -- screen underneath (the series, the page of chapters) stays where it was
        Bridge.file_problem(ctx, key, chapter_id, state, info, reason, opts)
        return true
    end
    if state ~= "online" then
        return Bridge.open_file(ctx, info.path, key, chapter_id, opts)
    end
    local entry = ctx.library:get(key)
    if not entry or entry.source == "local" then
        return nil, "Il file di questo " .. unit(ctx, key) .. " non è più sul dispositivo."
    end
    if ctx.update_installing then
        -- the downloads are stopped until the restart (core/updater.lua): said, not awaited
        return nil, require("tascabile/core/updater").installed
            and "Tascabile è stato aggiornato: riavvia KOReader per leggere online."
            or "Tascabile si sta aggiornando: riprova tra poco."
    end
    local message
    local cancelled = false
    local word = unit(ctx, key)
    local requested_job
    local queue = ctx.queue
    local reader = opts.reader_ui
    local document = reader and reader.document
    local function active()
        return not cancelled and not (opts.app and opts.app.closed) and reader_is_current(reader, document)
    end
    local function close_message()
        -- closed without «Annulla»: the work goes on or is over
        if message and not message.closed then message:dismiss() end
    end
    local function done(done_info, err)
        if cancelled then return end
        close_message()
        if not active() then return end
        local error_message = err and err.message or ""
        if done_info then
            local ok, open_err = Bridge.open_file(ctx, done_info.path, key, chapter_id, opts)
            if ok then return end
            error_message = open_err
        end
        -- A-2: the same ways out as a file that does not open (Riprova, the series page)
        Bridge.read_failed(ctx, key, chapter_id, "Impossibile aprire il " .. word .. "."
            .. (error_message ~= "" and ("\n\n" .. error_message) or ""), opts, nil, not done_info and err or nil)
    end
    local function cancel()
        cancelled = true
        -- Un download già accodato (o reso permanente nel frattempo) ha una richiesta propria.
        if requested_job and queue:find(key, chapter_id) == requested_job
                and (opts.permanent or requested_job.temporary) then
            queue:cancel(key, chapter_id)
        elseif queue:find(key, chapter_id) then
            -- a chapter that was already queued stays there, as a normal download
            -- (still waiting if the queue is paused: N-07)
            queue:drop_interactive(key, chapter_id)
        end
    end
    -- T-7: the first pages are enough to start (and the one where the reading stopped)
    local FIRST = require("tascabile/downloads/early").FIRST
    local saved = queue.open_early and ctx.library:progress(key, chapter_id)
    local left_at = saved and saved.page or 0
    local opens = "\nIl " .. word .. " si apre appena " .. (left_at > FIRST
        and "arriva la pagina dove eri rimasto." or "arrivano le prime pagine.")
    local function open_early()
        if not active() or not queue.open_early then return end
        local path = queue:open_early(key, chapter_id, math.max(FIRST, left_at))
        if not path then return end
        close_message()
        local ok, open_err = Bridge.open_file(ctx, path, key, chapter_id, opts)
        if not ok then Bridge.read_failed(ctx, key, chapter_id, open_err, opts) end
    end
    -- A-3: start() has run (the network was there), or KOReader is still asked for it
    local started, asked_network = false, false
    -- S-11: how far it is (the pages of this chapter, or what it waits for)
    local function wait_text()
        local line, fraction
        if not started and asked_network then
            return "In attesa della rete…" .. opens
        end
        line, fraction = Bridge.download_line(queue, key, chapter_id)
        return (line or "Avvio del download…") .. opens, fraction
    end
    local function start()
        started = true
        if not active() then
            if not cancelled then close_message() end
            return
        end
        local available = ctx.library:download(key, chapter_id)
        if available then return done(available) end
        local existing = queue:find(key, chapter_id)
        -- T-8: prepared on its own, so nobody's download: «Annulla» takes it away
        -- (so is one left by a reading of before the restart)
        -- and so is a reading that failed, asked again with «Riprova»
        if existing and (existing.prefetch or existing.left
            or (existing.state == "failed" and existing.temporary)) then existing = nil end
        -- interactive: downloaded now even with the queue paused, which stays paused
        -- (it used to be resumed here, and the whole queue started again: N-07)
        queue:enqueue(key, { chapter_id }, {
            temporary = not opts.permanent,
            front = true,
            interactive = true,
            on_done = done,
        })
        if not existing then requested_job = queue:find(key, chapter_id) end
    end
    message = require("tascabile/ui/sheet").wait("Preparazione del " .. word, wait_text, {
        app = opts.app, settings = ctx.settings, on_cancel = cancel, on_tick = open_early, every = 1, check = 0.25,
        after = function()
            if not active() then return close_message() end
            local ok, NetworkMgr = pcall(require, "ui/network/manager")
            if ok and NetworkMgr and NetworkMgr.runWhenOnline then
                NetworkMgr:runWhenOnline(start)
                if not started and active() then
                    asked_network = true
                    if message and message.poll then message:poll() end
                    -- A-3: «No» to KOReader's Wi-Fi question closes the wait and says why
                    Bridge.on_wifi_refused(function()
                        if started or not active() then return end
                        cancelled = true
                        close_message()
                        Bridge.read_failed(ctx, key, chapter_id, "Senza rete il " .. word
                            .. " non si scarica: non è sul dispositivo.\nAccendi il Wi-Fi e tocca «Riprova».",
                            opts, "Wi-Fi spento")
                    end)
                end
            else
                start()
            end
        end,
    })
    return true
end

--- A-3: KOReader's «Do you want to turn on Wi-Fi?» (`NetworkMgr:promptWifiOn`, a
-- ConfirmBox shown at once by `runWhenOnline`) has no hook for its «Cancel»: right after
-- `runWhenOnline` it is the topmost window, found by its text with the public
-- `getTopmostVisibleWidget` (as the reader-engine message in main.lua, T-23), and its
-- `cancel_callback` (also a tap outside it) tells Tascabile too. Not found (Wi-Fi set to
-- turn on by itself, another KOReader): nothing changes, the wait says it waits.
function Bridge.on_wifi_refused(fn)
    local ok = pcall(function()
        local UIManager = require("ui/uimanager")
        if type(UIManager.getTopmostVisibleWidget) ~= "function" then return end
        local _ = require("gettext")
        local w = UIManager:getTopmostVisibleWidget()
        if not (w and w.text == _("Do you want to turn on Wi-Fi?")) then return end
        local original = w.cancel_callback
        w.cancel_callback = function(...)
            if type(original) == "function" then original(...) end
            fn()
        end
    end)
    return ok
end

--- A-2/A-3: a chapter to read online did not arrive (the source, the network): what
-- happened, «Riprova» and the series page, like a file that does not open (file_problem).
-- 0.51.0: `err.kind` "unreadable" (the source has it only in a format KOReader does not
-- decode): trying again changes nothing, so the same chapter in the linked sources
-- («Leggi da MangaWorld · IT»), or where to look for it. The list saved of a linked source
-- can be old («Aggiornamenti» reads only the main one): opening that source updates it.
function Bridge.read_failed(ctx, key, chapter_id, message, opts, title, err)
    opts = opts or {}
    local lib = ctx.library
    local ch = lib.find_chapter and lib:find_chapter(key, chapter_id)
    local Sheet = require("tascabile/ui/sheet")
    if err and err.kind == "unreadable" then
        local Logos = require("tascabile/ui/logos")
        local buttons = {}
        local function source_name(entry)
            local source = ctx:source(entry.source)
            return source and source.name or Logos.info(entry.source).name
        end
        for _, twin in ipairs(lib:same_chapter_elsewhere(key, chapter_id)) do
            local entry = lib:get(twin.key)
            local lang = Logos.lang(entry.lang)
            -- a source gone (or that did not load) only with the chapter on the device
            if ctx:source(entry.source) or lib:download(twin.key, twin.chapter.id) then buttons[#buttons + 1] = {
                text = "Leggi da " .. source_name(entry) .. (lang and (" · " .. lang) or ""),
                bold = #buttons == 0,
                callback = function()
                    -- the reading that failed is over; a download asked for stays, with its reason
                    local job = ctx.queue:find(key, chapter_id)
                    if job and job.state == "failed" and job.temporary then ctx.queue:cancel(key, chapter_id) end
                    local ok, why = Bridge.read(ctx, twin.key, twin.chapter.id, opts)
                    if not ok and why then Sheet.message(why, nil, { app = opts.app, settings = ctx.settings }) end
                end,
            } end
        end
        if #buttons == 0 then
            local linked = {}
            for _, k in ipairs(lib:members(key)) do
                local entry = lib:get(k)
                if k ~= key and ctx:source(entry.source) then linked[#linked + 1] = source_name(entry) end
            end
            message = message .. "\n\n" .. (#linked > 0
                and ("Potrebbe essere su " .. table.concat(linked, " o ") .. ": passa a quella fonte dalla scheda della serie, che aggiorna i suoi capitoli.")
                or "Per leggerlo da un'altra fonte, collegane una da «Gestisci fonti» nella scheda della serie.")
        end
        buttons[#buttons + 1] = { text = "Scheda della serie", callback = function() Bridge.show_series(ctx, key, opts) end }
        return Sheet.choice(title or (ch and ch.label) or tostring(chapter_id), message, buttons,
            { app = opts.app, settings = ctx.settings })
    end
    local buttons = {
        { text = "Riprova", bold = true, callback = function()
            -- 0.46.1 (revisione, problema 5): the series gone meanwhile says so
            local ok, why = Bridge.read(ctx, key, chapter_id, opts)
            if not ok and why then
                require("tascabile/ui/sheet").message(why, nil, { app = opts.app, settings = ctx.settings })
            end
        end },
        { text = "Scheda della serie", callback = function() Bridge.show_series(ctx, key, opts) end },
    }
    return Sheet.choice(title or (ch and ch.label) or tostring(chapter_id), message, buttons,
        { app = opts.app, settings = ctx.settings })
end

--- La scheda della serie `key`: nella finestra di Tascabile ancora aperta; dal lettore
-- con l'evento TascabileOpenSeries (il capitolo si chiude, come «Torna a Esplora»);
-- altrimenti con `Bridge.open_series`, che main.lua imposta (Tascabile si apre sulla serie).
function Bridge.show_series(ctx, key, opts)
    opts = opts or {}
    local app = opts.app
    local entry = ctx.library:get(key)
    if not entry then return end
    if app and not app.closed then
        local top = app.current and app:current()
        if not (top and top.key == key and top.more_menu) then app:open_series(entry) end
        return
    end
    local reader = opts.reader_ui
    if reader and reader.handleEvent and reader_is_current(reader, reader.document) then
        reader:handleEvent(require("ui/event"):new("TascabileOpenSeries"))
        return
    end
    if Bridge.open_series then Bridge.open_series(key, Bridge.state.origin) end
end

local function refresh(opts)
    if opts.app and not opts.app.closed and opts.app.refresh then opts.app:refresh() end
end

--- Scarica di nuovo un capitolo il cui file è sparito o danneggiato: il file
-- rovinato (solo se è una copia di Tascabile) va via, poi la lettura riparte
-- come download permanente (o nella cache, se lo era).
function Bridge.redownload(ctx, key, chapter_id, opts)
    opts = opts or {}
    local lib = ctx.library
    local info = lib:chapter_data(key).downloads[chapter_id]
    local entry = lib:get(key)
    if info and (info.local_file or (entry and entry.source == "local")) then
        return nil, "È un file importato: Tascabile non lo scarica."
    end
    if info then
        local ok, err = ctx.queue:delete_download(key, chapter_id)
        if not ok then
            -- the file is outside the download folder or gone: forget the reference only
            local forgot, forget_err = lib:forget_file(key, chapter_id)
            if not forgot then return nil, forget_err or err end
        end
    end
    local read_opts = {}
    for k, v in pairs(opts) do read_opts[k] = v end
    read_opts.permanent = not (info and info.temporary)
    refresh(opts)
    return Bridge.read(ctx, key, chapter_id, read_opts)
end

--- Il file di un capitolo non si apre (N-06): mancante, danneggiato o rifiutato
-- dal lettore ("unreadable"). Spiega cosa è successo e propone Riprova, Scarica
-- di nuovo, Apri comunque (file importato) o Dimentica il file. Niente viene
-- cancellato senza una scelta; letture e progressi restano.
function Bridge.file_problem(ctx, key, chapter_id, state, info, reason, opts)
    opts = opts or {}
    local lib = ctx.library
    local entry = lib:get(key)
    local ch = lib:find_chapter(key, chapter_id)
    local label = ch and ch.label or tostring(chapter_id)
    local imported = info and (info.local_file or (entry and entry.source == "local"))
    local path = info and info.path or ""
    local name = path:match("([^/]+)$") or path
    local folder = path:match("^(.*)/[^/]+$") or ""
    -- the last two folders are enough to find it (and keep a long path readable)
    local short = folder:match("([^/]+/[^/]+)$")
    if short and short ~= folder:gsub("^/", "") then folder = "…/" .. short end
    local message
    if state == "missing" then
        message = imported
            and ("Il file importato “" .. name .. "” non è più nella cartella " .. folder
                .. ".\nPotrebbe essere stato spostato, rinominato o cancellato, oppure la memoria che lo contiene non è collegata.")
            or "Il file scaricato di questo " .. unit(ctx, key) .. " non è più sul dispositivo: potrebbe essere stato cancellato fuori da Tascabile."
    elseif state == "unreadable" then
        message = "Il lettore non è riuscito ad aprire “" .. name .. "”: il file potrebbe essere danneggiato o in un formato non supportato."
    else
        message = "Il file “" .. name .. "” è danneggiato o incompleto"
            .. (reason and (" (" .. reason .. ")") or "") .. " e non si può aprire."
    end
    message = message .. "\nLetture e progressi restano salvati."
    local Sheet = require("tascabile/ui/sheet")
    local sheet_opts = { app = opts.app, settings = ctx.settings }
    local buttons = {}
    local function add(text, cb, bold) buttons[#buttons + 1] = { text = text, callback = cb, bold = bold } end
    add("Riprova", function() read_again(ctx, key, chapter_id, opts) end)
    if not imported and entry and ctx:source(entry.source) then
        add("Scarica di nuovo", function()
            local ok, err = Bridge.redownload(ctx, key, chapter_id, opts)
            if not ok and err then Sheet.message(err, nil, sheet_opts) end
        end, true)
    end
    if imported and state == "missing" then
        add("Ricontrolla la cartella", function()
            local n, err = require("tascabile/storage/importer").rescan(lib, key)
            if not n then return Sheet.message(err, nil, sheet_opts) end
            refresh(opts)
            if lib:file_state(key, chapter_id) ~= "missing" and lib:find_chapter(key, chapter_id) then
                Bridge.read(ctx, key, chapter_id, opts)
            else
                Sheet.message(n .. (n == 1 and " file trovato" or " file trovati") .. " nella cartella: questo " .. unit(ctx, key) .. " non c'è più.", nil, sheet_opts)
            end
        end, true)
    end
    if imported and state ~= "missing" and path ~= "" then
        add("Apri comunque", function() Bridge.open_file(ctx, path, key, chapter_id, opts) end)
    end
    if info then
        -- S-03: deletes no file (letture e progressi restano): at once, with a notice
        add("Dimentica il file", function()
            local ok, err = lib:forget_file(key, chapter_id)
            Sheet.message(ok and ("File dimenticato: il " .. unit(ctx, key) .. " resta nella serie")
                or ("File non dimenticato: " .. tostring(err or "errore")), ok and 2 or nil, sheet_opts)
            refresh(opts)
        end)
    end
    refresh(opts)
    return Sheet.choice(label, message, buttons, sheet_opts)
end

--- Capitolo adiacente (successivo con step = 1) a quello indicato.
function Bridge.read_adjacent(ctx, key, chapter_id, step, opts)
    local nxt = ctx.library:adjacent_chapter(key, chapter_id, step)
    if not nxt then
        local word = unit(ctx, key)
        return nil, step > 0 and ("Questo è l'ultimo " .. word .. " disponibile.") or ("Questo è il primo " .. word .. ".")
    end
    return Bridge.read(ctx, key, nxt.id, opts)
end

return Bridge
