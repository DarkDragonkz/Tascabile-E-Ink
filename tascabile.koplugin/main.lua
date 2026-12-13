--[[--
Tascabile E-Ink — lettore di manga e comics per KOReader.

Punto di ingresso del plugin. Il PluginLoader di KOReader (v2026.03, v2026.07.2:
`frontend/pluginloader.lua`) mette la cartella del plugin in testa a `package.path`
durante il caricamento di questo file e, dopo, la rimette in coda per tutti i
plugin caricati (`PluginLoader:loadPlugins`): i moduli caricati in modo pigro la
trovano. Le righe qui sotto la aggiungono solo se manca: con queste versioni non
scatta mai, resta come garanzia. Tutti i moduli stanno sotto il prefisso
`tascabile/`, così non entrano in conflitto con KOReader o altri plugin.

@module koplugin.Tascabile
]]

local plugin_dir = (debug.getinfo(1, "S").source or ""):match("^@(.*)/main%.lua$")
if plugin_dir and not package.path:find(plugin_dir .. "/?.lua", 1, true) then
    package.path = plugin_dir .. "/?.lua;" .. package.path
end

local Dispatcher = require("dispatcher")
local Event = require("ui/event")
local InfoMessage = require("ui/widget/infomessage")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local logger = require("logger")

local Tascabile = WidgetContainer:extend({
    name = "tascabile",
    is_doc_only = false,
})

-- shared between the FileManager instance and the ReaderUI instance of the plugin
local shared = {}
Tascabile._shared = shared -- tests inject their context here

local function context()
    if not shared.ctx then
        local Context = require("tascabile/core/context")
        shared.ctx = Context.new()
        -- where updates from GitHub Releases are installed
        shared.ctx.plugin_dir = plugin_dir
        -- leftovers of an update interrupted after the folder swap
        local ok_clean, removed = pcall(require("tascabile/core/updater").cleanup, plugin_dir)
        if ok_clean and removed > 0 then logger.info("Tascabile: rimossi i resti di un aggiornamento interrotto:", removed) end
        if not ok_clean then logger.warn("Tascabile: pulizia dopo l'aggiornamento non riuscita:", removed) end
        logger.info("Tascabile: dati in", shared.ctx.data_dir, "download in", shared.ctx:download_dir())
    end
    return shared.ctx
end

local function bridge()
    return require("tascabile/reader/bridge")
end

--- Icona per la barra di SimpleUI: copia `icons/tascabile.svg` nella cartella delle
-- icone personali di SimpleUI (`settings/simpleui/sui_icons`), così compare in
-- *Modifica azione rapida → Icona*. Solo se SimpleUI è già stato usato su questo
-- dispositivo; scrive solo quel file e solo se manca o è cambiato.
local function offer_simpleui_icon()
    if shared.simpleui_icon_done or not plugin_dir then return end
    shared.simpleui_icon_done = true
    local ok_ds, DataStorage = pcall(require, "datastorage")
    local ok_lfs, lfs = pcall(require, "libs/libkoreader-lfs")
    if not (ok_ds and ok_lfs) then return end
    local sui = DataStorage:getSettingsDir() .. "/simpleui"
    if lfs.attributes(sui, "mode") ~= "directory" then return end
    local icons = sui .. "/sui_icons"
    if lfs.attributes(icons, "mode") ~= "directory" and not lfs.mkdir(icons) then return end
    local fs = require("tascabile/util/fs")
    local data = fs.read(plugin_dir .. "/icons/tascabile.svg")
    if not data then return end
    local target = icons .. "/tascabile.svg"
    if fs.read(target) ~= data then
        local ok, err = fs.write_atomic(target, data)
        if not ok then logger.warn("Tascabile: copia dell'icona SimpleUI non riuscita:", err) end
    end
end
Tascabile._offer_simpleui_icon = offer_simpleui_icon -- tests

