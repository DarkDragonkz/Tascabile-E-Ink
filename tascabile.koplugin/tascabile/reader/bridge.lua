--[[--
Ponte tra Tascabile e il lettore nativo di KOReader.

Decisione (vedi docs/ARCHITETTURA.md, ADR-003): la lettura usa sempre il
motore di KOReader sul CBZ del capitolo. Per la lettura "online" il capitolo
viene prima scaricato nella cache interna (temporaneo) e poi aperto: così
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
    origin = nil,       -- { origin = "library" | "home", library_state, host_origin } della lettura in corso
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

--- KOReader torna al FileManager se l'apertura del CBZ fallisce.
function Bridge.file_manager_ready()
    if opening and opening.started then
        release_opening()
        Bridge.state.switching = false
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

local function reader_is_current(reader, document)
    return not reader or (require("apps/reader/readerui").instance == reader and reader.document == document)
end

--- Apre un file già presente sul dispositivo.
function Bridge.open_file(ctx, path, key, chapter_id, opts)
    opts = opts or {}
    if not fs.is_file(path) then return nil, "Il file di questo capitolo non è più sul dispositivo." end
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
    seed_doc_settings(path, rtl, progress and progress.page, info and info.strip)
    if key and chapter_id then
        -- record the opening so "Continua a leggere" is right even if KOReader crashes
        local p = progress or {}
        ctx.library:set_progress(key, chapter_id, p.page or 1, p.pages)
        ctx.library:save()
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
    -- where the reader returns: the series page inside SimpleUI's Library when the
    -- window was opened from there; without a window the caller set it (Home, Library)
    if opts.app then
        -- host_origin: the host's lit tab (LibriMela) when the series page comes back
        Bridge.state.origin = (opts.app.origin or opts.app.host_origin)
            and { origin = opts.app.origin, library_state = opts.app.library_state,
                host_origin = opts.app.host_origin } or nil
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
            local InfoMessage = require("ui/widget/infomessage")
            UIManager:show(InfoMessage:new({ text = "Impossibile aprire il capitolo nel lettore." }))
        end
    end)
    return true
end

--- Legge un capitolo: apre il CBZ se c'è, altrimenti lo scarica nella cache
-- (o in modo permanente con `permanent`) e lo apre appena pronto.
function Bridge.read(ctx, key, chapter_id, opts)
    opts = opts or {}
    local info = ctx.library:download(key, chapter_id)
    if info then
        return Bridge.open_file(ctx, info.path, key, chapter_id, opts)
    end
    local entry = ctx.library:get(key)
    if not entry or entry.source == "local" then
        return nil, "Il file di questo capitolo non è più sul dispositivo."
    end
    local UIManager = require("ui/uimanager")
    local InfoMessage = require("ui/widget/infomessage")
    local message
    local cancelled = false
    local requested_job
    local queue = ctx.queue
    local reader = opts.reader_ui
    local document = reader and reader.document
    local function active()
        return not cancelled and not (opts.app and opts.app.closed) and reader_is_current(reader, document)
    end
    local function close_message()
        message.dismiss_callback = nil
        UIManager:close(message)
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
        UIManager:show(InfoMessage:new({ text = "Impossibile aprire il capitolo.\n\n" .. error_message }))
    end
    message = InfoMessage:new({
        text = "Preparazione del capitolo…\nLe pagine vengono scaricate e poi aperte nel lettore.\n\nTocca per annullare.",
        dismiss_callback = function()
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
        end,
    })
    local function start()
        if not active() then
            if not cancelled then close_message() end
            return
        end
        local available = ctx.library:download(key, chapter_id)
        if available then return done(available) end
        local existing = queue:find(key, chapter_id)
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
    require("tascabile/ui/present").show(message, function()
        if not active() then return close_message() end
        local ok, NetworkMgr = pcall(require, "ui/network/manager")
        if ok and NetworkMgr and NetworkMgr.runWhenOnline then
            NetworkMgr:runWhenOnline(start)
        else
            start()
        end
    end)
    return true
end

--- Capitolo adiacente (successivo con step = 1) a quello indicato.
function Bridge.read_adjacent(ctx, key, chapter_id, step, opts)
    local nxt = ctx.library:adjacent_chapter(key, chapter_id, step)
    if not nxt then return nil, step > 0 and "Questo è l'ultimo capitolo disponibile." or "Questo è il primo capitolo." end
    return Bridge.read(ctx, key, nxt.id, opts)
end

return Bridge
