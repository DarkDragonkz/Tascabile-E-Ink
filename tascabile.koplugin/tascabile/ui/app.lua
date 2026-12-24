--[[--
Finestra principale di Tascabile.

- Quattro sezioni (Home, Libreria, Esplora, Altro), ognuna con la propria pila
  di schermate: aprire una serie da Esplora e tornare indietro non fa perdere
  la posizione nelle altre sezioni.
- Barra superiore con titolo, indietro e azioni; barra inferiore persistente.
- Layout paginati: scorrimento orizzontale (swipe) o frecce per cambiare pagina,
  niente scorrimento inerziale.
- Refresh: "ui" (parziale) per gli aggiornamenti, "full" ogni N cambi di
  schermata/pagina (impostabile) per eliminare il ghosting.
- I lavori di rete (sottoprocessi) appartengono alla schermata che li ha
  avviati e vengono annullati quando la si chiude.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local logger = require("logger")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")

local Async = require("tascabile/network/async")
local C = require("tascabile/ui/components")
local Theme = require("tascabile/ui/theme")
-- TS-UI-12: LibriMela's colours always start from these, never from the ones read last time
local LM_DEFAULT = { palette = Theme.PALETTES.librimela, highlight = Theme.HIGHLIGHTS.librimela }
local Sheet = require("tascabile/ui/sheet")

local Screen = Device.screen

-- NOTE: UIManager reads some *fields* of shown widgets: `toast`, `modal`,
-- `covers_fullscreen`, `is_always_active`, `dithered`, `invisible`… A method with one
-- of those names changes how KOReader stacks the widget and routes input. Until
-- v0.2.2 a `toast` method made Tascabile a "toast": dialogs opened under it and taps
-- went through it (download, delete and search seemed to do nothing).
local App = InputContainer:extend({
    name = "tascabile",
    covers_fullscreen = true,
    is_always_active = true,
})

-- 0.40.0: no Home, Libreria and Cronologia of its own (LibriMela has them): the root
-- is Esplora, with and without LibriMela
local SCREENS = {
    updates = "tascabile/ui/screens/updates",
    explore = "tascabile/ui/screens/explore",
    more = "tascabile/ui/screens/more",
}

function App:init()
    assert(self.ctx, "App: contesto mancante")
    self.dimen = Geom:new({ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() })
    self.ges_events = {
        SwipeTascabile = { GestureRange:new({ ges = "swipe", range = self.dimen }) },
    }
    if Device:hasKeys() then
        self.key_events = self.key_events or {}
        self.key_events.BackTascabile = { { Device.input.group.Back } }
        self.key_events.NextPageTascabile = { { Device.input.group.PgFwd } }
        self.key_events.PrevPageTascabile = { { Device.input.group.PgBack } }
    end
    -- a section that no longer exists (an older call: "home", "library") opens Esplora
    if not SCREENS[self.tab or ""] then self.tab = "explore" end
    self.stacks = {}
    self.tasks = {}
    self.refresh_count = 0
    -- Stable root: LibriMela (ui/librimela.lua) wraps it with its bars and keeps a
    -- reference to it, so rebuilds refill the root instead of replacing self[1].
    self.root = FrameContainer:new({ bordersize = 0, padding = 0, margin = 0 })
    self[1] = self.root
    self:_load_theme()
    -- nothing to measure yet for whoever puts bars around the root before the first build
    if self.build_on_show then self.root[1] = C.vspace(0) end
    self:rebuild()
end

--- Dentro LibriMela 4 (ui/librimela.lua, UI Integration API): le sue barre attorno a
-- Tascabile, la sua scheda accesa, i suoi colori, caratteri e menu. Senza LibriMela
-- attivo non fa nulla. Chiamata da App:show, quando `origin` è già noto.
function App:_attach_librimela()
    local LM = require("tascabile/ui/librimela")
    local api = LM.api()
    if not api then return false end
    self.lm_tab = LM.tab_for(self.host_origin or self.origin)
    local ok, area = pcall(api.attach, self, {
        root = self.root,
        tab = self.lm_tab,
        close = function() self:close() end,
        -- tap on LibriMela's lit tab (Home, Libreria): back there
        on_reselect = function() self:close() end,
        -- LibriMela switched night mode from its quick panel (API MINOR 1): new theme
        on_refresh = function()
            if self.closed then return end
            self:_load_theme()
            self:refresh("full")
        end,
        -- "Esplora" is Tascabile's own section: stay here
        on_tab = function(id)
            if id ~= "explore" then return false end
            self.lm_tab = "explore"
            self.entry = nil
            if type(api.setTab) == "function" then pcall(api.setTab, self, "explore") end
            self:switch("explore")
            return true
        end,
    })
    if not ok or type(area) ~= "table" then
        logger.warn("Tascabile: LibriMela non ha accettato Tascabile:", ok and tostring(area) or area)
        -- LibriMela has the right API but refused (an error in its attach): Esplora and
        -- Altro say so and suggest a restart (0.40.5, N2); the screens were built before
        -- the attempt, so build them again
        self.lm_refused = true
        self:rebuild()
        return false
    end
    self.integrated = true
    self.host, self.host_name = "librimela", LM.HOST_NAME
    self.lm_api = api
    self.content_w, self.content_h = area.w, area.h
    self:_load_theme()
    self:rebuild()
    return true
end

--- Colori e forma: sempre quelli di LibriMela (stile Mela; dalla 0.40.0 niente altri
-- stili né temi). "Colori: bianco e nero" usa i grigi anche su uno schermo a colori;
-- sul Paperwhite i grigi sono l'unica possibilità. Le scelte salvate da versioni
-- precedenti («scaffale», «scuro»…) restano nel file e non si usano.
function App:_load_theme()
    local s = self.ctx.settings
    local color = Theme.use_color(s)
    if self.integrated and self.host == "librimela" then
        -- S-05: LibriMela's colour rendering rules; a saved «bianco e nero» does not act
        color = Theme.screen_color()
        -- inside LibriMela: its colours and serif titles; night mode is KOReader's
        -- inversion there (no pre-inverted dark palette)
        local LM = require("tascabile/ui/librimela")
        local tokens
        if self.lm_api and type(self.lm_api.tokens) == "function" then
            local okT, t = pcall(self.lm_api.tokens)
            if okT and type(t) == "table" then tokens = t end
        end
        Theme.PALETTES.librimela = LM.palette(tokens, LM_DEFAULT.palette)
        self.theme = Theme.new("librimela", color, Blitbuffer, false)
        -- light palette, but the screen inverts it: icons follow the screen (no light squares)
        self.theme.screen_inverted = Screen.night_mode and true or false
        -- inherited task 8: the groups as round as LibriMela's (its radius_card token)
        self.theme.card_radius = LM.card_radius(tokens)
        -- §1.2: LibriMela's page margin (its `lengths.margin` token) for Esplora
        self.theme.margin = LM.margin(tokens)
        -- LibriMela's orange (colour rendering only), pre-inverted under the night mode.
        -- UI API 1.5 (request 10): the colour and when to use it come from its tokens
        local hl_hex, hl_on = LM.highlight(tokens)
        Theme.HIGHLIGHTS.librimela = hl_hex or LM_DEFAULT.highlight
        self.theme.highlight = hl_on ~= false
            and Theme.highlight_color("librimela", color, Blitbuffer, self.theme.screen_inverted) or nil
        local Style = require("tascabile/ui/style")
        Style.DEFS.librimela.title_font = LM.title_font(tokens) or Style.FONTS.serif_bold
        C.set_style("librimela")
    else
        -- without LibriMela: its default colours; night mode is KOReader's inversion,
        -- as inside LibriMela
        self.theme = Theme.new("mela", color, Blitbuffer, Screen.night_mode and true or false)
        C.set_style("libreria")
    end
    self.style = C.style
end

function App:set_color_mode(mode)
    self.ctx.settings:set("color_mode", mode)
    self:save_data(self.ctx.settings)
    self:_load_theme()
    self:refresh("full")
end

-- -------------------------------------------------------------- schermate --

function App:stack()
    local stack = self.stacks[self.tab]
    if not stack and self.closed then return {} end
    if not stack then
        local Root = require(SCREENS[self.tab])
        stack = { Root.new(self) }
        self.stacks[self.tab] = stack
        if stack[1].on_enter then stack[1]:on_enter() end
    end
    return stack
end

function App:current()
    local stack = self:stack()
    return stack[#stack]
end

function App:switch(tab)
    if tab == self.tab then
        -- tapping the active tab goes back to its root
        local stack = self:stack()
        while #stack > 1 do self:_leave(table.remove(stack)) end
        if stack[1].on_reselect then stack[1]:on_reselect() end
    else
        self.tab = tab
        local screen = self:current()
        if screen.on_show then screen:on_show() end
    end
    self:refresh("flip")
end

function App:push(screen)
    local stack = self:stack()
    screen.left = nil
    stack[#stack + 1] = screen
    if screen.on_enter then screen:on_enter() end
    self:refresh("flip")
    -- a series opened now may have found its chapter file damaged
    if self.shown then self:_store_problems() end
end

--- S-06: apre i risultati di una ricerca. Se la pagina in cima è già un risultato di
-- ricerca, la nuova ne prende il posto invece di impilarsi (dopo tre ricerche
-- «indietro» torna dove si era partiti con un tocco); se era la pagina d'ingresso da
-- LibriMela, lo diventa la nuova.
function App:open_search(screen)
    local stack = self:stack()
    local top = stack[#stack]
    if not (top and top.is_search_result and #stack > 1) then return self:push(screen) end
    self:_leave(table.remove(stack))
    if self.entry and self.entry.screen == top then self.entry.screen = screen end
    self:push(screen)
end

--- Schermata d'ingresso aperta da fuori (Home o Libreria di LibriMela): "indietro"
-- da lì chiude Tascabile e torna da dove si era partiti, invece di scendere
-- alla radice della sezione.
function App:is_entry_screen()
    local entry = self.entry
    if not entry or entry.tab ~= self.tab then return false end
    local stack = self:stack()
    return stack[#stack] == entry.screen
end

function App:pop()
    if self:is_entry_screen() then
        self:close()
        return true
    end
    local stack = self:stack()
    if #stack <= 1 then return false end
    self:_leave(table.remove(stack))
    local screen = self:current()
    if screen.on_show then screen:on_show() end
    self:refresh("flip")
    return true
end

function App:_leave(screen)
    screen.left = true -- TS-UI-07: its late network work does not start (App:task)
    self:cancel_tasks(screen)
    if screen.on_leave then screen:on_leave() end
    self.ctx.covers:clear_pending()
end

--- Dentro LibriMela le sezioni non sono schede: Tascabile è la scheda Esplora di
-- LibriMela, e Novità, Download e Altro si aprono da lì come pagine (con «indietro»),
-- senza doppioni della barra in basso di LibriMela. Libreria e Cronologia sono le sue.
function App:hub()
    return self.integrated and self.host == "librimela"
end

--- Percorso delle impostazioni da citare nei messaggi: la pagina si chiama
-- «Impostazioni Tascabile» dentro LibriMela (rotella in Esplora), «Altro»
-- altrove. `...`: le pagine successive («Backup e dati», «Network Gateway»).
function App:settings_path(...)
    local parts = { self:hub() and "Impostazioni Tascabile" or "Altro" }
    for _, p in ipairs({ ... }) do parts[#parts + 1] = p end
    return table.concat(parts, " › ")
end

--- Apre una sezione: una scheda della barra in basso (Esplora, Altro) in modalità
-- autonoma, altrimenti una pagina sopra la schermata attuale; dentro LibriMela
-- sempre come pagina (vedi App:hub). 0.40.1: Novità senza LibriMela si apre sopra
-- Esplora, con la freccia indietro (prima diventava una radice e la X chiudeva).
function App:open_section(id)
    if not self:hub() then
        for _, item in ipairs(C.NAV_ITEMS) do
            if item.id == id then return self:switch(id) end
        end
    end
    if id == self.tab then
        local stack = self:stack()
        while #stack > 1 do self:_leave(table.remove(stack)) end
        return self:refresh("flip")
    end
    local Root = require(SCREENS[id])
    self:push(Root.new(self))
end

--- Apre la scheda di una serie (da ricerca, catalogo, Novità o da LibriMela).
function App:open_series(item)
    local Series = require("tascabile/ui/screens/series")
    self:push(Series.new(self, item))
end

-- ----------------------------------------------------------------- layout --

-- Con `build_on_show` (l'apertura da main.lua) le schermate si costruiscono una volta
-- sola, in App:show: prima si costruivano per tutto lo schermo e subito dopo per lo
-- spazio tra le barre di LibriMela, copertine comprese.
function App:rebuild()
    if self.build_on_show then return end
    self.built = true
    self.drawn_offline = require("tascabile/network/status").offline() -- C6
    local w, h = self.dimen.w, self.dimen.h
    -- LibriMela's bars: clock, battery and lit tab up to date
    if self.host == "librimela" and self.lm_api and type(self.lm_api.update) == "function" then
        pcall(self.lm_api.update, self)
    end
    if self.integrated then w, h = self.content_w, self.content_h end
    local theme = self.theme
    local stack = self:stack()
    local screen = stack[#stack]
    local function make_bar()
        local bar = screen.top_bar and screen:top_bar() or {}
        bar.title = bar.title or screen.title or ""
        if #stack > 1 or self:is_entry_screen() then
            bar.back = function() self:pop() end
        elseif self:hub() then
            -- inside LibriMela its bottom bar is the navigation: no section tabs here.
            -- Esplora is the root (LibriMela's lit tab); another section opened as a
            -- root (from LibriMela's Libreria) goes back to where it came from
            if self.tab ~= "explore" then bar.back = function() self:close() end end
        else
            -- the Kindle has no Back key: the root screens need a visible way out
            bar.close = function() self:close() end
        end
        return C.top_bar(theme, w, bar)
    end
    local top = make_bar()
    local nav = not self.integrated and C.bottom_nav(theme, w, self.tab, function(id) self:switch(id) end) or nil
    local content_h = h - top:getSize().h - (nav and nav:getSize().h or 0)
    self.cover_cache = self.cover_cache or {}
    -- 0.38.0: «Correzione colori» of LibriMela (read at every rebuild: on_refresh or a
    -- new level redraws with it). Gray covers are never saturated (components).
    local LM = require("tascabile/ui/librimela")
    local level = LM.color_level()
    C.covers_begin(self.cover_cache, { level = level, saturate = LM.saturate })
    C.wait_live = nil
    local ok, content = xpcall(screen.build, debug.traceback, screen, w, content_h)
    if ok and screen.top_bar then
        -- build() may change the screen's state (a series page: «Vai a…» picks the
        -- page while building): the bar follows it, at the same height (N-01)
        local again = make_bar()
        if again:getSize().h == top:getSize().h then top = again end
    end
    if not ok then
        -- the technical detail goes to the log, not on screen
        logger.err("Tascabile: schermata non disegnata:", content)
        content = C.error_state(theme, w, content_h, { kind = "crash",
            message = "Questa schermata non si è aperta per un errore interno. Il dettaglio è nel registro di KOReader (crash.log)." }, {
            retry = function() self:refresh("full") end,
        })
    end
    local root = self.root
    root.background = theme.bg
    root.width, root.height = w, h
    local old = root[1]
    root[1] = VerticalGroup:new({
        align = "left",
        top,
        C.top(w, content_h, content),
        nav,
    })
    -- TS-UI-01: the old tree's images and text buffers are C memory the GC does not
    -- see: free them now, not at the next collection
    if old and old.free then
        local okf, err = pcall(old.free, old)
        if not okf then logger.warn("Tascabile: albero di prima non liberato:", err) end
    end
    -- TS-UI-10: the cached covers this screen no longer shows (the old tree is gone)
    C.covers_end()
    -- TS-UI-02: covers or colours on screen: ask the hardware dithering (UIManager
    -- reads `dithered` for this window, also when a sheet above it closes)
    self.dithered = (C.images_drawn or theme.color) and true or nil
    -- X-2: a wait on this screen says since when, every few seconds
    self.wait_widget, C.wait_live = C.wait_live, nil
    self:tick_wait()
end

--- X-2: «In attesa della rete… da 12 s»: ogni App.WAIT_TICK secondi si ridisegna solo
-- quella riga, finché la schermata la mostra; un timer solo, che si ferma da sé.
App.WAIT_TICK = 5
function App:tick_wait()
    if self.wait_ticking or not self.wait_widget or not self.shown then return end
    self.wait_ticking = true
    UIManager:scheduleIn(App.WAIT_TICK, function()
        self.wait_ticking = false
        local widget = self.wait_widget
        if self.closed or not widget then return end
        if widget.dimen and widget:label() ~= widget.shown then self:refresh_region(widget) end
        self:tick_wait()
    end)
end

--- Ridisegna. `mode`: "ui" (predefinito), "flip" (cambio di schermata, scheda, filtro:
-- conta per il refresh completo periodico), "page" (vero cambio pagina di una schermata:
-- come "flip", e a Forte LibriMela può farne un refresh a colori), "full".
function App:refresh(mode)
    if self.closed then return end
    self:rebuild()
    local refresh = "ui"
    if mode == "flip" or mode == "page" then
        self.refresh_count = self.refresh_count + 1
        -- S-05: inside LibriMela no periodic full refresh of Tascabile's own (LibriMela's
        -- screens flash only by its rules); a saved «Refresh completo» does not act
        local every = self:hub() and 0 or self.ctx.settings:get("full_refresh_every") or 6
        if every > 0 and self.refresh_count >= every then
            self.refresh_count = 0
            refresh = "full"
        else
            refresh = "partial"
            -- 0.38.0: at Forte LibriMela turns a page change of a screen with covers
            -- into a colour refresh; the rule is LibriMela's (refreshMode, page_change).
            -- 0.38.2: only a real page change, and never with the gray theme
            if mode == "page" and C.images_drawn and self.theme.color
                and require("tascabile/ui/librimela").refresh_mode("ui", true, true) == "flashui" then
                refresh = "flashui"
            end
        end
    elseif mode == "full" then
        self.refresh_count = 0
        refresh = "full"
    end
    if not self.shown then return end
    -- inside LibriMela's bars the widget's dimen is resized to the content area but
    -- painted from the top of the screen: refresh the whole screen, or the bottom
    -- strip (Tascabile's pager) is never redrawn (seen in the emulator on 05/12/2026)
    local region = self.integrated and Geom:new({ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }) or self.dimen
    UIManager:setDirty(self, function() return refresh, region, self.dithered end)
end

--- Ridisegna sullo schermo solo la zona di `widget` (già disposto: C.live), senza
-- ricostruire la schermata. S-11: anche dentro LibriMela (la zona è quella dove il
-- widget si è disegnato, già spostata sotto la barra di LibriMela: provato con la
-- simulazione Colorsoft il 14/12/2026). Mai disegnato: tutto.
function App:refresh_region(widget)
    if self.closed or not self.shown then return end
    local d = widget and widget.dimen
    if not d then return self:refresh() end
    UIManager:setDirty(self, function()
        return "ui", Geom:new({ x = d.x, y = d.y, w = d.w, h = d.h }), self.dithered
    end)
end

--- Ridisegna solo se `screen` è ancora quella visibile (per callback asincroni).
function App:refresh_if_current(screen, mode)
    if not self.closed and self:current() == screen then self:refresh(mode) end
end

--- Raggruppa i ridisegni ravvicinati (es. copertine che arrivano una alla volta)
-- in un solo refresh parziale, per non far lampeggiare lo schermo E-Ink.
-- Every screen that asked is remembered: a pending request for another screen
-- (covers of the Home) used to swallow the Download queue's updates, and the
-- queue stayed on «In coda» after finishing (seen in the emulator on 07/12/2026).
function App:refresh_soon(screen)
    self.refresh_screens = self.refresh_screens or {}
    self.refresh_screens[screen] = true
    if self.refresh_pending then return end
    self.refresh_pending = true
    UIManager:scheduleIn(0.8, function()
        local asked = self.refresh_screens
        self.refresh_pending, self.refresh_screens = false, {}
        local current = self:current()
        if current and asked[current] then self:refresh_if_current(current) end
    end)
end

--- Percorso della copertina; se manca la scarica e ridisegna `screen` dopo.
function App:cover_path(screen, cover_url, referer, source_id)
    -- 0.39.2: a source taken out of Tascabile (MangaDot) is never contacted, not even
    -- for a cover: only the one already in the cache, else the placeholder
    if source_id and self.ctx:gone(source_id) then
        return cover_url and cover_url ~= "" and self.ctx.covers:path(cover_url) or nil
    end
    return self.ctx.covers:request(cover_url, referer, function()
        self:refresh_soon(screen)
    end)
end

-- ---------------------------------------------------------------- gesture --

--- X-6 (0.48.0): cambia pagina col dito o coi tasti, su ogni schermata a pagine: con la
-- sua `on_page`, o con `page`/`pages` (AniList, Tracking: prima il dito tornava indietro).
-- false: la schermata non ha pagine.
function App:turn_page(delta)
    local screen = self:current()
    if not screen then return false end
    if screen.on_page then screen:on_page(delta) return true end
    if (tonumber(screen.pages) or 1) <= 1 then return false end
    local target = math.max(1, math.min(screen.pages, (tonumber(screen.page) or 1) + delta))
    if target ~= screen.page then
        screen.page = target
        self:refresh("page")
    end
    return true
end

function App:onSwipeTascabile(_, ges)
    local screen = self:current()
    if not screen then return false end
    if ges.direction == "west" and self:turn_page(1) then return true end
    if ges.direction == "east" and self:turn_page(-1) then return true end
    if ges.direction == "east" then return self:pop() end
    return false
end

function App:onNextPageTascabile()
    local screen = self:current()
    if screen then self:turn_page(1) end
    return true
end

function App:onPrevPageTascabile()
    local screen = self:current()
    if screen then self:turn_page(-1) end
    return true
end

function App:onBackTascabile()
    if not self:pop() then self:close() end
    return true
end

function App:onClose()
    self:close()
    return true
end

-- ------------------------------------------------------------- operazioni --

--- Esegue un lavoro di rete per `owner` (schermata). `on_done(result, err)`.
function App:task(owner, fn, on_done)
    -- TS-UI-07: a window closed or a screen left meanwhile (a Wi-Fi accepted after
    -- leaving): nothing starts, the result would only be thrown away
    if self.closed or (type(owner) == "table" and owner.left) then
        return { done = true, cancelled = true, cancel = function() end }
    end
    local list = self.tasks[owner] or {}
    self.tasks[owner] = list
    local handle
    handle = Async.run(fn, function(result, err)
        for i, h in ipairs(list) do
            if h == handle then table.remove(list, i) break end
        end
        if self.closed then return end
        on_done(result, err)
    end)
    if not handle.done then list[#list + 1] = handle end
    return handle
end

function App:cancel_tasks(owner)
    for _, h in ipairs(self.tasks[owner] or {}) do h:cancel() end
    self.tasks[owner] = nil
end

--- Esegue `fn` quando la rete è disponibile (KOReader chiede di attivare il Wi-Fi).
-- Con `on_offline` la rete si verifica prima (`isOnline`, la stessa prova di
-- `runWhenOnline`): senza connessione `on_offline(err)` viene chiamata subito, così
-- la schermata mostra lo stato offline con «Riprova» invece di restare in
-- caricamento, sia con il Wi-Fi spento sia con il Wi-Fi connesso ma senza
-- Internet (lì KOReader non richiama mai `fn`). `fn` resta comunque in attesa
-- della connessione che KOReader propone.
-- `opts.quiet` (N-14): an update nobody asked for (a series page refreshing its
-- chapters on opening) does not ask to turn the Wi-Fi on; offline it just stops.
function App:online(fn, on_offline, opts)
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if not (ok and NetworkMgr and NetworkMgr.runWhenOnline) then return fn() end
    if on_offline then
        local probe = NetworkMgr.isOnline or NetworkMgr.isConnected
        if type(probe) == "function" then
            local ok_p, online = pcall(probe, NetworkMgr)
            if ok_p and online then return fn() end
            if ok_p then
                on_offline(require("tascabile/network/http").error("offline"))
                if opts and opts.quiet then return end
            end
        end
    end
    NetworkMgr:runWhenOnline(fn)
end

--- Salva `store` (la Libreria se manca) e, se non riesce, lo dice e lo scrive nel log
-- (TS-UI-05): ogni salvataggio dell'interfaccia passa di qui.
function App:save_data(store)
    local ok, err = (store or self.ctx.library):save()
    if not ok then
        logger.warn("Tascabile: salvataggio non riuscito:", err)
        self:notice("Salvataggio non riuscito: " .. tostring(err or "errore"), 4)
    end
    return ok, err
end

--- Salva Libreria, impostazioni, coda e AniList; un avviso del salvataggio si mostra.
function App:save_ctx()
    local ok, message = self.ctx:save()
    if not ok then
        logger.warn("Tascabile: salvataggio non riuscito:", message)
        self:notice("Salvataggio non riuscito: " .. tostring(message or "errore"), 4)
    elseif message then
        self:notice(message)
    end
    return ok, message
end

function App:notice(text, seconds)
    Sheet.message(text, seconds or 2, { app = self })
end

--- Avviso con «OK»; `title` facoltativo (in grigio sopra il testo nello stile Mela).
function App:alert(text, title)
    Sheet.message(text, nil, { app = self, title = title })
end

--- Conferma con «Annulla» e il verbo dell'azione; opts: { title }.
function App:confirm(text, ok_text, on_ok, opts)
    opts = opts or {}
    opts.app = self
    Sheet.confirm(text, ok_text, on_ok, opts)
end

--- Menu di scelte: `items` = { { text, callback, enabled } … } uno per riga. Foglio
-- d'azioni di LibriMela, foglio Mela o ButtonDialog di KOReader (ui/sheet.lua).
--- Menu. `opts.split`: menu di azioni (vedi Sheet.split); senza, elenco di scelte.
function App:menu(title, items, opts)
    return Sheet.menu(title, items, { app = self, split = opts and opts.split })
end

--- Richiesta di testo (ricerca, nome raccolta).
function App:prompt(title, value, hint, ok_text, on_ok)
    Sheet.input(title, ok_text, on_ok, { value = value, hint = hint })
end

-- T-06: what the user must know about the data files, once per session
local STORE_PROBLEMS = {
    recovered = "%s era danneggiato ed è stato ripreso dalla copia di backup: le modifiche più recenti potrebbero mancare.",
    reset = "%s era illeggibile e senza backup: si riparte da vuoto. Il file guasto è conservato accanto (.corrupt).",
    read_only = "%s viene da una versione più recente di Tascabile: è aperto in sola lettura e le modifiche non verranno salvate. Aggiorna Tascabile.",
}

function App:_store_problems()
    local ctx = self.ctx
    local lines = {}
    for _, it in ipairs({ { ctx and ctx.library, "Il file della Libreria" }, { ctx and ctx.settings, "Il file delle impostazioni" },
        { ctx and ctx.queue, "Il file della coda dei download" }, { ctx and ctx.tracker, "Il file della coda di AniList" } }) do
        local store = it[1] and it[1].store
        local kind = store and type(store.problem) == "function" and store:problem()
        if kind and STORE_PROBLEMS[kind] and not store.problem_shown then
            store.problem_shown = true
            lines[#lines + 1] = STORE_PROBLEMS[kind]:format(it[2])
        end
    end
    -- the chapter files, found damaged as they are opened (revisione della 0.34.0)
    local lib = ctx and ctx.library
    if lib and type(lib.chapter_problems) == "function" then
        lib.chapter_problems_shown = lib.chapter_problems_shown or {}
        for key, kind in pairs(lib:chapter_problems()) do
            if STORE_PROBLEMS[kind] and not lib.chapter_problems_shown[key] then
                lib.chapter_problems_shown[key] = true
                local entry = lib:get(key)
                lines[#lines + 1] = STORE_PROBLEMS[kind]:format("Il file dei capitoli di «"
                    .. tostring(entry and entry.title or key) .. "»")
            end
        end
    end
    -- T-08: a restore interrupted halfway, undone at start
    if lib and lib.interrupted_restore and lib.interrupted_restore ~= "completed" and not lib.interrupted_restore_shown then
        lib.interrupted_restore_shown = true
        lines[#lines + 1] = lib.interrupted_restore == "rolled_back"
            and "Un ripristino era rimasto a metà ed è stato annullato: la Libreria è com'era prima del ripristino. Puoi ripeterlo da " .. self:settings_path("Backup e dati") .. "."
            or ("Un ripristino era rimasto a metà e non è stato possibile annullarlo del tutto: "
                .. tostring(lib.interrupted_restore_error) .. ". Tascabile non riprova da solo, per non"
                .. " toccare quello che salvi da ora in poi. Controlla la Libreria; se serve, ripristina"
                .. " un backup da " .. self:settings_path("Backup e dati") .. ".")
    end
    if #lines > 0 then
        UIManager:nextTick(function() self:alert(table.concat(lines, "\n\n"), "Dati di Tascabile") end)
    end
end

function App:show()
    self.shown = true
    Sheet.window = self
    self.build_on_show = nil
    if not self.integrated then self:_attach_librimela() end
    if not self.built then self:rebuild() end -- without LibriMela
    UIManager:show(self, "full")
    self:_store_problems()
end

--- Stato della navigazione da ritrovare dopo la lettura (N-03): le pile di
-- schermate così come sono (serie, pagina, filtro, selezione, provenienza).
-- La finestra si chiude per il lettore; le schermate sopravvivono e
-- App:restore le riattacca alla finestra nuova.
function App:snapshot()
    return { tab = self.tab, stacks = self.stacks, entry = self.entry }
end

--- Riprende uno stato salvato da App:snapshot invece di partire dalla radice.
-- Ogni schermata torna a questa finestra; `on_restore` (facoltativo) riattiva
-- listener e lavori annullati alla chiusura, senza ricaricare ciò che c'è già.
function App:restore(saved)
    if not (saved and saved.stacks and saved.stacks[saved.tab]) then return false end
    for _, stack in pairs(self.stacks) do
        for i = #stack, 1, -1 do self:_leave(stack[i]) end
    end
    self.tab, self.entry, self.stacks = saved.tab, saved.entry, saved.stacks
    for _, stack in pairs(self.stacks) do
        for _, screen in ipairs(stack) do
            screen.app = self
            screen.left = nil
            if screen.on_restore then
                screen:on_restore()
            elseif screen.loading then
                -- its network work was cancelled when the window closed
                screen.loading = false
            end
        end
    end
    local screen = self:current()
    if screen and screen.on_show then screen:on_show() end
    self:rebuild()
    return true
end

--- Chiude ogni schermata una volta sola (dalla cima di ogni pila): toglie i listener,
-- annulla i lavori di rete e le copertine in attesa e libera i riferimenti. I download
-- in coda continuano (la coda appartiene al plugin, non alla finestra).
-- Restituisce false se era già stato fatto.
function App:_teardown()
    if self.closed then return false end
    self.closed = true
    self.closing = true
    if Sheet.window == self then Sheet.window = nil end
    for _, stack in pairs(self.stacks) do
        for i = #stack, 1, -1 do self:_leave(stack[i]) end
    end
    self.stacks = {}
    for owner in pairs(self.tasks) do self:cancel_tasks(owner) end
    self.ctx.covers:clear_pending()
    -- the cached covers belong to no widget: free them with the window (TS-UI-10)
    if self.cover_cache then C.covers_free(self.cover_cache) end
    return true
end

--- Chiusa da altri (LibriMela che cambia scheda, KOReader che esce…): stessa pulizia
-- e un solo salvataggio. Se l'ha chiusa App:close, qui non fa nulla.
function App:onCloseWidget()
    if not self:_teardown() then return end
    if self.on_close then self.on_close() end
    -- after the screen that comes next is drawn (Context:save_later)
    self.ctx:save_later(1, function(saved, err)
        if err then logger.warn("Tascabile:", saved and err or ("Salvataggio non riuscito: " .. tostring(err))) end
    end)
end

function App:close(for_reader)
    if not self:_teardown() then return end
    UIManager:close(self, "full")
    if self.on_close then self.on_close() end
    -- for the reader: ReaderReady brings it forward, 5 s if the chapter does not open
    self.ctx:save_later(for_reader and 5 or 1, function(saved, err)
        if not err then return end
        local message = saved and err or ("Salvataggio non riuscito: " .. tostring(err))
        if for_reader then
            logger.warn("Tascabile:", message)
        elseif saved then
            self:notice(message, 4)
        else
            self:alert(message)
        end
    end)
end

return App