function Tascabile:init()
    self:onDispatcherRegisterActions()
    self.ui.menu:registerToMainMenu(self)
    if not self.ui.document then
        -- KOReader's PluginLoader wraps a plugin's on* handlers in callable tables
        -- (HandlerSandbox), while LibriMela 4.1.1 offers its «Tascabile» row in Altro ›
        -- Aggiornamenti only if `onTascabileCheckUpdates` is a function: this instance
        -- gets a plain one, protected like the sandbox
        -- LibriMela 4.10 (UI API 1.5) passes `done`: called when the check ends, so
        -- its row is redrawn at once (request 7)
        self.onTascabileCheckUpdates = function(this, done)
            local ok, err = pcall(Tascabile.check_updates, this or self, done)
            if not ok then logger.err("Tascabile: controllo degli aggiornamenti non riuscito:", err) end
            return true
        end
        -- LibriMela 4.10: its Altro › «Tascabile E-Ink» row opens Tascabile's
        -- settings directly (request 8)
        self.onTascabileOpenSettings = function(this)
            local ok, err = pcall(Tascabile.open_settings, this or self)
            if not ok then logger.err("Tascabile: impostazioni non aperte:", err) end
            return true
        end
        -- LibriMela 4.2+ (UI API 1.4): the state shown in its «Tascabile» row, from
        -- the last check saved in the settings (never the network)
        self.librimelaUpdateStatus = function()
            local ok, status = pcall(function()
                return require("tascabile/core/updater").status(context(), require("tascabile/network/status").offline())
            end)
            if ok then return status end
            logger.warn("Tascabile: stato degli aggiornamenti non disponibile:", status)
            return { installed = require("tascabile/core/context").VERSION, state = "unknown" }
        end
        pcall(offer_simpleui_icon)
        -- the cover cache within its limit (60 MB, Library covers kept): once per
        -- KOReader session, a couple of minutes after the first file manager (§6)
        local Covers = require("tascabile/network/covers")
        if not Covers.trim_scheduled then
            Covers.trim_scheduled = true
            UIManager:scheduleIn(120, function()
                local ok, err = pcall(function() return context():trim_covers() end)
                if not ok then logger.warn("Tascabile: pulizia delle copertine non riuscita:", err) end
            end)
        end
        -- inside SimpleUI: its bars around Tascabile and Tascabile's modules on
        -- its Home (ui/simpleui.lua); nothing happens without SimpleUI
        pcall(function()
            require("tascabile/ui/components").ICON_DIR = (plugin_dir or "plugins/tascabile.koplugin") .. "/icons"
            local SUI = require("tascabile/ui/simpleui")
            SUI.register(function(widget)
                if widget and widget.on_simpleui_inject then widget:on_simpleui_inject() end
            end)
            require("tascabile/ui/simpleui_modules").register(context, function(series_key, tab, opts)
                self:open(series_key, tab, opts)
            end)
            -- saved series in SimpleUI's Library, next to the books (needs the
            -- external-content extension of SimpleUI; without it nothing changes)
            require("tascabile/ui/simpleui_library").register(context, function(series_key, tab, opts)
                self:open(series_key, tab, opts)
            end)
        end)
        local Bridge = bridge()
        local failed = Bridge.file_manager_ready()
        local state = Bridge.state
        -- the reader refused the file (N-06): the window comes back as it was, with
        -- the reason and the ways out, instead of leaving the user in the file manager
        Bridge.on_open_failed = function(request) self:reopen_after_failure(request) end
        if failed and failed.key then
            state.reopen, state.reopen_series, state.open_failed = true, failed.key, failed
        end
        if state.reopen then
            state.reopen = false
            local open_failed = state.open_failed
            state.open_failed = nil
            local key = state.reopen_series
            -- back where the chapter was opened from: the series page, inside
            -- the Library when it was opened from there
            local origin = state.origin
            -- the screens left for the reader (page, filter, where it came from): N-03
            local saved = state.saved_ui
            local opts = origin or {}
            opts.restore = saved
            UIManager:nextTick(function()
                self:open(key, nil, opts)
                if open_failed then self:show_open_failure(open_failed) end
            end)
        end
        state.origin = nil
        state.saved_ui = nil
    end
end

