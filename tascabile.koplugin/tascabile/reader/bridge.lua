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

local Bridge = {}

--- Stato condiviso tra l'istanza del plugin nel FileManager e quella nel lettore.
Bridge.state = {
    reopen = false,     -- riaprire Tascabile quando torna il FileManager
    switching = false,  -- passaggio diretto a un altro capitolo
    reopen_series = nil,
}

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

--- Elimina le impostazioni del lettore KOReader salvate per un file (cartella
-- `.sdr`): zoom, ritaglio, modalità, pagina. Si usa quando un capitolo viene
-- eliminato o riscaricato, perché quelle impostazioni descrivono il file vecchio
-- (es. pagine intere prima della divisione delle doppie pagine).
function Bridge.purge_doc_settings(path)
    local ok, DocSettings = pcall(require, "docsettings")
    if not ok or not DocSettings or not path then return false end
    local pok = pcall(function()
        local ds = DocSettings:open(path)
        if ds.purge then ds:purge() end
    end)
    return pok
end

--- Apre un file già presente sul dispositivo.
function Bridge.open_file(ctx, path, key, chapter_id, opts)
    opts = opts or {}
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
    Bridge.state.reopen_series = key
    if opts.app then opts.app:close() end
    local UIManager = require("ui/uimanager")
    local ReaderUI = require("apps/reader/readerui")
    Bridge.state.switching = opts.from_reader or false
    UIManager:nextTick(function()
        -- from an open chapter: switch document inside the same reader (like
        -- KOReader's "Open next file"), so the screen is not rebuilt twice
        local reader = opts.reader_ui
        if reader and ReaderUI.instance == reader and reader.document and reader.switchDocument then
            reader:switchDocument(path, true)
        else
            Bridge.state.switching = opts.from_reader and ReaderUI.instance ~= nil or false
            ReaderUI:showReader(path)
        end
    end)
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
    message = InfoMessage:new({
        text = "Preparazione del capitolo…\nLe pagine vengono scaricate e poi aperte nel lettore.\n\nTocca per annullare.",
        dismiss_callback = function()
            cancelled = true
            ctx.queue:cancel(key, chapter_id)
        end,
    })
    require("tascabile/ui/present").show(message)
    local function start()
        ctx.queue:enqueue(key, { chapter_id }, {
            temporary = not opts.permanent,
            front = true,
            on_done = function(done_info, err)
                if cancelled then return end
                UIManager:close(message)
                if done_info then
                    Bridge.open_file(ctx, done_info.path, key, chapter_id, opts)
                else
                    UIManager:show(InfoMessage:new({ text = "Impossibile aprire il capitolo.\n\n" .. (err and err.message or "") }))
                end
            end,
        })
        -- a paused queue would never start: reading is an explicit request
        if ctx.queue.paused then ctx.queue:resume() end
    end
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if ok and NetworkMgr and NetworkMgr.runWhenOnline then
        NetworkMgr:runWhenOnline(start)
    else
        start()
    end
    return true
end

--- Capitolo adiacente (successivo con step = 1) a quello indicato.
function Bridge.read_adjacent(ctx, key, chapter_id, step, opts)
    local nxt = ctx.library:adjacent_chapter(key, chapter_id, step)
    if not nxt then return nil, step > 0 and "Questo è l'ultimo capitolo disponibile." or "Questo è il primo capitolo." end
    return Bridge.read(ctx, key, nxt.id, opts)
end

return Bridge
