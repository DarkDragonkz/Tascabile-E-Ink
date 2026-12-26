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
        shared.ctx = Context.new({ opening_file = shared.opening_file })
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

--- Apre Tascabile per conto di LibriMela, dall'ultima finestra del FileManager. Mai
-- dall'istanza del lettore: chi si registra resta per tutta la sessione e terrebbe vivo
-- il documento chiuso.
local function open_for_host(series_key, tab, opts)
    return (shared.host or Tascabile):open(series_key, tab, opts)
end

--- Le serie salvate nella Home e nella Libreria di LibriMela (Content API) e, nel suo
-- lettore, il nome del capitolo (`describe`). Anche dal lettore (0.49.1): KOReader può
-- ripartire dentro un capitolo senza passare dal FileManager. Una registrazione sola per
-- sessione; senza LibriMela non succede niente.
local function register_in_librimela()
    pcall(function()
        local provider = require("tascabile/ui/librimela_library")
        if not provider.librimela_api() then return end -- nothing else to load at start
        require("tascabile/ui/components").ICON_DIR = (plugin_dir or "plugins/tascabile.koplugin") .. "/icons"
        provider.register(context, open_for_host)
    end)
end

function Tascabile:init()
    self:onDispatcherRegisterActions()
    self.ui.menu:registerToMainMenu(self)
    if self.ui.document then
        shared.opening_file = self.ui.document.file -- until onReaderReady
    else
        shared.host = self
        shared.opening_file = nil
        if shared.ctx then shared.ctx.queue:drop_left() end
    end
    register_in_librimela()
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
        local Bridge = bridge()
        local failed = Bridge.file_manager_ready()
        local state = Bridge.state
        -- the reader refused the file (N-06): the window comes back as it was, with
        -- the reason and the ways out, instead of leaving the user in the file manager
        Bridge.on_open_failed = function(request) self:reopen_after_failure(request) end
        -- A-2/A-3: «Scheda della serie» of a chapter that did not arrive, with the
        -- window closed (read from LibriMela's Home): Tascabile opens on the series
        Bridge.open_series = function(key, origin)
            local opts = {}
            for k, v in pairs(origin or {}) do opts[k] = v end
            opts.direct = nil
            self:open(key, nil, opts)
        end
        if failed and failed.key then
            state.reopen, state.reopen_series, state.open_failed = true, failed.key, failed
        end
        if state.reopen then
            state.reopen = false
            local open_failed = state.open_failed
            state.open_failed = nil
            -- S-13: a book closed with LibriMela's house goes to the Home, the series page
            -- is not reopened over it; a file the reader refused still comes back (N-06)
            local home = not open_failed and require("tascabile/ui/librimela").home_after_reader()
            local key = state.reopen_series
            -- back where the chapter was opened from: the series page, inside
            -- the Library when it was opened from there
            local origin = state.origin
            -- the screens left for the reader (page, filter, where it came from): N-03
            local saved = state.saved_ui
            local opts = origin or {}
            opts.restore = saved
            -- T-08: opened with the FileManager's Show event (onShow below), so the
            -- reader's "full" refresh and the series page go in one repaint, one flash;
            -- on the next tick the FileManager flashed first. The tick stays as a fallback.
            if not home then
                self._tasc_reopen = function()
                    self:open(key, nil, opts)
                    if open_failed then self:show_open_failure(open_failed) end
                end
                UIManager:nextTick(function() self:run_pending_reopen() end)
            end
        end
        state.origin = nil
        state.saved_ui = nil
    end
end

--- La scheda da riaprire dopo la lettura, una volta sola (init).
function Tascabile:run_pending_reopen()
    local reopen = self._tasc_reopen
    if not reopen then return end
    self._tasc_reopen = nil
    reopen()
end

--- UIManager:show manda Show alla finestra e il FileManager lo passa ai suoi moduli:
-- il FileManager è sullo schermo e non ancora disegnato (T-08). Non consumato.
function Tascabile:onShow()
    if self._tasc_reopen and not (self.ui and self.ui.document) then self:run_pending_reopen() end
    return false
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
    Dispatcher:registerAction("tascabile_open_series", { category = "none", event = "TascabileOpenSeries", title = "Tascabile: scheda della serie", reader = true })
end

--- Apre l'interfaccia di Tascabile (facoltativamente sulla scheda di una serie
-- o su una sezione: "updates", "explore", "more"; oppure "search" e
-- "downloads", che si aprono sopra la prima sezione).
-- `opts` (facoltativo): `origin` = "library" quando si arriva dalla Home o dalla
-- Libreria di LibriMela (`host_origin`: quale delle due), `chapter_filter` per la
-- scheda, `query` per "search".
function Tascabile:open(series_key, tab, opts)
    opts = opts or {}
    local ok, err = pcall(function()
        local ctx = context()
        -- gateway.txt copied from the PC: imported once (then deleted) before any
        -- screen is built, so every screen uses the gateway from the start
        local imported = ctx:import_gateway_file(require("tascabile/ui/librimela").available()
            and "Impostazioni Tascabile" or "Altro")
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
        local Provider = require("tascabile/ui/librimela_library")
        -- only one Tascabile window: a second open replaces the first
        if shared.app and not shared.app.closed then pcall(function() shared.app:close() end) end
        local app = App:new({ ctx = ctx, tab = section, build_on_show = true })
        app.origin = opts.origin
        app.host_origin = opts.host_origin -- LibriMela: the screen it was opened from
        app.chapter_filter = opts.chapter_filter
        shared.app = app
        -- AniList: questions (going back always asks) and redraws in this window
        local detach_tracking = require("tascabile/ui/screens/tracking").attach(app)
        app.on_close = function()
            detach_tracking()
            if shared.app == app then shared.app = nil end
            -- reading, downloads or library changes show up in LibriMela's Home and Libreria
            Provider.changed()
        end
        local restored = opts.restore and app:restore(opts.restore)
        if not restored and series_key and ctx.library:get(series_key) then
            app.tab = "explore"
            app:open_series(ctx.library:get(series_key))
            -- before the first drawing: the bar says where «indietro» goes («‹ Home»)
            local stack = app:stack()
            if opts.origin and #stack > 1 then app.entry = { tab = app.tab, screen = stack[#stack] } end
        end
        app:show()
        if tab == "search" then
            if opts.query and opts.query ~= "" then
                local Search = require("tascabile/ui/screens/search")
                if app.tab ~= "explore" then app:switch("explore") end
                app:open_search(Search.new(app, opts.query, "all"))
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
        -- opened from LibriMela's Home or Libreria: back from the first screen
        -- returns there (App:pop), not to Tascabile's own section root
        if not restored and opts.origin and (series_key or tab == "search" or tab == "downloads") then
            local stack = app:stack()
            if #stack > 1 then app.entry = { tab = app.tab, screen = stack[#stack] } end
        end
        if imported then
            app:alert(imported)
        else
            -- at most once a day, only with the network already on; installing asks first
            require("tascabile/core/updater").auto_check(app)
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
-- window is closed: the same sheets, in the Mela colours.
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
            require("tascabile/ui/components").set_style("libreria")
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
    -- S-11: from LibriMela's Altro (it keeps that tab lit, UI API currentTab) «indietro»
    -- from the settings goes back to Altro: the settings page is the entry screen
    local from_more = require("tascabile/ui/librimela").current_tab() == "more"
    self:open(nil, nil, { host_origin = from_more and "more" or "explore", after = function(a)
        a:open_section("more")
        if from_more then
            local stack = a:stack()
            a.entry = { tab = a.tab, screen = stack[#stack] }
        end
    end })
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
        -- T-7: a chapter still arriving, opened again from KOReader's history
        local early = not key and ctx.queue:early(file)
        if early then key, chapter = early.key, early.chapter end
        self._tracking = key and { key = key, chapter = chapter } or false
    end
    return self._tracking or nil
end

function Tascabile:onReaderReady()
    local path = self.ui.document and self.ui.document.file
    local request = bridge().take_opening(path)
    self._opening = request or self._opening
    if request then
        bridge().state.switching = false
        if request.ctx._save_wanted then request.ctx:save_later(1, nil, true) end -- the page first
    end
    self._tracking = nil
    local t = self:tracking()
    if t and self.ui.getCurrentPage then
        t.page = self.ui:getCurrentPage()
    end
    -- the chapter being read, for providers' describe() (files read online have
    -- no entry in library.paths)
    local state = bridge().state
    state.reading = t and { path = path, key = t.key, chapter = t.chapter } or nil
    if not t and not (path and context().queue.promoted_cache[path]) then
        -- (a copy of the cache just kept among the downloads is still the chapter)
        -- another book opened from the chapter (KOReader's history): closing it goes back
        -- where any book does, not to the series left behind
        state.reopen, state.reopen_series, state.origin, state.saved_ui = false, nil, nil, nil
    end
    self:watch_early(t, path)
    if request and request.location then
        UIManager:nextTick(function()
            if self.ui.document then
                self.ui:handleEvent(require("ui/event"):new("RestoreBookLocation", request.location))
            end
        end)
    end
    local left = not t and path and context().queue.left_early[path]
    shared.opening_file = nil
    if not left and context().queue.left_job then
        UIManager:nextTick(function() context().queue:drop_left() end)
    end
    if left then
        -- T-7: KOReader started again on a chapter that was still arriving
        context().queue.left_early[path] = nil
        if not self._pinned_path then -- the file stays while it is open here
            context().queue:pin_file(path)
            self._pinned_path = path
        end
        UIManager:nextTick(function()
            context().queue:drop_left()
            if self.ui.document then bridge().read(context(), left.key, left.chapter, { reader_ui = self.ui }) end
        end)
    end
    if not t and path and not self._pinned_path and context().queue.promoted_cache[path] then
        -- KOReader started again on a cache copy already moved to the downloads: it stays
        -- until the book is closed
        context().queue:pin_file(path)
        self._pinned_path = path
    end
    if t then
        if not self._pinned_path then
            if not self._opening then context().queue:pin_file(path) end
            self._pinned_path = path
        end
        self:install_chapter_end()
        self:hide_footer()
        -- A-7: a chapter opened without Tascabile's window (LibriMela's Home, S-01) reads
        -- AniList too, as the window does at its opening: the same pull, at most every
        -- PULL_EVERY, only with the network already on; read only (`read_only`: the
        -- queue is not sent from here). Questions wait for the window (tracker.ui).
        local ctx = context()
        if ctx.tracker then
            local ok, err = pcall(ctx.tracker.pull, ctx.tracker, { read_only = true })
            if not ok then logger.warn("Tascabile: lettura di AniList non riuscita:", err) end
        end
    end
end

--- T-7: il documento aperto è un'anteprima, con le pagine arrivate finora. `_early`
-- ricorda com'era all'apertura: il file cresce, il documento aperto no.
-- T-8: con il capitolo completo si prepara il successivo.
function Tascabile:watch_early(t, path)
    self:unwatch_early()
    if not t then return end
    local queue = context().queue
    local early = queue:early(path)
    if not early or early.complete then
        if early then queue.early_files[path] = nil end
        return self:prepare_next(t)
    end
    self._early = { file = early, done = early.done, ready = early.ready,
        pages = self.ui.document and self.ui.document:getPageCount() }
    self._early_listener = queue:on_change(function(event)
        -- «failed» too: the file is replaced, only its registration went wrong
        if event and (event.type == "done" or event.type == "failed") and early.complete then
            self:unwatch_early(true)
            if event.type == "done" then self:prepare_next(t) end
            self:open_finished()
        end
    end)
    if t.page and t.page > early.ready then self:need_page(t.page) end
end

function Tascabile:unwatch_early(keep)
    if self._early_listener then context().queue:off_change(self._early_listener) end
    self._early_listener = nil
    if not keep then self._early = nil end
end

--- Il capitolo finito ha preso il posto dell'anteprima aperta: si riapre alla stessa pagina,
-- perché sul Kindle quelle dell'anteprima non si leggono più (bianche, 0.50.2). Con una
-- finestra sopra il lettore si aspetta che si chiuda; `now`: a un cambio di pagina no.
function Tascabile:open_finished(now)
    local early = self._early
    if not early or early.busy or not self.ui.document then return end
    local function open()
        if self._early ~= early or early.busy or not self.ui.document then return end
        local top = UIManager.getTopmostVisibleWidget and UIManager:getTopmostVisibleWidget()
        if not now and top and top ~= self.ui then return UIManager:scheduleIn(1, open) end
        -- turning pages from KOReader's Skim window: it holds on to the document being closed
        if top and top.goToPage and top.curr_page then UIManager:close(top) end
        early.busy = true
        if not bridge().reload_early(context(), self.ui, early.file.path, nil, early.ready) then early.busy = nil end
    end
    UIManager:nextTick(open)
end

--- Il capitolo successivo a quello aperto, nella cache, qualche secondo dopo l'apertura:
-- prima la pagina che si sta guardando.
function Tascabile:prepare_next(t)
    local document = self.ui.document
    UIManager:scheduleIn(5, function()
        if not document or self.ui.document ~= document then return end
        local ctx = context()
        local ok, err = pcall(function()
            local nxt = ctx.library:adjacent_chapter(t.key, t.chapter, 1)
            local info = ctx.library:download(t.key, t.chapter)
            if nxt then ctx.queue:prefetch(t.key, nxt.id, info and info.size) end
        end)
        if not ok then logger.warn("Tascabile: capitolo successivo non preparato:", err) end
    end)
end

--- La pagina `pageno` del documento aperto è un segnaposto: il documento si ricarica lì
-- quando la pagina c'è (subito, se è già arrivata).
function Tascabile:need_page(pageno)
    local early = self._early
    if not early or early.busy or pageno <= early.ready then return end
    early.busy = true
    local orig = early.done + pageno - early.ready
    -- before the next repaint: the placeholder is not even drawn when the page is here
    UIManager:nextTick(function()
        if self._early ~= early or not self.ui.document then return end
        bridge().wait_page(context(), { reader = self.ui, early = early.file, orig = orig, back = function()
            if self._early ~= early or not self.ui.document then return end
            self.ui:handleEvent(require("ui/event"):new("GotoPage", early.ready))
            early.busy = nil
            if early.file.complete then self:open_finished(true) end
        end })
    end)
end

--- Il capitolo aperto nel lettore, per LibriMela (la barra del suo lettore) e per chi
-- lo chiede con `ui.tascabile:current_chapter()`: `{ series = titolo della serie,
-- chapter = etichetta breve («Cap. 181», «Numero 12» per i fumetti), key = chiave della
-- serie, chapter_id = id del capitolo }`, oppure nil se il documento aperto non è un
-- capitolo di Tascabile (o nel file manager). Solo dati locali, mai la rete.
-- Per aprire la scheda della serie di quel capitolo: l'evento TascabileOpenSeries.
function Tascabile:current_chapter()
    local ok, out = pcall(function()
        local t = self.ui and self.ui.document and self:tracking()
        if not t then return nil end
        local lib = context().library
        local entry = lib:get(t.key)
        if not entry then return nil end
        local ch = lib:find_chapter(t.key, t.chapter)
        local label = ch and ch.label
        if not label and entry.last_chapter and entry.last_chapter.id == t.chapter then label = entry.last_chapter.label end
        local Resume = require("tascabile/ui/resume")
        return { series = entry.title or t.key, chapter = Resume.short_label(label or tostring(t.chapter)),
                 key = t.key, chapter_id = t.chapter }
    end)
    if ok then return out end
    logger.warn("Tascabile: capitolo corrente non disponibile:", out)
    return nil
end

--- Chiude il capitolo e torna alla scheda della sua serie, come «Torna a Esplora» a
-- fine capitolo (con l'origine della lettura: dentro LibriMela, la sua scheda accesa).
-- false se il documento aperto non è un capitolo di Tascabile.
function Tascabile:open_series_page()
    local t = self:tracking()
    if not t then return false end
    local state = bridge().state
    state.reopen = true -- even with "Torna a Esplora dopo la lettura" off
    state.reopen_series = t.key
    UIManager:nextTick(function()
        if self.ui.status and self.ui.document then self.ui.status:openFileBrowser() end
    end)
    return true
end

--- Evento TascabileOpenSeries (LibriMela 4.15+: il tocco sul nome del capitolo nel suo
-- lettore; anche un gesto di KOReader, «Tascabile: scheda della serie»): apre la scheda
-- della serie del capitolo aperto. Fuori da un capitolo di Tascabile non fa niente e
-- lascia passare l'evento (false).
function Tascabile:onTascabileOpenSeries()
    if not (self.ui and self.ui.document) then return false end
    local ok, handled = pcall(self.open_series_page, self)
    if not ok then
        logger.warn("Tascabile: scheda della serie non aperta:", handled)
        return false
    end
    return handled
end

--- Barra di stato nei capitoli di Tascabile: nascosta (scelta dell'utente, 30/11/2026)
-- così la tavola usa tutta l'altezza. Solo in QUESTO lettore e solo per i CBZ di
-- Tascabile: `applyFooterMode` non salva `reader_footer_mode`, quindi libri e altri
-- documenti restano come li hanno impostati KOReader o altri plugin (Apple Books).
-- Alla fine dell'apertura, dopo i ReaderReady degli altri moduli e prima che la pagina
-- sia sullo schermo: un tick dopo si disegnava due volte.
function Tascabile:hide_footer()
    if context().settings:get("reader_footer") ~= "hide" then return end
    -- S-05: with LibriMela the status bar is its own (its reader panel)
    if require("tascabile/ui/librimela").hosting() then return end
    local function hide()
        local view = self.ui and self.ui.view
        local footer = view and view.footer
        if not (self.ui.document and footer and footer.mode_list and type(footer.applyFooterMode) == "function") then return end
        if not view.footer_visible then return end
        footer:applyFooterMode(footer.mode_list.off)
        -- lets ReaderView recompute the page area without the bar
        if type(footer.onUpdateFooter) == "function" then footer:onUpdateFooter(true) end
    end
    local ui = self.ui
    if type(ui.registerPostReaderReadyCallback) == "function" and ui.postReaderReadyCallback then
        ui:registerPostReaderReadyCallback(hide)
    else
        UIManager:nextTick(hide)
    end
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
    -- T-7: the end of the pages arrived so far is not the end of the chapter
    if self._early then
        self:need_page(self.ui.document:getPageCount())
        return true
    end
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
    local text = require("tascabile/util/text")
    local entry = ctx.library:get(t.key)
    local kind = entry and entry.kind
    local items = {}
    if nxt then
        local note = ctx.library:download(t.key, nxt.id) and ""
            or ctx.queue:find(t.key, nxt.id) and " (in arrivo)" or " (da scaricare)"
        items[#items + 1] = {
            text = text.unit_word(kind) .. " successivo: " .. text.chapter_label(nxt.label or "") .. note,
            bold = true,
            callback = function() self:adjacent(1) end,
        }
    end
    items[#items + 1] = {
        -- S-07: Tascabile is «Esplora» for the user (LibriMela's tab, and the root alone)
        text = "Torna a Esplora",
        callback = function()
            local state = bridge().state
            state.reopen = true -- even with "Torna a Esplora dopo la lettura" off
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
    if not require("tascabile/ui/librimela").bricks_api() then C.set_style("libreria") end
    local title = text.chapter_end_title(kind, nxt ~= nil)
    local on_close = function() self._chapter_end_open = nil end
    self._chapter_end_open = true
    Sheet.menu(title, items, { settings = ctx.settings, cancel_text = "Resta qui",
        name = "tascabile_chapter_end", on_close = on_close, on_cancel = on_close })
    return true
end

function Tascabile:onPageUpdate(pageno)
    local t = self._tracking
    if t and pageno then t.page = pageno end
    local early = self._early
    if early and pageno and early.file.complete and pageno <= early.ready then
        self:open_finished(true)
    elseif early and pageno then
        -- in continuous scroll the next page is already in sight
        local view = self.ui.view
        if pageno == early.ready and view and view.page_scroll and context().queue:extend_early(early.file.path, early.done + 1) then
            if early.busy then return end
            early.busy = true
            UIManager:nextTick(function()
                if self._early == early and self.ui.document
                    and not bridge().reload_early(context(), self.ui, early.file.path, nil, early.ready) then
                    early.busy = nil
                end
            end)
        else
            self:need_page(pageno)
        end
    end
end

--- Chiudendo su un segnaposto KOReader ricorderebbe quella pagina, che nel capitolo finito
-- può essere un'altra (doppie pagine divise): resta l'ultima arrivata, come nei progressi di
-- Tascabile. I plugin salvano dopo ReaderPaging.
function Tascabile:onSaveSettings()
    local early, t = self._early, self._tracking
    local settings = self.ui and self.ui.doc_settings
    if early and t and t.page and settings and t.page > early.ready then
        settings:saveSetting("last_page", early.ready)
        -- KOReader counts the page on screen: the last one would say 100%
        -- (`pages` was read when it opened: at this point the document may be closed already)
        if (early.pages or 0) > 0 then settings:saveSetting("percent_finished", early.ready / early.pages) end
    end
end

--- `later`: un altro capitolo sta per aprirsi, si salva quando la sua pagina è a schermo.
function Tascabile:save_progress(later)
    local t = self:tracking()
    if not t then return end
    local ctx = context()
    local pages = self.ui.document and self.ui.document:getPageCount()
    local page = t.page or (self.ui.getCurrentPage and self.ui:getCurrentPage()) or 1
    local early = self._early
    if early then
        -- T-7: never past what was really there, so never «read»
        page = math.min(page, early.ready)
        pages = early.file.complete and early.file.pages or pages
        if pages and page >= pages then page = math.max(1, pages - 1) end
    end
    ctx.library:set_progress(t.key, t.chapter, page, pages)
    if later then
        ctx:save_later(5, function(saved, err) self.progress_saved(saved, err) end, true)
    else
        self.progress_saved(ctx.library:save())
    end
end

--- Esito del salvataggio dei progressi (anche a libro già chiuso).
function Tascabile.progress_saved(saved, err)
    if not saved then
        logger.warn("Tascabile: salvataggio dei progressi non riuscito:", err)
        -- T-06: reading from LibriMela or the history never opens Tascabile,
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
    self:unwatch_early(true)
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
    local state = bridge().state
    -- closing for good (or KOReader is leaving: it looks the same from here) saves now
    local ok, err = pcall(function() self:save_progress(state.switching and bridge().in_transition()) end)
    if not ok then logger.warn("Tascabile: salvataggio dei progressi non riuscito:", err) end
    -- LibriMela's Home and Libreria show the new position of the series
    pcall(function() require("tascabile/ui/librimela_library").changed() end)
    if state.switching then
        state.switching = false
    elseif not (state.origin and state.origin.direct) and context().settings:get("return_after_reading") then
        -- S-01: a chapter opened at once from LibriMela's Home or Libreria goes back
        -- there, like a book (only «Torna a Esplora» at the end of it sets reopen)
        state.reopen = true
        state.reopen_series = t.key
    end
end

--- What waits on a timer in memory (Context:save_later, and the online-cache map learnt by
-- describe, saved 5 s later): KOReader drops pending timers when it exits, so FlushSettings
-- and Suspend save it now. No context yet: nothing to save (never created just for this).
-- `transition`: FlushSettings of the screen closed to open a chapter, not an exit.
local function flush_pending(transition)
    local ctx = shared.ctx
    if ctx and not transition then pcall(ctx.save_pending, ctx) end
    local names = ctx and ctx._online_names
    if not names then return end
    local ok, saved, err = pcall(names.save_if_dirty, names)
    if not (ok and saved) then
        logger.warn("Tascabile: mappa della cache online non salvata:", tostring(ok and err or saved))
    end
end

function Tascabile:onFlushSettings()
    flush_pending(bridge().in_transition())
end

function Tascabile:onSuspend()
    if self.ui.document and self:tracking() then pcall(function() self:save_progress() end) end
    flush_pending()
end

--- N-14: the network changed (Wi-Fi on or off, back from sleep): the screens ask
-- again whether the device is offline and redraw the chapters that depend on it.
-- C6: only if the answer changed since the last drawing (one change of network sends
-- several events); `resumed`: always, the clock on the screen is old.
local function network_changed(resumed)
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
    if app and not app.closed and app.refresh and (resumed or app.drawn_offline ~= status.offline()) then
        pcall(function() app:refresh() end)
    end
end

function Tascabile:onNetworkConnected() network_changed() end
function Tascabile:onNetworkDisconnected() network_changed() end
function Tascabile:onResume()
    network_changed(true)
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
    self:save_progress(true)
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
            -- S-07: «Numero» in a comic
            local T = require("tascabile/util/text")
            local current = tracked and context().library:get(self:tracking().key)
            local Word = T.unit_word(current and current.kind)
            local word = Word:lower()
            local items = {
                {
                    text = "Apri Tascabile",
                    callback = function()
                        local t = self:tracking()
                        if t then self:save_progress() end
                        self:open(t and t.key)
                    end,
                },
                { text = Word .. " successivo", enabled = tracked, callback = function() self:adjacent(1) end },
                { text = Word .. " precedente", enabled = tracked, callback = function() self:adjacent(-1) end },
                {
                    text = "Conserva questo " .. word .. " nei download",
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
                            local text = info and not info.temporary and (Word .. " conservato nella cartella dei download.")
                                or ("Impossibile conservare il " .. word .. " nella cartella dei download.")
                            require("tascabile/ui/sheet").message(text, 3, { settings = ctx.settings })
                        end
                    end,
                },
            }
            -- S-05: with LibriMela its reader panel has the reading direction
            if not require("tascabile/ui/librimela").hosting() then
                items[#items + 1] = {
                    text = "Inverti la direzione di lettura",
                    callback = function() self.ui:handleEvent(Event:new("ToggleReadingOrder")) end,
                }
            end
            return items
        end,
    }
end

return Tascabile