--- Il lettore non ha aperto il file (eccezione in showReader): la finestra lasciata
-- per il lettore torna com'era (N-03) e mostra il problema (N-06).
function Tascabile:reopen_after_failure(request)
    local Bridge = bridge()
    local state = Bridge.state
    local opts = state.origin or {}
    opts.restore = state.saved_ui
    state.origin, state.saved_ui, state.reopen = nil, nil, false
    self:open(request.key, nil, opts)
    self:show_open_failure(request)
end

--- KOReader's own message for a file it cannot open ("No reader engine…") would
-- stay on screen above Tascabile's, saying the same thing: closed here.
-- T-23: with the public getTopmostVisibleWidget, not the private window stack. The
-- message is an InfoMessage, modal: it stays above the file manager and Tascabile.
local function close_reader_engine_message()
    pcall(function()
        if type(UIManager.getTopmostVisibleWidget) ~= "function" then return end
        local _ = require("gettext")
        local wanted = _("No reader engine for this file or invalid file.")
        for _i = 1, 5 do -- one message per failed attempt; never an endless loop
            local w = UIManager:getTopmostVisibleWidget()
            if not (w and w.text == wanted) then return end
            UIManager:close(w)
        end
    end)
end

Tascabile._close_reader_engine_message = close_reader_engine_message -- for the tests

function Tascabile:show_open_failure(request)
    if not (request and request.key and request.chapter) then return end
    close_reader_engine_message()
    local Bridge = bridge()
    local ctx = request.ctx or context()
    local info = ctx.library:chapter_data(request.key).downloads[request.chapter]
    Bridge.file_problem(ctx, request.key, request.chapter, "unreadable", info or { path = request.path }, nil,
        { app = shared.app })
end

function Tascabile:onDispatcherRegisterActions()
    Dispatcher:registerAction("tascabile_open", { category = "none", event = "TascabileOpen", title = "Tascabile: apri", general = true })
    Dispatcher:registerAction("tascabile_next_chapter", { category = "none", event = "TascabileNextChapter", title = "Tascabile: capitolo successivo", reader = true })
    Dispatcher:registerAction("tascabile_prev_chapter", { category = "none", event = "TascabilePrevChapter", title = "Tascabile: capitolo precedente", reader = true })
end

--- Apre l'interfaccia di Tascabile (facoltativamente sulla scheda di una serie
-- o su una sezione: "library", "updates", "explore", "more"; oppure "search" e
-- "downloads", che si aprono sopra la prima sezione).
-- `opts` (facoltativo): `origin` = "library" quando si arriva dalla Library di
-- SimpleUI (la sua scheda resta accesa e alla chiusura la Library torna com'era,
-- `library_state`), `chapter_filter` per la scheda, `query` per "search".
function Tascabile:open(series_key, tab, opts)
    opts = opts or {}
    local ok, err = pcall(function()
        local ctx = context()
        -- gateway.txt copied from the PC: imported once (then deleted) before any
        -- screen is built, so every screen uses the gateway from the start
        local imported = ctx:import_gateway_file()
        -- anilist.txt: the AniList token, imported the same way (read, deleted, saved)
        local anilist_imported = ctx:import_anilist_file()
        if anilist_imported then imported = imported and (imported .. "\n\n" .. anilist_imported) or anilist_imported end
        -- once per session: files deleted outside Tascabile stop counting as on the
        -- device, and the counts of 0.14 and earlier get the new split (N-04/N-05)
        if not ctx.files_verified then
            ctx.files_verified = true
            pcall(function() if ctx.library:verify_files() > 0 then ctx.library:save() end end)
        end
        local C = require("tascabile/ui/components")
        C.ICON_DIR = (plugin_dir or "plugins/tascabile.koplugin") .. "/icons"
        local App = require("tascabile/ui/app")
        -- "search" and "downloads" are actions, not sections: they open over the first section
        local section = (tab and tab ~= "search" and tab ~= "downloads") and tab or nil
        local SUI = require("tascabile/ui/simpleui")
        local SUILibrary = require("tascabile/ui/simpleui_library")
        -- only one Tascabile window: a second open replaces the first
        if shared.app and not shared.app.closed then pcall(function() shared.app:close() end) end
        local app = App:new({ ctx = ctx, tab = section })
        app.origin = opts.origin
        app.host_origin = opts.host_origin -- LibriMela: the screen it was opened from
        app.library_state = opts.library_state
        app.chapter_filter = opts.chapter_filter
        shared.app = app
        SUI.origin = opts.origin
        if opts.origin == "library" then SUILibrary.keep_library(app) end
        -- AniList: questions (going back always asks) and redraws in this window
        local detach_tracking = require("tascabile/ui/screens/tracking").attach(app)
        app.on_close = function()
            detach_tracking()
            if shared.app == app then shared.app = nil end
            if SUI.origin == app.origin then SUI.origin = nil end
            -- reading, downloads or library changes show up in SimpleUI's Library
            SUILibrary.changed()
            if app.origin == "library" and not app.closing_for_reader then
                SUILibrary.restore_library(app.library_state)
            end
        end
        local restored = opts.restore and app:restore(opts.restore)
        if not restored and series_key and ctx.library:get(series_key) then
            app.tab = "library"
            app:open_series(ctx.library:get(series_key))
        end
        app:show()
        if tab == "search" then
            if opts.query and opts.query ~= "" then
                local Search = require("tascabile/ui/screens/search")
                if app.tab ~= "explore" then app:switch("explore") end
                app:push(Search.new(app, opts.query, "all"))
            else
                require("tascabile/ui/screens/explore").global_search(app)
            end
        end
        if tab == "downloads" then app:push(require("tascabile/ui/screens/downloads").new(app)) end
        -- an action asked from LibriMela's menu (Content API 1.1), e.g. «Scarica capitoli…»
        if type(opts.after) == "function" then
            local ok_after, err_after = pcall(opts.after, app)
            if not ok_after then logger.warn("Tascabile: azione dopo l'apertura non riuscita:", err_after) end
        end
        -- opened from SimpleUI's Library or Home: back from the first screen
        -- returns there (App:pop), not to Tascabile's own section root
        if not restored and opts.origin and (series_key or tab == "search" or tab == "downloads") then
            local stack = app:stack()
            if #stack > 1 then app.entry = { tab = app.tab, screen = stack[#stack] } end
        end
        if imported then
            app:alert(imported)
        else
            -- a source taken out of Tascabile (MangaDot, 12/12/2026): moving its series is
            -- offered once, before the update check (one question at a time)
            local ok_move, asked = pcall(require("tascabile/ui/source_move").offer, app)
            if not ok_move then logger.warn("Tascabile: spostamento delle serie non riuscito:", asked) end
            if not (ok_move and asked) then
                -- at most once a day, only with the network already on; installing asks first
                require("tascabile/core/updater").auto_check(app)
            end
        end
        -- downloads left in the queue resume when the user comes back
        if #ctx.queue:jobs() > 0 and not ctx.queue.paused then ctx.queue:start() end
        -- AniList is read on opening (only with the network already on), then the queue goes
        pcall(ctx.tracker.pull, ctx.tracker)
    end)
    if not ok then
        logger.err("Tascabile: apertura non riuscita:", err)
        -- the technical detail goes to the log: on screen, what happened and where to look
        UIManager:show(InfoMessage:new({ text = "Tascabile non si è aperto per un errore interno.\n"
            .. "Il dettaglio è nel registro di KOReader (crash.log)." }))
    end
end

function Tascabile:onTascabileOpen()
    self:open()
    return true
end

--- What the updater needs from the app (ctx, notice, alert, confirm) when Tascabile's
-- window is closed: the same sheets, with the theme taken from the settings.
local function headless_app(ctx)
    local Sheet = require("tascabile/ui/sheet")
    local function with_settings(opts)
        opts = opts or {}
        opts.settings = ctx.settings
        return opts
    end
    local app = { ctx = ctx }
    function app:notice(text, seconds) Sheet.message(text, seconds or 2, with_settings()) end
    function app:alert(text, title) Sheet.message(text, nil, with_settings({ title = title })) end
    function app:confirm(text, ok_text, on_ok, opts) Sheet.confirm(text, ok_text, on_ok, with_settings(opts)) end
    return app
end

--- Altro › Controlla aggiornamenti, also with Tascabile closed. LibriMela (4.1.1+) calls
-- `onTascabileCheckUpdates` from the «Tascabile» row of its Altro › Aggiornamenti sheet
-- (`Nav.updateItems`); the same check is the event TascabileCheckUpdates.
function Tascabile:check_updates(done)
    local app = shared.app
    if not app or app.closed then
        local ctx = context()
        if not require("tascabile/ui/librimela").bricks_api() then
            require("tascabile/ui/components").set_style(ctx.settings:get("style"))
        end
        app = headless_app(ctx)
    end
    require("tascabile/core/updater").check_now(app, type(done) == "function" and done or nil)
    return true
end

--- «Impostazioni Tascabile» (the settings root): over the open window, or in a new
-- one opened on Esplora (LibriMela 4.10, Altro › «Tascabile E-Ink»).
function Tascabile:open_settings()
    local app = shared.app
    if app and not app.closed then
        app:open_section("more")
        return true
    end
    self:open(nil, nil, { host_origin = "explore", after = function(a) a:open_section("more") end })
    return true
end

function Tascabile:onTascabileCheckUpdates()
    return self:check_updates()
end

-- --------------------------------------------------------------- lettore --

function Tascabile:tracking()
    if not self.ui.document then return nil end
    if self._tracking == nil then
        local file = self.ui.document.file
        local ctx = context()
        local key, chapter = ctx.library:find_by_path(file)
        if not key and self._opening and self._opening.path == file then
            key, chapter = self._opening.key, self._opening.chapter
        end
        self._tracking = key and { key = key, chapter = chapter } or false
    end
    return self._tracking or nil
end

function Tascabile:onReaderReady()
    local path = self.ui.document and self.ui.document.file
    local request = bridge().take_opening(path)
    self._opening = request or self._opening
    if request then bridge().state.switching = false end
    self._tracking = nil
    local t = self:tracking()
    if t and self.ui.getCurrentPage then
        t.page = self.ui:getCurrentPage()
    end
    -- the chapter being read, for providers' describe() (files read online have
    -- no entry in library.paths)
    bridge().state.reading = t and { path = path, key = t.key, chapter = t.chapter } or nil
    if t then
        if not self._pinned_path then
            if not self._opening then context().queue:pin_file(path) end
            self._pinned_path = path
        end
        self:install_chapter_end()
        self:hide_footer()
    end
end

--- Barra di stato nei capitoli di Tascabile: nascosta (scelta dell'utente, 30/11/2026)
-- così la tavola usa tutta l'altezza. Solo in QUESTO lettore e solo per i CBZ di
-- Tascabile: `applyFooterMode` non salva `reader_footer_mode`, quindi libri e altri
-- documenti restano come li hanno impostati KOReader o altri plugin (Apple Books).
-- Al tick successivo, dopo i ReaderReady degli altri moduli.
function Tascabile:hide_footer()
    if context().settings:get("reader_footer") ~= "hide" then return end
    UIManager:nextTick(function()
        local view = self.ui and self.ui.view
        local footer = view and view.footer
        if not (self.ui.document and footer and footer.mode_list and type(footer.applyFooterMode) == "function") then return end
        if not view.footer_visible then return end
        footer:applyFooterMode(footer.mode_list.off)
        -- lets ReaderView recompute the page area without the bar
        if type(footer.onUpdateFooter) == "function" then footer:onUpdateFooter(true) end
    end)
end

--- Fine del capitolo: per i soli CBZ di Tascabile si avvolge il gestore
-- `onEndOfBook` di QUESTA istanza di ReaderStatus (idea di suwayomi.koplugin).
-- Così la scelta "capitolo successivo" compare qualunque sia l'azione di fine
-- documento globale di KOReader (anche quella impostata da altri plugin), e gli
-- altri documenti non sono toccati.
function Tascabile:install_chapter_end()
    local status = self.ui.status
    if not status or rawget(status, "_tascabile_end") or type(status.onEndOfBook) ~= "function" then return end
    local native = status.onEndOfBook
    local plugin = self
    status.onEndOfBook = function(this, ...)
        local ok, handled = pcall(plugin.handle_chapter_end, plugin)
        if not ok then logger.warn("Tascabile: fine capitolo:", handled) end
        if ok and handled then return true end
        return native(this, ...)
    end
    status._tascabile_end = true
end

function Tascabile:handle_chapter_end()
    local t = self:tracking()
    if not t then return false end
    local ctx = context()
    if ctx.settings:get("chapter_end") ~= "ask" then return false end
    -- the dialog opens on the next tick: a second tap on the last page must not open another
    if self._chapter_end_open then return true end
    -- last page reached: the chapter counts as read
    local pages = self.ui.document and self.ui.document:getPageCount()
    if pages then
        t.page = pages
        self:save_progress()
    end
    local nxt = ctx.library:adjacent_chapter(t.key, t.chapter, 1)
    local items = {}
    if nxt then
        local downloaded = ctx.library:download(t.key, nxt.id) ~= nil
        items[#items + 1] = {
            text = "Capitolo successivo: " .. require("tascabile/util/text").chapter_label(nxt.label or "") .. (downloaded and "" or " (da scaricare)"),
            bold = true,
            callback = function() self:adjacent(1) end,
        }
    end
    items[#items + 1] = {
        text = "Torna a Tascabile",
        callback = function()
            local state = bridge().state
            state.reopen = true -- even with "Torna a Tascabile dopo la lettura" off
            state.reopen_series = t.key
            UIManager:nextTick(function()
                if self.ui.status and self.ui.document then self.ui.status:openFileBrowser() end
            end)
        end,
    }
    -- same look as Tascabile's other sheets: LibriMela's action sheet inside LibriMela,
    -- the Mela sheet («Resta qui» apart, like «Annulla») or KOReader's ButtonDialog
    local Sheet = require("tascabile/ui/sheet")
    local C = require("tascabile/ui/components")
    -- LibriMela 4.10.14+ (UI API MINOR 6): its sheets also inside the book
    if not require("tascabile/ui/librimela").bricks_api() then C.set_style(ctx.settings:get("style")) end
    local title = nxt and "Capitolo finito" or "Capitolo finito. È l'ultimo capitolo disponibile."
    local on_close = function() self._chapter_end_open = nil end
    if Sheet.mode() == "native" then
        items[#items + 1] = { text = "Resta qui" }
    end
    self._chapter_end_open = true
    Sheet.menu(title, items, { settings = ctx.settings, cancel_text = "Resta qui",
        name = "tascabile_chapter_end", on_close = on_close, on_cancel = on_close })
    return true
end

function Tascabile:onPageUpdate(pageno)
    local t = self._tracking
    if t and pageno then t.page = pageno end
end

function Tascabile:save_progress()
    local t = self:tracking()
    if not t then return end
    local ctx = context()
    local pages = self.ui.document and self.ui.document:getPageCount()
    local page = t.page or (self.ui.getCurrentPage and self.ui:getCurrentPage()) or 1
    ctx.library:set_progress(t.key, t.chapter, page, pages)
    local saved, err = ctx.library:save()
    if not saved then
        logger.warn("Tascabile: salvataggio dei progressi non riuscito:", err)
        -- T-06: reading from LibriMela, SimpleUI or the history never opens Tascabile,
        -- so its notice at opening would never come: say it here, once per session
        if not shared.progress_warned then
            shared.progress_warned = true
            UIManager:show(InfoMessage:new({ text = "Tascabile: i progressi di lettura non sono stati salvati ("
                .. tostring(err) .. ").", timeout = 6 }))
        end
    elseif err then
        logger.warn("Tascabile:", err)
    end
end

function Tascabile:onCloseDocument()
    local path = self._pinned_path
    if path then
        local queue = context().queue
        self._pinned_path = nil
        -- CloseDocument precede la chiusura del file. Una riapertura di KOReader
        -- carica lo stesso CBZ al tick dopo: lascia che il nuovo ReaderReady lo protegga.
        UIManager:tickAfterNext(function() queue:unpin_file(path) end)
    end
    local t = self:tracking()
    if not t then return end
    local ok, err = pcall(function() self:save_progress() end)
    if not ok then logger.warn("Tascabile: salvataggio dei progressi non riuscito:", err) end
    local state = bridge().state
    -- SimpleUI's Library shows the new position of the series
    pcall(function() require("tascabile/ui/simpleui_library").changed() end)
    if state.switching then
        state.switching = false
    elseif state.origin and state.origin.origin == "home" then
        -- resumed from SimpleUI's Home: back to where SimpleUI takes a closed
        -- book, like any book, not to Tascabile's series page
        state.reopen = false
    elseif context().settings:get("return_after_reading") then
        state.reopen = true
        state.reopen_series = t.key
    end
end

function Tascabile:onSuspend()
    if self.ui.document and self:tracking() then pcall(function() self:save_progress() end) end
end

--- N-14: the network changed (Wi-Fi on or off, back from sleep): the screens ask
-- again whether the device is offline and redraw the chapters that depend on it.
local function network_changed()
    local status = require("tascabile/network/status")
    status.reset()
    -- a queue waiting for the network tries again (once per event; then its timer)
    local ok, ctx = pcall(context)
    if ok and ctx and ctx.queue and ctx.queue.waiting and not status.offline() then
        pcall(function() ctx.queue:network_back() end)
    end
    -- progress read offline waits in the AniList queue: it goes now (T-03)
    if ok and ctx and ctx.tracker and not status.offline() then
        pcall(function() ctx.tracker:flush() end)
    end
    local app = shared.app
    if app and not app.closed and app.refresh then pcall(function() app:refresh() end) end
end

function Tascabile:onNetworkConnected() network_changed() end
function Tascabile:onNetworkDisconnected() network_changed() end
function Tascabile:onResume()
    network_changed()
    -- anilist.txt copied with the cable while the window stayed open
    local app = shared.app
    if app and not app.closed and shared.ctx then pcall(shared.ctx.check_anilist_file, shared.ctx, app) end
end

function Tascabile:adjacent(step)
    local t = self:tracking()
    if not t then
        require("tascabile/ui/sheet").message("Questo file non fa parte della libreria di Tascabile.", 3, { settings = context().settings })
        return
    end
    self:save_progress()
    local ok, err = bridge().read_adjacent(context(), t.key, t.chapter, step, { reader_ui = self.ui })
    if not ok and err then require("tascabile/ui/sheet").message(err, 3, { settings = context().settings }) end
end

function Tascabile:onTascabileNextChapter()
    self:adjacent(1)
    return true
end

function Tascabile:onTascabilePrevChapter()
    self:adjacent(-1)
    return true
end

-- ------------------------------------------------------------------ menu --

function Tascabile:addToMainMenu(menu_items)
    if not self.ui.document then
        menu_items.tascabile = {
            text = "Tascabile",
            sorting_hint = "main",
            callback = function() self:open() end,
        }
        return
    end
    menu_items.tascabile = {
        text = "Tascabile",
        sorting_hint = "main",
        sub_item_table_func = function()
            local tracked = self:tracking() ~= nil
            return {
                {
                    text = "Apri Tascabile",
                    callback = function()
                        local t = self:tracking()
                        if t then self:save_progress() end
                        self:open(t and t.key)
                    end,
                },
                { text = "Capitolo successivo", enabled = tracked, callback = function() self:adjacent(1) end },
                { text = "Capitolo precedente", enabled = tracked, callback = function() self:adjacent(-1) end },
                {
                    text = "Conserva questo capitolo nei download",
                    enabled_func = function()
                        local t = self:tracking()
                        local info = t and context().library:download(t.key, t.chapter)
                        return info and info.temporary or false
                    end,
                    callback = function()
                        local t = self:tracking()
                        if t then
                            local ctx = context()
                            ctx.queue:enqueue(t.key, { t.chapter })
                            local info = ctx.library:download(t.key, t.chapter)
                            local text = info and not info.temporary and "Capitolo conservato nella cartella dei download."
                                or "Impossibile conservare il capitolo nella cartella dei download."
                            require("tascabile/ui/sheet").message(text, 3, { settings = ctx.settings })
                        end
                    end,
                },
                {
                    text = "Inverti la direzione di lettura",
                    callback = function() self.ui:handleEvent(Event:new("ToggleReadingOrder")) end,
                },
            }
        end,
    }
end

return Tascabile
