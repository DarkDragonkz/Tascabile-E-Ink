-- Test SIMULATO dell'interfaccia: widget KOReader sostituiti da stub
-- (tests/stubs/koreader.lua), rete finta sulle fixture, sottoprocessi
-- eseguiti in modo sincrono. Verifica costruzione delle schermate,
-- navigazione, flusso di lettura e integrazione con il lettore; NON verifica
-- l'aspetto reale sullo schermo E-Ink (serve il Kindle).
local T = require("t")
local data_dir = T.tmpdir("ui")
local S = require("stubs/koreader").install(data_dir)

local MangaWorld = require("tascabile/sources/mangaworld")
local reader_html = T.fixture("mangaworld/reader-berserk-list-2026-11.html")
local image_urls = {}
for _, u in ipairs(MangaWorld.parse_pages(reader_html)) do image_urls[u] = true end

local requests = {}
local function route(u)
    requests[#requests + 1] = u
    if u:find("^https://www%.mangaworld%.me/archive%?keyword=berserk") then return { fixture = "mangaworld/search-berserk-2026-11.html" } end
    if u:find("^https://www%.mangaworld%.me/archive") then return { fixture = "mangaworld/archive-most-read-2026-11.html" } end
    if u:find("^https://www%.mangaworld%.me/manga/2278/berserk/read/") then return { body = reader_html } end
    if u == "https://www.mangaworld.me/manga/2278/berserk" then return { fixture = "mangaworld/detail-berserk-2026-11.html" } end
    if u == "https://www.mangaworld.me/" then return { fixture = "mangaworld/home-2026-11.html" } end
    if image_urls[u] or u:find("^https://cdn%.mangaworld%.me/") or u:find("compsci88") or u:find("cdn%.readcomicsonline") then
        return { body = T.JPEG }
    end
    if u:find("^https://weebcentral%.com/search/data") then return { fixture = "weebcentral/search-berserk-2026-11.html" } end
    if u:find("^https://atsu%.moe/collections/manga/documents/search%?") then return { fixture = "atsu/search-sintetico.json" } end
    if u == "https://atsu.moe/api/manga/page?id=aB3dE" then return { fixture = "atsu/series-sintetico.json" } end
    if u == "https://atsu.moe/api/manga/allChapters?mangaId=aB3dE" then return { fixture = "atsu/chapters-sintetico.json" } end
    if u:find("readcomicsonline%.ru") then
        return { status = 403, headers = { ["cf-mitigated"] = "challenge" }, body = "<title>Just a moment...</title>" }
    end
    return nil
end
local transport = T.fake_transport(setmetatable({}, { __index = function(_, u) return route(u) end }))

local Context = require("tascabile/core/context")
local function new_context(root)
    local now = 100
    return Context.new({
        data_dir = root .. "/tascabile", download_dir = root .. "/Tascabile", transport = transport,
        clock = function() return now end, sleep = function(seconds) now = now + seconds end,
    })
end
local ctx = new_context(data_dir)
-- T-8 has its own tests (test_early): here the chapters in the queue are counted
ctx.settings:set("prepare_next", false)
local C = require("tascabile/ui/components")
C.ICON_DIR = T.root .. "/tascabile.koplugin/icons"
local App = require("tascabile/ui/app")

local app = App:new({ ctx = ctx })
app:show()

local function screen_text() return S.render(app) end

T.test("UI: senza LibriMela si apre su Esplora, con Novità, la riga per LibriMela e la barra Esplora · Altro (0.40.0)", function()
    T.eq(app.tab, "explore")
    local txt = screen_text()
    for _, needle in ipairs({ "Esplora", "Cerca in tutte le fonti", "Novità", "Per Libreria e Cronologia attiva LibriMela",
        "MangaWorld", "Altro" }) do
        T.contains(txt, needle)
    end
    for _, gone in ipairs({ "Home", "Libreria di Tascabile", "Continua a leggere", "Cronologia ›" }) do
        T.ok(not txt:find(gone, 1, true), "niente «" .. gone .. "»")
    end
    T.eq(#C.NAV_ITEMS, 2)
    -- an older call asking for a section that is gone opens Esplora
    T.eq(App:new({ ctx = ctx, tab = "home" }).tab, "explore")
    T.eq(App:new({ ctx = ctx, tab = "library" }).tab, "explore")
    -- every icon referenced by the screen exists in the plugin
    for _, file in ipairs(S.images) do
        if file and file:find("/icons/", 1, true) then T.ok(io.open(file, "rb"), "icona mancante " .. file) end
    end
end)

local function assert_fits(label)
    local size = app[1]:getSize()
    T.eq(size.h, S.SCREEN_H, label)
    local content = app[1][1][2] -- top bar, content, nav
    local inner = content[1]:getSize()
    T.ok(inner.h <= content:getSize().h + 2, label .. ": contenuto " .. inner.h .. " > " .. content:getSize().h)
end

T.test("UI: le schermate principali entrano nello schermo del Colorsoft", function()
    for _, tab in ipairs({ "explore", "more" }) do
        app:switch(tab)
        assert_fits(tab)
    end
    app:switch("explore")
end)

T.test("UI: Esplora mostra le fonti come schede e l'avviso Cloudflare (0.44.0)", function()
    app:switch("explore")
    local txt = screen_text()
    T.contains(txt, "MangaWorld")
    T.contains(txt, "WeebCentral")
    T.contains(txt, "Read Comics Online")
    T.contains(txt, "Accesso limitato")
    T.contains(txt, C.upper("Cataloghi di MangaWorld"), "la prima fonte è scelta")
    -- a card not chosen: chosen, with its catalogues below
    S.tap(app, "Read Comics Online")
    T.eq(#app:stack(), 1, "la scheda si sceglie, non si apre")
    T.contains(screen_text(), C.upper("Cataloghi di Read Comics Online"))
    T.eq(ctx.settings:get("explore_source"), "readcomicsonline", "la scelta resta")
    -- the chosen card again: the source's page
    S.tap(app, "Read Comics Online")
    T.contains(screen_text(), "Cloudflare")
    assert_fits("fonte RCO")
    app:pop()
    S.tap(app, "MangaWorld")
    T.eq(#app:stack(), 1)
end)

T.test("UI: catalogo MangaWorld paginato con copertine", function()
    S.tap(app, "MangaWorld")
    T.contains(screen_text(), "Più letti")
    S.tap(app, "Più letti")
    local screen = app:current()
    T.eq(screen.title, "Più letti")
    T.eq(#screen.items, 20)
    local txt = screen_text()
    T.contains(txt, screen.items[1].title)
    T.contains(txt, "Pagina 1 di ")
    S.flush()
    T.ok(ctx.covers:path(screen.items[1].cover_url), "copertina in cache dopo il download")
    assert_fits("catalogo")
    app:pop()
    app:pop()
end)

T.test("UI: ricerca globale raggruppata per fonte, errore esplicito per RCO", function()
    S.next_input = "berserk"
    require("tascabile/ui/screens/explore").global_search(app)
    local dialog = S.last("input")
    T.ok(dialog, "finestra di ricerca")
    dialog.buttons[1][2].callback()
    local screen = app:current()
    T.eq(screen.query, "berserk")
    local txt = screen_text()
    -- Mela: sources as group captions (in capitals), results in rounded groups
    T.ok(txt:lower():find("mangaworld", 1, true), "fonte MangaWorld")
    T.contains(txt, "Berserk")
    T.ok(txt:lower():find("weebcentral", 1, true), "fonte WeebCentral")
    T.ok(txt:lower():find("atsumaru", 1, true), "fonte Atsumaru")
    T.contains(txt, "verifica anti-bot")
    T.contains(txt, "Verifica anti-bot richiesta", "errore come riga del gruppo, con titolo per tipo")
    T.contains(txt, "Riprova", "con «Riprova»")
    assert_fits("ricerca")
    -- five sources: the compact form puts «Tutti» in the captions, still tappable
    T.contains(txt, "Mostra tutti ›")
    S.tap(app, "Mostra tutti ›")
    T.ok(app:current() ~= screen and app:current().query == "berserk", "«Tutti» apre la ricerca completa nella fonte")
    app:pop()
end)

T.test("S-06: una nuova ricerca sostituisce la precedente; nella pagina della fonte resta solo la lente", function()
    local Catalog = require("tascabile/ui/screens/catalog")
    local SourceScreen = require("tascabile/ui/screens/source")
    local source = ctx:source("mangaworld")
    local function ask(text, open)
        S.next_input = text
        open()
        S.last("input").buttons[1][2].callback()
        S.flush()
    end
    -- over a page that is not a search (the earlier test left its results on top, and the
    -- next ones use them)
    local below = app:current()
    app:push(SourceScreen.new(app, source))
    local base = #app:stack()
    ask("berserk", function() require("tascabile/ui/screens/explore").global_search(app) end)
    local first = app:current()
    T.eq(#app:stack(), base + 1)
    -- from the results, the magnifier: the new search takes the place of the old one
    ask("vagabond", function() first:top_bar().actions[1].callback() end)
    T.eq(#app:stack(), base + 1, "non si impila")
    T.eq(app:current().query, "vagabond")
    T.ok(first.left, "la ricerca di prima è lasciata (niente lavoro in ritardo)")
    -- one source's results: the same
    app:push(Catalog.new(app, { source = source, query = "berserk" }))
    local n = #app:stack()
    ask("monster", function() app:current():search_here() end)
    T.eq(#app:stack(), n, "ricerca in una fonte: sostituita")
    T.eq(app:current().query, "monster")
    app:pop()
    -- a search started from a catalogue (not a search) still opens over it
    app:push(Catalog.new(app, { source = source, listing = source.listings[1] }))
    n = #app:stack()
    ask("monster", function() app:current():search_here() end)
    T.eq(#app:stack(), n + 1, "dal catalogo si apre sopra")
    app:pop()
    app:pop()
    -- opened from LibriMela's Cerca: the new search stays the page that closes Tascabile
    app.entry = { tab = app.tab, screen = app:current() }
    ask("akira", function() app:current():top_bar().actions[1].callback() end)
    T.eq(app.entry.screen, app:current(), "«indietro» chiude ancora Tascabile")
    app.entry = nil
    app:pop()
    T.eq(#app:stack(), base)
    -- the source page: only the magnifier, no «Cerca in …» row
    T.ok(not screen_text():find("Cerca in", 1, true), "niente riga «Cerca in …»")
    T.eq(app:current():top_bar().actions[1].icon, "search", "la lente resta")
    app:pop()
    T.eq(app:current(), below, "pila com'era")
end)

T.test("UI: offline — catalogo, ricerca e serie mostrano «Sei offline» con Riprova, poi caricano", function()
    local NetworkMgr = require("ui/network/manager")
    local orig_run, orig_conn = NetworkMgr.runWhenOnline, NetworkMgr.isConnected
    local pending
    NetworkMgr.isConnected = function() return false end
    NetworkMgr.runWhenOnline = function(_, cb) pending = cb end
    local ok, err = pcall(function()
        -- catalog: offline state instead of an endless «Caricamento…»
        local Catalog = require("tascabile/ui/screens/catalog")
        local source = ctx:source("mangaworld")
        app:push(Catalog.new(app, { source = source, listing = source.listings[1] }))
        local txt = screen_text()
        T.contains(txt, "Sei offline", "catalogo offline")
        T.contains(txt, "Riprova")
        T.contains(txt, "Capitoli scaricati", "rimando ai capitoli scaricati (0.40.0: la pagina Download)")
        T.ok(not txt:find("Caricamento", 1, true), "niente caricamento infinito")
        assert_fits("catalogo offline")
        -- the Wi-Fi comes up: the queued request runs and the grid appears
        NetworkMgr.isConnected = orig_conn
        pending()
        S.flush()
        T.ok(#app:current().items > 0, "catalogo caricato dopo la connessione")
        app:pop()
        -- search: one offline page, not one error row per source (over a source page:
        -- over the earlier results it would take their place, S-06)
        app:push(require("tascabile/ui/screens/source").new(app, source))
        NetworkMgr.isConnected = function() return false end
        S.next_input = "berserk"
        require("tascabile/ui/screens/explore").global_search(app)
        S.last("input").buttons[1][2].callback()
        txt = screen_text()
        T.contains(txt, "Sei offline", "ricerca offline")
        local _, rows = txt:gsub("Sei offline", "")
        T.eq(rows, 1, "un solo stato offline per tutte le fonti")
        app:pop()
        app:pop()
        -- series not yet in the library: reason and retry instead of «Nessun capitolo»
        app:open_series({ source = "mangaworld", id = "9999/offline", key = "mangaworld:9999/offline", title = "Serie offline", kind = "manga" })
        txt = screen_text()
        T.contains(txt, "Sei offline", "scheda offline")
        T.contains(txt, "Riprova")
        assert_fits("scheda offline")
        app:pop()
    end)
    NetworkMgr.runWhenOnline, NetworkMgr.isConnected = orig_run, orig_conn
    if not ok then error(err, 0) end
end)

T.test("UI: una schermata che va in errore mostra un messaggio chiaro, non l'errore Lua", function()
    app:push({ title = "Prova", build = function() error("boom interno") end })
    local txt = screen_text()
    T.contains(txt, "Errore interno")
    T.contains(txt, "Riprova")
    T.ok(not txt:find("boom interno", 1, true), "il dettaglio tecnico va nel registro")
    app:pop()
end)

T.test("UI: il widget di Tascabile non usa campi riservati di UIManager (toast, modal)", function()
    -- a `toast` method made KOReader treat Tascabile as a toast: dialogs opened under it
    for _, field in ipairs({ "toast", "modal", "invisible" }) do
        T.eq(app[field], nil, "campo riservato: " .. field)
    end
end)

--- T-2 (0.48.0): le righe dei capitoli sulla pagina (`chapter_row` = id del capitolo).
local function chapter_rows(w, out)
    out = out or {}
    if type(w) ~= "table" then return out end
    if w.chapter_row then out[#out + 1] = w end
    for _, child in ipairs(w) do chapter_rows(child, out) end
    return out
end

--- La riga del capitolo `number` della lista mostrata, oppure nil.
local function row_of(widget, screen, number)
    local ids = {}
    for _, ch in ipairs(screen:chapters()) do if ch.number == number then ids[ch.id] = true end end
    for _, t in ipairs(chapter_rows(widget)) do if ids[t.chapter_row] then return t end end
end

T.test("UI: scheda serie con 403 capitoli, stati e paginazione", function()
    local search = app:current()
    app:open_series(search.groups[1].result.items[1])
    local screen = app:current()
    T.eq(screen.key, "mangaworld:2278/berserk")
    local txt = screen_text()
    T.contains(txt, "Berserk")
    -- T-3: the three big numbers beside the cover; T-2: the words over the list
    T.contains(txt, "403")
    T.contains(txt, "0%")
    T.contains(txt, "CAPITOLI")
    T.contains(txt, "Vai al n. …")
    T.contains(txt, "Inizia · Cap. 00.01")
    local tiles = chapter_rows(app)
    T.ok(#tiles >= 3, "righe nella pagina d'apertura: " .. #tiles)
    T.eq(tiles[1].chapter_row, screen:chapters()[1].id, "ordine dal più recente: la prima riga è il più recente")
    assert_fits("scheda serie")
    T.ok(screen.first_rows >= 3, "capitoli nella prima pagina: " .. tostring(screen.first_rows))
    -- the rows fill the page (from 46 to 58 high, no empty row left)
    local Series = require("tascabile/ui/screens/series")
    local min_h, max_h = C.px(Series.ROW_MIN_H), C.px(Series.ROW_MAX_H)
    T.ok(min_h - 1 >= C.px(44), "una riga è un'area di tocco")
    for _, room in ipairs({ 40, 120, 230, 238, 500, 999, 1400 }) do
        local rows, rh = screen:fit_rows(room)
        T.ok(rh >= min_h and rh <= max_h, room .. ": righe alte " .. rh)
        T.ok(rows == 1 or rows * rh <= room, room .. ": " .. rows .. " righe entrano")
        T.ok(rh == max_h or rows == 1 or room - rows * rh < min_h, room .. ": nessuna riga vuota")
    end
    T.ok(screen.rest_rows >= 8, "capitoli nelle altre pagine: " .. tostring(screen.rest_rows))
    T.ok(screen.rest_rows > screen.first_rows, "senza la parte alta entrano più righe")
    screen:on_page(1)
    -- from page 2: the series title on top, «Capitoli» and the count (mockup)
    T.ok(not screen_text():find("disponibili", 1, true), "S-17: il conteggio è già nell'intestazione")
    T.contains(screen_text(), "Berserk")
    assert_fits("scheda serie pagina 2")
    screen:on_page(-1)
end)

local cbz_path
T.test("UI: vai al capitolo (numero esatto, più vicino, testo) e alla pagina", function()
    local Series = require("tascabile/ui/screens/series")
    local screen = app:current()
    T.eq(screen.key, "mangaworld:2278/berserk")
    local list = screen:chapters()
    local i, exact = Series.find_chapter(list, "380")
    T.eq(list[i].number, 380)
    T.eq(exact, true)
    local j, exact2 = Series.find_chapter(list, "9999")
    T.ok(j, "capitolo più vicino")
    T.eq(exact2, false)
    T.eq(Series.find_chapter(list, ""), nil)
    -- through the dialog: search icon, type the number, Go
    S.tap(app, "Vai al n. …")
    local dialog = S.last("input")
    T.ok(dialog, "finestra Vai al capitolo")
    T.contains(dialog.input_hint, "Numero")
    -- N-15: the range and how many chapters there are, so a gap is not a surprise
    T.contains(dialog.input_hint, "capitoli")
    S.next_input = "100"
    dialog.buttons[1][2].callback()
    local idx = Series.find_chapter(list, "100")
    T.eq(screen.page, screen:page_of(idx))
    T.ok(screen.page > 1)
    local txt = screen_text()
    T.contains(txt, "▶")
    T.ok(row_of(app, screen, 100), "la riga del capitolo 100")
    assert_fits("scheda serie dopo Vai al capitolo")
    -- pager: tap on "N / M" asks the page
    S.tap(app, "Capitoli ")
    local pd = S.last("input")
    S.next_input = "1"
    pd.buttons[1][2].callback()
    T.eq(screen.page, 1)
    -- download menu after "Vai al capitolo": from the chapter found
    S.tap(app, "Scarica… ›") -- over the list, while nothing is downloaded or queued
    local menu = S.last("buttons")
    T.contains(menu.buttons[1][1].text, "5 da Capitolo 100")
    screen.highlight = nil
    S.shown = {}
end)

T.test("UI: N-01/N-02 — paginazione stabile e tocco sul capitolo giusto dopo «Vai a…»", function()
    local Series = require("tascabile/ui/screens/series")
    local screen = app:current()
    T.eq(screen.key, "mangaworld:2278/berserk")
    local function content_h() return app[1][1][2]:getSize().h end
    local function layout()
        return table.concat({ screen.page, screen:page_count(), screen.first_rows, screen.rest_rows }, "/")
    end
    -- the same space for the list on page 1 (no title in the bar) and on the others
    screen:reset_home()
    app:refresh()
    local h1 = content_h()
    screen:on_page(1)
    T.eq(content_h(), h1, "altezza del contenuto uguale su pagina 1 e 2")
    -- every chapter on exactly one page, in order, for both orders and a filter
    local function check_cover(label)
        app:refresh()
        local list = screen:chapters()
        local next_i = 1
        for p = 1, screen:page_count() do
            local s, e = screen:page_range(p, #list)
            T.eq(s, next_i, label .. ": pagina " .. p .. " inizia dove finisce la precedente")
            T.ok(e >= s, label .. ": pagina " .. p .. " non vuota")
            for i = s, e do T.eq(screen:page_of(i), p, label .. ": page_of(" .. i .. ")") end
            next_i = e + 1
        end
        T.eq(next_i, #list + 1, label .. ": nessun capitolo saltato o ripetuto")
    end
    check_cover("recenti")
    screen:toggle_order()
    check_cover("dal primo")
    screen:toggle_order()
    -- from page 1, «Vai a… 182»: the page drawn is the page kept by later redraws
    screen:reset_home()
    app:refresh()
    S.tap(app, "Vai al n. …")
    S.next_input = "182"
    S.last("input").buttons[1][2].callback()
    local first = layout()
    local list = screen:chapters()
    local idx = Series.find_chapter(list, "182")
    T.eq(screen.page, screen:page_of(idx), "pagina del capitolo cercato")
    T.ok(row_of(app, screen, 182), "la riga del capitolo 182")
    T.contains(screen_text(), "Berserk", "titolo della serie nella barra della pagina raggiunta")
    -- a queue or cover update redraws the screen: nothing may move under the finger
    app:refresh()
    T.eq(layout(), first, "stesso stato dopo un nuovo disegno")
    app:refresh_soon(screen)
    S.flush()
    T.eq(layout(), first, "stesso stato dopo refresh_soon")
    -- the row tapped opens the chapter it shows (by id, not by position)
    local opened
    local orig = screen.read
    screen.read = function(_, ch) opened = ch end
    row_of(app, screen, 182):onTapTascabile()
    screen.read = orig
    T.ok(opened, "riga toccata")
    T.eq(opened.id, list[idx].id, "aperto il capitolo mostrato")
    T.eq(opened.number, 182)
    -- the same after changing filter, order and page
    screen:set_filter("unread")
    screen:go_to(list[idx].id)
    T.eq(screen.filter, "unread")
    app:refresh()
    T.ok(row_of(app, screen, 182), "182 nel filtro «Non letti»")
    screen:set_filter("all")
    screen:toggle_order()
    screen:go_to(list[idx].id)
    T.ok(row_of(app, screen, 182), "182 dal primo")
    local before = layout()
    app:refresh()
    T.eq(layout(), before, "stabile anche dal primo")
    screen:toggle_order()
    screen.highlight = nil
    screen:reset_home()
    app:refresh()
end)

T.test("UI: N-03 — dopo la lettura la scheda torna alla stessa pagina, filtro e provenienza", function()
    local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
    Plugin._shared.ctx = ctx
    local Bridge = require("tascabile/reader/bridge")
    local screen = app:current()
    local below = app:stack()[#app:stack() - 1]
    T.eq(screen.key, "mangaworld:2278/berserk")
    T.ok(below, "la scheda è sopra la schermata da cui è stata aperta")
    -- page 7, «Non letti», a chapter marked by «Vai a…»
    screen:set_filter("unread")
    screen:on_page(6)
    local page, anchor = screen.page, screen.anchor_id
    local list = screen:chapters()
    screen.highlight = list[60].id
    -- reading: the window closes for the reader and keeps its screens
    local orig_open = Bridge.open_file
    local saved
    Bridge.state.saved_ui = nil
    saved = app:snapshot()
    app:close(true)
    Bridge.state.saved_ui = saved
    -- back from the reader: the plugin reopens Tascabile with the saved screens
    local plugin = Plugin:new({ ui = { menu = { registerToMainMenu = function() end } } })
    plugin:open(screen.key, nil, { restore = saved })
    Bridge.open_file = orig_open
    local app2 = Plugin._shared.app
    T.ok(app2 and app2 ~= app, "finestra nuova")
    local back = app2:current()
    T.eq(back, screen, "la stessa scheda")
    T.eq(back.app, app2, "riattaccata alla finestra nuova")
    -- a build at another size first (inside LibriMela its bars arrive at show time)
    back:build(S.SCREEN_W, S.SCREEN_H - 300)
    app2:refresh()
    T.eq(back.page, page, "stessa pagina")
    T.eq(back.anchor_id, anchor, "stesso primo capitolo")
    T.eq(back.filter, "unread", "stesso filtro")
    T.eq(back.highlight, list[60].id, "stesso capitolo evidenziato")
    T.ok(back.queue_listener, "di nuovo in ascolto della coda")
    T.ok(not back.left, "schermata attiva")
    -- «indietro» goes where the series was opened from, not to a section root
    app2:pop()
    T.eq(app2:current(), below, "indietro: la schermata di provenienza")
    app2:push(back)
    -- the next tests use the series page on page 1 with every chapter
    back:set_filter("all")
    back.page, back.anchor_id, back.highlight = 1, nil, nil
    app = app2
    app:refresh()
    T.contains(screen_text(), "Inizia · Cap. 00.01")
end)

T.test("T-1: la scheda aperta dalla copertina nella Home dice «‹ Home» già al primo disegno", function()
    local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
    Plugin._shared.ctx = ctx
    local App = require("tascabile/ui/app")
    local orig_show, seen = App.show, nil
    App.show = function(self) seen = { entry = self:is_entry_screen(), screen = self:current().key } end
    local plugin = Plugin:new({ ui = { menu = { registerToMainMenu = function() end } } })
    local ok, err = pcall(plugin.open, plugin, "mangaworld:2278/berserk", nil, { origin = "library", host_origin = "home" })
    App.show = orig_show
    T.ok(ok, tostring(err))
    T.ok(seen, "la finestra si mostra")
    T.eq(seen.screen, "mangaworld:2278/berserk")
    T.eq(seen.entry, true, "la provenienza è già nota prima del disegno")
end)

T.test("UI: lettura online → CBZ temporaneo → lettore KOReader (manga RTL)", function()
    local screen = app:current()
    S.tap(app, "Inizia · Cap. 00.01")
    S.flush()
    local entry = ctx.library:get("mangaworld:2278/berserk")
    T.ok(entry.last_read_at, "lettura registrata")
    T.eq(#S.opened, 1, "showReader chiamato")
    T.ok(require("tascabile/reader/bridge").state.saved_ui, "schermate conservate per il ritorno (N-03)")
    cbz_path = S.opened[1]
    T.ok(cbz_path:find("/cache/online/", 1, true), cbz_path)
    T.ok(require("tascabile/downloads/zip").verify(cbz_path))
    T.eq(S.docsettings[cbz_path].inverse_reading_order, true, "manga da destra a sinistra")
    T.eq(S.docsettings[cbz_path].kopt_page_scroll, 0, "una pagina per schermata, non scorrimento continuo")
    T.eq(S.docsettings[cbz_path].zoom_mode, "page", "tavola intera, non adattata alla larghezza")
    T.ok(app.closed, "Tascabile si chiude per lasciare spazio al lettore")
    local _ = screen
end)

T.test("Uscita da KOReader o sospensione: la mappa della cache online imparata si salva", function()
    -- KOReader drops pending timers when it exits: FlushSettings and Suspend save the map
    local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
    local test_ctx = new_context(T.tmpdir("flush-names"))
    Plugin._shared.ctx = test_ctx
    local OnlineNames = require("tascabile/storage/online_names")
    local file = test_ctx.data_dir .. "/online_names.lua"
    local plugin = Plugin:new({ ui = { menu = { registerToMainMenu = function() end } } })
    for i, event in ipairs({ "onFlushSettings", "onSuspend" }) do
        local name = string.format("%016x.cbz", i)
        T.ok(test_ctx:online_names():learn(name, "mangaworld:1/a", "c" .. i, i, "Capitolo " .. i))
        T.eq(OnlineNames.open(file):find(name), nil, "ancora solo in memoria")
        plugin[event](plugin)
        T.eq(select(3, OnlineNames.open(file):find(name)), "Capitolo " .. i, event .. " salva la mappa")
    end
    -- nothing pending: the file is not written again
    local fs = require("tascabile/util/fs")
    local function content() local fh = assert(io.open(file, "rb")) local t = fh:read("*a") fh:close() return t end
    local before = content()
    local names = test_ctx:online_names()
    local real_save = names.save
    local writes = 0
    names.save = function(self) writes = writes + 1 return real_save(self) end
    plugin:onSuspend()
    plugin:onFlushSettings()
    T.eq(writes, 0, "senza modifiche non scrive")
    T.eq(content(), before)
    T.ok(fs.exists(file))
    -- an error while saving stays inside Tascabile (logged), never reaches KOReader
    names.save_if_dirty = function() error("disco pieno") end
    T.ok(pcall(plugin.onSuspend, plugin), "un errore nel salvataggio non esce")
    T.ok(pcall(plugin.onFlushSettings, plugin))
    names.save, names.save_if_dirty = nil, nil
    -- no context yet: nothing written, no error
    Plugin._shared.ctx = nil
    T.ok(pcall(plugin.onFlushSettings, plugin))
    T.eq(Plugin._shared.ctx, nil, "non crea il contesto solo per salvare")
    S.flush()
end)

T.test("Lettore: progressi salvati alla chiusura e ritorno a Tascabile", function()
    local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
    Plugin._shared.ctx = ctx
    local page_count = 24
    local reader_ui = {
        menu = { registerToMainMenu = function() end },
        document = { file = cbz_path, getPageCount = function() return page_count end },
        getCurrentPage = function() return 1 end,
        handleEvent = function() end,
    }
    local plugin = Plugin:new({ ui = reader_ui })
    plugin:onReaderReady()
    plugin:onPageUpdate(10)
    plugin:onCloseDocument()
    local entry = ctx.library:get("mangaworld:2278/berserk")
    -- the plugin keeps its own context: reload the library from disk to see what it saved
    local reloaded = require("tascabile/storage/library").open(data_dir .. "/tascabile/library")
    local saved = reloaded:get("mangaworld:2278/berserk")
    T.eq(saved.last_chapter.page, 10)
    T.near(saved.last_chapter.percent, 10 / 24, 1e-6)
    T.ok(require("tascabile/reader/bridge").state.reopen, "Tascabile si riaprirà nel FileManager")
    local _ = entry
    -- reader menu entries exist
    local items = {}
    plugin:addToMainMenu(items)
    local sub = items.tascabile.sub_item_table_func()
    T.eq(sub[2].text, "Capitolo successivo")
    -- S-07: in a comic, «Numero»
    local own = Plugin._shared.ctx.library:get("mangaworld:2278/berserk")
    local kind = own.kind
    own.kind = "comic"
    sub = items.tascabile.sub_item_table_func()
    own.kind = kind
    T.eq(sub[2].text, "Numero successivo")
    T.eq(sub[3].text, "Numero precedente")
    T.eq(sub[4].text, "Conserva questo numero nei download")
end)

T.test("S-01: un capitolo aperto dalla Home di LibriMela, chiuso, torna a LibriMela e non alla scheda", function()
    local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
    Plugin._shared.ctx = ctx
    local state = require("tascabile/reader/bridge").state
    local before = { state.reopen, state.reopen_series, state.origin }
    local reader_ui = {
        menu = { registerToMainMenu = function() end },
        document = { file = cbz_path, getPageCount = function() return 24 end },
        getCurrentPage = function() return 1 end,
        handleEvent = function() end,
    }
    local ok, err = pcall(function()
        state.reopen = false
        state.origin = { origin = "library", host_origin = "home", direct = true }
        local plugin = Plugin:new({ ui = reader_ui })
        plugin:onReaderReady()
        plugin:onPageUpdate(10) -- the same page as the test above: later tests expect 41%
        plugin:onCloseDocument()
        T.eq(state.reopen, false, "come per un libro: niente scheda di Tascabile sopra la Home")
        -- from the series page (no direct): back to the series page as before
        state.origin = { origin = "library", host_origin = "home" }
        local plugin2 = Plugin:new({ ui = reader_ui })
        plugin2:onReaderReady()
        plugin2:onPageUpdate(10)
        plugin2:onCloseDocument()
        T.ok(state.reopen, "aperto dalla scheda: si torna alla scheda")
    end)
    state.reopen, state.reopen_series, state.origin = before[1], before[2], before[3]
    assert(ok, err)
end)

T.test("0.46.0: TascabileOpenSeries e current_chapter() nel lettore; senza capitolo nil e niente", function()
    local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
    Plugin._shared.ctx = ctx
    local state = require("tascabile/reader/bridge").state
    local before = { state.reopen, state.reopen_series, state.origin }
    local tracker = ctx.tracker
    local pulls = {}
    if tracker then tracker.pull = function(_, o) pulls[#pulls + 1] = o or {} end end
    local opened = 0
    local function ui(file)
        return {
            menu = { registerToMainMenu = function() end },
            document = file and { file = file, getPageCount = function() return 24 end } or nil,
            getCurrentPage = function() return 1 end,
            handleEvent = function() end,
            status = { openFileBrowser = function() opened = opened + 1 end },
        }
    end
    local ok, err = pcall(function()
        -- nothing open (the FileManager): nil, and the event passes on
        local fm = Plugin:new({ ui = ui(nil) })
        T.eq(fm:current_chapter(), nil)
        T.eq(fm:onTascabileOpenSeries(), false)
        -- a book that is not Tascabile's
        local book = Plugin:new({ ui = ui(data_dir .. "/un-libro.epub") })
        book:onReaderReady()
        T.eq(book:current_chapter(), nil)
        T.eq(book:onTascabileOpenSeries(), false)
        S.flush()
        T.eq(opened, 0, "un libro resta aperto")
        -- a chapter of Tascabile
        state.reopen, state.reopen_series = false, nil
        state.origin = { origin = "library", host_origin = "home", direct = true }
        local plugin = Plugin:new({ ui = ui(cbz_path) })
        plugin:onReaderReady()
        if tracker then
            T.ok(#pulls > 0 and pulls[#pulls].read_only == true, "A-7: AniList letto anche aprendo da fuori, in sola lettura")
        end
        local cur = plugin:current_chapter()
        T.ok(cur ~= nil, "capitolo descritto")
        T.eq(cur.series, "Berserk")
        T.eq(cur.key, "mangaworld:2278/berserk")
        T.ok(cur.chapter:find("^Cap%. ") ~= nil, "«Cap. N»: " .. tostring(cur.chapter))
        T.eq(plugin:onTascabileOpenSeries(), true)
        T.eq(state.reopen, true, "la scheda si apre chiudendo il capitolo")
        T.eq(state.reopen_series, "mangaworld:2278/berserk")
        S.flush()
        T.eq(opened, 1, "il lettore chiude verso il FileManager")
        plugin:onPageUpdate(10) -- the same page as the tests above: later tests expect 41%
        plugin:onCloseDocument()
    end)
    if tracker then tracker.pull = nil end
    state.reopen, state.reopen_series, state.origin = before[1], before[2], before[3]
    assert(ok, err)
end)

T.test("T-08 di LibriMela: chiudendo un capitolo la scheda si apre con lo Show del FileManager, un lampo solo", function()
    -- the reader closes with a "full" refresh and shows a new FileManager; the series
    -- page must be shown with the FileManager's Show event (UIManager:show sends it to
    -- the modules before painting), so both go in one repaint, not one tick later
    local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
    Plugin._shared.ctx = ctx
    local state = require("tascabile/reader/bridge").state
    local before = { state.reopen, state.reopen_series, state.origin, state.saved_ui }
    local orig_open = Plugin.open
    local opened = {}
    Plugin.open = function(_, key) opened[#opened + 1] = key end
    local fm_ui = { menu = { registerToMainMenu = function() end } }
    local ok, err = pcall(function()
        state.reopen, state.reopen_series = true, "mangaworld:2278/berserk"
        local fm = Plugin:new({ ui = fm_ui })
        T.eq(#opened, 0, "niente mentre il FileManager si costruisce")
        T.ok(fm.onShow ~= nil, "il plugin riceve lo Show del FileManager")
        T.eq(fm:onShow(), false, "Show non è consumato: arriva anche agli altri moduli")
        T.eq(#opened, 1, "la scheda si apre con lo Show, prima del disegno")
        T.eq(opened[1], "mangaworld:2278/berserk")
        S.flush()
        T.eq(#opened, 1, "e non una seconda volta al tick dopo")
        -- without a Show event the next tick still opens it, as before
        state.reopen, state.reopen_series = true, "mangaworld:2278/berserk"
        local fm2 = Plugin:new({ ui = fm_ui })
        S.flush()
        T.eq(#opened, 2, "senza Show, il tick dopo la apre come prima")
        fm2:onShow()
        T.eq(#opened, 2, "uno Show arrivato dopo non la riapre")
        -- a FileManager with nothing to reopen
        local fm3 = Plugin:new({ ui = fm_ui })
        T.eq(fm3:onShow(), false)
        S.flush()
        T.eq(#opened, 2, "niente da riaprire: niente")
    end)
    Plugin.open = orig_open
    state.reopen, state.reopen_series, state.origin, state.saved_ui = before[1], before[2], before[3], before[4]
    assert(ok, err)
end)

T.test("S-13: la casetta di LibriMela dentro un capitolo porta alla Home, la scheda non si riapre", function()
    -- LibriMela 4.10.36 (UI API MINOR 8): homeAfterReader() is true when the book was closed
    -- with its house (top menu, «Home», gesture); then the series page is not reopened over
    -- the Home. Other ways out (✕, end of chapter) and an older LibriMela reopen it (T-08).
    local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
    Plugin._shared.ctx = ctx
    local LM = require("tascabile/ui/librimela")
    local state = require("tascabile/reader/bridge").state
    local before = { state.reopen, state.reopen_series, state.origin, state.saved_ui, state.open_failed }
    local had = package.loaded[LM.MODULE]
    local orig_open = Plugin.open
    local opened = {}
    Plugin.open = function(_, key) opened[#opened + 1] = key end
    local fm_ui = { menu = { registerToMainMenu = function() end } }
    local home, asked = true, 0
    local api = { API_VERSION = LM.API_VERSION, MINOR = 8,
        active = function() return false end, attach = function() end,
        homeAfterReader = function() asked = asked + 1 return home end }
    local function close_chapter()
        state.reopen, state.reopen_series = true, "mangaworld:2278/berserk"
        local fm = Plugin:new({ ui = fm_ui })
        fm:onShow()
        S.flush()
    end
    local ok, err = pcall(function()
        package.loaded[LM.MODULE] = api
        close_chapter()
        T.eq(#opened, 0, "casetta: la Home, nessuna scheda sopra")
        T.eq(asked, 1, "letta una volta, quando si prepara la riapertura")
        T.eq(state.reopen, false, "la riapertura è consumata, non resta per dopo")
        home = false
        close_chapter()
        T.eq(#opened, 1, "✕ o fine del capitolo: la scheda torna (T-08)")
        home = true
        api.MINOR = 7
        close_chapter()
        T.eq(#opened, 2, "LibriMela prima della 4.10.36: come oggi")
        api.MINOR, api.API_VERSION = 8, LM.API_VERSION + 1
        close_chapter()
        T.eq(#opened, 3, "un'altra UI API: come oggi")
        api.API_VERSION = LM.API_VERSION
        api.homeAfterReader = nil
        close_chapter()
        T.eq(#opened, 4, "MINOR 8 senza la funzione: come oggi")
        api.homeAfterReader = function() error("rotta") end
        close_chapter()
        T.eq(#opened, 5, "una funzione che fallisce: come oggi")
        api.homeAfterReader = function() return "sì" end
        close_chapter()
        T.eq(#opened, 6, "solo true vale")
        package.loaded[LM.MODULE] = nil
        close_chapter()
        T.eq(#opened, 7, "senza LibriMela: come oggi")
        -- a file the reader refused: the page comes back with the reason, house or not
        package.loaded[LM.MODULE] = { API_VERSION = LM.API_VERSION, MINOR = 8,
            active = function() return false end, attach = function() end,
            homeAfterReader = function() return true end }
        local shown = 0
        local orig_fail = Plugin.show_open_failure
        Plugin.show_open_failure = function() shown = shown + 1 end
        state.open_failed = { key = "mangaworld:2278/berserk", message = "x" }
        close_chapter()
        Plugin.show_open_failure = orig_fail
        T.eq(#opened, 8, "file rifiutato: la scheda torna comunque")
        T.eq(shown, 1)
    end)
    Plugin.open = orig_open
    package.loaded[LM.MODULE] = had
    state.reopen, state.reopen_series, state.origin, state.saved_ui, state.open_failed =
        before[1], before[2], before[3], before[4], before[5]
    assert(ok, err)
end)

T.test("UI: Tascabile riaperto parte da Esplora; la lettura riprende con capitolo e percentuale", function()
    local app2 = App:new({ ctx = new_context(data_dir) })
    app2:show()
    T.eq(app2.tab, "explore", "0.40.0: niente Home, si apre su Esplora")
    T.contains(S.render(app2), "Novità")
    local info = require("tascabile/ui/resume").for_series(app2.ctx.library, "mangaworld:2278/berserk")
    T.eq(info.text, "Riprendi · Cap. 00.01 · 41%", "capitolo e percentuale del capitolo, scritti")
    app = app2
    ctx = app2.ctx
end)

T.test("UI: la libreria resta nei dati senza una schermata propria (0.40.0)", function()
    local key = "mangaworld:2278/berserk"
    ctx.library:add(key)
    ctx.library:save()
    T.ok(ctx.library:get(key).in_library)
    -- LibriMela's Libreria lists it (ui/librimela_library); Tascabile has no Libreria section
    T.ok(not pcall(require, "tascabile/ui/screens/library"), "niente schermata Libreria")
end)

T.test("UI: Novità in elenco, il tocco apre la scheda filtrata sui nuovi", function()
    local key = "mangaworld:2278/berserk"
    local entry = ctx.library:get(key)
    local before = entry.new_chapters
    entry.new_chapters = 3
    app:switch("updates")
    local txt = screen_text()
    T.contains(txt, "Berserk")
    -- 0.45.0: «+3 / NUOVI» on the row, the totals in big numbers on top
    T.contains(txt, "+3")
    T.contains(txt, "NUOVI")
    T.contains(txt, "CAPITOLI NUOVI")
    T.contains(txt, "MangaWorld", "la fonte sotto il titolo")
    assert_fits("Novità in elenco")
    S.tap(app, "Berserk")
    local series = app:current()
    T.eq(series.key, key)
    T.eq(series.filter, "new", "la scheda si apre sui capitoli nuovi")
    T.eq(app.chapter_filter, nil, "il filtro vale una volta sola")
    app:pop()
    entry.new_chapters = before
    app:switch("explore")
end)

T.test("UI: download in coda, pausa e ripresa", function()
    local key = "mangaworld:2278/berserk"
    local chapters = ctx.library:chapter_data(key).chapters
    ctx.queue:pause()
    ctx.queue:enqueue(key, { chapters[2].id, chapters[3].id })
    app:push(require("tascabile/ui/screens/downloads").new(app))
    local txt = screen_text()
    T.contains(txt, "2 in attesa")
    T.contains(txt, "Coda in pausa", "stato della coda in cima")
    T.contains(txt, "2 elementi", "numero degli elementi accanto al titolo")
    T.contains(txt, "Non avviato", "nessuna pagina inventata per un capitolo mai avviato")
    T.ok(not txt:find("%", 1, true), "nessuna percentuale senza un avanzamento contato")
    T.contains(txt, "Riprendi")
    -- §27: a chapter interrupted by the pause, with the pages counted by then
    ctx.queue:jobs()[1].partial = { done = 102, total = 115 }
    app:refresh()
    txt = screen_text()
    T.contains(txt, "88%", "percentuale dalle pagine contate, per difetto")
    T.contains(txt, "102 di 115 pagine")
    T.contains(txt, "1 in attesa")
    T.contains(txt, "capitolo 1 di 2", "avanzamento complessivo della coda")
    ctx.queue.batch_done = 3
    app:refresh()
    T.contains(screen_text(), "capitolo 4 di 5", "con i capitoli già finiti")
    ctx.queue.batch_done = 0
    app:refresh()
    T.contains(txt, "In pausa", "il capitolo interrotto")
    T.contains(txt, "In coda", "l'altro aspetta")
    ctx.queue:jobs()[1].partial = nil
    ctx.queue:resume()
    S.flush()
    T.eq(#ctx.queue:jobs(), 0, "coda completata")
    local info = ctx.library:download(key, chapters[2].id)
    T.ok(info and info.path:find("/Tascabile/Manga/Berserk [", 1, true), info and info.path)
    T.contains(screen_text(), "SUL DISPOSITIVO")
    app:pop()
end)

T.test("UI §27: l'avanzamento aggiorna solo la scheda di stato, senza ricostruire la schermata", function()
    local fs = require("tascabile/util/fs")
    local serialize = require("tascabile/util/serialize")
    local key = "mangaworld:2278/berserk"
    local chapters = ctx.library:chapter_data(key).chapters
    local q = ctx.queue
    q:pause()
    q:enqueue(key, { chapters[4].id })
    local job = q:jobs()[1]
    local path = ctx.data_dir .. "/cache/progress-test-27.lua"
    fs.mkdirp(ctx.data_dir .. "/cache")
    fs.write_atomic(path, serialize.encode({ done = 10, total = 40 }))
    q.paused = false
    job.state = "running"
    q.current = { job = job, progress_path = path }
    S.flush()
    app:push(require("tascabile/ui/screens/downloads").new(app))
    local txt = screen_text()
    T.contains(txt, "In download")
    T.contains(txt, "25%")
    T.contains(txt, "10 di 40 pagine")
    local rebuilds = 0
    local rebuild = app.rebuild
    app.rebuild = function(...) rebuilds = rebuilds + 1 return rebuild(...) end
    local dirty = S.dirty
    fs.write_atomic(path, serialize.encode({ done = 20, total = 40 }))
    S.flush(1) -- the screen's timer
    app.rebuild = nil
    txt = screen_text()
    T.contains(txt, "50%", "scheda aggiornata")
    T.contains(txt, "20 di 40 pagine")
    -- the queue row does not keep an older count than the card («5 di 8» against «3 di 8»)
    T.ok(not txt:find("10 di 40 pagine", 1, true), "nessun contatore vecchio nella riga della coda")
    T.eq(rebuilds, 0, "nessuna ricostruzione della schermata")
    T.ok(S.dirty > dirty, "ridisegnata la zona della scheda")
    -- no new pages counted: nothing redrawn
    dirty = S.dirty
    S.flush(1)
    T.eq(S.dirty, dirty, "senza pagine nuove nessun ridisegno")
    q.current = nil
    os.remove(path)
    q:cancel(key, chapters[4].id)
    app:pop()
    S.flush()
    q:resume()
end)

T.test("S-11: un cambio in coda ridisegna solo la riga che cambia (e la scheda di stato)", function()
    local UIManager = require("ui/uimanager")
    local key = "mangaworld:2278/berserk"
    local chapters = ctx.library:chapter_data(key).chapters
    local q = ctx.queue
    q:pause()
    q:enqueue(key, { chapters[5].id, chapters[6].id, chapters[7].id })
    app:push(require("tascabile/ui/screens/downloads").new(app))
    S.flush()
    T.contains(screen_text(), "Non avviato")
    local rebuilds, regions = 0, {}
    local rebuild, set_dirty = app.rebuild, UIManager.setDirty
    local ok, err = pcall(function()
        app.rebuild = function(...) rebuilds = rebuilds + 1 return rebuild(...) end
        UIManager.setDirty = function(_, _w, fn)
            local _, region = fn()
            regions[#regions + 1] = region
        end
        -- the second chapter fails: its row and the card change, nothing moves
        local job = q:jobs()[2]
        job.state, job.error = "failed", "Pagina 3 non trovata"
        q:_notify({ type = "failed", job = job })
        S.flush()
        local txt = screen_text()
        T.contains(txt, "Non riuscito")
        T.contains(txt, "Pagina 3 non trovata")
        T.contains(txt, "1 non riuscito", "la scheda di stato aggiornata")
        T.eq(rebuilds, 0, "nessuna ricostruzione della schermata")
        T.eq(#regions, 2, "la riga e la scheda")
        for _, r in ipairs(regions) do
            T.ok(r and r.h < app.dimen.h / 3, "solo una zona, non lo schermo")
        end
        -- nothing changed: nothing redrawn
        regions = {}
        q:_notify({ type = "change" })
        S.flush()
        T.eq(#regions, 1, "solo la scheda di stato")
        -- one more chapter: the list changes, the screen is built again
        q:enqueue(key, { chapters[8].id })
        S.flush()
        T.eq(rebuilds, 1, "un capitolo in più: ricostruita")
        T.contains(screen_text(), "4 elementi")
        -- as many as before, but another chapter in the place of one: built again
        q:cancel(key, chapters[5].id)
        q:enqueue(key, { chapters[9].id })
        S.flush()
        T.eq(rebuilds, 2, "un capitolo al posto di un altro: ricostruita")
        -- a row goes away: the list moves, the screen is built again
        q:cancel(key, chapters[8].id)
        S.flush()
        T.eq(rebuilds, 3, "un capitolo in meno: ricostruita")
        T.contains(screen_text(), "3 elementi")
    end)
    app.rebuild, UIManager.setDirty = nil, set_dirty
    for i = 5, 9 do q:cancel(key, chapters[i].id) end
    app:pop()
    S.flush()
    q:resume()
    assert(ok, err)
end)

T.test("S-07: eliminare i download di una serie a fumetti dice «numeri»", function()
    local Bulk = require("tascabile/ui/bulk")
    local asked, said = {}, {}
    local fake = {
        ctx = {
            library = { get = function(_, key) return key == "batcave:x" and { kind = "comic" } or nil end },
            queue = {
                downloads_size = function(_, key) return key and 2 or 0, 2048 end,
                delete_downloads = function() return 2 end,
            },
        },
        confirm = function(_, t, _ok, cb) asked[#asked + 1] = t cb() end,
        notice = function(_, t) said[#said + 1] = t end,
        refresh = function() end,
    }
    Bulk.delete_downloads(fake, "batcave:x", nil)
    T.contains(asked[1], "Eliminare 2 numeri scaricati?")
    T.eq(said[1], "2 numeri eliminati")
    Bulk.delete_downloads(fake, nil, nil)
    T.eq(said[2], "Nessun capitolo da eliminare", "fuori da una serie restano i capitoli")
end)

T.test("UI: eliminazione rapida dei capitoli scaricati", function()
    local key = "mangaworld:2278/berserk"
    local chapters = ctx.library:chapter_data(key).chapters
    T.ok(ctx.library:download(key, chapters[2].id) and ctx.library:download(key, chapters[3].id), "due capitoli scaricati")
    local path2 = ctx.library:download(key, chapters[2].id).path
    local annotations = { { page = 2, note = "Una nota" } }
    S.docsettings[path2] = { annotations = annotations, zoom_mode = "pagewidth" }
    ctx.library:set_read(key, chapters[2].id, true)
    ctx.library:save()
    app:open_series(ctx.library:get(key))
    -- "…" in the series top bar → "Elimina capitoli scaricati…" → "Già letti (1)"
    app:current():more_menu() -- "…" in the top bar (more.svg is also the Altro tab)
    local found = false
    for _, row in ipairs(S.last("buttons").buttons) do
        if row[1].text == "Elimina capitoli scaricati…" then found = true row[1].callback() end
    end
    T.ok(found, "eliminazione nel menu …")
    local menu = S.last("buttons")
    T.contains(menu.buttons[1][1].text, "Già letti (1)")
    T.contains(menu.buttons[2][1].text, "Tutti gli scaricati (2)")
    menu.buttons[1][1].callback()
    S.last("confirm").ok_callback()
    T.eq(ctx.library:download(key, chapters[2].id), nil, "letto: eliminato")
    T.eq(require("tascabile/util/fs").is_file(path2), false)
    T.same(S.docsettings[path2].annotations, annotations, "le annotazioni KOReader restano")
    T.eq(S.docsettings[path2].zoom_mode, "pagewidth", "la preferenza di zoom resta")
    T.ok(ctx.library:download(key, chapters[3].id), "non letto: resta")
    T.eq(ctx.library:is_read(key, chapters[2].id), true, "il progresso resta")
    -- selection → trash
    local screen = app:current()
    screen.selecting = true
    screen.selected = { [chapters[3].id] = true }
    app:refresh()
    S.tap(app, "delete.svg")
    S.last("confirm").ok_callback()
    T.eq(ctx.library:download(key, chapters[3].id), nil)
    T.eq(screen.selecting, false)
    app:pop()
end)

T.test("UI: widget a tutto schermo con nome", function()
    T.eq(app.covers_fullscreen, true)
    T.eq(app.name, "tascabile")
end)

T.test("UI: le schermate principali si chiudono con la X (il Kindle non ha il tasto Indietro)", function()
    app:switch("explore")
    local stack = app:stack()
    while #stack > 1 do app:pop() end
    S.render(app)
    local images = table.concat(S.images, "\n")
    T.contains(images, "close.svg")
    -- inside a pushed screen the same place shows "back"
    app:push(require("tascabile/ui/screens/downloads").new(app))
    S.render(app)
    T.contains(table.concat(S.images, "\n"), "back.svg")
    app:pop()
    local closed = false
    local on_close = app.on_close
    app.on_close = function() closed = true end
    S.tap(app, "close.svg")
    T.ok(app.closed and closed, "Tascabile chiuso")
    -- reopen a fresh app for the following tests
    app = App:new({ ctx = ctx })
    app.on_close = on_close
    app:show()
end)

T.test("UI: impostazioni, temi e gestione fonti", function()
    app:switch("more")
    -- every page of Altro (grouped: Libreria e download, Lettura, Aspetto, Fonti…)
    local screen, pages = app:current(), {}
    screen.page = 1
    repeat
        pages[#pages + 1] = screen_text()
        local before = screen.page
        screen:on_page(1)
    until screen.page == before
    screen.page = 1
    local txt = table.concat(pages, " | ")
    -- §28: the first page lists the categories (mockup 04)
    for _, group in ipairs({ "Libreria", "Preferenze", "Servizi e dati" }) do
        T.ok(txt:find(group, 1, true) or txt:find(C.upper(group), 1, true), group) -- Mela: heading in capitals
    end
    for _, cat in ipairs({ "Per Libreria e Cronologia attiva LibriMela", "Lettura", "Aspetto", "Fonti",
        "Download e archiviazione", "Network Gateway", "Backup e dati", "Aggiornamenti", "Informazioni" }) do
        T.contains(txt, cat)
    end
    T.ok(not txt:find("I capitoli letti di recente", 1, true), "niente Cronologia propria (0.40.0)")
    app:refresh()
    S.tap(app, "Aspetto")
    T.eq(app:current().category, "aspetto", "una categoria apre la sua pagina")
    txt = screen_text()
    T.contains(txt, "Colori")
    T.contains(txt, "Refresh completo")
    for _, gone in ipairs({ "Stile", "Tema", "Modalità autonoma" }) do
        T.ok(not txt:find(gone, 1, true), "niente «" .. gone .. "» (0.40.0)")
    end
    app:pop()
    -- N-12: a setting with choices opens them; the first tap changes nothing
    app:push(require("tascabile/ui/screens/more").new(app, "lettura"))
    local before = ctx.settings:get("reader_footer")
    S.shown = {}
    S.tap(app, "Barra di stato nei capitoli")
    T.eq(ctx.settings:get("reader_footer"), before, "il primo tocco non cambia l'impostazione")
    local chosen
    for _, r in ipairs(S.last("buttons").buttons) do
        if r[1].text:find("Come KOReader", 1, true) then chosen = r[1] end
        if r[1].text:find("Nascosta", 1, true) and before == "hide" then T.ok(r[1].text:find("✓", 1, true), "scelta attuale spuntata") end
    end
    chosen.callback()
    T.eq(ctx.settings:get("reader_footer"), "show")
    ctx.settings:set("reader_footer", before)
    app:pop()
    -- a theme or style saved by an older version is read as Mela, and stays in the file
    ctx.settings:set("theme", "dark")
    ctx.settings:set("style", "indice")
    app:_load_theme()
    T.eq(app.theme.id, "mela")
    T.eq(C.style.id, "libreria")
    T.eq(ctx.settings:get("theme"), "dark", "la scelta salvata resta")
    T.eq(app.set_theme, nil)
    T.eq(app.set_style, nil)
    ctx.settings:set("theme", "mela")
    ctx.settings:set("style", "libreria")
    app:_load_theme()
    app:push(require("tascabile/ui/screens/sources").new(app))
    -- Mela: one group per source, on pages; the note about the gateway on the last one
    local all = screen_text()
    local sources_screen = app:current()
    for _ = 2, sources_screen.pages or 1 do sources_screen:on_page(1) all = all .. screen_text() end
    T.contains(all, "Network Gateway")
    -- 18+: option removed in 0.36.2 (the user's decision): no switch, no confirmation
    T.ok(not all:find("adulti", 1, true), "nessun interruttore per adulti")
    T.eq(require("tascabile/ui/screens/sources").toggle_adult, nil)
    assert_fits("fonti")
    app:pop()
end)

T.test("T-03: quando torna la rete parte anche la coda AniList", function()
    local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
    Plugin._shared.ctx = ctx
    local Status = require("tascabile/network/status")
    local flush = ctx.tracker.flush
    local flushed = 0
    ctx.tracker.flush = function() flushed = flushed + 1 end
    local ok, err = pcall(function()
        local plugin = Plugin:new({ ui = { menu = { registerToMainMenu = function() end } } })
        Status.set(false)
        plugin:onNetworkConnected()
        T.eq(flushed, 1, "rete tornata: la coda AniList riparte")
        Status.set(true)
        plugin:onNetworkDisconnected()
        T.eq(flushed, 1, "senza rete non si prova")
    end)
    Status.set(nil)
    ctx.tracker.flush = flush
    assert(ok, err)
end)

T.test("T-10 dalla scheda: un elenco vuoto lascia elenco e conteggio salvati, con un avviso", function()
    local Series = require("tascabile/ui/screens/series")
    local lib = ctx.library
    local key = lib:upsert({ source = "mangaworld", id = "t10/scheda", title = "Scheda T-10", kind = "manga" }).key
    lib:set_chapters(key, {
        { id = "c1", number = 1, order = 1, label = "Capitolo 1" },
        { id = "c2", number = 2, order = 2, label = "Capitolo 2" },
        { id = "c3", number = 3, order = 3, label = "Capitolo 3" },
    })
    lib:set_read_upto(key, 1, true)
    T.eq(lib:get(key).chapter_count, 3)
    local s = Series.new(app, { key = key, source = "mangaworld", id = "t10/scheda", title = "Scheda T-10" })
    s.source = { id = "mangaworld", series = function()
        return { source = "mangaworld", id = "t10/scheda", title = "Scheda T-10", chapter_count = 0, chapters = {} }
    end }
    local UIManager = require("ui/uimanager")
    local show, seen = UIManager.show, nil
    UIManager.show = function(um, w, ...) if w.kind == "info" then seen = w end return show(um, w, ...) end
    local ok, err = pcall(function()
        s:fetch()
        S.flush()
    end)
    UIManager.show = show
    assert(ok, err)
    T.eq(#lib:chapter_data(key).chapters, 3, "elenco salvato")
    T.eq(lib:get(key).chapter_count, 3, "conteggio salvato")
    T.eq(lib:get(key).completed_count, 1)
    T.ok(seen, "avviso mostrato")
    T.contains(seen and seen.text or "", "La fonte non ha restituito capitoli")
end)

T.test("Catalogo: una pagina tutta filtrata (18+) non chiude l'elenco se il sito ne ha altre", function()
    local Catalog = require("tascabile/ui/screens/catalog")
    local fake = setmetatable({ catalog = function() return { items = {}, has_more = true, site_count = 24 } end },
        { __index = ctx:source("mangaworld") })
    local cat = Catalog.new(app, { source = fake, listing = { id = "latest" } })
    app:push(cat)
    S.flush()
    T.eq(cat.error, nil)
    T.eq(#cat.items, 0)
    T.eq(cat.has_more, true, "l'elenco continua")
    fake.catalog = function() return { items = {}, has_more = true, site_count = 0 } end
    cat:load_more()
    S.flush()
    T.eq(cat.has_more, false, "una pagina vuota del sito chiude l'elenco")
    app:pop()
end)

T.test("Catalogo: dopo una pagina tutta filtrata (18+) carica da solo la successiva", function()
    local Catalog = require("tascabile/ui/screens/catalog")
    local calls = {}
    local fake = setmetatable({ catalog = function(_, _, page)
        calls[#calls + 1] = page
        if page == 1 then return { items = {}, has_more = true, site_count = 24 } end
        return { items = { { key = "mangaworld:p2", source = "mangaworld", id = "p2", title = "Titolo di pagina due" } },
            has_more = false, site_count = 1 }
    end }, { __index = ctx:source("mangaworld") })
    local cat = Catalog.new(app, { source = fake, listing = { id = "latest" } })
    app:push(cat)
    S.flush()
    S.flush()
    T.same(calls, { 1, 2 }, "pagina 2 chiesta senza tocchi")
    T.eq(#cat.items, 1)
    T.contains(screen_text(), "Titolo di pagina due")
    T.ok(not screen_text():find("Caricamento", 1, true), "non resta su «Caricamento…»")
    app:pop()
    -- many filtered pages in a row: after 3 it stops and offers «Carica altri»
    calls = {}
    fake.catalog = function(_, _, page)
        calls[#calls + 1] = page
        return { items = {}, has_more = true, site_count = 24 }
    end
    cat = Catalog.new(app, { source = fake, listing = { id = "latest" } })
    app:push(cat)
    for _ = 1, 6 do S.flush() end
    T.eq(#calls, 3, "al massimo 3 pagine di fila")
    local text = screen_text()
    T.ok(not text:find("Caricamento", 1, true), "non resta su «Caricamento…»")
    T.contains(text, "Carica altri")
    T.contains(text, "solo titoli già mostrati")
    T.ok(not text:find("adulti", 1, true), "MangaWorld non scarta titoli per adulti")
    app:pop()
    -- Atsumaru still drops the titles the site flags isAdult: the message says so (revisione 0.37.5)
    local atsu = setmetatable({ catalog = function() return { items = {}, has_more = true, site_count = 24 } end },
        { __index = ctx:source("atsu") })
    cat = Catalog.new(app, { source = atsu, listing = { id = "latest" } })
    app:push(cat)
    for _ = 1, 6 do S.flush() end
    T.contains(screen_text(), "per adulti")
    app:pop()
end)

T.test("TS-UI-05: un avviso di riuscita solo dopo un salvataggio riuscito", function()
    -- «Salvataggio non riuscito» then «Aggiunto alla libreria» on top of it: never
    local bad = {}
    for _, file in ipairs({ "screens/series.lua", "screens/series_sources.lua",
        "screens/tracking.lua", "screens/updates.lua", "screens/device.lua", "screens/more.lua",
        "screens/sources.lua", "screens/downloads.lua", "screens/anilist.lua" }) do
        local f = assert(io.open(T.root .. "/tascabile.koplugin/tascabile/ui/" .. file))
        local lines = {}
        for line in (f:read("*a") .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
        f:close()
        for i, line in ipairs(lines) do
            if (line:find("save_data(", 1, true) or line:find("save_ctx(", 1, true))
                and not line:match("^%s*if%s") and not line:match("^%s*return%s") and not line:match("^%s*local%s")
                and not line:match("%sif%s") then
                for j = i + 1, math.min(i + 5, #lines) do
                    if lines[j]:match("^%s*end%f[%W]") then break end
                    if lines[j]:find(":notice(", 1, true) then bad[#bad + 1] = file .. ":" .. j break end
                end
            end
        end
    end
    T.eq(table.concat(bad, ", "), "", "avvisi dopo un salvataggio non controllato")
end)

T.test("TS-UI-05: un salvataggio non riuscito si vede e va nel log", function()
    local lib = ctx.library
    local save = lib.save
    lib.save = function() return nil, "file di una versione più nuova" end
    local ok, err = pcall(function()
        -- timed notices close themselves (the stub runs scheduleIn at once): catch it shown
        local UIManager = require("ui/uimanager")
        local show, seen = UIManager.show, nil
        UIManager.show = function(um, w, ...) if w.kind == "info" then seen = w end return show(um, w, ...) end
        local saved, why = app:save_data()
        S.flush()
        UIManager.show = show
        T.eq(saved, nil)
        T.contains(why, "versione più nuova")
        T.ok(seen, "avviso mostrato")
        T.contains(seen.text, "Salvataggio non riuscito")
        -- LibriMela: no "done" announced when the library was not saved
        local SUILibrary = require("tascabile/ui/librimela_library")
        local res = SUILibrary.run(ctx, function() end, "mangaworld:2278/berserk", "favorite")
        T.eq(res.ok, false)
        T.contains(res.error or "", "Salvataggio non riuscito")
    end)
    lib.save = save
    assert(ok, err)
    -- the screens save through the app (message and log), never discarding the result
    for _, file in ipairs({ "screens/series.lua", "screens/series_sources.lua",
        "screens/tracking.lua", "screens/updates.lua", "screens/device.lua", "screens/more.lua",
        "screens/sources.lua", "app.lua" }) do
        local f = assert(io.open(T.root .. "/tascabile.koplugin/tascabile/ui/" .. file))
        local text = f:read("*a")
        f:close()
        for line in text:gmatch("[^\n]+") do
            local bare = line:match("^%s*([%w_%.]+:save%(%))") or line:match("[%)%s]([%w_%.]+:save%(%))%s")
            if bare and not line:find("=%s*[%w_%.]+:save%(%)") and not line:find("return%s") then
                error(file .. ": esito di " .. bare .. " ignorato: " .. line)
            end
        end
    end
end)

T.test("copertine: la pulizia della cache parte una volta per sessione, in ritardo", function()
    local Covers = require("tascabile/network/covers")
    local UIManager = require("ui/uimanager")
    local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
    Plugin._shared.ctx = ctx
    local trim, sched = ctx.trim_covers, UIManager.scheduleIn
    local trims, delays = 0, {}
    ctx.trim_covers = function() trims = trims + 1 return 0 end
    UIManager.scheduleIn = function(um, secs, fn, ...) delays[#delays + 1] = secs return sched(um, secs, fn, ...) end
    local before = Covers.trim_scheduled
    Covers.trim_scheduled = nil
    local ok, err = pcall(function()
        for _ = 1, 2 do Plugin:new({ ui = { menu = { registerToMainMenu = function() end } } }) end
        S.flush()
    end)
    ctx.trim_covers, UIManager.scheduleIn, Covers.trim_scheduled = trim, sched, before
    assert(ok, err)
    T.eq(trims, 1, "due finestre del FileManager, una pulizia")
    local late = false
    for _, d in ipairs(delays) do if d >= 60 then late = true end end
    T.ok(late, "non all'avvio: almeno un minuto dopo")
end)

T.test("UI: tocco sulla barra di navigazione (Esplora · Altro)", function()
    app:switch("explore")
    S.tap(app, "Altro")
    T.eq(app.tab, "more")
    S.tap(app, "Esplora")
    T.eq(app.tab, "explore")
end)

T.test("tema: contrasto del testo sufficiente in tutti i temi", function()
    local Theme = require("tascabile/ui/theme")
    for id, p in pairs(Theme.PALETTES) do
        T.ok(Theme.contrast_ratio(p.text, p.bg) >= 7, id .. " testo/sfondo")
        T.ok(Theme.contrast_ratio(p.text2, p.bg) >= 4.5, id .. " testo secondario/sfondo")
        T.ok(Theme.contrast_ratio(p.on_accent, p.accent) >= 3, id .. " pulsante principale")
    end
end)

T.test("tema: modalità notte di KOReader → Mela chiaro che lo schermo inverte, come LibriMela (0.40.0)", function()
    local Theme = require("tascabile/ui/theme")
    local BB = {
        gray = function(v) return { gray = v } end,
        ColorRGB32 = function(r, g, b) return { r = r, g = g, b = b } end,
    }
    T.eq(Theme.invert_hex("#EAE6DA"), "#151925")
    T.eq(Theme.PALETTES.dark, nil, "niente tema Scuro")
    -- a theme saved by an older version («paper», «dark») is Mela
    local night = Theme.new("paper", true, BB, true)
    T.eq(night.id, "mela")
    T.eq(night.night, nil, "nessun tema notte proprio (0.40.4)")
    T.eq(night.screen_inverted, true)
    T.same(night.bg, { r = 255, g = 255, b = 255 }, "sfondo bianco: lo inverte lo schermo")
    T.ok(night.text.gray > 0.5, "testo nero, come di giorno")
    -- only the highlight is painted inverted, so the screen shows orange
    T.same(night.highlight, { r = 255 - 0xC2, g = 255 - 0x41, b = 255 - 0x0C })
    local day = Theme.new("dark", true, BB, false)
    T.eq(day.id, "mela")
    T.same(day.highlight, { r = 0xC2, g = 0x41, b = 0x0C })
    -- icons: the screen inverts them with the rest (no light squares), never by us
    local C = require("tascabile/ui/components")
    local icon = C.icon(night, "explore", 40)
    T.eq(icon.invert, nil)
    T.eq(icon.original_in_nightmode, false)
    local day_icon = C.icon(day, "explore", 40)
    T.eq(day_icon.invert, nil)
    T.eq(day_icon.original_in_nightmode, true)
end)

T.test("Lettore: fine capitolo → capitolo successivo nello stesso lettore", function()
    local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
    Plugin._shared.ctx = ctx
    local ReaderUI = package.loaded["apps/reader/readerui"]
    local native_calls, switched = 0, nil
    local reader_ui
    reader_ui = {
        menu = { registerToMainMenu = function() end },
        document = { file = cbz_path, getPageCount = function() return 24 end },
        getCurrentPage = function() return 24 end,
        handleEvent = function() end,
        status = { onEndOfBook = function() native_calls = native_calls + 1 end },
        switchDocument = function(_, path, seamless) switched = { path = path, seamless = seamless } end,
    }
    ReaderUI.instance = reader_ui
    -- status bar (e.g. Apple Books' preset): hidden in this reader only, never saved
    local footer_modes = {}
    reader_ui.view = { footer_visible = true, footer = {
        mode_list = { off = 0, page_progress = 1 },
        applyFooterMode = function(this, mode) footer_modes[#footer_modes + 1] = mode reader_ui.view.footer_visible = mode ~= this.mode_list.off end,
        onUpdateFooter = function() end,
    } }
    local G = rawget(_G, "G_reader_settings")
    local saved_mode = G and G:readSetting("reader_footer_mode")
    local plugin = Plugin:new({ ui = reader_ui })
    plugin:onReaderReady()
    plugin:onReaderReady() -- a second ReaderReady must not wrap twice
    S.flush()
    -- KOReader's callback at the end of the opening: hidden before the first drawing
    local ready, native_ready = {}, footer_modes
    footer_modes, reader_ui.view.footer_visible = {}, true
    reader_ui.postReaderReadyCallback = ready
    reader_ui.registerPostReaderReadyCallback = function(this, fn) table.insert(this.postReaderReadyCallback, fn) end
    plugin:hide_footer()
    T.eq(#footer_modes, 0)
    for _, fn in ipairs(ready) do fn() end
    T.same(footer_modes, { 0 }, "senza aspettare il tick dopo")
    footer_modes, reader_ui.postReaderReadyCallback = native_ready, nil
    T.same(footer_modes, { 0 }, "barra nascosta una volta sola")
    T.eq(reader_ui.view.footer_visible, false)
    if G then T.eq(G:readSetting("reader_footer_mode"), saved_mode, "impostazione globale invariata") end
    ctx.settings:set("reader_footer", "show")
    reader_ui.view.footer_visible = true
    plugin:onReaderReady()
    S.flush()
    T.eq(#footer_modes, 1, "con «Come KOReader» la barra resta")
    ctx.settings:set("reader_footer", "hide")
    -- the next chapter with the source's English label: the same name as in the series page
    local upcoming = ctx.library:adjacent_chapter("mangaworld:2278/berserk", plugin:tracking().chapter, 1)
    local upcoming_label = upcoming.label
    upcoming.label = "Chapter 00.02"
    reader_ui.status:onEndOfBook()
    T.eq(native_calls, 0, "l'azione di fine documento di KOReader non parte")
    S.flush()
    upcoming.label = upcoming_label
    local dialog = S.shown[#S.shown]
    T.eq(dialog.name, "tascabile_chapter_end")
    T.contains(dialog.buttons[1][1].text, "Capitolo successivo: Capitolo 00.02")
    local back
    for _, row in ipairs(dialog.buttons) do for _, b in ipairs(row) do if b.text == "Torna a Esplora" then back = b end end end
    T.ok(back, "S-07: «Torna a Esplora», il nome che l'utente vede")
    local key = "mangaworld:2278/berserk"
    local current = plugin:tracking().chapter
    local nxt = ctx.library:adjacent_chapter(key, current, 1)
    local next_info = ctx.library:download(key, nxt.id)
    T.eq(dialog.buttons[1][1].text:find("da scaricare", 1, true) ~= nil, next_info == nil, "indicazione del download")
    T.eq(ctx.library:is_read(key, current), true, "ultima pagina: capitolo letto")
    -- tapping again at the end does not open a second dialog
    local shown = #S.shown
    reader_ui.status:onEndOfBook()
    T.eq(#S.shown, shown)
    -- next chapter: downloaded in the cache, then opened with switchDocument
    S.opened = {}
    dialog.buttons[1][1].callback()
    S.flush()
    T.ok(switched, "switchDocument usato")
    T.eq(#S.opened, 0, "nessun nuovo lettore")
    T.eq(switched.path, ctx.library:download(key, nxt.id).path)
    T.eq(switched.seamless, true)
    T.eq(require("tascabile/reader/bridge").state.switching, true)
    -- with the KOReader option the native action runs
    ctx.settings:set("chapter_end", "koreader")
    S.shown = {}
    reader_ui.status:onEndOfBook()
    T.eq(native_calls, 1)
    ctx.settings:set("chapter_end", "ask")
    ReaderUI.instance = nil
    require("tascabile/reader/bridge").state.switching = false
end)

T.test("Senza SimpleUI (0.37.0): con SimpleUI presente Tascabile non si aggancia e non copia icone", function()
    -- decision of the user (13/12/2026): Tascabile lives inside LibriMela; SimpleUI's
    -- folder, core and external-content extension are simply ignored
    package.loaded["libs/libkoreader-lfs"] = package.loaded["libs/libkoreader-lfs"] or require("lfs")
    local fs = require("tascabile/util/fs")
    local settings_dir = require("datastorage"):getSettingsDir()
    fs.mkdirp(settings_dir .. "/simpleui")
    local injected, ext = {}, { API_VERSION = 1, providers = {}, changes = 0 }
    function ext.register(p) ext.providers[p.id] = p; return true end
    function ext.changed() ext.changes = ext.changes + 1 end
    local saved_core = package.loaded["infra/sui_core"]
    local saved_ext = package.loaded["features/library/sui_external_content"]
    package.loaded["infra/sui_core"] = {
        BarInjection = { register = function(d) injected[#injected + 1] = d end, unregister = function() end },
        getContentHeight = function() return 1000 end,
    }
    package.loaded["features/library/sui_external_content"] = ext
    for _, m in ipairs({ "tascabile/ui/simpleui", "tascabile/ui/simpleui_modules", "tascabile/ui/simpleui_continue" }) do
        package.loaded[m] = nil
    end
    local ok, err = pcall(function()
        local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
        Plugin._shared.ctx = ctx
        Plugin._shared.app = nil
        Plugin:new({ ui = { menu = { registerToMainMenu = function() end } } })
        T.eq(fs.is_file(settings_dir .. "/simpleui/sui_icons/tascabile.svg"), false, "nessuna icona per SimpleUI")
        T.eq(#injected, 0, "nessuna barra di SimpleUI attorno a Tascabile")
        T.eq(ext.providers.tascabile, nil, "nessuna serie nella Library di SimpleUI")
        for _, m in ipairs({ "tascabile/ui/simpleui", "tascabile/ui/simpleui_modules", "tascabile/ui/simpleui_continue" }) do
            T.eq(package.loaded[m], nil, m .. " non caricato")
        end
    end)
    package.loaded["infra/sui_core"] = saved_core
    package.loaded["features/library/sui_external_content"] = saved_ext
    fs.remove_tree(settings_dir .. "/simpleui", settings_dir)
    if not ok then error(err, 0) end
end)

T.test("Senza SimpleUI (0.37.0): con SimpleUI e LibriMela caricati insieme, le serie vanno in LibriMela", function()
    -- a check like «SimpleUI is there, so skip» in main.lua must make this fail
    local saved_core = package.loaded["infra/sui_core"]
    local saved_ext = package.loaded["features/library/sui_external_content"]
    local saved_reg = package.loaded["librimela/content/registry"]
    local ext = { API_VERSION = 1, providers = {} }
    function ext.register(p) ext.providers[p.id] = p; return true end
    function ext.changed() end
    local lm = { API_VERSION = 1, MINOR = 1, providers = {} }
    function lm.register(p) lm.providers[p.id] = p; return true end
    function lm.changed() end
    package.loaded["infra/sui_core"] = { BarInjection = { register = function() end, unregister = function() end } }
    package.loaded["features/library/sui_external_content"] = ext
    package.loaded["librimela/content/registry"] = lm
    local Provider = require("tascabile/ui/librimela_library")
    Provider._reset()
    local ok, err = pcall(function()
        local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
        Plugin._shared.ctx = ctx
        Plugin._shared.app = nil
        Plugin:new({ ui = { menu = { registerToMainMenu = function() end } } })
        T.ok(lm.providers.tascabile, "registrato in LibriMela anche con SimpleUI presente")
        T.eq(ext.providers.tascabile, nil, "mai nella Library di SimpleUI")
    end)
    package.loaded["infra/sui_core"] = saved_core
    package.loaded["features/library/sui_external_content"] = saved_ext
    package.loaded["librimela/content/registry"] = saved_reg
    Provider._reset()
    if not ok then error(err, 0) end
end)

T.test("UI: Mela × Colorsoft e Paperwhite, a colori e in bianco e nero: tutto entra nello schermo", function()
    local sizes = { { 1272, 1696, "Colorsoft" }, { 1264, 1680, "Paperwhite 2024" },
        { 1236, 1648, "Paperwhite 5" }, { 1072, 1448, "Paperwhite" } }
    local saved_w, saved_h = S.SCREEN_W, S.SCREEN_H
    local saved = { style = ctx.settings:get("style"), theme = ctx.settings:get("theme"), color_mode = ctx.settings:get("color_mode"),
        library_view = ctx.settings:get("library_view"), library_columns = ctx.settings:get("library_columns") }
    for _, size in ipairs(sizes) do
        S.SCREEN_W, S.SCREEN_H = size[1], size[2]
        for _, style in ipairs({ require("tascabile/ui/style").DEFAULT }) do
            for _, mode in ipairs({ "auto", "gray" }) do
                local label = size[3] .. " " .. style .. " " .. mode
                ctx.settings:set("style", style)
                ctx.settings:set("color_mode", mode)
                local a = App:new({ ctx = ctx })
                T.eq(a.style.id, style, label)
                T.eq(a.theme.color, mode == "auto", label .. ": colori")
                for _, tab in ipairs({ "explore", "more" }) do
                    a:switch(tab)
                    local frame = a[1]
                    T.eq(frame:getSize().h, S.SCREEN_H, label .. " " .. tab)
                    local content = frame[1][2]
                    T.ok(content[1]:getSize().h <= content:getSize().h + 2, label .. " " .. tab .. ": troppo alto")
                end
                a:switch("explore")
                a:open_series({ source = "mangaworld", id = "2278/berserk", key = "mangaworld:2278/berserk", title = "Berserk", kind = "manga" })
                local sc = a:current()
                local content = a[1][1][2]
                T.ok(content[1]:getSize().h <= content:getSize().h + 2, label .. " scheda: troppo alta")
                T.ok(sc.first_rows >= 3, label .. " scheda: capitoli in prima pagina " .. tostring(sc.first_rows))
                local txt = S.render(a)
                T.contains(txt, "Berserk", label)
                -- global search over all five sources (a fifth source made it too tall)
                S.next_input = "berserk"
                require("tascabile/ui/screens/explore").global_search(a)
                S.last("input").buttons[1][2].callback()
                T.eq(a:current().query, "berserk", label)
                local search = a[1][1][2]
                T.ok(search[1]:getSize().h <= search:getSize().h + 2,
                    label .. " ricerca: troppo alta " .. search[1]:getSize().h .. " > " .. search:getSize().h)
                T.ok(S.render(a):lower():find("atsumaru", 1, true), label .. " ricerca: Atsumaru")
                a:close()
            end
        end
    end
    S.SCREEN_W, S.SCREEN_H = saved_w, saved_h
    for k, v in pairs(saved) do ctx.settings:set(k, v) end
end)

T.test("Lettore: annullare prima del Wi-Fi non avvia il download e un errore non annulla il lavoro", function()
    local Bridge = require("tascabile/reader/bridge")
    local NetworkMgr = require("ui/network/manager")
    local original_online = NetworkMgr.runWhenOnline
    local connect, enqueued, cancelled, dropped = nil, 0, 0, 0
    local job, defer_result, last_opts
    NetworkMgr.runWhenOnline = function(_, callback) connect = callback end
    local test_ctx = {
        library = {
            download = function() end,
            file_state = function() return "online" end,
            get = function() return { source = "mangaworld" } end,
        },
        queue = {
            find = function() return job end,
            enqueue = function(_, _, _, opts)
                enqueued = enqueued + 1
                last_opts = opts
                if defer_result then
                    job = job or { temporary = opts.temporary }
                else
                    opts.on_done(nil, { message = "Download interrotto" })
                end
            end,
            cancel = function() cancelled = cancelled + 1 job = nil end,
            drop_interactive = function() dropped = dropped + 1 end,
            resume = function() error("la lettura non deve riprendere la coda (N-07)") end,
            paused = true,
        },
    }
    S.shown = {}
    Bridge.read(test_ctx, "mangaworld:1/a", "1")
    S.last("wait"):cancel()
    connect()
    local after_cancel = enqueued
    Bridge.read(test_ctx, "mangaworld:1/a", "2")
    S.flush()
    connect()
    local after_error = cancelled
    -- A-2: the failure has «Riprova» and «Scheda della serie», like a file that does not open
    local failure = S.last("choice")
    local error_message = failure.text
    local failure_buttons = {}
    for _, b in ipairs(failure.buttons_list) do failure_buttons[#failure_buttons + 1] = b.text end
    T.eq(table.concat(failure_buttons, "|"), "Riprova|Scheda della serie|Annulla")
    local permanent_job = { temporary = false }
    job, defer_result = permanent_job, true
    Bridge.read(test_ctx, "mangaworld:1/a", "3")
    S.flush()
    connect()
    S.last("wait"):cancel()
    local after_existing = job
    job = nil
    Bridge.read(test_ctx, "mangaworld:1/a", "4")
    S.flush()
    connect()
    S.last("wait"):cancel()
    NetworkMgr.runWhenOnline = original_online
    T.eq(after_cancel, 0, "la callback Wi-Fi rispetta l'annullamento")
    T.eq(after_error, 0, "la chiusura del messaggio di avanzamento non annulla il lavoro fallito")
    T.contains(error_message, "Download interrotto")
    T.eq(after_existing, permanent_job, "annullare la lettura non cancella un download preesistente")
    T.eq(cancelled, 1, "si annulla solo il download aggiunto dalla lettura")
    T.eq(last_opts.interactive, true, "lettura come richiesta interattiva (N-07)")
    T.eq(dropped, 1, "annullata la lettura, il download preesistente torna normale")
end)

T.test("A-3 (0.46.0): «No» al Wi-Fi chiude l'attesa e dice che senza rete il capitolo non si scarica", function()
    local Bridge = require("tascabile/reader/bridge")
    local NetworkMgr = require("ui/network/manager")
    local UIManager = require("ui/uimanager")
    -- KOReader's gettext is a callable table (the stub is a plain one)
    local had_gettext = _G.package.loaded["gettext"]
    _G.package.loaded["gettext"] = setmetatable({}, { __call = function(_, s) return s end })
    local gt = require("gettext")
    local original_online = NetworkMgr.runWhenOnline
    local enqueued, declined = 0, 0
    local question
    -- KOReader's promptWifiOn: a ConfirmBox shown at once, «No» is its cancel_callback
    NetworkMgr.runWhenOnline = function(_, callback)
        question = { text = gt("Do you want to turn on Wi-Fi?"), ok_callback = callback,
            cancel_callback = function() declined = declined + 1 end }
        UIManager:show(question)
    end
    local test_ctx = {
        library = {
            download = function() end,
            file_state = function() return "online" end,
            get = function() return { source = "mangaworld" } end,
            find_chapter = function() return { id = "7", label = "Capitolo 7" } end,
        },
        queue = {
            find = function() end,
            enqueue = function() enqueued = enqueued + 1 end,
            cancel = function() end,
            drop_interactive = function() end,
            paused = true,
        },
    }
    local ok, err = pcall(function()
        S.shown = {}
        Bridge.read(test_ctx, "mangaworld:1/a", "7")
        S.flush()
        T.ok(question ~= nil, "KOReader chiede il Wi-Fi")
        local wait = S.last("wait")
        T.ok(wait ~= nil, "attesa mostrata")
        T.contains(wait.text or "", "In attesa della rete", "l'attesa dice che aspetta la rete")
        question.cancel_callback()
        S.flush()
        T.eq(declined, 1, "il «No» di KOReader fa ancora il suo")
        T.eq(enqueued, 0, "niente download")
        local still = false
        for _, w in ipairs(S.shown) do if w == wait then still = true end end
        T.ok(not still, "l'attesa si chiude")
        local failure = S.last("choice")
        T.ok(failure ~= nil, "un avviso dice cosa è successo")
        T.eq(failure.title, "Wi-Fi spento")
        T.contains(failure.text, "Senza rete il capitolo non si scarica")
        local labels = {}
        for _, b in ipairs(failure.buttons_list) do labels[#labels + 1] = b.text end
        T.eq(table.concat(labels, "|"), "Riprova|Scheda della serie|Annulla")
        -- some other dialog on top: nothing is wrapped
        T.eq(Bridge.on_wifi_refused(function() error("mai") end), true)
    end)
    NetworkMgr.runWhenOnline = original_online
    _G.package.loaded["gettext"] = had_gettext
    S.flush()
    S.scheduled = {}
    S.shown = {}
    assert(ok, err)
end)

T.test("S-11: l'attesa di un capitolo dice la pagina e si annulla solo con «Annulla»", function()
    local Bridge = require("tascabile/reader/bridge")
    local NetworkMgr = require("ui/network/manager")
    local original_online = NetworkMgr.runWhenOnline
    NetworkMgr.runWhenOnline = function(_, cb) cb() end
    local job, progress
    local cancelled = 0
    local test_ctx = {
        library = { download = function() end, file_state = function() return "online" end,
            get = function() return { source = "batcave", kind = "comic" } end },
        queue = {
            find = function() return job end,
            enqueue = function(_, key, ids, o) job = { key = key, chapter = ids[1], temporary = o.temporary } end,
            cancel = function() cancelled = cancelled + 1 job = nil end,
            drop_interactive = function() end,
            progress = function() return progress end,
        },
    }
    local ok, err = pcall(function()
        S.shown = {}
        Bridge.read(test_ctx, "batcave:x", "i2")
        local w = S.last("wait")
        T.ok(w, "foglio d'attesa")
        T.eq(w.title, "Preparazione del numero")
        T.contains(w.text, "Avvio del download")
        -- the queue is on this chapter: its pages
        test_ctx.queue.current = { job = job }
        progress = { done = 3, total = 24 }
        w:poll()
        T.contains(w.text, "Pagina 3 di 24", "la pagina")
        T.eq(select(2, w.text_of()), 3 / 24, "X-2: quanto è fatto, per la barra")
        -- another chapter in the queue: not its pages
        test_ctx.queue.current = { job = { key = "batcave:y", chapter = "i9" } }
        progress = { done = 7, total = 30 }
        w:poll()
        T.ok(not w.text:find("7 di 30", 1, true), "le pagine di un altro capitolo no")
        test_ctx.queue.current, test_ctx.queue.waiting = nil, { network = true }
        w:poll()
        T.contains(w.text, "In attesa della rete")
        -- the same text: nothing redrawn
        local dirty = S.dirty
        w:poll()
        T.eq(S.dirty, dirty, "testo uguale, nessun ridisegno")
        -- a tap outside the card does nothing: only «Annulla» cancels
        w:onTapOutsideTascabile()
        T.ok(not w.closed, "il tocco fuori non annulla")
        T.eq(cancelled, 0)
        w:cancel()
        T.ok(w.closed)
        T.eq(cancelled, 1, "«Annulla» toglie il download della lettura")
        S.flush()
        T.eq(#S.scheduled, 0, "chiuso, l'aggiornamento si ferma")
    end)
    NetworkMgr.runWhenOnline = original_online
    S.shown = {}
    assert(ok, err)
end)

T.test("X-4 e X-6: «⋯» dove c'è un tocco lungo, e il dito gira le pagine ovunque", function()
    local Grid = require("tascabile/ui/grid")
    local held, tapped = 0, 0
    local item = { source = "mangaworld", id = "z/1", key = "mangaworld:z/1", title = "Un titolo lungo che va tagliato" }
    local L = { cell_w = C.px(110), cover_h = C.px(165), cell_h = C.px(215) }
    local cell = Grid.cell(app, {}, item, L, { on_tap = function() tapped = tapped + 1 end, on_hold = function() held = held + 1 end })
    local taps = {}
    local function walk(w)
        if type(w) ~= "table" then return end
        if getmetatable(w) and getmetatable(w).__index == C.Tap then taps[#taps + 1] = w end
        for _, x in ipairs(w) do walk(x) end
    end
    walk(cell)
    T.eq(#taps, 2, "la copertina e «⋯»")
    T.eq(taps[2]:getSize().w, C.px(44))
    T.eq(taps[2]:getSize().h, C.px(44), "area di almeno 44")
    taps[2]:onTapTascabile()
    T.eq(held, 1, "«⋯» fa quello che fa il tocco lungo")
    -- the event of the whole cell reaches «⋯» too: with the finger elsewhere it lets it go
    taps[2].dimen.x, taps[2].dimen.y = 165, 400
    T.eq(taps[2]:onTapTascabile(nil, { pos = { x = 20, y = 50 } }), false, "dito sulla copertina: non è «⋯»")
    T.eq(taps[2]:onHoldTascabile(nil, { pos = { x = 20, y = 50 } }), false)
    T.eq(held, 1)
    T.eq(taps[2]:onTapTascabile(nil, { pos = { x = 170, y = 410 } }), true, "dito su «⋯»")
    held = 1
    taps[1]:onTapTascabile()
    T.eq(tapped, 1)
    taps = {}
    walk(Grid.cell(app, {}, item, L, { on_tap = function() end }))
    T.eq(#taps, 1, "senza tocco lungo niente «⋯»")
    taps = {}
    walk(C.row(app.theme, 900, { title = "Riga", right = "In Libreria", callback = function() end, hold = function() held = held + 1 end }))
    T.eq(#taps, 2, "righe: «⋯» al posto della freccia")
    taps[2]:onTapTascabile()
    T.eq(held, 2)
    -- a screen with pages and no on_page of its own (Tracking, AniList)
    local built = 0
    app:push({ title = "Prova", page = 1, pages = 3, build = function() built = built + 1 return C.vspace(10) end })
    app:onSwipeTascabile(nil, { direction = "west" })
    T.eq(app:current().page, 2, "a sinistra: pagina dopo")
    app:onSwipeTascabile(nil, { direction = "east" })
    app:onSwipeTascabile(nil, { direction = "east" })
    T.eq(app:current().page, 1, "a destra: pagina prima, e sulla prima si resta")
    T.eq(app:current().title, "Prova")
    app:pop()
    T.contains(S.render(C.pager(app.theme, 1272, 1, 8, function() end)), "scorri col dito")
end)

T.test("X-2: le attese dicono che cosa si carica, da quanto o quanto manca, e «Annulla» le ferma", function()
    T.eq(C.elapsed_label(3), "", "nei primi secondi niente")
    T.eq(C.elapsed_label(12), "da 12 s")
    T.eq(C.elapsed_label(60), "da 1 min")
    T.eq(C.elapsed_label(65), "da 1 min 5 s")
    local original = app.task
    local pending, stopped = {}, 0
    app.task = function(self, owner, fn, on_done)
        local h = { cancel = function(x) x.cancelled = true stopped = stopped + 1 end }
        self.tasks[owner] = self.tasks[owner] or {}
        table.insert(self.tasks[owner], h)
        pending[#pending + 1] = function(...) if not h.cancelled then on_done(...) end end
        return h
    end
    local depth = #app:stack()
    local ok, err = pcall(function()
        -- a catalogue: title, source, page; stopped, it offers «Riprova»
        local Catalog = require("tascabile/ui/screens/catalog")
        local source = ctx:source("mangaworld")
        local cat = Catalog.new(app, { source = source, listing = source.listings[1] })
        app:push(cat)
        local txt = screen_text()
        T.contains(txt, "Carico «" .. source.listings[1].title .. "»")
        T.contains(txt, source.name .. " · pagina 1")
        T.contains(txt, "In attesa della rete…")
        assert_fits("attesa del catalogo")
        T.ok(app.wait_widget, "la riga dei secondi è quella da aggiornare")
        app.wait_widget.since = os.time() - 12
        T.contains(app.wait_widget:label(), "da 12 s")
        S.tap(app, "Annulla")
        T.eq(stopped, 1, "la richiesta si ferma")
        T.ok(not cat.loading)
        T.contains(screen_text(), "Caricamento annullato")
        T.contains(screen_text(), "Riprova")
        T.eq(app.wait_widget, nil, "niente più secondi da contare")
        S.tap(app, "Riprova")
        T.eq(cat.loading, true, "«Riprova» ricarica")
        -- titles arrived, the next page (the source says how many): «pagina 2 di 5»
        local items = {}
        for i = 1, 200 do items[i] = { source = "mangaworld", id = "w/" .. i, key = "mangaworld:w/" .. i, title = "T" .. i } end
        pending[#pending]({ items = items, has_more = true, pages = 5 })
        T.eq(cat:wait_info().text, source.name .. " · pagina 2 di 5")
        local per = cat:per_page()
        cat.page = math.ceil(200 / per)
        cat:on_page(1)
        T.contains(screen_text(), "pagina 2 di 5")
        S.tap(app, "Annulla")
        T.eq(cat.page, math.ceil(200 / per), "annullata: torna all'ultima pagina arrivata")
        T.eq(cat.error, nil)
        app:pop()
        -- the search: 1 of 2 sources; stopped, the results stay
        local Search = require("tascabile/ui/screens/search")
        local s = Search.new(app, "prova")
        s.groups = { { source = ctx:source("mangaworld"), result = { items = {} } }, { source = ctx:source("atsu") } }
        s.on_enter = function(x) x:run(x.groups[2]) end
        app:push(s)
        T.contains(screen_text(), "Cerco · 1 di 2 fonti")
        S.tap(app, "Annulla")
        T.eq(s.groups[2].loading, false)
        T.contains(screen_text(), "Caricamento annullato")
        T.ok(s.groups[1].result, "quello che è arrivato resta")
        app:pop()
        -- Novità: «Controllo in corso: 0 di N serie», then «fermato»
        local up = require("tascabile/ui/screens/updates").new(app)
        app:push(up)
        up:start()
        if up.running then
            T.contains(screen_text(), "Controllo in corso: 0 di " .. up.total .. " serie")
            S.tap(app, "Annulla")
            T.eq(up.running, false)
            T.contains(screen_text(), "Controllo fermato: 0 di")
        end
        app:pop()
        -- a series refreshing: the saved chapters stay
        local key = "mangaworld:2278/berserk"
        app:open_series(ctx.library:get(key))
        local sc = app:current()
        if not sc.loading then sc:fetch() end
        app:refresh()
        T.contains(screen_text(), "Annulla")
        sc:cancel_fetch()
        T.eq(sc.loading, false)
        T.eq(sc.error, nil, "con i capitoli salvati nessun errore")
        app:pop()
    end)
    app.task = original
    while #app:stack() > depth do app:pop() end
    assert(ok, err)
end)

T.test("S-11 (P-13): «Fonti» apre l'elenco, «Libera spazio…», Download vuoto in un riquadro solo", function()
    local root = T.tmpdir("s11-p13")
    local empty_ctx = new_context(root)
    local a = App:new({ ctx = empty_ctx })
    local ok, err = pcall(function()
        a:show()
        a:switch("more")
        local More = require("tascabile/ui/screens/more")
        -- «Fonti» opens the list of the sources, not a page with one row
        local fonti
        for _, r in ipairs(a:current():root_rows()) do if r.title == "Fonti" then fonti = r end end
        T.ok(fonti, "riga Fonti")
        fonti.callback()
        T.eq(getmetatable(a:current()), require("tascabile/ui/screens/sources"), "subito l'elenco delle fonti")
        a:pop()
        -- «Libera spazio…» instead of «Elimina capitoli già letti»
        a:push(More.new(a, "archivio"))
        local txt = S.render(a)
        T.contains(txt, "Libera spazio…")
        T.ok(not txt:find("Elimina capitoli già letti", 1, true))
        a:pop()
        -- Download with nothing in the queue and nothing on the device: one box
        a:push(require("tascabile/ui/screens/downloads").new(a))
        txt = S.render(a)
        T.contains(txt, "Nessun download in corso")
        T.ok(not txt:find("La coda è vuota", 1, true), "niente riquadro «Coda» vuoto")
        T.ok(not txt:find("CODA", 1, true), "neanche il titolo «Coda»")
        T.ok(not txt:find("SUL DISPOSITIVO", 1, true), "né il titolo «Sul dispositivo»")
        T.ok(not txt:find("Nessun capitolo scaricato", 1, true), "niente riquadro «Sul dispositivo» vuoto")
        a:pop()
        -- only the online cache on the device: its link, without an empty «no chapters» box
        local fs = require("tascabile/util/fs")
        local path = empty_ctx:online_dir() .. "/cache.cbz"
        T.ok(fs.mkdirp(empty_ctx:online_dir()))
        T.ok(fs.write_atomic(path, string.rep("x", 2048)))
        empty_ctx.library:upsert({ source = "mangaworld", id = "1/a", title = "Prova", kind = "manga" })
        empty_ctx.library:set_download("mangaworld:1/a", "1", { path = path, pages = 3, size = 2048, temporary = true })
        a:push(require("tascabile/ui/screens/downloads").new(a))
        txt = S.render(a)
        T.contains(txt, "Letture online in cache")
        T.ok(not txt:find("Nessun capitolo scaricato", 1, true), "niente riga vuota sopra la cache")
        a:pop()
    end)
    a:close()
    S.flush()
    assert(ok, err)
end)

T.test("Lettore: la cache resta leggibile fino alla chiusura, anche oltre il limite", function()
    local fs = require("tascabile/util/fs")
    local Bridge = require("tascabile/reader/bridge")
    local root = T.tmpdir("ui-cache")
    local test_ctx = new_context(root)
    local key, chapter = "mangaworld:2278/berserk", "1"
    local path = test_ctx:online_dir() .. "/cache.cbz"
    local cbz = fs.read(cbz_path)
    T.ok(cbz)
    T.ok(fs.mkdirp(test_ctx:online_dir()))
    T.ok(fs.write_atomic(path, cbz))
    test_ctx.library:upsert({ source = "mangaworld", id = "2278/berserk", title = "Berserk", kind = "manga" })
    test_ctx.library:set_download(key, chapter, { path = path, pages = 24, size = 101 * 1024 * 1024, temporary = true })
    test_ctx.settings:set("online_cache_mb", 100)
    local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
    Plugin._shared.ctx = test_ctx
    local plugin = Plugin:new({ ui = {
        menu = { registerToMainMenu = function() end },
        document = { file = path, getPageCount = function() return 24 end },
        getCurrentPage = function() return 3 end,
    } })
    S.opened = {}
    Bridge.read(test_ctx, key, chapter)
    T.eq(test_ctx.queue:evict_online(0), 0, "Svuota ora durante l'apertura")
    S.flush()
    T.eq(S.opened[1], path)
    plugin:onReaderReady()
    T.eq(test_ctx.queue:evict_online(0), 0, "Svuota ora durante la lettura")
    plugin:onCloseDocument()
    T.ok(fs.is_file(path), "il lettore nativo deve ancora chiudere il documento")
    local reloaded = Plugin:new({ ui = plugin.ui })
    require("ui/uimanager"):nextTick(function()
        -- ReaderUI:reloadDocument riapre lo stesso file nel tick successivo.
        T.ok(fs.is_file(path), "il CBZ resta disponibile durante la riapertura di KOReader")
        reloaded:onReaderReady()
    end)
    S.flush()
    T.ok(fs.is_file(path), "il nuovo lettore ha preso in carico il CBZ")
    reloaded:onCloseDocument()
    S.flush()
    T.eq(fs.is_file(path), false, "oltre il limite, il file si elimina dopo la chiusura")
    T.eq(test_ctx.library:progress(key, chapter).page, 3)
    Bridge.state.reopen = false
end)

T.test("UI: la chiusura distingue errore di scrittura e avviso del backup", function()
    local function close_app(saved, err, for_reader)
        local a = App:new({ ctx = ctx })
        local Context = require("tascabile/core/context")
        a.ctx = setmetatable({ covers = { clear_pending = function() end },
            save = function(c) c:_save_done() return saved, err end }, Context)
        S.shown = {}
        a:show()
        -- timed notices close themselves (scheduleIn, run at once by the stub): keep
        -- the last one that was shown
        local UIManager = require("ui/uimanager")
        local show, seen = UIManager.show, nil
        UIManager.show = function(um, w, ...) if w.kind == "info" then seen = w end return show(um, w, ...) end
        a:close(for_reader)
        S.flush()
        UIManager.show = show
        return seen
    end
    local failed = close_app(nil, "spazio esaurito")
    T.ok(failed)
    T.contains(failed.text, "Salvataggio non riuscito: spazio esaurito")
    local warning = close_app(true, "Backup giornaliero non riuscito")
    T.eq(warning.text, "Backup giornaliero non riuscito")
    T.eq(warning.timeout, 4)
    T.eq(close_app(true, "Backup giornaliero non riuscito", true), nil, "nessun dialogo durante l'apertura del lettore")
end)

-- B3: the library is written after the next screen is drawn, never lost on the way out
local function counting_ctx(name)
    local root = T.tmpdir(name)
    local c = new_context(root)
    local n, save = { saves = 0 }, c.library.save
    c.library.save = function(...) n.saves = n.saves + 1 return save(...) end
    return c, n, root
end

local function with_file_manager(instance, fn)
    local before = package.loaded["apps/filemanager/filemanager"]
    package.loaded["apps/filemanager/filemanager"] = { instance = instance }
    S.scheduled = {}
    local ok, err = pcall(fn)
    package.loaded["apps/filemanager/filemanager"] = before
    S.scheduled = {}
    assert(ok, err)
end

T.test("Salvataggio rimandato: dopo la schermata, uno solo, e subito se KOReader si chiude", function()
    local c, n = counting_ctx("rimandato")
    with_file_manager({}, function()
        local outcome
        c:save_later(1)
        c:save_later(1, function(ok) outcome = ok end)
        T.eq(n.saves, 0, "prima la schermata")
        T.eq(#S.scheduled, 1, "un timer solo")
        S.flush()
        T.eq(n.saves, 1)
        T.eq(outcome, true)
        -- any save in the meantime does its work: nothing is left to do
        c:save_later(1)
        T.ok(c:save())
        T.eq(#S.scheduled, 0)
        T.ok(c:save_pending())
        T.eq(n.saves, 2, "niente di rimasto")
        -- sleep and FlushSettings do not wait for the timer
        local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
        Plugin._shared.ctx = c
        local plugin = Plugin:new({ ui = { menu = { registerToMainMenu = function() end } } })
        S.scheduled = {}
        c:save_later(1)
        plugin:onSuspend()
        T.eq(n.saves, 3, "alla sospensione")
        c:save_later(1)
        plugin:onFlushSettings()
        T.eq(n.saves, 4, "quando KOReader chiude la sua schermata")
        T.eq(#S.scheduled, 0)
    end)
    with_file_manager(nil, function()
        c:save_later(1)
        T.eq(n.saves, 5, "nessuna schermata di KOReader: i timer andrebbero persi")
    end)
    with_file_manager({ tearing_down = true }, function()
        c:save_later(1)
        T.eq(n.saves, 6, "si sta chiudendo")
    end)
end)

T.test("Salvataggio rimandato: aprire un capitolo e passare al successivo scrive una volta, a pagina mostrata", function()
    local Bridge = require("tascabile/reader/bridge")
    local ReaderUI = require("apps/reader/readerui")
    local fs = require("tascabile/util/fs")
    local c, n, root = counting_ctx("apertura")
    local key = "mangaworld:2278/berserk"
    c.library:upsert({ source = "mangaworld", id = "2278/berserk", title = "Berserk", kind = "manga" })
    c.library:set_chapters(key, { { id = "c1", number = 1, label = "1", order = 1 }, { id = "c2", number = 2, label = "2", order = 2 } })
    local files, cbz = {}, fs.read(cbz_path)
    for _, id in ipairs({ "c1", "c2" }) do
        files[id] = root .. "/dl/" .. id .. ".cbz"
        T.ok(fs.mkdirp(root .. "/dl"))
        T.ok(fs.write_atomic(files[id], cbz))
        c.library:set_download(key, id, { path = files[id], pages = 24, size = #cbz })
    end
    c:save()
    n.saves = 0
    local instance, on_open = ReaderUI.instance, nil
    with_file_manager({}, function()
        local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
        Plugin._shared.ctx = c
        local function reader(id)
            return Plugin:new({ ui = { menu = { registerToMainMenu = function() end },
                document = { file = files[id], getPageCount = function() return 24 end },
                getCurrentPage = function() return 3 end, handleEvent = function() end } })
        end
        T.ok(Bridge.open_file(c, files.c1, key, "c1"))
        T.eq(n.saves, 0)
        T.ok(Bridge.in_transition())
        local fm = Plugin:new({ ui = { menu = { registerToMainMenu = function() end } } })
        fm:onFlushSettings() -- KOReader closes the FileManager to open the reader
        T.eq(n.saves, 0, "non è un'uscita: prima la pagina")
        local first = reader("c1")
        -- as in KOReader: the FileManager is gone, the reader declares itself after ReaderReady
        local FM = package.loaded["apps/filemanager/filemanager"]
        FM.instance, ReaderUI.instance = nil, nil
        first:onReaderReady()
        ReaderUI.instance = first.ui
        T.eq(n.saves, 0, "la pagina non è ancora a schermo")
        S.flush()
        T.eq(n.saves, 1)
        -- next chapter in the same reader: CloseDocument and FlushSettings on the way
        local switched
        first.ui.switchDocument = function(_, path)
            first.ui.tearing_down = true
            first:onCloseDocument()
            first:onFlushSettings()
            ReaderUI.instance = nil
            switched, on_open = path, n.saves
        end
        first:onPageUpdate(7)
        first:adjacent(1)
        for _, fn in ipairs(S.scheduled) do if not switched and fn ~= c._save_task then fn() end end
        T.eq(switched, files.c2)
        T.eq(on_open, 1, "nessun salvataggio prima del capitolo nuovo")
        local second = reader("c2")
        second:onReaderReady()
        T.eq(n.saves, 1)
        c._save_task()
        T.eq(n.saves, 2, "uno solo per tutto il passaggio")
        T.eq(c.library:progress(key, "c1").page, 7)
        -- closing for good: at once, KOReader may be leaving
        second:onPageUpdate(9)
        second:onCloseDocument()
        T.eq(n.saves, 3)
        T.eq(require("tascabile/storage/library").open(root .. "/tascabile/library"):get(key).last_chapter.page, 9)
    end)
    ReaderUI.instance = instance
    Bridge.state.reopen, Bridge.state.reading = false, nil
end)

T.test("tema: niente seppia (v0.8.2): grigi neutri e chi aveva Sepia torna al tema predefinito (Mela dalla 0.12.0)", function()
    local Theme = require("tascabile/ui/theme")
    T.eq(Theme.PALETTES.sepia, nil)
    for _, id in ipairs(Theme.ORDER) do
        local p = Theme.PALETTES[id]
        for _, role in ipairs({ "bg", "surface", "text", "text2", "separator", "card" }) do
            local r, g, b = Theme.hex_to_rgb(p[role])
            T.ok(r == g and g == b, id .. "." .. role .. " non è un grigio neutro: " .. p[role])
        end
    end
    local Settings = require("tascabile/storage/settings")
    local dir = T.tmpdir("no-sepia")
    -- a value saved by v0.8.0 or earlier, written in the real file format
    local old = Settings.open(dir .. "/settings.lua")
    old.store.data.theme = "sepia"
    old.store:mark_dirty()
    old:save()
    local raw = io.open(dir .. "/settings.lua", "rb"):read("*a")
    T.contains(raw, "sepia", "valore vecchio sul disco")
    local st = Settings.open(dir .. "/settings.lua")
    T.eq(st:get("theme"), "mela")
end)

local function listener_count(q) return #q.listeners end

T.test("Pulizia: aprire e chiudere Serie e Download non lascia listener né salvataggi doppi", function()
    local test_ctx = new_context(T.tmpdir("ui-cleanup"))
    local key = "mangaworld:2278/berserk"
    test_ctx.library:upsert({ source = "mangaworld", id = "2278/berserk", title = "Berserk", kind = "manga" })
    local q = test_ctx.queue
    local base = listener_count(q)
    local a = App:new({ ctx = test_ctx })
    a:show()
    for _ = 1, 3 do
        a:open_series(test_ctx.library:get(key))
        T.eq(listener_count(q), base + 1, "un solo listener per la scheda aperta")
        a:pop()
        T.eq(listener_count(q), base, "scheda chiusa: listener tolto")
        a:push(require("tascabile/ui/screens/downloads").new(a))
        T.eq(listener_count(q), base + 1)
        a:pop()
        T.eq(listener_count(q), base)
    end
    -- "Elimina capitoli già letti" from Altro: no screen, no listener
    require("tascabile/ui/screens/downloads").delete_read({ app = a })
    T.eq(listener_count(q), base)
    S.flush()

    -- closing with screens open: each left once, one save, nothing updated afterwards
    a:open_series(test_ctx.library:get(key))
    a:push(require("tascabile/ui/screens/downloads").new(a))
    local saves, original_save = 0, test_ctx.save
    test_ctx.save = function(...) saves = saves + 1 return original_save(...) end
    local series_screen = a.stacks[a.tab][2]
    a:refresh_soon(series_screen)
    a:close()
    test_ctx:save_pending() -- after the next screen, once (B3)
    T.eq(listener_count(q), base, "chiusura: nessun listener rimasto")
    T.eq(saves, 1, "un solo salvataggio alla chiusura")
    a:close()
    test_ctx:save_pending()
    T.eq(saves, 1, "chiudere due volte non salva di nuovo")
    local dirty = S.dirty
    S.flush()
    q:_notify("changed")
    T.eq(S.dirty, dirty, "nessun ridisegno di schermate chiuse")
    T.eq(next(a.tasks), nil, "nessun lavoro di rete rimasto")
    test_ctx.save = original_save

    -- closed by someone else (LibriMela changing tab, KOReader exiting)
    local b = App:new({ ctx = test_ctx })
    b:show()
    b:open_series(test_ctx.library:get(key))
    T.eq(listener_count(q), base + 1)
    local UIManager = require("ui/uimanager")
    UIManager:close(b)
    T.eq(b.closed, true)
    T.eq(listener_count(q), base, "chiusura esterna: listener tolto")
    -- LibriMela's tab switch goes through onClose
    local c = App:new({ ctx = test_ctx })
    c:show()
    c:open_series(test_ctx.library:get(key))
    c:onClose()
    T.eq(listener_count(q), base)
end)

T.test("Continua: stessa proposta in LibriMela e nella scheda", function()
    local Bridge = require("tascabile/reader/bridge")
    local Resume = require("tascabile/ui/resume")
    local test_ctx = new_context(T.tmpdir("ui-resume"))
    local lib = test_ctx.library
    local model = require("tascabile/core/model")
    local key = lib:upsert({ source = "mangaworld", id = "2278/berserk", title = "Berserk", kind = "manga" }).key
    lib:add(key)
    local list = {}
    for i = 1, 200 do list[i] = { id = "c" .. i, label = "Capitolo " .. i, number = i } end
    lib:set_chapters(key, model.normalize_chapters(list, "asc", "manga"))
    lib:set_progress(key, "c181", 20, 20) -- started at 181 and finished it
    -- fresh data: the series page must not refetch the real chapter list
    lib:chapter_data(key).fetched_at = os.time()
    lib:upsert({ source = "mangaworld", id = "2278/berserk", description = "Gatsu." })
    local info = Resume.for_series(lib, key)
    T.eq(info.text, "Leggi il successivo · Cap. 182")

    local opened = {}
    local original = Bridge.read
    Bridge.read = function(_, k, id) opened[#opened + 1] = k .. "/" .. id return true end
    local ok, err = pcall(function()
        local a = App:new({ ctx = test_ctx })
        a:show()
        -- LibriMela's Home and Libreria («Riprendi» of the item; 0.40.0: no Home of its own)
        local res = require("tascabile/ui/librimela_library").run(test_ctx, function() end, key, "resume")
        T.eq(res.ok, true)
        -- series page: the primary button
        a:open_series(lib:get(key))
        T.contains(S.render(a), "Continua · Cap. 182")
        S.tap(a, "Continua · Cap. 182")
        a:close()
    end)
    Bridge.read = original
    T.ok(ok, err)
    T.eq(table.concat(opened, " "), table.concat({ key .. "/c182", key .. "/c182" }, " "), "LibriMela e scheda aprono lo stesso capitolo")
    T.eq(lib:is_read(key, "c1"), false, "nessun capitolo precedente segnato come letto")
end)

T.test("Griglie: colonne secondo lo spazio", function()
    local Grid = require("tascabile/ui/grid")
    -- narrow space: fewer columns only on screen
    T.eq(Grid.columns(1272, 4), 4)
    T.ok(Grid.columns(420, 4) < 4, "colonna stretta: meno copertine")
    T.eq(Grid.columns(120, 3), 1)
end)

T.test("Libreria: didascalia «Cap. N · %» e segno solo per le novità", function()
    local Grid = require("tascabile/ui/grid")
    local item = Grid.from_entry({ key = "k", title = "Berserk", new_chapters = 2, downloaded_count = 3,
        last_chapter = { id = "c181", label = "Capitolo 181", percent = 0.1 }, unread_count = 200, last_read_at = 1 })
    T.eq(item.subtitle, "Cap. 181 · 10%")
    T.eq(item.badge, "+2", "il segno sulla copertina è per le novità")
    T.eq(item.offline, nil, "niente segno offline (tolto nella 0.40.4)")
    T.eq(item.progress, nil, "niente barra: la percentuale è del capitolo, non della serie")
    local plain = Grid.from_entry({ key = "k", title = "X", unread_count = 50, last_read_at = 1,
        last_chapter = { id = "c2", label = "Capitolo 2", percent = 1 } })
    T.eq(plain.badge, nil, "niente conteggio dei non letti sulla copertina")
    T.eq(plain.subtitle, "Cap. 2 · letto")
end)

T.test("Altro: gruppi e nessun titolo di sezione isolato in fondo a una pagina", function()
    local More = require("tascabile/ui/screens/more")
    local pages = More.paginate({ 10, 50, 50, 10, 50 }, { true, false, false, true, false }, 115)
    T.eq(#pages, 2)
    T.eq(pages[2][1], 4, "il titolo va nella pagina della sua prima riga")
    -- V-09: a group split across pages repeats its heading on the next one
    pages = More.paginate({ 10, 50, 50, 50 }, { true, false, false, false }, 115)
    T.eq(#pages, 2)
    T.eq(pages[2].continued, 1, "titolo del gruppo ripetuto")
    T.eq(pages[1].continued, nil)
    local saved_w, saved_h = S.SCREEN_W, S.SCREEN_H
    local test_ctx = new_context(T.tmpdir("ui-more"))
    for _, size in ipairs({ { 1272, 1696 }, { 1072, 1448 }, { 1272, 900 } }) do
        S.SCREEN_W, S.SCREEN_H = size[1], size[2]
        for _, integrated in ipairs({ false }) do -- inside LibriMela: see the UI API tests
            local a = App:new({ ctx = test_ctx })
            a:show()
            a:switch("more")
            local root = a:current()
            local label0 = size[1] .. "x" .. size[2] .. (integrated and " LibriMela" or "")
            local titles = {}
            for _, r in ipairs(root:rows()) do if r.section then titles[#titles + 1] = r.section end end
            T.eq(table.concat(titles, ","), "Libreria,Preferenze,Servizi e dati", label0)
            -- every page (the first and each category): no heading alone at the bottom, nothing too tall
            local ids = { false }
            for _, c in ipairs(More.CATEGORIES) do if not c.screen then ids[#ids + 1] = c.id end end
            for _, id in ipairs(ids) do
                if id then a:push(More.new(a, id)) end
                local sc = a:current()
                local rows = sc:rows()
                local label = label0 .. " " .. (id or "prima pagina")
                S.render(a)
                for p, list in ipairs(sc.page_rows) do
                    T.eq(rows[list[#list]].section, nil, label .. ": titolo isolato in fondo alla pagina " .. p)
                end
                for p = 1, sc.pages do
                    sc.page = p
                    a:rebuild()
                    local content = a[1][1][2]
                    T.ok(content[1]:getSize().h <= content:getSize().h + 2, label .. ": pagina " .. p .. " troppo alta")
                end
                if id then
                    T.ok(#rows > 1, label .. ": pagina vuota")
                    if id == "aspetto" then
                        local found = false
                        for _, r in ipairs(rows) do if r.section == "Modalità autonoma" then found = true end end
                        T.eq(found, integrated, label .. ": «Modalità autonoma» solo dentro LibriMela")
                    end
                    a:pop()
                end
            end
            a:close()
        end
    end
    S.SCREEN_W, S.SCREEN_H = saved_w, saved_h
    -- "Colori" says what it does
    T.contains((More.color_description(true, "gray")), "grigio")
    T.contains((More.color_description(true, "auto")), "colori")
    T.contains((More.color_description(false, "auto")), "solo toni di grigio")
end)

T.test("Scheda: pagine dei capitoli senza salti né doppioni (ordine, aggiornamento, dimensioni, vai al capitolo)", function()
    local model = require("tascabile/core/model")
    local test_ctx = new_context(T.tmpdir("ui-pages"))
    local lib = test_ctx.library
    local key = lib:upsert({ source = "mangaworld", id = "2278/berserk", title = "Berserk", kind = "manga",
        description = "Gatsu, il guerriero nero, combatte contro gli apostoli." }).key
    local function chapters(n)
        local list = {}
        for i = 1, n do list[i] = { id = "c" .. i, label = "Capitolo " .. i, number = i } end
        return model.normalize_chapters(list, "asc", "manga")
    end
    lib:set_chapters(key, chapters(403))
    lib:chapter_data(key).fetched_at = os.time()
    local a = App:new({ ctx = test_ctx })
    a:show()
    a:open_series(lib:get(key))
    local sc = a:current()
    local function check(label)
        S.render(a)
        local list = sc:chapters()
        local seen, prev_e = {}, 0
        for p = 1, sc:page_count() do
            local s, e = sc:page_range(p, #list)
            T.eq(s, prev_e + 1, label .. ": pagina " .. p .. " parte dal capitolo dopo")
            for i = s, e do
                T.ok(not seen[i], label .. ": doppione " .. i)
                seen[i] = true
            end
            prev_e = e
        end
        T.eq(prev_e, #list, label .. ": nessun capitolo mancante")
        -- the visible page shows exactly its rows and fits
        local s, e = sc:page_range(sc.page, #list)
        S.render(a)
        T.eq(#chapter_rows(a), e - s + 1, label .. ": righe mostrate")
        local content = a[1][1][2]
        T.ok(content[1]:getSize().h <= content:getSize().h + 2, label .. ": troppo alta")
    end
    check("iniziale")
    T.ok(sc.first_rows >= 3 and sc.rest_rows > sc.first_rows)
    sc:on_page(4)
    check("pagina 5")
    local first_id = sc.anchor_id
    -- data update: 10 new chapters; the chapter at the top stays on screen
    lib:set_chapters(key, chapters(413))
    sc.header_cache = nil
    a:refresh()
    check("dopo l'aggiornamento")
    local s = sc:page_range(sc.page, #sc:chapters())
    local e = select(2, sc:page_range(sc.page, #sc:chapters()))
    local list = sc:chapters()
    local found = false
    for i = s, e do if list[i].id == first_id then found = true end end
    T.ok(found, "il capitolo che si vedeva resta sullo schermo")
    -- order change
    sc:toggle_order()
    check("ordine invertito")
    sc:toggle_order()
    check("ordine ripristinato")
    -- resize (e.g. inside LibriMela's bars)
    a.dimen.h = 1200
    a:rebuild()
    check("altezza ridotta")
    a.dimen.h = S.SCREEN_H
    a:rebuild()
    -- go to chapter: lands on the page that shows it
    for _, n in ipairs({ 1, 2, 3, 4, 50, 250, 413 }) do
        sc:go_to("c" .. n)
        list = sc:chapters()
        local ps, pe = sc:page_range(sc.page, #list)
        local idx
        for i, ch in ipairs(list) do if ch.id == "c" .. n then idx = i end end
        T.ok(idx >= ps and idx <= pe, "vai al capitolo " .. n)
        T.contains(S.render(a), "▶")
    end
    -- in reading: shows the proposed chapter
    lib:set_progress(key, "c200", 3, 20)
    sc:show_current()
    list = sc:chapters()
    local ps, pe = sc:page_range(sc.page, #list)
    local idx
    for i, ch in ipairs(list) do if ch.id == "c200" then idx = i end end
    T.ok(idx >= ps and idx <= pe, "In lettura porta al capitolo 200")
    -- chapter states in words and marks
    local txt = S.render(a)
    T.contains(txt, "15%")
    T.contains(txt, "Vai al n. …")
    T.contains(txt, "IN LETTURA · 15%")
    a:close()
end)

T.test("Loghi: iniziali leggibili di giorno e in modalità notte, a colori (0.40.1, R1)", function()
    local Theme = require("tascabile/ui/theme")
    local Logos = require("tascabile/ui/logos")
    local Blitbuffer = require("ffi/blitbuffer")
    local ids = {}
    for id in pairs(Logos.INFO) do ids[#ids + 1] = id end
    ids[#ids + 1] = "sconosciuta"
    for _, inverted in ipairs({ false, true }) do
        local theme = Theme.new("mela", true, Blitbuffer, inverted)
        -- what the screen shows: in night mode it inverts what is painted
        local function shown(hex) return inverted and Theme.invert_hex(hex) or hex end
        for _, id in ipairs(ids) do
            local badge, letters = Logos.paint_colors(theme, id, "Sconosciuta")
            local label = id .. (inverted and " di notte" or " di giorno")
            T.eq(shown(badge), Logos.info(id, "Sconosciuta").color, label .. ": il quadratino nel suo colore")
            local ratio = Theme.contrast_ratio(shown(letters), shown(badge))
            T.ok(ratio >= 3, label .. ": iniziali " .. shown(letters) .. " su " .. shown(badge) .. ", contrasto " .. ratio)
            -- 0.40.3: the drawn widget uses those colours (the test checked only the function)
            local logo = Logos.widget(theme, id, 22, "Sconosciuta")
            S.render_painted(logo)
            T.eq(#S.blits, 1, label .. ": il quadratino si tinge")
            local blit = S.blits[1] or { color = {} }
            T.eq(blit.w, C.px(22), label .. ": tinto per tutto il lato")
            T.eq(blit.h, C.px(22))
            T.eq(string.format("#%02X%02X%02X", blit.color.r or 0, blit.color.g or 0, blit.color.b or 0), badge,
                label .. ": la tinta è quella di paint_colors")
            if inverted then
                -- the initials over the colour, in the ink of `letters`
                local fg = logo[2][1].fgcolor
                T.same(fg, Blitbuffer.gray(1 - Theme.luminance(letters) / 255), label .. ": iniziali nell'inchiostro di paint_colors")
            else
                -- holes in the tinted square: drawn in the background colour, out of the mask
                T.same(logo[1][1][1].fgcolor, theme.bg, label .. ": iniziali come buchi")
            end
        end
        local w = Logos.widget(theme, "anilist", 22)
        T.contains(S.render(w), "AL")
        T.eq(#w, inverted and 2 or 1, inverted and "di notte le iniziali sopra il colore" or "di giorno buchi nel colore")
        -- the tinted square takes its size from its content, as KOReader's FrameContainer
        -- does (0.40.1: a 1×0 content, no tint, white squares at night)
        local tinted = inverted and w[1] or w
        local content = tinted[1][1]:getSize()
        T.eq(content.w, C.px(22), "lato del contenuto del quadratino")
        T.eq(content.h, C.px(22))
    end
    T.eq(Logos.paint_colors(Theme.new("mela", false, Blitbuffer, true), "anilist"), nil, "bianco e nero: inchiostro")
end)

T.test("Fogli: il contenuto è largo quanto la cornice meno il bordo (0.40.3)", function()
    -- KOReader measures a FrameContainer from its content: with a 3 px border (C.px(1) on
    -- the Colorsoft) a content of card_w - 2 made rows overflow the right edge by 2 px
    T.ok(C.px(1) > 1, "bordo più spesso di 1 px, come sul Colorsoft")
    local a = App:new({ ctx = ctx })
    a:show()
    S.shown = {}
    a:menu("Prova", { { text = "Uno", callback = function() end }, { text = "Due", callback = function() end } })
    local w = S.last("buttons")
    T.ok(w and w.card, "foglio Mela")
    local main_w, cancel_w = w.card[1]:getSize().w, w.card[3]:getSize().w
    T.eq(main_w, cancel_w, "elenco e Annulla larghi uguali")
    T.ok(math.abs(main_w - (S.SCREEN_W - 2 * w.ox)) <= 1, "elenco largo quanto la scheda")
    S.shown = {}
    a:confirm("Testo di prova", "OK", function() end)
    local alert = S.last("confirm")
    T.ok(alert and alert.card, "avviso Mela")
    T.ok(math.abs(alert.card:getSize().w - (S.SCREEN_W - 2 * alert.ox)) <= 1, "avviso largo quanto la scheda")
    a:close()
end)

T.test("0.45.0: in Esplora il logo della fonte, l'iniziale finché non è arrivato", function()
    T.contains(ctx:source("mangaworld").icon_url or "", "/public/assets/seo/apple-icon-180x180.png")
    T.contains(ctx:source("atsu").icon_url or "", "/favicon/apple-touch-icon.png")
    T.contains(ctx:source("weebcentral").icon_url or "", "/static/images/apple-touch-icon.png")
    local real = ctx.covers.request
    local asked, ready = {}, false
    ctx.covers.request = function(c, url, referer, ...)
        if url == ctx:source("mangaworld").icon_url then
            asked[#asked + 1] = referer
            return ready and "/tmp/tascabile-logo-mw.png" or nil
        end
        return real(c, url, referer, ...)
    end
    local a = App:new({ ctx = ctx })
    a:show()
    S.texts, S.images = {}, {}
    local txt = S.render(a)
    T.ok(#asked > 0, "il logo è chiesto alla scheda della fonte")
    T.eq(asked[1], "https://www.mangaworld.me/", "con il sito come referer")
    T.ok(not table.concat(S.images, "\n"):find("tascabile-logo-mw", 1, true), "non ancora arrivato: nessuna immagine")
    T.contains(txt, "MangaWorld")
    -- arrived: the image instead of the initial
    ready = true
    a:refresh()
    S.texts, S.images = {}, {}
    S.render(a)
    T.contains(table.concat(S.images, "\n"), "tascabile-logo-mw.png", "il logo al posto dell'iniziale")
    ctx.covers.request = real
    a:close()
end)

T.test("Senza LibriMela, Novità si apre sopra Esplora con la freccia indietro (0.40.1, R2)", function()
    local a = App:new({ ctx = ctx })
    a:show()
    T.eq(a.tab, "explore")
    a:open_section("updates")
    T.eq(a.tab, "explore", "Esplora resta la scheda accesa")
    T.eq(#a:stack(), 2, "Novità come pagina sopra Esplora")
    T.contains(S.render(a), "Novità", "S-07: la pagina si chiama come la voce")
    local images = table.concat(S.images, "\n")
    T.contains(images, "back.svg", "freccia indietro")
    T.ok(not images:find("close.svg", 1, true), "niente X che chiude Tascabile")
    S.tap(a, "back.svg")
    T.ok(not a.closed, "Tascabile resta aperto")
    T.eq(#a:stack(), 1)
    a:open_section("more")
    T.eq(a.tab, "more", "Altro resta una scheda")
    a:close()
end)

T.test("Raccolte: rinomina ed elimina da Altro; colonne dei cataloghi in Aspetto (0.40.1, R5, R6)", function()
    local More = require("tascabile/ui/screens/more")
    local lib = ctx.library
    local key = "mangaworld:2278/berserk"
    lib:create_collection("Prova R5")
    lib:set_in_collection(key, "Prova R5", true)
    local a = App:new({ ctx = ctx })
    a:show()
    a:switch("more")
    local root = a:current()
    local found
    for _, r in ipairs(root:rows()) do if r.title == "Raccolte" then found = r end end
    T.ok(found, "riga Raccolte in Altro")
    local menus, notices = {}, {}
    a.menu = function(_, title, items) menus[#menus + 1] = { title = title, items = items } end
    a.notice = function(_, text) notices[#notices + 1] = text end
    a.prompt = function(_, _, value, _, _, on_ok) T.eq(value, "Prova R5") on_ok("  Rinominata R5 ") end
    local asked
    a.confirm = function(_, text, _, on_ok, opts) asked = { text = text, title = opts and opts.title } on_ok() end
    found.callback()
    local function pick(label)
        for _, it in ipairs(menus[#menus].items) do if it.text == label then return it.callback() end end
        error("voce mancante: " .. label)
    end
    pick("Prova R5")
    pick("Rinomina…")
    T.ok(lib:get(key).collections["Rinominata R5"], "la serie segue il nome nuovo")
    T.eq(lib:get(key).collections["Prova R5"], nil)
    T.contains(notices[#notices], "rinominata")
    T.eq(select(2, lib:rename_collection("Rinominata R5", "")), "nome non valido")
    -- 0.40.4 (Q4): the limit counts characters, not bytes
    local accented = string.rep("è", 50)
    T.eq(#accented, 100, "50 lettere accentate sono 100 byte")
    T.ok(lib:rename_collection("Rinominata R5", accented), "50 caratteri: accettato")
    T.ok(lib:get(key).collections[accented])
    T.ok(lib:rename_collection(accented, "Rinominata R5"))
    local long_ok, long_err = lib:rename_collection("Rinominata R5", string.rep("à", 61))
    T.eq(long_ok, nil)
    T.eq(long_err, "nome troppo lungo (max 60 caratteri)")
    T.eq(select(2, lib:create_collection(string.rep("a", 61))), "nome troppo lungo (max 60 caratteri)")
    T.ok(lib:create_collection(string.rep("ù", 60)), "60 caratteri: il massimo")
    lib:delete_collection(string.rep("ù", 60))
    T.eq(select(2, lib:create_collection("   ")), "nome non valido", "vuoto: non valido")
    -- 0.40.5 (N1): bytes outside a valid UTF-8 sequence count one each
    local text = require("tascabile/util/text")
    T.eq(text.char_count("a" .. ("\191"):rep(1000)), 1001)
    T.eq(text.char_count(("\128"):rep(300)), 300)
    T.eq(text.char_count("è\195"), 2, "sequenza troncata: il byte conta da solo")
    T.eq(text.char_count("\195a"), 2, "inizio senza continuazione: la lettera dopo non si perde")
    T.eq(text.char_count("\240\159\141"), 3, "emoji troncata: tre byte, tre caratteri")
    T.eq(text.char_count("città 日本 🍎"), 10)
    T.eq(select(2, lib:create_collection("a" .. ("\191"):rep(1000))), "nome troppo lungo (max 60 caratteri)")
    T.eq(select(2, lib:create_collection(("\128"):rep(300))), "nome troppo lungo (max 60 caratteri)")
    -- 0.40.3: a name already used is refused, even with spaces around it (M3)
    lib:create_collection("Altra R5")
    local ok_dup, err_dup = lib:rename_collection("Rinominata R5", "  Altra R5 ")
    T.eq(ok_dup, nil, "nome già usato")
    T.eq(err_dup, "esiste già")
    local count = 0
    for _, n in ipairs(lib:collections()) do if n == "Altra R5" or n == "Rinominata R5" then count = count + 1 end end
    T.eq(count, 2, "nessun doppione, la raccolta resta con il suo nome")
    T.ok(lib:get(key).collections["Rinominata R5"], "la serie resta nella sua raccolta")
    lib:delete_collection("Altra R5")
    root:collection_actions("Rinominata R5")
    asked = nil
    pick("Elimina")
    T.eq(asked, nil, "S-03: «Elimina raccolta» senza conferma")
    T.contains(notices[#notices], "Raccolta eliminata")
    T.eq(lib:get(key).collections["Rinominata R5"], nil, "tolta dalla serie")
    T.ok(lib:get(key).in_library, "la serie resta nella Libreria")
    for _, name in ipairs(lib:collections()) do T.ok(name ~= "Rinominata R5") end
    -- R6: the catalogues' columns, back in Aspetto
    local saved_cols = ctx.settings:get("library_columns")
    a:push(More.new(a, "aspetto"))
    local cols
    for _, r in ipairs(a:current():rows()) do if r.title == "Colonne dei cataloghi" then cols = r end end
    T.ok(cols, "colonne dei cataloghi in Aspetto")
    cols.callback()
    pick("4")
    T.eq(ctx.settings:get("library_columns"), 4)
    ctx.settings:set("library_columns", saved_cols)
    a:close()
end)

T.test("Icone: tema chiaro invertito dallo schermo (LibriMela di notte) senza quadrati chiari", function()
    local C = require("tascabile/ui/components")
    local i1 = C.icon({ screen_inverted = true }, "search", 20)
    T.eq(i1.original_in_nightmode, false, "l'icona la inverte lo schermo, come lo sfondo")
    T.eq(i1.invert, nil, "mai invertita da Tascabile")
    local i2 = C.icon({ screen_inverted = false }, "search", 20)
    T.eq(i2.original_in_nightmode, true, "di giorno com'era")
    T.eq(i2.invert, nil)
end)

T.test("LibriMela MINOR 6: dentro un libro i fogli usano i mattoni con available(), le barre no", function()
    local LM = require("tascabile/ui/librimela")
    local Sheet = require("tascabile/ui/sheet")
    local saved = package.loaded[LM.MODULE]
    local menus = 0
    local function fake(minor)
        local api = { API_VERSION = 1, MINOR = minor, attach = function() end,
            active = function() return false end, -- in the reader: LibriMela's bars are not there
            available = function() return true end,
            menu = function() menus = menus + 1 return {} end }
        for _, f in ipairs({ "largeTitle", "groupCaption", "searchField", "group", "segmented", "roundButton" }) do
            api[f] = function() return {} end
        end
        return api
    end
    local ok, err = pcall(function()
        package.loaded[LM.MODULE] = fake(6)
        T.eq(LM.api(), nil, "barre e schede: sempre active()")
        T.ok(LM.blocks(), "mattoni: available() con la MINOR 6")
        T.eq(Sheet.mode(), "librimela")
        Sheet.menu("Capitolo finito", { { text = "Capitolo successivo", callback = function() end } }, { now = true })
        S.flush()
        T.eq(menus, 1, "il foglio «Capitolo finito» è quello di LibriMela")
        -- «Apri Tascabile» from the reader: a window of its own (not attached), in
        -- Tascabile's style: its sheets are Tascabile's too, one look per window
        local style = ctx.settings:get("style")
        ctx.settings:set("style", "libreria")
        local a = App:new({ ctx = ctx })
        a:show()
        T.ok(not a.integrated, "finestra non agganciata")
        T.ok(Sheet.mode() ~= "librimela", "fogli nello stile della finestra")
        a:close()
        S.flush()
        T.eq(Sheet.mode(), "librimela", "finestra chiusa: di nuovo i fogli di LibriMela")
        ctx.settings:set("style", style)
        -- LibriMela 4.10.13 or older (MINOR 5): as before, nothing of LibriMela in the reader
        package.loaded[LM.MODULE] = fake(5)
        T.eq(LM.blocks(), nil)
        T.ok(Sheet.mode() ~= "librimela")
    end)
    package.loaded[LM.MODULE] = saved
    assert(ok, err)
end)

T.test("LibriMela (UI Integration API 1): barre, stile, menu e schede; senza LibriMela niente cambia", function()
    local LM = require("tascabile/ui/librimela")
    local saved = package.loaded[LM.MODULE]
    -- no LibriMela: Tascabile's own window, its own bottom bar
    package.loaded[LM.MODULE] = nil
    T.eq(LM.available(), false)
    local a0 = App:new({ ctx = ctx })
    a0:show()
    T.eq(a0.integrated, nil, "senza LibriMela: finestra propria")
    local txt0 = S.render(a0)
    T.contains(txt0, "Altro", "barra di Tascabile: Esplora · Altro")
    T.contains(txt0, "Per Libreria e Cronologia attiva LibriMela")
    a0:close()
    -- another API version or LibriMela not active: ignored
    package.loaded[LM.MODULE] = { API_VERSION = 2, active = function() return true end, attach = function() end }
    T.eq(LM.available(), false, "versione diversa: ignorata")
    -- 0.40.4 (R8): LibriMela on with another API version: «update LibriMela», not «turn it on»
    local UPDATE = "Aggiorna LibriMela (serve la 4.x con UI API 1)"
    T.ok(LM.refused(), "LibriMela acceso con un'altra UI API")
    local a2 = App:new({ ctx = ctx })
    a2:show()
    T.eq(a2.integrated, nil, "versione diversa: finestra propria")
    local txt2 = S.render(a2)
    T.contains(txt2, UPDATE, "Esplora chiede di aggiornare LibriMela")
    T.ok(not txt2:find("attiva LibriMela", 1, true), "non «attiva LibriMela»")
    a2:switch("more")
    T.contains(S.render(a2), UPDATE, "anche Altro")
    a2:close()
    -- same API version but attach fails: refused too
    package.loaded[LM.MODULE] = { API_VERSION = 1, active = function() return true end,
        attach = function() error("UI API diversa") end }
    T.eq(LM.refused(), false, "versione giusta: la decide attach")
    local a3 = App:new({ ctx = ctx })
    local logger, warned = require("logger"), {}
    local saved_warn = logger.warn
    logger.warn = function(...) warned[#warned + 1] = table.concat({ tostring(select(1, ...)), tostring(select(2, ...)) }, " ") end
    a3:show()
    logger.warn = saved_warn
    T.eq(a3.lm_refused, true, "attach rifiutato")
    T.ok(warned[1] and warned[1]:find("non ha accettato", 1, true) and warned[1]:find("UI API diversa", 1, true),
        "errore di attach nel registro")
    -- 0.40.5 (N2): the API is already 1, so not «update» but «restart», error in the log
    local txt3 = S.render(a3)
    T.contains(txt3, "LibriMela non ha accettato Tascabile: riavvia KOReader")
    T.ok(not txt3:find("Aggiorna LibriMela", 1, true), "non chiede di aggiornare")
    a3:close()
    package.loaded[LM.MODULE] = { API_VERSION = 2, active = function() return false end, attach = function() end }
    T.eq(LM.refused(), false, "LibriMela spento: «attiva LibriMela»")
    package.loaded[LM.MODULE] = { API_VERSION = 1, active = function() return false end, attach = function() end }
    T.eq(LM.available(), false, "LibriMela non attivo: ignorato")
    package.loaded[LM.MODULE] = { API_VERSION = 1, active = function() error("x") end, attach = function() end }
    T.eq(LM.available(), false, "errore di LibriMela: ignorato")
    -- fake LibriMela
    local log = { attach = 0, update = 0, menus = {}, tabs = {} }
    local api = {
        API_VERSION = 1,
        active = function() return true end,
        attach = function(window, o)
            log.attach = log.attach + 1
            log.opts = o
            T.eq(o.root, window.root, "contenuto di Tascabile dentro le barre")
            return { x = 0, y = 36, w = S.SCREEN_W, h = S.SCREEN_H - 110 }
        end,
        update = function() log.update = log.update + 1; return true end,
        setTab = function(_, id) log.tabs[#log.tabs + 1] = id; return true end,
        tokens = function() return { colors = { bg = "#FFFFFF", text = "#000000", text2 = "#555555", rule = "#D6D6D6",
            accent = "#000000", on_accent = "#FFFFFF", fill = "#EFEFEF", track = "#D6D6D6" },
            fonts = { serif_bold = "SourceSerif4-Bold.ttf" } } end,
        menu = function(o) log.menus[#log.menus + 1] = o; return {} end,
    }
    package.loaded[LM.MODULE] = api
    T.eq(LM.available(), true)
    T.eq(LM.tab_for("home"), "home")
    T.eq(LM.tab_for("library"), "library")
    T.eq(LM.tab_for(nil), "explore")
    -- opened by main.lua: one build only, already between LibriMela's bars
    local Explore = require("tascabile/ui/screens/explore")
    local build, heights = Explore.build, {}
    Explore.build = function(this, w, h) heights[#heights + 1] = h return build(this, w, h) end
    local once = App:new({ ctx = ctx, build_on_show = true })
    T.eq(#heights, 0, "niente schermate prima di App:show")
    T.ok(pcall(once.root.getSize, once.root), "la radice si può misurare")
    once:show()
    Explore.build = build
    T.eq(#heights, 1, "Esplora costruita una volta sola")
    T.ok(heights[1] < S.SCREEN_H - 110)
    T.contains(S.render(once), "Novità")
    once:refresh()
    once:close()
    log.attach = 0
    local a = App:new({ ctx = ctx })
    a:show()
    T.eq(log.attach, 1)
    T.eq(log.opts.tab, "explore", "aperto da Esplora: scheda Esplora accesa")
    T.eq(a.integrated, true)
    T.eq(a.host, "librimela")
    T.eq(a.tab, "explore", "niente Home di Tascabile: si apre su Esplora")
    T.eq(C.style.id, "librimela")
    T.eq(C.style.title_font, "SourceSerif4-Bold.ttf", "titoli con il serif di LibriMela")
    T.eq(a.theme.id, "librimela")
    T.eq(a.content_h, S.SCREEN_H - 110, "spazio tra le barre di LibriMela")
    local txt = S.render(a)
    T.contains(txt, "Novità", "le sezioni di Tascabile come righe di Esplora")
    T.ok(not txt:find("Libreria di Tascabile", 1, true), "niente Libreria propria (0.40.0)")
    T.ok(not txt:find("Per Libreria e Cronologia", 1, true), "dentro LibriMela non serve dirlo")
    T.ok(log.update > 0, "barre di LibriMela aggiornate a ogni ridisegno")
    -- context menu: LibriMela's action sheet, on the next tick
    a:menu("Ordina", { { text = "Titolo", callback = function() end } })
    S.flush()
    T.eq(#log.menus, 1)
    T.eq(log.menus[1].title, "Ordina")
    T.eq(log.menus[1].items[1].text, "Titolo")
    -- sheet refused: KOReader's dialog
    api.menu = function() return nil end
    a:menu("Ordina", { { text = "Titolo" } })
    S.flush()
    local nd = S.last("buttons")
    T.ok(nd ~= nil and nd.title == "Ordina", "menu nativo se il foglio non si apre")
    api.menu = function(o) log.menus[#log.menus + 1] = o; return {} end
    -- tabs: Esplora stays in Tascabile, the lit tab closes it
    a:switch("more")
    T.eq(log.opts.on_tab("explore"), true)
    T.eq(a.tab, "explore")
    T.eq(log.tabs[#log.tabs], "explore")
    T.eq(log.opts.on_tab("home"), false, "le altre schede le gestisce LibriMela")
    -- Altro › Aspetto: no style or theme (0.40.0)
    a:switch("more")
    for _, r in ipairs(require("tascabile/ui/screens/more").new(a, "aspetto"):rows()) do
        T.ok(not (r.title or ""):find("Stile", 1, true) and not (r.title or ""):find("Tema", 1, true), tostring(r.title))
    end
    -- night mode switched by LibriMela (API MINOR 1): the theme follows the screen
    local screen = require("device").screen
    local saved_night = screen.night_mode
    screen.night_mode = true
    T.eq(type(log.opts.on_refresh), "function", "on_refresh passato a LibriMela")
    log.opts.on_refresh()
    T.eq(a.theme.screen_inverted, true, "notte di LibriMela: icone invertite con lo schermo")
    T.eq(a.theme.night, nil, "palette chiara, la inverte lo schermo")
    screen.night_mode = saved_night
    log.opts.on_refresh()
    T.eq(a.theme.screen_inverted, false)
    log.opts.on_reselect()
    T.eq(a.closed, true, "scheda accesa: si torna a LibriMela")
    -- opened from LibriMela's Libreria: that tab lit
    local b = App:new({ ctx = ctx })
    b.origin = "library"
    b:show()
    T.eq(log.opts.tab, "library")
    T.eq(b.tab, "explore", "la base è Esplora (0.40.0)")
    b:close()
    -- the Content API always says "library"; LibriMela's own origin wins
    local h = App:new({ ctx = ctx })
    h.origin, h.host_origin = "library", "home"
    h:show()
    T.eq(log.opts.tab, "home", "aperto dalla Home di LibriMela: Home accesa")
    h:close()
    -- attach refused: Tascabile's own window
    api.attach = function() return nil end
    local c = App:new({ ctx = ctx })
    c:show()
    T.eq(c.integrated, nil)
    c:close()
    -- the same with the screens built at App:show, and without LibriMela at all
    for _, module in ipairs({ api, false }) do
        package.loaded[LM.MODULE] = module or nil
        local d = App:new({ ctx = ctx, build_on_show = true })
        d:show()
        T.eq(d.integrated, nil)
        T.contains(S.render(d), "Novità")
        d:close()
    end
    package.loaded[LM.MODULE] = api
    -- palette from tokens, invalid colours replaced by the fallback
    local fallback = { bg = "#EDEDED", text = "#262626", text2 = "#5C5C5C", accent = "#6F7B62", on_accent = "#FFFFFF",
        surface = "#E0E0E0", separator = "#BDBDBD", card = "#F7F7F7" }
    local pal = LM.palette({ colors = { bg = "#FFFFFF", text = "rosso" } }, fallback)
    T.eq(pal.bg, "#FFFFFF")
    T.eq(pal.text, fallback.text)
    T.eq(LM.title_font({ fonts = {} }), nil)
    package.loaded[LM.MODULE] = saved
    require("tascabile/ui/components").set_style(require("tascabile/ui/style").DEFAULT)
end)

T.test("Mela: componenti del design system (misure e tocchi)", function()
    local theme = app.theme
    local w = 1272
    local picked
    local items = { { id = "a", label = "Libreria" }, { id = "b", label = "Raccolte" } }
    local seg = C.segmented(theme, w - 36, items, "a", function(id) picked = id end)
    T.eq(seg:getSize().w, w - 36)
    T.eq(picked, nil)
    T.eq(C.round_button(theme, "back", function() end):getSize().w, C.px(C.ROUND))
    local with_count = C.round_button(theme, "download", function() end, { count = 3 })
    T.ok(with_count:getSize().w > C.px(C.ROUND), "badge accanto al pulsante")
    local header = C.large_header(theme, w, { title = "Libreria", segments = items, active = "a",
        on_tab = function() end, close = function() end,
        actions = { { icon = "search", callback = function() end } } })
    T.ok(header:getSize().w <= w, "intestazione entro lo schermo")
    local plain = C.large_header(theme, w, { back = function() end })
    T.ok(plain:getSize().h < header:getSize().h, "senza titolo né sezioni è più bassa")
    local inner = C.group_inner_w(w)
    local group = C.group(theme, w, { C.row(theme, inner, { title = "Tema", right = "Mela" }),
        C.row(theme, inner, { title = "Stile", right = "Libreria" }) })
    T.ok(group:getSize().w <= w, "gruppo entro lo schermo")
    T.eq(C.search_field(theme, w - 36, "Cerca titoli", function() end):getSize().w, w - 36)
    T.eq(C.upper("Modalità autonoma"), "MODALITÀ AUTONOMA")
end)

T.test("LibriMela 1.2 (alpha.13): Esplora con i mattoni di LibriMela; senza, quelli di Tascabile", function()
    local LM = require("tascabile/ui/librimela")
    local saved = package.loaded[LM.MODULE]
    local calls = {}
    local function block(name, label)
        calls[#calls + 1] = name
        return C.text(app.theme, "LM:" .. name .. ":" .. tostring(label), 16)
    end
    local api = {
        API_VERSION = 1, MINOR = 2,
        active = function() return true end,
        attach = function() return { x = 0, y = 36, w = S.SCREEN_W, h = S.SCREEN_H - 110 } end,
        update = function() return true end,
        setTab = function() return true end,
        tokens = function() return { colors = {}, fonts = {} } end,
        menu = function() return {} end,
        largeTitle = function(text) return block("largeTitle", text) end,
        groupCaption = function(label) return block("groupCaption", label) end,
        searchField = function(o) return block("searchField", o.placeholder) end,
        group = function(o) return block("group", o.rows[1].label) end,
        segmented = function(o) return block("segmented", o.selected) end,
        roundButton = function(o) return block("roundButton", o.icon) end,
    }
    -- LibriMela alpha.12 (MINOR 1): no blocks
    package.loaded[LM.MODULE] = setmetatable({ MINOR = 1 }, { __index = api })
    T.eq(LM.blocks(), nil, "MINOR 1: niente mattoni")
    package.loaded[LM.MODULE] = api
    T.ok(LM.blocks() == LM.safe(api), "MINOR 2: mattoni disponibili (attraverso l'involucro protetto)")
    local a = App:new({ ctx = ctx })
    a:show()
    a:switch("explore")
    local txt = S.render(a)
    T.contains(txt, "LM:largeTitle:Esplora", "titolo grande di LibriMela")
    -- navigation: LibriMela's bottom bar, no section tabs (they doubled it)
    T.eq(txt:find("LM:segmented", 1, true), nil, "niente schede Libreria · Novità · Esplora · Altro")
    T.eq(txt:find("Altro", 1, true), nil, "nessuna scheda doppia")
    -- 0.44.0: the sources as cards, the search in all sources, Novità from «Le tue serie qui»
    ctx.settings:set("explore_source", "mangaworld")
    txt = S.render(a)
    T.contains(txt, "LM:searchField:Cerca in tutte le fonti", "campo di ricerca di LibriMela")
    T.contains(txt, "MangaWorld")
    T.contains(txt, "Manga · Italiano", "tipo e lingua (§22)")
    T.contains(txt, C.upper("Le tue serie qui"))
    T.contains(txt, C.upper("Cataloghi di MangaWorld"))
    T.eq(txt:find("LM:roundButton:search", 1, true), nil, "niente lente doppia sopra il campo")
    T.eq(txt:find("Per Libreria e Cronologia", 1, true), nil, "dentro LibriMela non serve")
    S.tap(a, "Novità ›")
    T.eq(a:current().title, "Novità", "Novità si apre come pagina")
    T.eq(#a:stack(), 2, "sopra Esplora, con indietro")
    T.eq(a.tab, "explore", "Novità non cambia scheda")
    a:pop()
    T.eq(#a:stack(), 1)
    S.tap(a, "Più letti")
    T.eq(a:current().title, "Più letti", "il riquadro apre il catalogo")
    a:pop()
    S.tap(a, "MangaWorld")
    T.eq(a:current().source.id, "mangaworld", "la scheda già scelta apre la fonte")
    a:pop()
    -- a block that fails (nil): Tascabile's own widget, nothing missing
    api.searchField = function() return nil end
    api.group = function() return nil end
    txt = S.render(a)
    T.contains(txt, "Cerca in tutte le fonti", "campo di Tascabile al posto del mattone mancante")
    T.contains(txt, "MangaWorld")
    a:close()
    package.loaded[LM.MODULE] = saved
    C.set_style(require("tascabile/ui/style").DEFAULT)
end)

T.test("Fogli: Mela, nativo e LibriMela 1.2 con gli stessi campi (menu, conferme, avvisi)", function()
    local Sheet = require("tascabile/ui/sheet")
    local LM = require("tascabile/ui/librimela")
    local Style = require("tascabile/ui/style")
    local function is_shown(w) for _, x in ipairs(S.shown) do if x == w then return true end end return false end
    C.set_style("libreria")
    T.eq(Sheet.mode(), "mela")
    local picked
    local sheet = Sheet.menu("Ordina", {
        { text = "Titolo", callback = function() picked = "titolo" end },
        { text = "✓ Recenti", callback = function() picked = "recenti" end },
    }, { app = app })
    S.flush() -- opened on the next UIManager tick, like every dialog
    T.ok(is_shown(sheet), "foglio aperto")
    T.eq(sheet.kind, "buttons", "stessi campi di ButtonDialog")
    local txt = S.render(sheet)
    for _, needle in ipairs({ "Ordina", "Titolo", "Recenti", "Annulla" }) do T.contains(txt, needle) end
    T.eq(txt:find("✓", 1, true), nil, "la spunta è un'icona, non un carattere")
    S.tap(sheet, "Titolo")
    S.flush()
    T.eq(picked, "titolo")
    T.ok(not is_shown(sheet), "il foglio si chiude dopo la scelta")
    -- confirm: ok_callback and «Annulla» → on_cancel
    local confirmed, cancelled = false, false
    local box = Sheet.confirm("Eliminare i capitoli letti?", "Elimina", function() confirmed = true end,
        { app = app, on_cancel = function() cancelled = true end })
    T.eq(box.kind, "confirm")
    T.contains(S.render(box), "Elimina")
    box.ok_callback()
    T.ok(confirmed, "ok_callback esegue l'azione")
    box = Sheet.confirm("Di nuovo?", "Sì", function() end, { app = app, on_cancel = function() cancelled = true end })
    S.flush()
    S.tap(box, "Annulla")
    S.flush()
    T.ok(cancelled, "«Annulla» chiama on_cancel")
    -- very long text (release notes): it scrolls, the buttons stay on screen
    local long = {}
    for i = 1, 120 do long[i] = "• Novità numero " .. i .. " con una descrizione abbastanza lunga da andare a capo." end
    local installed, dropped = false, false
    box = Sheet.confirm(table.concat(long, "\n"), "Installa", function() installed = true end,
        { app = app, title = "Aggiornamento disponibile", on_cancel = function() dropped = true end })
    T.ok(box.scroll, "testo scorrevole")
    T.ok(box.card:getSize().h <= S.SCREEN_H, "la scheda sta nello schermo: " .. box.card:getSize().h)
    T.contains(S.render(box), "Installa")
    S.flush()
    S.tap(box, "Annulla")
    S.flush()
    T.ok(dropped and not installed, "«Annulla» raggiungibile")
    -- timed notice: closes by itself
    local note = Sheet.message("Fatto", 2, { app = app })
    T.eq(note.kind, "info")
    S.flush()
    T.ok(not is_shown(note), "l'avviso a tempo si chiude da solo")
    -- a style saved by an older version (Scaffale, gone in 0.40.0) is Mela: the same sheets
    C.set_style("scaffale")
    T.eq(C.style.id, "libreria")
    T.eq(Sheet.mode(), "mela")
    T.eq(Sheet.menu("Ordina", { { text = "Titolo", callback = function() end } }, { app = app }).kind, "buttons")
    T.eq(Sheet.confirm("Ok?", "Sì", function() end, { app = app }).kind, "confirm")
    -- inside LibriMela 1.2: its action sheet (api.menu)
    local saved = package.loaded[LM.MODULE]
    local got
    local api = { API_VERSION = 1, MINOR = 2, active = function() return true end, attach = function() return {} end,
        menu = function(spec) got = spec return {} end }
    for _, f in ipairs({ "largeTitle", "groupCaption", "searchField", "group", "segmented", "roundButton" }) do
        api[f] = function() return nil end
    end
    package.loaded[LM.MODULE] = api
    T.eq(Sheet.mode(), "librimela")
    Sheet.menu("Ordina", { { text = "Titolo", callback = function() end } }, { app = app })
    S.flush()
    T.ok(got and got.title == "Ordina" and got.items[1].text == "Titolo", "menu passato a api.menu")
    -- T-01 (LM-020): the whole title; LibriMela's sheet wraps a long one in its card
    local long_title = "Stile dell'interfaccia (cambia anche tema e vista della libreria)"
    Sheet.menu(long_title, { { text = "Mela", callback = function() end } }, { app = app })
    S.flush()
    T.eq(got.title, long_title, "titolo lungo intero, senza «…»")
    -- api.menu that fails: Tascabile's own sheet, nothing lost
    api.menu = function() error("rotto") end
    local fallback = Sheet.menu("Ordina", { { text = "Titolo", callback = function() end } }, { app = app })
    S.flush()
    T.ok(fallback or S.last("buttons"), "ripiego sul foglio di Tascabile")
    package.loaded[LM.MODULE] = saved
    C.set_style(Style.DEFAULT)
end)

T.test("Componenti: segni di stato dei capitoli e interruttori", function()
    local theme = app.theme
    for _, kind in ipairs({ "read", "started", "new", "unread", "selected", "unselected", "current", "error", "running", "paused" }) do
        local w = C.state_mark(theme, kind, C.px(24))
        T.ok(w and w:getSize().w > 0, "segno " .. kind)
    end
    local on, off = C.switch(theme, true), C.switch(theme, false)
    T.eq(on:getSize().w, off:getSize().w, "interruttori della stessa misura")
    T.ok(on:getSize().h >= C.px(24), "interruttore abbastanza grande per il tocco")
end)

T.test("Trama e dettagli: testo lungo a pagine con il pager, dettagli in gruppo", function()
    local Details = require("tascabile/ui/screens/details")
    local long = string.rep("Una trama molto lunga che non entra in una sola pagina dello schermo. ", 120)
    local screen = Details.new(app, { title = "Prova", description = long, author = "Autore", genres = { "Azione", "Drammatico" },
        status = "In corso", kind = "manga", source = "mangaworld" }, ctx:source("mangaworld"))
    app:push(screen)
    local txt = screen_text()
    T.contains(txt, "Trama")
    T.ok(screen.pages and screen.pages > 1, "trama su più pagine")
    T.contains(txt, "Pagina 1 di " .. screen.pages)
    screen:on_page(1)
    T.eq(screen.page, 2, "pagina successiva")
    local seen_details = false
    for _ = 2, screen.pages do
        if screen_text():find("Autore", 1, true) then seen_details = true end
        screen:on_page(1)
    end
    T.ok(seen_details or screen_text():find("Autore", 1, true), "dettagli dopo la trama")
    assert_fits("trama")
    app:pop()
end)

T.test("LibriMela 1.1 o assente: Esplora integrata con i gruppi Mela di Tascabile, stesse sezioni", function()
    local LM = require("tascabile/ui/librimela")
    local saved = package.loaded[LM.MODULE]
    -- alpha.12 (MINOR 1): integration without blocks
    package.loaded[LM.MODULE] = { API_VERSION = 1, MINOR = 1, active = function() return true end,
        attach = function() return { x = 0, y = 36, w = S.SCREEN_W, h = S.SCREEN_H - 110 } end,
        update = function() return true end, setTab = function() return true end,
        tokens = function() return { colors = {}, fonts = {} } end }
    T.eq(LM.blocks(), nil)
    local a = App:new({ ctx = ctx })
    a:show()
    a:switch("explore")
    local txt = S.render(a)
    T.contains(txt, "Novità", "sezioni di Tascabile anche senza mattoni")
    T.ok(not txt:find("Libreria di Tascabile", 1, true), "niente Libreria propria (0.40.0)")
    T.ok(not txt:find("Cronologia", 1, true), "niente Cronologia propria (0.40.0)")
    T.contains(txt, "MangaWorld")
    S.tap(a, "Novità")
    T.eq(#a:stack(), 2, "Novità come pagina con indietro")
    a:close()
    package.loaded[LM.MODULE] = saved
    C.set_style(require("tascabile/ui/style").DEFAULT)
end)

T.test("Ridisegno raggruppato: una richiesta per un'altra schermata non blocca quella visibile", function()
    local other = { title = "Altra", build = function() return C.hspace(1) end }
    local current = app:current()
    local rebuilds = 0
    local orig = app.rebuild
    app.rebuild = function(self) rebuilds = rebuilds + 1 return orig(self) end
    app:refresh_soon(other)   -- e.g. a cover of a screen no longer visible
    app:refresh_soon(current) -- e.g. the Download queue changing
    S.flush()
    app.rebuild = orig
    T.ok(rebuilds >= 1, "la schermata visibile viene ridisegnata")
end)

T.test("Download: «Sul dispositivo» elenca anche le serie scaricate non in libreria", function()
    local lib = ctx.library
    lib:upsert({ source = "mangaworld", id = "777/solo", key = "mangaworld:777/solo", title = "Solo scaricata", kind = "manga" })
    local entry = lib:get("mangaworld:777/solo")
    entry.downloaded_count = 2
    T.ok(not entry.in_library, "non in libreria")
    local found = false
    for _, e in ipairs(lib:with_downloads()) do if e.key == entry.key then found = true end end
    T.ok(found, "with_downloads la include")
    local Downloads = require("tascabile/ui/screens/downloads")
    app:push(Downloads.new(app))
    T.contains(screen_text(), "Solo scaricata")
    assert_fits("download")
    app:pop()
    entry.downloaded_count = 0
end)

T.test("LibriMela 1.3 (4.1.0): mattoni nuovi usati se presenti; con la 1.2 i componenti di Tascabile", function()
    local LM = require("tascabile/ui/librimela")
    local Sheet = require("tascabile/ui/sheet")
    local saved = package.loaded[LM.MODULE]
    local calls = {}
    local function block(name)
        return function(o)
            calls[name] = o or true
            local w = C.text(app.theme, "LM13:" .. name, 14)
            w.kind = (name == "confirm" and "confirm") or ((name == "alert" or name == "toast") and "info") or (name == "input" and "input") or nil
            return w
        end
    end
    local api = { API_VERSION = 1, MINOR = 3, active = function() return true end,
        attach = function() return { x = 0, y = 36, w = S.SCREEN_W, h = S.SCREEN_H - 110 } end,
        update = function() return true end, setTab = function() return true end,
        tokens = function() return { colors = {}, fonts = {} } end, menu = function() return {} end }
    for _, f in ipairs({ "largeTitle", "groupCaption", "searchField", "group", "segmented", "roundButton",
        "switch", "progressBar", "emptyState", "errorState", "backButton", "confirm", "alert", "toast", "input" }) do
        api[f] = block(f)
    end
    package.loaded[LM.MODULE] = api
    C.set_style("librimela")
    local theme = app.theme
    local toggled = false
    C.switch(theme, true, function() toggled = true end)
    T.ok(calls.switch and calls.switch.on == true, "switch di LibriMela")
    calls.switch.on_change(false)
    T.ok(toggled, "on_change passa all'azione della riga")
    C.progress(theme, 200, 6, 0.4)
    T.eq(calls.progressBar and calls.progressBar.value, 0.4, "progressBar")
    C.error_state(theme, 600, 800, { kind = "timeout", message = "lenta" }, { retry = function() end })
    T.ok(calls.errorState and calls.errorState.title == "La fonte non risponde", "errorState con il titolo per tipo")
    calls.emptyState = nil
    C.error_state(theme, 600, 800, { kind = "offline", message = "x" }, { retry = function() end, library = function() end })
    T.eq(calls.emptyState, nil, "con due azioni resta lo stato di Tascabile")
    C.large_header(theme, 600, { title = "Pagina", back = function() end })
    T.ok(calls.backButton, "backButton a chevron")
    calls.roundButton = nil
    local counted = C.round_button(theme, "search", function() end, { count = 294 })
    T.eq(calls.roundButton, nil, "con un contatore il pulsante è di Tascabile (V-08)")
    T.ok(counted:getSize().w > C.px(C.ROUND), "badge accanto all'icona, non sopra")
    C.round_button(theme, "search", function() end)
    T.ok(calls.roundButton, "senza contatore il pulsante di LibriMela")
    T.eq(Sheet.confirm("Eliminare?", "Elimina", function() end, { app = app, title = "Capitoli" }).kind, "confirm")
    T.eq(calls.confirm.ok_label, "Elimina")
    T.eq(calls.confirm.title, "Capitoli")
    Sheet.message("Fatto", 2, { app = app })
    T.ok(calls.toast, "toast per gli avvisi a tempo")
    Sheet.message("Leggi", nil, { app = app })
    T.ok(calls.alert, "alert per gli avvisi con OK")
    Sheet.input("Nome", "Salva", function() end, { app = app, value = "x" })
    T.eq(calls.input and calls.input.ok_label, "Salva", "campo di testo di LibriMela")
    -- a 1.3 function that fails: Tascabile's own widget
    api.confirm = function() error("rotto") end
    local box = Sheet.confirm("Di nuovo?", "Sì", function() end, { app = app })
    T.eq(box.kind, "confirm", "ripiego su ConfirmBox")
    -- LibriMela 1.2: no 1.3 calls
    calls = {}
    api.MINOR = 2
    C.switch(theme, true, function() end)
    C.progress(theme, 200, 6, 0.4)
    C.round_button(theme, "search", function() end, { count = 3 })
    Sheet.message("Fatto", 2, { app = app })
    T.eq(calls.switch, nil, "1.2: interruttore di Tascabile")
    T.eq(calls.progressBar, nil, "1.2: barra di Tascabile")
    T.eq(calls.roundButton, nil, "1.2: contatore disegnato da Tascabile")
    T.eq(calls.toast, nil, "1.2: avviso di KOReader")
    package.loaded[LM.MODULE] = saved
    C.set_style(require("tascabile/ui/style").DEFAULT)
    S.flush()
end)

T.test("LibriMela: un errore dentro l'UI API ripiega sui componenti di Tascabile", function()
    local LM = require("tascabile/ui/librimela")
    local Sheet = require("tascabile/ui/sheet")
    local saved = package.loaded[LM.MODULE]
    local thrown = 0
    local function broken() thrown = thrown + 1; error("LibriMela rotto") end
    local api = { API_VERSION = 1, MINOR = 5, active = function() return true end,
        attach = function() return { x = 0, y = 36, w = S.SCREEN_W, h = S.SCREEN_H - 110 } end,
        update = function() return true end, setTab = function() return true end,
        tokens = function() return { colors = {}, fonts = {} } end, menu = broken, iconFile = broken }
    for _, f in ipairs({ "largeTitle", "groupCaption", "searchField", "group", "segmented", "roundButton",
        "switch", "progressBar", "emptyState", "errorState", "backButton", "confirm", "alert", "toast", "input" }) do
        api[f] = broken
    end
    package.loaded[LM.MODULE] = api
    C.set_style("librimela")
    local theme = app.theme
    local function ok_widget(w, what) T.ok(type(w) == "table" and w.getSize ~= nil, what) end
    ok_widget(C.switch(theme, true, function() end), "interruttore di Tascabile")
    ok_widget(C.progress(theme, 200, 6, 0.4), "barra di Tascabile")
    ok_widget(C.segmented(theme, 400, { { id = "a", label = "A" }, { id = "b", label = "B" } }, "a", function() end), "segmentato di Tascabile")
    ok_widget(C.search_field(theme, 400, "Cerca", function() end), "campo di ricerca di Tascabile")
    ok_widget(C.round_button(theme, "search", function() end), "pulsante tondo di Tascabile")
    ok_widget(C.large_header(theme, 600, { title = "Pagina", back = function() end }), "intestazione con indietro")
    ok_widget(C.large_header(theme, 600, { title = "Radice" }), "titolo grande di Tascabile")
    ok_widget(C.empty_state(theme, 600, 800, "Vuoto", "niente", "Riprova", function() end), "stato vuoto di Tascabile")
    T.eq(Sheet.confirm("Eliminare?", "Elimina", function() end, { app = app }).kind, "confirm", "conferma di ripiego")
    T.ok(Sheet.message("Fatto", 2, { app = app }), "avviso di ripiego")
    T.ok(Sheet.input("Nome", "Salva", function() end, { app = app, value = "x" }), "campo di testo di ripiego")
    T.ok(thrown >= 10, "le funzioni di LibriMela sono state davvero chiamate (" .. thrown .. ")")
    package.loaded[LM.MODULE] = saved
    C.set_style(require("tascabile/ui/style").DEFAULT)
    S.flush()
end)

T.test("Aggiornamenti dal foglio di LibriMela: controllo anche con Tascabile chiuso", function()
    local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
    Plugin._shared.ctx = ctx
    Plugin._shared.app = nil
    local Updater = require("tascabile/core/updater")
    local Async = require("tascabile/network/async")
    local run, installed = Async.run, Updater.installed
    local pending
    Async.run = function(_, on_done) pending = on_done end
    Updater.installed = nil
    -- KOReader's PluginLoader (HandlerSandbox) turns the module's on* functions into
    -- callable tables before creating the instances
    local sandbox_mt = { __call = function(h, module, ...) return h.f(module, ...) end }
    for key, value in pairs(Plugin) do
        if key:sub(1, 2) == "on" and type(value) == "function" then
            Plugin[key] = setmetatable({ f = value }, sandbox_mt)
        end
    end
    local plugin = Plugin:new({ ui = { menu = { registerToMainMenu = function() end } } })
    local ok, err = pcall(function()
        -- LibriMela 4.1.1 (Nav.updateItems) offers the row only for a function, and calls it
        -- with no arguments
        T.eq(type(Plugin.onTascabileCheckUpdates), "table", "metodo della classe nel sandbox")
        T.eq(type(plugin.onTascabileCheckUpdates), "function", "l'istanza del FileManager espone una funzione")
        T.eq(plugin:onTascabileCheckUpdates(), true)
        T.eq(type(pending), "function", "il controllo parte senza aprire Tascabile")
        pending({ available = true, release = { version = "9.9.0", notes = "## [9.9.0]\n\n- Novità" } })
        local offer = S.last("confirm")
        T.ok(offer, "offerta d'installazione")
        T.contains(offer.text, "9.9.0")
        T.eq(offer.ok_text, "Installa")
        pending(nil, { message = "GitHub non risponde" })
        T.contains(S.last("info").text, "GitHub non risponde")
        pending({ available = false })
        T.contains(S.last("info").text, "Hai già l'ultima versione")
        -- with Tascabile's window open, its own dialogs
        local got
        Plugin._shared.app = { ctx = ctx, notice = function() end,
            alert = function(_, text) got = text end, confirm = function() end }
        plugin:onTascabileCheckUpdates()
        pending({ available = false })
        T.contains(got, "Hai già l'ultima versione")
    end)
    Async.run, Updater.installed = run, installed
    Plugin._shared.app = nil
    S.flush()
    T.ok(ok, err)
end)

-- N-04/N-05/N-06/N-08/N-09/N-14 -------------------------------------------------

local function choice_labels(dlg)
    local labels = {}
    for _, b in ipairs(dlg.buttons_list or {}) do labels[#labels + 1] = b.text end
    return table.concat(labels, "|")
end

T.test("UI N-06: file sparito o danneggiato → avviso con le scelte, la finestra resta aperta", function()
    local fs = require("tascabile/util/fs")
    local Bridge = require("tascabile/reader/bridge")
    local key = "mangaworld:2278/berserk"
    local ch = ctx.library:chapter_data(key).chapters[3]
    local p = T.tmpdir("ui-missing") .. "/c.cbz"
    fs.write_atomic(p, "PK")
    T.ok(ctx.library:set_download(key, ch.id, { path = p }))
    ctx.library:set_progress(key, ch.id, 5, 20)
    os.remove(p)
    local a = App:new({ ctx = ctx })
    a:show()
    local opened = #S.opened
    S.shown = {}
    T.ok(Bridge.read(ctx, key, ch.id, { app = a }))
    local dlg = S.last("choice")
    T.ok(dlg, "avviso con le scelte")
    T.contains(dlg.text, "non è più sul dispositivo")
    T.contains(choice_labels(dlg), "Riprova")
    T.contains(choice_labels(dlg), "Scarica di nuovo")
    T.contains(choice_labels(dlg), "Dimentica il file")
    T.eq(#S.opened, opened, "il lettore non parte")
    T.ok(not a.closed, "si resta sulla schermata di prima")
    T.eq(ctx.library:progress(key, ch.id).page, 5, "posizione conservata")
    -- damaged: the reason is said; «Dimentica» keeps the file
    fs.write_atomic(p, "PK\3\4 troncato")
    S.shown = {}
    Bridge.read(ctx, key, ch.id, { app = a })
    dlg = S.last("choice")
    T.contains(dlg.text, "danneggiato o incompleto")
    S.shown = {}
    for _, b in ipairs(dlg.buttons_list) do if b.text == "Dimentica il file" then b.callback() end end
    T.eq(S.last("confirm"), nil, "S-03: «Dimentica il file» senza conferma")
    T.eq(ctx.library:file_state(key, ch.id), "online")
    T.ok(fs.is_file(p), "il file non viene cancellato")
    T.eq(ctx.library:progress(key, ch.id).page, 5)
    a:close()
end)

T.test("UI N-04/N-14: stato del capitolo nella riga e «Solo online» senza rete", function()
    local NetStatus = require("tascabile/network/status")
    local key = "mangaworld:2278/berserk"
    local a = App:new({ ctx = ctx })
    a:show()
    a:open_series(ctx.library:get(key))
    local screen = a:current()
    local data = ctx.library:chapter_data(key)
    local ch = data.chapters[4]
    local p = T.tmpdir("ui-states") .. "/c.cbz"
    T.ok(require("tascabile/downloads/zip").write(p, { { name = "001.jpg", data = "x" } }))
    T.ok(ctx.library:set_download(key, ch.id, { path = p, temporary = true }))
    T.contains(screen:chapter_state(ch, data).right or "", "In cache")
    T.ok(ctx.library:set_download(key, ch.id, { path = p }))
    T.contains(screen:chapter_state(ch, data).right or "", "Scaricato")
    local online = data.chapters[5]
    NetStatus.set(false)
    T.eq(screen:chapter_state(online, data).right, nil, "online e con la rete: niente da dire")
    NetStatus.set(true)
    local st = screen:chapter_state(online, data)
    T.eq(st.right, "Solo online")
    T.ok(st.unavailable, "titolo in grigio")
    -- §25/V-13: every file state with its icon beside the word
    T.eq(st.parts[1].icon, "offline")
    T.eq(screen:chapter_state(ch, data).parts[1].icon, "check", "S-15: la spunta")
    T.eq(screen:chapter_state(ch, data).right, "Scaricato", "un file sul dispositivo resta leggibile offline")
    NetStatus.set(nil)
    -- long press: actions of the state
    S.shown = {}
    screen:chapter_menu(ch)
    S.flush()
    local menu = S.shown[#S.shown]
    local txt = S.render(menu)
    T.contains(txt, "Elimina il file scaricato")
    T.ok(not txt:find("Scarica\n", 1, true))
    T.ok(ctx.library:set_download(key, ch.id, nil))
    os.remove(p)
    a:close()
end)

T.test("UI N-08: le conferme dicono quanti capitoli e quanto spazio", function()
    local Bulk = require("tascabile/ui/bulk")
    local fs = require("tascabile/util/fs")
    local key = "mangaworld:2278/berserk"
    local a = App:new({ ctx = ctx })
    a:show()
    local ch = ctx.library:chapter_data(key).chapters[6]
    local p = ctx:online_dir() .. "/test-n08.cbz"
    fs.mkdirp(ctx:online_dir())
    T.ok(require("tascabile/downloads/zip").write(p, { { name = "001.jpg", data = ("x"):rep(4096) } }))
    T.ok(ctx.library:set_download(key, ch.id, { path = p, temporary = true, size = fs.size(p) }))
    S.shown = {}
    Bulk.clear_cache(a)
    local box = S.last("confirm")
    T.contains(box.text, "capitol")
    T.contains(box.text, "KB da liberare")
    T.contains(box.text, "Letture e progressi restano salvati")
    box.ok_callback()
    T.eq(fs.is_file(p), false)
    T.eq(ctx.library:file_state(key, ch.id), "online")
    -- empty queue: a notice, no confirmation
    S.shown = {}
    Bulk.clear_queue(a)
    T.eq(S.last("confirm"), nil)
    a:close()
end)

T.test("0.43.3: «Svuota la coda» e «Elimina il file importato…» non fanno niente prima della conferma", function()
    -- holes found by the review's mutations: without the confirmation both survived
    local Bulk = require("tascabile/ui/bulk")
    local Series = require("tascabile/ui/screens/series")
    local fs = require("tascabile/util/fs")
    local q = ctx.queue
    local a = App:new({ ctx = ctx })
    a:show()
    local saved_jobs = q.store.data.jobs
    q.store.data.jobs = { { key = "mangaworld:2278/berserk", chapter = "c9", state = "queued" },
        { key = "mangaworld:2278/berserk", chapter = "c8", state = "failed" } }
    S.shown = {}
    Bulk.clear_queue(a)
    local box = S.last("confirm")
    T.ok(box, "chiede conferma")
    T.contains(box.text, "Togliere dalla coda 2 capitoli?")
    T.eq(#q:jobs(), 2, "prima della conferma la coda resta")
    box.ok_callback()
    T.eq(#q:jobs(), 0, "confermato: la coda è vuota")
    q.store.data.jobs = saved_jobs
    -- an imported file is the user's original: never deleted before the confirmation
    local imported = ctx:download_dir() .. "/importato-0433.cbz"
    T.ok(fs.write_atomic(imported, "file dell'utente"))
    ctx.library:upsert({ key = "local:imp0433", id = "imp0433", source = "local", title = "Importato", kind = "manga" })
    ctx.library:set_chapters("local:imp0433", { { id = "i1", label = "Capitolo 1", number = 1, order = 1 } })
    T.ok(ctx.library:set_download("local:imp0433", "i1", { path = imported, local_file = true }))
    local screen = setmetatable({ app = a, key = "local:imp0433" }, { __index = Series })
    S.shown = {}
    screen:confirm_delete_imported({ id = "i1" }, { path = imported })
    box = S.last("confirm")
    T.ok(box, "chiede conferma")
    T.contains(box.text, "importato-0433.cbz")
    T.ok(fs.is_file(imported), "prima della conferma il file resta")
    box.ok_callback()
    T.ok(not fs.is_file(imported), "confermato: cancellato")
    T.eq(ctx.library:file_state("local:imp0433", "i1"), "missing")
    a:close()
end)

T.test("UI N-09: le serie scaricate fuori dalla Libreria sono raggiungibili", function()
    local Device = require("tascabile/ui/screens/device")
    local key = ctx.library:upsert({ source = "mangaworld", id = "9/fuori", title = "Fuori dalla Libreria" }).key
    ctx.library:set_chapters(key, { { id = "f1", label = "Capitolo 1", number = 1, order = 1 } })
    local p = ctx:download_dir() .. "/fuori-1.cbz"
    T.ok(require("tascabile/downloads/zip").write(p, { { name = "001.jpg", data = "x" } }))
    T.ok(ctx.library:set_download(key, "f1", { path = p }))
    T.eq(ctx.library:get(key).in_library, false, "un download non aggiunge alla Libreria")
    local a = App:new({ ctx = ctx })
    a:show()
    a:push(Device.new(a))
    local txt = S.render(a)
    T.contains(txt, "Fuori dalla Libreria")
    T.contains(txt, "Non in Libreria · 1 scaricato")
    S.tap(a, "Fuori dalla Libreria")
    T.eq(a:current().key, key, "si apre la scheda")
    T.eq(ctx.library:get(key).favorite, nil)
    ctx.library:set_download(key, "f1", nil)
    os.remove(p)
    a:close()
end)

T.test("S-08, S-15, S-17, S-18: scheda più compatta, ⬇ sui capitoli da scaricare, «Scaricato» con la spunta", function()
    local ChapterStatus = require("tascabile/ui/chapter_status")
    local C = require("tascabile/ui/components")
    -- S-15: a state, not a button
    T.eq(ChapterStatus.ICONS.downloaded, "check", "«Scaricato» con la spunta, non con la freccia di download")
    T.eq(ChapterStatus.ICONS.imported, "check", "anche i file importati sono già sul dispositivo")
    local key = "mangaworld:2278/berserk"
    local a = App:new({ ctx = ctx })
    a:show()
    a:open_series(ctx.library:get(key))
    local screen = a:current()
    local txt = S.render(a)
    -- S-17: the count is said once, in the chapters' label
    T.ok(not txt:find("disponibil", 1, true), "niente «N disponibili», che ripete il conteggio")
    T.contains(txt, "403")
    -- T-3 (0.48.0): the bar of the opening page says where one came from and the source;
    -- from the next page it has the title
    T.ok(screen:top_bar().crumb, "pagina d'apertura: «‹ Esplora» e la fonte")
    T.contains(txt, "Esplora")
    T.contains(txt, "MANGAWORLD")
    local step = screen.page > 1 and -1 or 1 -- the opening page may be the last one
    screen:on_page(step)
    T.eq(screen:top_bar().crumb, nil)
    T.eq(screen:top_bar().title, screen.entry.title, "il titolo nella barra dalle altre pagine")
    screen:on_page(-step)
    T.ok(screen:top_bar().crumb, "di nuovo la pagina d'apertura")
    assert_fits("scheda da rivista")
    -- S-11: every touch area of the sheet is at least 44 high (capsules were 36 and 38)
    local function low_taps(w, out)
        out = out or {}
        if type(w) ~= "table" then return out end
        if getmetatable(w) == C.Tap and w.height and w.height < C.px(44) then
            S.texts = {}
            pcall(function() w:paintTo(nil, 0, 0) end)
            out[#out + 1] = (table.concat(S.texts, " ")) .. "=" .. w.height
        end
        for _, child in ipairs(w) do low_taps(child, out) end
        return out
    end
    local low = low_taps(a)
    T.eq(#low, 0, "aree di tocco sotto 44: " .. table.concat(low, ", "))
    -- T-2: a row per chapter; tap reads it, long press opens its actions (with «Scarica»
    -- for a chapter not on the device: S-08's ⬇ is now in the long press)
    local tiles = chapter_rows(a)
    T.ok(#tiles >= 3, "righe: " .. #tiles)
    local t = tiles[1]
    T.ok(t:getSize().w >= C.px(44) and t:getSize().h >= C.px(44), "area di tocco di almeno 44")
    local opened
    local orig = screen.read
    screen.read = function(_, ch) opened = ch end
    t:onTapTascabile()
    screen.read = orig
    T.eq(opened and opened.id, t.chapter_row, "il tocco apre il capitolo della riga")
    S.shown = {}
    t.hold_callback()
    local menu = S.last("buttons")
    T.ok(menu, "pressione lunga: il menu del capitolo")
    local labels = {}
    for _, row in ipairs(menu.buttons) do for _, b in ipairs(row) do labels[#labels + 1] = b.text end end
    T.contains(table.concat(labels, "|"), "Scarica", "«Scarica» nel menu di un capitolo da scaricare")
    -- a chapter in the queue: the row says so in words
    local id = t.chapter_row
    local was_paused = ctx.queue.paused
    ctx.queue:pause()
    screen:enqueue({ id })
    S.flush()
    a:refresh()
    for _, w in ipairs(chapter_rows(a)) do
        if w.chapter_row == id then
            local said = S.render(w)
            T.ok(said:find("IN CODA", 1, true) or said:find("IN PAUSA", 1, true), "in coda, a parole: " .. said)
        end
    end
    ctx.queue:cancel(key, id)
    if not was_paused then ctx.queue:resume() end
    -- selecting: a tap chooses, it does not read
    screen.selecting = true
    a:refresh()
    opened = nil
    screen.read = function(_, ch) opened = ch end
    chapter_rows(a)[1]:onTapTascabile()
    screen.read = orig
    T.eq(opened, nil, "in selezione il tocco sceglie")
    T.ok(next(screen.selected) ~= nil, "riga scelta")
    screen.selecting, screen.selected = false, {}
    a:close()
end)

T.test("S-16: le frecce di pagina restano nello stesso posto, a destra, su ogni pagina", function()
    local C = require("tascabile/ui/components")
    local saved = C.style.pager
    local ok, err = pcall(function()
        for _, full in ipairs({ true, false }) do
            C.style.pager = full and "full" or nil
            local function layout(page, pages)
                local bar = C.pager(app.theme, 600, page, pages, function() end)
                local out, x = { arrows = {} }, 0
                for _, child in ipairs(bar) do
                    S.texts, S.images = {}, {}
                    child:paintTo(nil, 0, 0)
                    if table.concat(S.texts, " "):find("Pagina", 1, true) then
                        out.label_x, out.label_end = x, x + child:getSize().w
                    elseif #S.images > 0 then
                        out.arrows[S.images[1]:match("([%w]+)%.svg$")] = x
                    end
                    x = x + child:getSize().w
                end
                return out
            end
            local first, mid, last = layout(1, 3), layout(2, 3), layout(3, 3)
            local tag = full and "con prima e ultima" or "solo avanti e indietro"
            T.eq(mid.label_x, 0, "il numero di pagina a sinistra (" .. tag .. ")")
            for name, x in pairs(mid.arrows) do
                T.ok(x >= mid.label_end, "freccia " .. name .. " a destra del numero (" .. tag .. ")")
            end
            T.eq(first.arrows.next, mid.arrows.next, "«avanti» nello stesso posto a pagina 1 e 2 (" .. tag .. ")")
            T.eq(last.arrows.back, mid.arrows.back, "«indietro» nello stesso posto a pagina 2 e 3 (" .. tag .. ")")
            T.eq(first.arrows.back, nil, "a pagina 1 niente «indietro»")
        end
    end)
    C.style.pager = saved
    assert(ok, err)
end)

T.test("S-14: in Esplora, dentro LibriMela, il nome sotto ⬇ e ⚙", function()
    local Explore = require("tascabile/ui/screens/explore")
    local C = require("tascabile/ui/components")
    local opened = {}
    local fake = { ctx = ctx, hub = function() return true end, stack = function() return { 1 } end,
        push = function(_, s) opened[#opened + 1] = s end, open_section = function(_, s) opened[#opened + 1] = s end }
    local bar = Explore.top_bar({ app = fake })
    T.eq(bar.actions[1].label, "Download")
    T.eq(bar.actions[2].label, "Impostazioni")
    local header = C.large_header(app.theme, 600, bar)
    local txt = S.render(header)
    T.contains(txt, "Download")
    T.contains(txt, "Impostazioni")
    -- the name is part of the button
    S.tap(header, "Impostazioni")
    T.eq(opened[#opened], "more", "il nome apre le impostazioni come il pulsante")
end)

T.test("0.43.5: tra il titolo (e la sua riga nera) e i pulsanti c'è spazio", function()
    local C = require("tascabile/ui/components")
    local header = C.large_header(app.theme, 600, { title = "Esplora",
        actions = { { icon = "download", label = "Download", callback = function() end } } })
    local row = header[2]
    local span
    for i, w in ipairs(row) do
        -- the span right after the title's container (the 2nd item: 1st is the margin)
        if i == 3 then span = w end
    end
    T.ok(span and span.width == C.px(16), "16 di spazio dopo il titolo")
    local plain = C.large_header(app.theme, 600, { title = "Esplora" })
    T.ok(#plain[2] == 3, "senza pulsanti nessuno spazio in più (margine, titolo, margine)")
end)

T.test("T-3: scheda come il modello — tre righe di trama e «Trama e dettagli ›» nella pagina d'apertura, «Capitoli» su ogni pagina", function()
    local key = "mangaworld:2278/berserk"
    local a = App:new({ ctx = ctx })
    a:show()
    local entry = ctx.library:get(key)
    local saved_desc = entry.description
    entry.description = "Una trama di prova che si legge nella pagina d'apertura."
    a:open_series(entry)
    local screen = a:current()
    local txt = S.render(a)
    local function absent(h, n, m) T.ok(not h:find(n, 1, true), m .. ": " .. n) end
    for _, needle in ipairs({ "Una trama di prova", "Trama e dettagli ›", "CAPITOLI", "Vai al n. …" }) do
        T.contains(txt, needle)
    end
    absent(txt, "▾", "segmenti senza ▾")
    -- page 2: series title on top, the same head, the same rows per page as page 3
    local step = screen.page > 1 and -1 or 1
    screen:on_page(step)
    txt = S.render(a)
    T.contains(txt, entry.title)
    T.contains(txt, "CAPITOLI")
    absent(txt, "Una trama di prova", "la trama solo nella pagina d'apertura")
    local rest = screen.rest_rows
    screen:on_page(step)
    S.render(a)
    T.eq(screen.rest_rows, rest, "righe per pagina stabili")
    -- «Trama e dettagli» opens the plot with the series title
    screen:show_details()
    txt = S.render(a)
    T.contains(txt, "Una trama di prova")
    T.contains(txt, entry.title)
    entry.description = saved_desc
    a:close()
end)

T.test("§26: trama breve e molti dati — i dati riempiono la pagina e continuano riga per riga", function()
    local Details = require("tascabile/ui/screens/details")
    local alt = {}
    for i = 1, 5 do alt[i] = string.rep("Titolo alternativo molto lungo numero " .. i .. " ", 4) end
    local genres = {}
    for i = 1, 40 do genres[i] = "Genere" .. i end
    local entry = { title = "Prova", description = "Breve.", author = "Autore", artist = "Disegnatore",
        status = "In corso", kind = "manga", lang = "it", chapter_count = 1203, completed_count = 12,
        downloaded_count = 3, genres = genres, alt_titles = alt }
    local screen = Details.new(app, entry, ctx:source("mangaworld"))
    local w = S.SCREEN_W
    -- a short page: the details must start under the plot and go on, never overflow
    local h = 700
    local pages = screen:paginate(w, h)
    T.ok(#pages >= 2, "dati su più pagine: " .. #pages)
    for _, page in ipairs(pages) do
        local total = 0
        for _, wdg in ipairs(page) do total = total + wdg:getSize().h end
        T.ok(total <= h, "pagina entro l'altezza: " .. total .. " ≤ " .. h)
    end
    local first = S.render(C.vgroup(pages[1]))
    T.contains(first, "Breve.")
    T.contains(first, "Autore", "i dati partono sotto una trama breve")
    -- 0.45.0: labels in small capitals, short facts two by two
    T.contains(S.render(C.vgroup(pages[#pages])), "ALTRI TITOLI", "e continuano nelle pagine seguenti")
    local facts = screen:pairs(screen:facts(), w)
    T.ok(facts[1].pair and facts[1].label == "Autore" and facts[1].pair.label == "Disegni", "Autore e Disegni sulla stessa riga")
    -- on the page too: the smallest widget with both is one row, not the whole card
    local best
    local function walk(wdg)
        if type(wdg) ~= "table" or not wdg.getSize then return end
        local t = S.render(wdg)
        if t:find("AUTORE", 1, true) and t:find("DISEGNI", 1, true) then
            if not best or wdg:getSize().h < best then best = wdg:getSize().h end
            for _, child in ipairs(wdg) do walk(child) end
        end
    end
    for _, wdg in ipairs(pages[1]) do walk(wdg) end
    T.ok(best and best < C.px(90), "Autore e Disegni affiancati: " .. tostring(best))
    for _, f in ipairs(facts) do
        T.ok(not (f.pair and (f.label == "Generi" or f.pair.label == "Generi")), "Generi su una riga sua")
    end
end)

T.test("Colore di richiamo: arancione solo con i colori, in grigio niente (inchiostro)", function()
    local Theme = require("tascabile/ui/theme")
    local Blitbuffer = require("ffi/blitbuffer")
    local t = Theme.new("mela", true, Blitbuffer, false)
    T.eq(t.highlight.kind, "rgb")
    T.eq(t.highlight.r, 0xC2)
    T.eq(Theme.new("mela", false, Blitbuffer, false).highlight, nil, "bianco e nero")
    -- 0.40.0: a theme saved by an older version (High Contrast, Scuro) is Mela, with its orange
    T.eq(Theme.new("contrast", true, Blitbuffer, false).highlight.r, 0xC2, "tema tolto: Mela")
    local night = Theme.new("mela", true, Blitbuffer, true)
    T.eq(night.highlight.r, 255 - 0xC2, "notte: dipinto già invertito, appare arancione")
    -- C.tint without a colour gives back the widget itself
    local w = C.text(t, "Nuovo", 15)
    T.eq(C.tint(Theme.new("mela", false, Blitbuffer, false), w), w)
    T.eq(require("tascabile/util/text").thousands(1203), "1.203")
    T.eq(require("tascabile/util/text").thousands(1234567), "1.234.567")
    T.eq(require("tascabile/util/text").thousands(12), "12")
end)

T.test("§29, N-11: le sessioni di lettura restano nei dati (la Cronologia è quella di LibriMela, 0.40.0)", function()
    local lib = ctx.library
    local key = "mangaworld:2278/berserk"
    local chapters = lib:chapter_data(key).chapters
    local a, b = chapters[2].id, chapters[3].id
    local saved = lib.data.history
    lib.data.history = {}
    -- A, B, A: three sessions, two chapters
    lib:set_progress(key, a, 2, 20)
    lib:set_progress(key, b, 5, 20)
    lib:set_progress(key, a, 10, 20)
    T.eq(#lib.data.history, 3, "tre sessioni salvate")
    T.ok(not pcall(require, "tascabile/ui/screens/history"), "niente schermata Cronologia")
    lib.data.history = saved
end)

T.test("V-01: niente «▾» nel testo dei chip", function()
    -- (V-02 «Cerca in» spuntato: la riga è andata con la 0.44.0, la ricerca di Esplora è in tutte le fonti)
    local txt = S.render(C.chip(app.theme, "Tutti", { dropdown = true }))
    T.ok(not txt:find("▾", 1, true), "chip senza «▾»")
    local found = false
    for _, f in ipairs(S.images) do if f and f:find("/icons/down.svg", 1, true) then found = true end end
    T.ok(found, "freccia disegnata come icona")
end)

T.test("§22: Esplora con tipo e lingua delle fonti, stato come icona e connessione nel titolo", function()
    local Explore = require("tascabile/ui/screens/explore")
    local NetStatus = require("tascabile/network/status")
    local mw = ctx:source("mangaworld")
    T.eq(Explore.source_icon(mw), "explore")
    local e = setmetatable({ app = app }, { __index = Explore })
    T.eq(e:source_value(mw), "Manga · Italiano")
    T.eq(e:card_caption(mw), "Manga · Italiano")
    T.eq(e:card_caption(ctx:source("readcomicsonline")), "Accesso limitato")
    T.eq(Explore.catalogs_caption(mw), "Cataloghi di MangaWorld")
    NetStatus.set(true)
    T.eq(Explore.catalogs_caption(mw), "Cataloghi di MangaWorld · sei offline")
    ctx.settings:set("explore_source", "mangaworld")
    app:switch("explore")
    T.contains(screen_text(), C.upper("Cataloghi di MangaWorld · sei offline"))
    NetStatus.set(nil)
    -- every catalogue of every source has an icon of the plugin
    for _, s in ipairs(ctx:enabled_sources()) do
        for _, l in ipairs(s.listings) do
            local name = Explore.LISTING_ICONS[l.id] or "list"
            T.ok(io.open(T.root .. "/tascabile.koplugin/icons/" .. name .. ".svg", "rb"), s.id .. "/" .. l.id .. ": icona " .. name)
        end
    end
end)

T.test("0.44.0: Esplora piena (mockup D2): le tue serie della fonte, prima le nuove, poi i cataloghi", function()
    local Explore = require("tascabile/ui/screens/explore")
    local all = ctx:enabled_sources()
    local three = { ctx:source("mangaworld"), ctx:source("atsu"), ctx:source("batcave") }
    local entries = {
        { key = "mangaworld:b", source = "mangaworld", id = "b", title = "Beta", new_chapters = 0 },
        { key = "mangaworld:a", source = "mangaworld", id = "a", title = "Alfa", new_chapters = 2 },
        { key = "mangaworld:g", source = "mangaworld", id = "g", title = "Gamma", new_chapters = 5, reading_status = "dropped" },
        { key = "atsu:d", source = "atsu", id = "d", title = "Delta", new_chapters = 1 },
    }
    local opened = {}
    local function fake(sources, list, settings)
        settings = settings or {}
        return {
            theme = app.theme,
            hub = function() return true end,
            cover_path = function() return nil end,
            open_section = function(_, id) opened[#opened + 1] = id end,
            open_series = function(_, it) opened[#opened + 1] = it.key end,
            push = function(_, sc) opened[#opened + 1] = sc end,
            refresh = function() end,
            ctx = {
                enabled_sources = function() return sources end,
                settings = { get = function(_, k) return settings[k] end, set = function(_, k, v) settings[k] = v end },
                library = { list = function() return list end },
            },
        }
    end
    local w, h = S.SCREEN_W, S.SCREEN_H - C.px(200)
    local e = setmetatable({ app = fake(three, entries), title = "Esplora" }, { __index = Explore })
    local by, news = e:library_by_source()
    T.eq(news.mangaworld, 2, "i capitoli nuovi delle serie abbandonate non contano")
    T.eq(news.atsu, 1)
    T.eq(#by.mangaworld, 2, "niente serie abbandonate")
    T.eq(by.mangaworld[1].title, "Alfa", "prima le serie con capitoli nuovi")
    local built = e:build(w, h)
    local bh = built:getSize().h
    T.ok(bh <= h, "sta nell'altezza: " .. bh .. " > " .. h)
    T.ok(bh >= h - C.px(40), "niente bianco in fondo: " .. bh .. " su " .. h)
    local txt = S.render(built)
    T.ok(txt:find("Alfa", 1, true) < txt:find("Beta", 1, true), "Alfa prima di Beta")
    T.eq(txt:find("Gamma", 1, true), nil, "Gamma è abbandonata")
    T.contains(txt, "2 capitoli nuovi · Novità ›")
    T.contains(txt, "+2", "il numero sulla scheda di MangaWorld")
    T.contains(txt, "+1", "e su quella di Atsumaru")
    for _, l in ipairs(three[1].listings) do T.contains(txt, l.title, "riquadro " .. l.title) end
    S.tap(built, "Alfa")
    T.eq(opened[#opened], "mangaworld:a", "la copertina apre la serie")
    S.tap(built, "Novità ›")
    T.eq(opened[#opened], "updates")
    -- little height: no covers, the series in one line, the catalogues still there
    local small = e:build(w, C.px(540))
    local stxt = S.render(small)
    T.contains(stxt, "Alfa +2 · Beta", "le serie in una riga")
    T.ok(small:getSize().h <= C.px(540), "sta anche in poco spazio")
    local tiny = e:build(w, C.px(400))
    T.ok(tiny:getSize().h <= C.px(400), "e in pochissimo: " .. tiny:getSize().h)
    T.contains(S.render(tiny), "Più letti", "i cataloghi restano")
    -- nothing followed in the chosen source (BatCave)
    local b = setmetatable({ app = fake(three, entries, { explore_source = "batcave" }) }, { __index = Explore })
    local btxt = S.render(b:build(w, h))
    T.contains(btxt, "Non segui ancora serie su BatCave")
    T.contains(btxt, C.upper("Cataloghi di BatCave"))
    -- all the sources (5): cards on two rows, the screen still within its height
    local five = setmetatable({ app = fake(all, entries) }, { __index = Explore })
    local fb = five:build(w, h)
    T.ok(fb:getSize().h <= h, "5 fonti: sta nell'altezza")
    for _, src in ipairs(all) do T.contains(S.render(fb), src.name) end
    -- landscape: within its height as well
    local land = e:build(S.SCREEN_H, S.SCREEN_W - C.px(200))
    T.ok(land:getSize().h <= S.SCREEN_W - C.px(200), "in orizzontale sta nell'altezza")
end)

T.test("0.44.3: Esplora (revisione della 0.44.1): schede larghe, Novità senza fonti, gateway, ripiego", function()
    local Explore = require("tascabile/ui/screens/explore")
    local all = ctx:enabled_sources()
    local entries = { { key = "mangaworld:a", source = "mangaworld", id = "a", title = "Alfa", new_chapters = 2 } }
    local opened = {}
    local function fake(sources, settings)
        settings = settings or {}
        return {
            theme = app.theme, hub = function() return true end, cover_path = function() return nil end,
            open_section = function(_, id) opened[#opened + 1] = id end,
            open_series = function(_, it) opened[#opened + 1] = it.key end,
            push = function(_, sc) opened[#opened + 1] = sc end, refresh = function() end,
            settings_path = function(_, x) return x end,
            ctx = {
                enabled_sources = function() return sources end,
                settings = { get = function(_, k) return settings[k] end, set = function(_, k, v) settings[k] = v end },
                library = { list = function() return entries end },
            },
        }
    end
    local W, H = S.SCREEN_W, S.SCREEN_H - C.px(200)
    -- TA3: 4 sources on 2 columns (2 rows), 3 and 5 on 3 columns
    local c4, r4 = Explore.card_layout(W, 4)
    T.eq(c4, 2, "4 fonti: 2 per riga"); T.eq(r4, 2)
    T.eq(Explore.card_layout(W, 3), 3)
    T.eq(Explore.card_layout(W, 5), 3)
    -- 2: in landscape the left column is narrow: no card under CARD_MIN_W
    local e = setmetatable({ app = fake(all) }, { __index = Explore })
    local pad = app.theme.margin or C.px(18)
    local lw = math.floor(S.SCREEN_H * 0.42) - pad * 2
    for n = 1, 5 do
        local cols = Explore.card_layout(lw, n)
        local cw = math.floor((lw - C.px(10) * (cols - 1)) / cols)
        T.ok(cw >= C.px(Explore.CARD_MIN_W) or cols == 1, n .. " fonti in orizzontale: schede di " .. cw .. " px")
    end
    local land = e:build(S.SCREEN_H, S.SCREEN_W - C.px(200))
    T.ok(land:getSize().h <= S.SCREEN_W - C.px(200), "in orizzontale sta nell'altezza")
    for _, src in ipairs(all) do T.contains(S.render(land), src.name, "nome intero: " .. src.name) end
    -- 0.44.5 (revisione della 0.44.3, 3): S.render ignores max_width; here the widths
    local function texts(wd, out)
        out = out or {}
        if type(wd) ~= "table" then return out end
        if wd.text and wd.face then out[#out + 1] = wd end
        for _, c in ipairs(wd) do texts(c, out) end
        return out
    end
    local function full_w(t) return math.floor(#(t.text:gsub("[\128-\191]", "")) * t.face.size * 0.55) end
    local function fits(tree, label)
        for _, t in ipairs(texts(tree)) do
            if t.text == label then return not t.max_width or full_w(t) <= t.max_width end
        end
        return false
    end
    for _, src in ipairs(all) do
        T.ok(fits(land, src.name), "in orizzontale il nome non è tagliato: " .. src.name)
    end
    for n = 3, 5 do
        local cols = Explore.card_layout(lw, n)
        local cw = math.floor((lw - C.px(10) * (cols - 1)) / cols)
        local card = e:source_card(all[1], cw, C.px(Explore.CARD_H2), false, 12)
        T.ok(fits(card, all[1].name), n .. " fonti in orizzontale, con il numero: nome intero")
        T.contains(S.render(card), "+12", "il numero dei capitoli nuovi resta")
    end
    -- (revisione della 0.44.3, 4): a low card says at least «via gateway», whole
    local gws = { name = "Prova", kind = "manga", lang = "en", gateway = {}, gateway_id = "x" }
    local narrow = e:source_card(gws, math.floor((lw - C.px(10)) / 2), C.px(Explore.CARD_H2), false, 0)
    T.ok(fits(narrow, "via gateway"), "scheda bassa e stretta: «via gateway» intero")
    local wide = e:source_card(gws, W, C.px(Explore.CARD_H), false, 0)
    T.ok(fits(wide, "Inglese · via gateway"), "scheda larga: lingua e gateway")
    -- 3: no source on: «Novità ›» is still there
    local none = setmetatable({ app = fake({}) }, { __index = Explore })
    local nb = none:build(W, H)
    T.contains(S.render(nb), "Novità ›", "senza fonti c'è ancora Novità")
    S.tap(nb, "Novità ›")
    T.eq(opened[#opened], "updates")
    -- 3: very little height: the label with «Novità ›» stays
    local tiny = e:source_body(W - pad * 2, C.px(120), all[1], {}, {})
    T.contains(S.render(tiny), "Novità ›", "in pochissima altezza resta l'etichetta")
    -- 7: a source through the gateway says so on its card
    local gw = { name = "Prova", kind = "manga", lang = "it", gateway = {}, gateway_id = "x" }
    T.contains(e:card_caption(gw), "via gateway")
    T.eq(e:card_caption({ name = "Diretta", kind = "manga", lang = "it" }):find("gateway", 1, true), nil)
    -- 4: an error in the chosen source's part: Esplora stays, simpler
    local broken = setmetatable({ app = fake(all) }, { __index = Explore })
    broken.source_body = function() error("rotto") end
    local ok, bb = pcall(broken.build, broken, W, H)
    T.ok(ok, "Esplora si apre: " .. tostring(bb))
    T.contains(S.render(bb), C.upper("Cataloghi di"), "restano i cataloghi")
    broken.tiles = function() error("rotto anche questo") end
    local ok2, bb2 = pcall(broken.build, broken, W, H)
    T.ok(ok2, "e anche senza riquadri: " .. tostring(bb2))
    for _, src in ipairs(all) do T.contains(S.render(bb2), src.name) end
end)

T.test("V-03, V-04: il foglio di una scelta ha il titolo della riga e le stesse parole del valore", function()
    local More = require("tascabile/ui/screens/more")
    for _, case in ipairs({
        { "lettura", { "Doppie pagine", "Fine del capitolo", "Barra di stato nei capitoli" } },
        { "aspetto", { "Refresh completo" } },
        { "archivio", { "Spazio libero minimo" } },
    }) do
        app:push(More.new(app, case[1]))
        for _, title in ipairs(case[2]) do
            app:refresh()
            local txt = screen_text()
            S.shown = {}
            S.tap(app, title)
            local sheet = S.last("buttons")
            T.eq(sheet.title, title, "titolo del foglio = titolo della riga")
            local ticked
            for _, r in ipairs(sheet.buttons) do
                if r[1].text:find("✓", 1, true) then ticked = r[1].text:gsub("^✓%s*", "") end
            end
            T.ok(ticked, title .. ": scelta attuale spuntata")
            T.ok(txt:find(ticked, 1, true), title .. ": «" .. ticked .. "» è anche il valore della riga")
        end
        app:pop()
    end
end)

T.test("V-10: segnaposto con il font dei titoli", function()
    local w = C.cover(app.theme, nil, 200, 300, "Titolo senza copertina")
    T.ok(w, "segnaposto")
    local font_used
    local Font = require("ui/font")
    local orig = Font.getFace
    Font.getFace = function(self, name, size) font_used = name return orig(self, name, size) end
    C.cover(app.theme, nil, 200, 300, "Titolo")
    Font.getFace = orig
    T.eq(font_used, C.style.title_font, "font dei titoli dello stile")
end)

T.test("§23: la ricerca per fonte divide le righe libere; errori su due righe; la ricerca in una fonte la nomina", function()
    local Search = require("tascabile/ui/screens/search")
    local function g(n) local items = {} for i = 1, n do items[i] = { title = "t" .. i } end return { result = { items = items } } end
    local a, b, c, e = g(3), g(1), g(5), { error = { kind = "gateway" } }
    local per = Search.share_rows({ a, b, e, c }, 5, 3)
    T.eq(per[a], 2) T.eq(per[b], 1) T.eq(per[c], 2)
    T.eq(per[e], nil, "una fonte in errore non ha righe di risultati")
    per = Search.share_rows({ a, b, c }, 20, 3)
    T.eq(per[a], 3) T.eq(per[b], 1) T.eq(per[c], 3)
    per = Search.share_rows({ a, c }, 1, 3)
    T.eq(per[a], 1) T.eq(per[c], 1, "almeno una riga ciascuna")
    local long = "Network Gateway non raggiungibile: controlla la connessione e l'indirizzo del gateway nelle impostazioni"
    local one = C.row(app.theme, 600, { title = "Errore", subtitle = long })
    local two = C.row(app.theme, 600, { title = "Errore", subtitle = long, subtitle_lines = 2 })
    T.ok(two:getSize().h > one:getSize().h, "il messaggio va su due righe")
    local Catalog = require("tascabile/ui/screens/catalog")
    local cat = Catalog.new(app, { source = ctx:source("mangaworld"), query = "berserk" })
    T.eq(cat:top_bar().trailing, "MangaWorld")
    T.eq(Catalog.new(app, { source = ctx:source("mangaworld") }):top_bar().trailing, nil)
end)

T.test("Ricerca: i risultati segnano le serie già in Libreria", function()
    local Search = require("tascabile/ui/screens/search")
    local key = "mangaworld:2278/berserk"
    ctx.library:add(key)
    local previous = C.style.id
    for _, id in ipairs({ "libreria", "librimela" }) do
        C.set_style(id)
        local s = Search.new(app, "berserk")
        s.groups = { { source = ctx:source("mangaworld"), result = { items = {
            { source = "mangaworld", id = "2278/berserk", title = "Berserk" },
            { source = "mangaworld", id = "9/altro", title = "Un altro manga" },
        } } } }
        local txt = S.render(s:build(1272, 1400))
        local _, marks = txt:gsub("In Libreria", "")
        T.eq(marks, 1, id .. ": solo la serie già in Libreria è segnata (" .. txt:gsub("\n", " | ") .. ")")
        -- «Mostra tutti»: the catalogue of the search marks it too
        local Catalog = require("tascabile/ui/screens/catalog")
        local cat = Catalog.new(app, { source = ctx:source("mangaworld"), query = "berserk" })
        cat.items, cat.has_more = s.groups[1].result.items, false
        txt = S.render(cat:build(1272, 1400))
        _, marks = txt:gsub("In Libreria", "")
        T.eq(marks, 1, id .. ": catalogo della ricerca (" .. txt:gsub("\n", " | ") .. ")")
    end
    C.set_style(previous)
end)

T.test("0.45.0: Ricerca a file di copertine, Catalogo con etichetta e capsule dei filtri", function()
    local Search = require("tascabile/ui/screens/search")
    local Catalog = require("tascabile/ui/screens/catalog")
    local items = {}
    for i = 1, 9 do items[i] = { source = "mangaworld", id = "x/" .. i, key = "mangaworld:x/" .. i, title = "Titolo " .. i } end
    local s = Search.new(app, "prova")
    s.groups = {
        { source = ctx:source("mangaworld"), result = { items = items, has_more = true } },
        { source = ctx:source("atsu"), result = { items = {} } },
        { source = ctx:source("weebcentral"), loading = true },
    }
    local strips = s:build_strips(1272, 1500)
    T.ok(strips ~= nil, "le copertine entrano")
    local txt = S.render(strips)
    T.contains(txt, "MANGAWORLD · 9+ RISULTATI")
    T.contains(txt, "Mostra tutti ›")
    T.contains(txt, "Nessun risultato", "Atsumaru senza risultati: una riga")
    T.contains(txt, "Ricerca in corso…")
    T.ok(strips:getSize().h <= 1500, "entro l'altezza")
    -- X-2: over them how many sources answered, until the last one has
    T.eq(S.render(s:build(1272, 1500)), "Cerco · 2 di 3 fonti\nAnnulla\n" .. txt, "la schermata usa le file di copertine")
    -- too low for covers: the list as before
    T.eq(s:build_strips(1272, 300), nil, "troppo bassa: l'elenco")
    T.ok(s:build(1272, 300) ~= nil)
    -- «Mostra tutti ›» opens the source's search
    local before = #app:stack()
    S.tap(strips, "Mostra tutti")
    T.eq(#app:stack(), before + 1)
    T.eq(app:current().query, "prova")
    app:current().left = true
    app:pop()

    local src = ctx:source("mangaworld")
    local cat = Catalog.new(app, { source = src, listing = { id = "x", title = "Tutti" } })
    cat.items, cat.has_more = { items[1], items[2] }, false
    txt = S.render(cat:build(1272, 1500))
    T.contains(txt, "MANGAWORLD · 2 TITOLI")
    local def = src.filters[1]
    T.contains(txt, def.title .. ": Qualsiasi", "una capsula per filtro")
    T.ok(not txt:find("Azzera", 1, true), "«Azzera» solo con un filtro scelto")
    cat.filters[def.id] = def.options[1][1]
    txt = S.render(cat:build(1272, 1500))
    T.contains(txt, def.title .. ": " .. def.options[1][2])
    T.contains(txt, "Azzera")
    -- a chip opens the choice of its filter
    S.shown = {}
    S.tap(cat:build(1272, 1500), def.title .. ": ")
    T.eq(S.last("buttons") and S.last("buttons").title, def.title)
    cat.left = true
    app:cancel_tasks(cat)
end)

T.test("Griglie: copertine grandi quanto la colonna e titoli interi", function()
    local Grid = require("tascabile/ui/grid")
    local previous = C.style.id
    local items = {}
    for i, name in ipairs({ "Alfa di prova", "Beta di prova", "Gamma di prova" }) do
        items[i] = { title = name, subtitle = "6 numeri", source = "mangaworld", id = "x" .. i }
    end
    for _, case in ipairs({ { "libreria", 4 }, { "libreria", 3 } }) do
        C.set_style(case[1])
        local w, h = 1272, 1300
        local cols = Grid.columns(w, case[2], h)
        local grid, L = Grid.build(app, app:current(), items, 1, w, h, cols, { on_tap = function() end })
        local col_w = math.floor((w - C.px(16) * 2 - C.px(14) * (cols - 1)) / cols)
        T.ok(L.cell_w >= col_w * 0.85, case[1] .. ": copertina " .. L.cell_w .. " su colonna " .. col_w)
        local txt = S.render(grid)
        for _, it in ipairs(items) do T.contains(txt, it.title, case[1] .. ": titolo intero") end
    end
    C.set_style(previous)
end)

T.test("§30: cartelle, file, testo e QR in finestre di Tascabile invece di quelle di KOReader", function()
    local fs = require("tascabile/util/fs")
    local Files = require("tascabile/ui/screens/files")
    local root = data_dir .. "/scelta"
    fs.mkdirp(root .. "/Manga/Berserk")
    fs.mkdirp(root .. "/Comics")
    fs.mkdirp(root .. "/.nascosta")
    fs.write_atomic(root .. "/Tascabile-backup-20261207.lua", "return {}")
    fs.write_atomic(root .. "/altro.txt", "x")
    T.eq(Files.existing(root .. "/Manga/non-esiste/ancora"), root .. "/Manga", "cartella mancante: la più vicina esistente")
    local dirs, files = Files.entries(root, "file", function(n) return n:match("^Tascabile%-backup") ~= nil end)
    T.eq(table.concat(dirs, ","), "Comics,Manga", "senza cartelle nascoste, in ordine")
    T.eq(table.concat(files, ","), "Tascabile-backup-20261207.lua", "solo i file del filtro")
    -- folder: navigate down, up, then choose
    local chosen
    app:switch("more")
    local depth = #app:stack()
    app:push(Files.new(app, { title = "Cartella dei download", path = root, select = "dir", on_choose = function(p) chosen = p end }))
    local txt = screen_text()
    T.contains(txt, "Manga")
    T.contains(txt, "Usa questa cartella")
    T.ok(not txt:find(".nascosta", 1, true))
    S.tap(app, "Manga")
    T.eq(app:current().path, root .. "/Manga")
    app:refresh()
    S.tap(app, "Berserk")
    app:refresh()
    S.tap(app, "Cartella superiore")
    app:refresh()
    S.tap(app, "Usa questa cartella")
    T.eq(chosen, root .. "/Manga", "sceglie la cartella mostrata")
    T.eq(#app:stack(), depth, "la schermata si chiude dopo la scelta")
    -- file
    chosen = nil
    app:push(Files.new(app, { title = "Scegli il file di backup", path = root, select = "file",
        filter = function(n) return n:match("^Tascabile%-backup") ~= nil end, on_choose = function(p) chosen = p end }))
    txt = screen_text()
    T.ok(not txt:find("altro.txt", 1, true), "il filtro nasconde gli altri file")
    T.ok(not txt:find("Usa questa cartella", 1, true))
    S.tap(app, "Tascabile-backup-20261207.lua")
    T.eq(chosen, root .. "/Tascabile-backup-20261207.lua")
    -- the settings use it (no PathChooser)
    local More = require("tascabile/ui/screens/more")
    local m = More.new(app, "archivio")
    app:push(m)
    m:choose_folder("Cartella dei download", root, function() end)
    T.eq(getmetatable(app:current()), Files, "Archiviazione apre la scelta di Tascabile")
    app:pop() app:pop()
    -- long text: a Tascabile page with the pager
    local TextPage = require("tascabile/ui/screens/textpage")
    app:push(TextPage.new(app, "Licenza", "GNU AFFERO GENERAL PUBLIC LICENSE\n\nVersion 3"))
    txt = screen_text()
    T.contains(txt, "Licenza")
    T.contains(txt, "AFFERO")
    app:pop()
    -- QR
    S.shown = {}
    require("tascabile/ui/sheet").qr("Pagina della serie sulla fonte", "https://example.org/serie/1", { app = app })
    local qr = S.last("qr")
    T.ok(qr, "QR mostrato")
    T.eq(qr.text, "https://example.org/serie/1")
end)

T.test("§31: prestazioni con una serie di 3000 capitoli (apertura, pagine, filtri, Vai a, ritorno dalla lettura)", function()
    local Series = require("tascabile/ui/screens/series")
    local lib = ctx.library
    local key = "mangaworld:perf/serie-lunga"
    lib:upsert({ key = key, source = "mangaworld", id = "perf/serie-lunga", title = "Serie lunga", kind = "manga" })
    local chapters = {}
    for i = 1, 3000 do chapters[i] = { id = "c" .. i, label = "Capitolo " .. i, number = i, order = i } end
    lib:set_chapters(key, chapters)
    lib:set_read_upto(key, 1500, true)
    local W, H = app.dimen.w, app.dimen.h - C.px(200)
    local times = {}
    local function measure(label, fn)
        local t0 = os.clock()
        fn()
        times[#times + 1] = string.format("%s %.0f ms", label, (os.clock() - t0) * 1000)
        T.ok(os.clock() - t0 < 2, label .. " sotto i 2 s (simulato)")
    end
    local s = Series.new(app, { key = key, source = "mangaworld", id = "perf/serie-lunga", title = "Serie lunga" })
    measure("apertura", function() s:build(W, H) end)
    T.ok(s:page_count() > 20, "pagine: " .. s:page_count())
    measure("pagina 2", function() s.page = 2 s:build(W, H) end)
    measure("ultima pagina", function() s.page = s:page_count() s:build(W, H) end)
    measure("filtro non letti", function() s.filter, s.page = "unread", 1 s:build(W, H) end)
    measure("filtro scaricati", function() s.filter, s.page = "downloaded", 1 s:build(W, H) end)
    s.filter = "all"
    measure("Vai a 2750", function()
        local list = s:chapters()
        local idx = Series.find_chapter(list, "2750")
        T.ok(idx, "capitolo trovato")
        s.page = s:page_of(idx)
        s:build(W, H)
    end)
    local saved = app:snapshot()
    measure("ritorno dalla lettura", function() app:restore(saved) s:build(W, H) end)
    print("    tempi (stub, senza disegno): " .. table.concat(times, " · "))
end)

T.test("§23: nessun simbolo di testo al posto delle icone (↓ ✓ → ↻ ▾ ⚠) nelle stringhe dell'interfaccia", function()
    local fs = require("tascabile/util/fs")
    local found = {}
    local function scan(dir)
        for _, name in ipairs(fs.list(dir)) do
            local path = dir .. "/" .. name
            if fs.is_dir(path) then scan(path)
            elseif name:match("%.lua$") then
                local n = 0
                for line in (fs.read(path) or ""):gmatch("[^\n]*") do
                    n = n + 1
                    local code = line:match("^%s*%-%-") and "" or line:gsub("%s%-%-%s.*$", "")
                    for str in code:gmatch('"([^"]*)"') do
                        for _, sym in ipairs({ "↓", "→", "↻", "▾", "⟳", "⚠" }) do
                            if str:find(sym, 1, true) and str ~= "A → Z" then found[#found + 1] = path .. ":" .. n .. " " .. str end
                        end
                    end
                end
            end
        end
    end
    scan("tascabile.koplugin/tascabile")
    T.eq(table.concat(found, "\n"), "", "simboli di testo nelle stringhe")
    local b = C.button(app.theme, "Scarica", 50, function() end, { icon = "download", height = 50 })
    S.render(b)
    local icon = false
    for _, f in ipairs(S.images) do if f and f:find("download.svg", 1, true) then icon = true end end
    T.ok(icon, "pulsante con l'icona del design system")
end)

T.test("A32: durante l'installazione la pagina Aggiornamenti mostra quanto è stato scaricato", function()
    local Updater = require("tascabile/core/updater")
    local fs = require("tascabile/util/fs")
    T.eq(Updater.format_size(1234567), "1,2 MB")
    T.eq(Updater.format_size(850000), "850 kB")
    T.eq(Updater.progress(), nil, "niente in corso")
    local path = data_dir .. "/update-progress.zip"
    fs.write_atomic(path, string.rep("x", 500))
    Updater.busy, Updater.job = true, { path = path, total = 1000, version = "9.9.9" }
    local p = Updater.progress()
    T.eq(p.done, 500) T.eq(p.phase, "download")
    app:switch("more")
    app:push(require("tascabile/ui/screens/more").new(app, "aggiornamenti"))
    local txt = screen_text()
    T.contains(txt, "Scaricamento di 9.9.9")
    T.contains(txt, "50%")
    fs.write_atomic(path, string.rep("x", 1000))
    app:refresh()
    T.contains(screen_text(), "Verifica e installazione di 9.9.9")
    Updater.busy, Updater.job = false, nil
    app:refresh()
    T.ok(not screen_text():find("9.9.9", 1, true), "a installazione finita la riga sparisce")
    app:pop()
end)

T.test("Task 8: i gruppi usano il raggio di LibriMela quando c'è (token radius_card)", function()
    local LM = require("tascabile/ui/librimela")
    T.eq(LM.card_radius({ lengths = { radius_card = 22 } }), 22)
    T.eq(LM.card_radius({ lengths = {} }), nil)
    T.eq(LM.card_radius(nil), nil)
    local theme = setmetatable({ card_radius = 22 }, { __index = app.theme })
    local g = C.group(theme, 600, { C.row(theme, 560, { title = "Riga" }) })
    local frame = g[2]
    T.eq(frame.radius, 22)
end)

T.test("§30: i messaggi citano il percorso giusto delle impostazioni (Altro o Impostazioni Tascabile)", function()
    local hub = app.hub
    app.hub = function() return false end
    T.eq(app:settings_path("Fonti", "Gestione delle fonti"), "Altro › Fonti › Gestione delle fonti")
    app.hub = function() return true end
    T.eq(app:settings_path("Download e archiviazione"), "Impostazioni Tascabile › Download e archiviazione")
    app.hub = hub
end)

T.test("S-05: dentro LibriMela niente barra di stato, bianco e nero, refresh completo né Aggiornamenti, e i valori salvati non agiscono", function()
    local More = require("tascabile/ui/screens/more")
    local UIManager = require("ui/uimanager")
    local function titles(cat)
        local t = {}
        for _, r in ipairs(More.new(app, cat):rows()) do if r.title then t[r.title] = r end end
        return t
    end
    local s = ctx.settings
    local keep = { app.hub, app.integrated, app.host, s:get("full_refresh_every"), s:get("color_mode"), UIManager.setDirty, S.COLOR,
        app.content_w, app.content_h }
    local asked
    local ok, err = pcall(function()
        S.COLOR = true
        s:set("full_refresh_every", 1)
        s:set("color_mode", "gray")
        UIManager.setDirty = function(_, _w, fn) asked = { fn() } end
        -- Tascabile da solo (Esplora ridotta): tutto come prima
        app.hub = function() return false end
        T.ok(titles(nil)["Aggiornamenti"], "da solo: Aggiornamenti c'è")
        T.ok(titles("lettura")["Barra di stato nei capitoli"], "da solo: barra di stato c'è")
        T.ok(titles("aspetto")["Refresh completo"], "da solo: refresh completo c'è")
        T.ok(titles("aspetto")["Colori"], "da solo: colori c'è")
        app.refresh_count = 0
        app:refresh("flip")
        T.eq(asked[1], "full", "da solo: «ogni 1» vale ancora")
        app:_load_theme()
        T.eq(app.theme.color, false, "da solo: «bianco e nero» vale ancora")
        -- dentro LibriMela: comanda LibriMela
        app.hub = function() return true end
        app.integrated, app.host = true, "librimela"
        app.content_w, app.content_h = app.dimen.w, app.dimen.h
        T.eq(titles(nil)["Aggiornamenti"], nil, "Aggiornamenti è in Altro di LibriMela")
        T.eq(titles("lettura")["Barra di stato nei capitoli"], nil, "la barra di stato è quella di LibriMela")
        T.eq(titles("aspetto")["Refresh completo"], nil, "i lampi li conta LibriMela")
        T.eq(titles("aspetto")["Colori"], nil, "i colori sono quelli di LibriMela")
        T.ok(titles("aspetto")["Colonne dei cataloghi"], "resta la voce dei cataloghi")
        app.refresh_count = 0
        for _ = 1, 3 do
            app:refresh("flip")
            T.ok(asked[1] ~= "full", "«ogni 1» salvato non lampeggia dentro LibriMela")
        end
        app:_load_theme()
        T.eq(app.theme.color, true, "«bianco e nero» salvato non spegne i colori dentro LibriMela")
    end)
    app.hub, app.integrated, app.host = keep[1], keep[2], keep[3]
    s:set("full_refresh_every", keep[4])
    s:set("color_mode", keep[5])
    UIManager.setDirty, S.COLOR = keep[6], keep[7]
    app.content_w, app.content_h = keep[8], keep[9]
    app:_load_theme()
    assert(ok, err)
end)

T.test("S-05: dentro LibriMela il menu del lettore non ha «Inverti la direzione» e la barra di stato resta a LibriMela", function()
    local LM = require("tascabile/ui/librimela")
    local UIManager = require("ui/uimanager")
    local saved_lm, saved_tick = package.loaded[LM.MODULE], UIManager.nextTick
    local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
    Plugin._shared.ctx = ctx
    local reader_ui = {
        menu = { registerToMainMenu = function() end },
        document = { file = cbz_path, getPageCount = function() return 24 end },
        getCurrentPage = function() return 1 end,
        handleEvent = function() end,
    }
    local function texts(plugin)
        local items, t = {}, {}
        plugin:addToMainMenu(items)
        for _, it in ipairs(items.tascabile.sub_item_table_func()) do t[it.text] = true end
        return t
    end
    local ticks = 0
    local ok, err = pcall(function()
        UIManager.nextTick = function() ticks = ticks + 1 end
        local plugin = Plugin:new({ ui = reader_ui })
        T.ok(texts(plugin)["Inverti la direzione di lettura"], "da solo: c'è")
        plugin:hide_footer()
        T.eq(ticks, 1, "da solo: la barra di stato si nasconde come prima")
        -- LibriMela is the interface (inside a book `active()` is false, `available()` true)
        package.loaded[LM.MODULE] = { API_VERSION = 1, MINOR = 7, active = function() return false end,
            available = function() return true end, attach = function() end }
        T.eq(texts(plugin)["Inverti la direzione di lettura"], nil, "dentro LibriMela: il pannello del lettore basta")
        T.ok(texts(plugin)["Capitolo successivo"], "il resto del menu resta")
        plugin:hide_footer()
        T.eq(ticks, 1, "dentro LibriMela la barra di stato la decide LibriMela")
    end)
    package.loaded[LM.MODULE], UIManager.nextTick = saved_lm, saved_tick
    assert(ok, err)
end)

T.test("UI API 1.5 (LibriMela 4.10): spunta nei fogli, badge fuori dall'icona, arancio dai token, Controlla con done, impostazioni da Altro", function()
    local LM = require("tascabile/ui/librimela")
    local Theme = require("tascabile/ui/theme")
    local saved = package.loaded[LM.MODULE]
    local saved_hl = Theme.HIGHLIGHTS.librimela
    local log = { menus = {}, round = {} }
    local hl_on = true
    local api = { API_VERSION = 1, MINOR = 5, active = function() return true end,
        attach = function() return { x = 0, y = 36, w = S.SCREEN_W, h = S.SCREEN_H - 110 } end,
        update = function() return true end, setTab = function() return true end,
        tokens = function() return { colors = { bg = "#FFFFFF", text = "#000000", highlight = "#E8590C" },
            fonts = {}, highlight_on = hl_on } end,
        menu = function(o) log.menus[#log.menus + 1] = o; return {} end }
    for _, f in ipairs({ "largeTitle", "groupCaption", "searchField", "group", "segmented", "switch",
        "progressBar", "emptyState", "errorState", "backButton", "confirm", "alert", "toast", "input" }) do
        api[f] = function() return C.text(app.theme, "LM:" .. f, 14) end
    end
    api.roundButton = function(o) log.round[#log.round + 1] = o; return C.text(app.theme, "LM:round", 14) end
    package.loaded[LM.MODULE] = api
    local ok, err = pcall(function()
        T.eq(LM.v15(), true)
        local hex, on = LM.highlight({ colors = { highlight = "#E8590C" }, highlight_on = false })
        T.eq(hex, "#E8590C"); T.eq(on, false)
        hex, on = LM.highlight({ colors = { highlight = "arancio" } })
        T.eq(hex, nil, "colore non valido ignorato"); T.eq(on, nil, "senza highlight_on: come prima")
        -- request 12: the current choice gets LibriMela's check mark, not «✓ » in the text
        local a = App:new({ ctx = ctx })
        a:show()
        T.eq(a.host, "librimela")
        a:menu("Ordina", { { text = "✓ Titolo", callback = function() end }, { text = "Data", callback = function() end } })
        S.flush()
        local items = log.menus[#log.menus].items
        T.eq(items[1].text, "Titolo", "senza «✓ » nel testo")
        T.eq(items[1].checked, true, "checked = true")
        T.eq(items[2].checked, nil)
        T.eq(type(items[1].callback), "function", "la voce tiene la sua azione")
        -- request 10: orange only when LibriMela uses it
        T.eq(Theme.HIGHLIGHTS.librimela, "#E8590C")
        hl_on = false
        a:_load_theme()
        T.eq(a.theme.highlight, nil, "highlight_on = false: inchiostro, come LibriMela")
        -- request 11: LibriMela's button with the badge outside the icon
        C.set_style("librimela")
        log.round = {}
        C.round_button(a.theme, "search", function() end, { count = 294 })
        T.eq(log.round[1] and log.round[1].count, 294, "contatore passato a LibriMela")
        T.eq(log.round[1].badge_outside, true, "badge fuori dall'icona")
        log.round = {}
        local own = C.round_button(a.theme, "download", function() end, { count = 5 })
        T.eq(#log.round, 0, "icona che LibriMela non ha: pulsante di Tascabile")
        T.ok(own:getSize().w > C.px(C.ROUND), "badge di Tascabile accanto all'icona")
        -- 1.4: no checked, no count to LibriMela
        api.MINOR = 4
        a:menu("Ordina", { { text = "✓ Titolo" } })
        S.flush()
        T.eq(log.menus[#log.menus].items[1].text, "✓ Titolo", "1.4: segno nel testo come prima")
        log.round = {}
        C.round_button(a.theme, "search", function() end, { count = 3 })
        T.eq(#log.round, 0, "1.4: contatore disegnato da Tascabile")
        a:close()
    end)
    package.loaded[LM.MODULE] = saved
    Theme.HIGHLIGHTS.librimela = saved_hl
    C.set_style(require("tascabile/ui/style").DEFAULT)
    S.flush()
    T.ok(ok, err)
end)

T.test("S-09: «Aggiorna» di LibriMela offre subito l'installazione; «Controlla» senza un avviso da chiudere", function()
    local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
    Plugin._shared.ctx = ctx
    Plugin._shared.app = nil
    local Updater = require("tascabile/core/updater")
    local Async = require("tascabile/network/async")
    local Sheet = require("tascabile/ui/sheet")
    local run, installed, confirm = Async.run, Updater.installed, Sheet.confirm
    local saved_status = ctx.settings:get("update_status")
    local checks, asked, pending = 0, nil, nil
    Async.run = function(_, on_done) checks = checks + 1 pending = on_done end
    Sheet.confirm = function(text, _, _, opts) asked = { text = text, title = opts and opts.title } end
    Updater.installed = nil
    local plugin = Plugin:new({ ui = { menu = { registerToMainMenu = function() end } } })
    local function said()
        local t = {}
        for _, w in ipairs(S.shown) do t[#t + 1] = tostring(w.text or "") end
        return table.concat(t, "|")
    end
    local ok, err = pcall(function()
        -- the row already says «Aggiorna»: no second check, the install confirmation stays
        ctx.settings:set("update_status", { checked = 1, latest = "9.1.0", notes = "Novità di prova" })
        T.eq(plugin:librimelaUpdateStatus().state, "available")
        local done_n = 0
        plugin.onTascabileCheckUpdates(plugin, function() done_n = done_n + 1 end)
        T.eq(checks, 0, "nessun secondo controllo di rete")
        T.ok(asked, "la conferma di installazione resta")
        T.eq(asked.title, "Aggiornamento disponibile")
        T.contains(asked.text, "9.1.0")
        T.contains(asked.text, "Novità di prova")
        T.eq(done_n, 1, "done subito: LibriMela ridisegna la riga")
        -- «Controlla» from LibriMela with nothing new: its row says so, no alert to close
        ctx.settings:set("update_status", { checked = 1, latest = ctx.VERSION })
        asked, S.shown = nil, {}
        plugin.onTascabileCheckUpdates(plugin, function() end)
        T.eq(checks, 1, "stato «current»: si controlla")
        pending({ available = false, release = { version = ctx.VERSION } })
        S.flush()
        T.ok(not said():find("Hai già l'ultima versione", 1, true), "nessun avviso da chiudere")
        -- without done (Tascabile's own row, older LibriMela): it says so, as before
        S.shown = {}
        plugin.onTascabileCheckUpdates(plugin)
        pending({ available = false, release = { version = ctx.VERSION } })
        S.flush()
        T.contains(said(), "Hai già l'ultima versione")
    end)
    Async.run, Updater.installed, Sheet.confirm = run, installed, confirm
    ctx.settings:set("update_status", saved_status)
    S.flush()
    assert(ok, err)
end)

T.test("Richieste 7 e 8: «Controlla» chiama done a controllo finito; «Tascabile E-Ink» in Altro apre le impostazioni", function()
    local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
    Plugin._shared.ctx = ctx
    Plugin._shared.app = nil
    local Updater = require("tascabile/core/updater")
    local Async = require("tascabile/network/async")
    local run, installed = Async.run, Updater.installed
    local pending
    Async.run = function(_, on_done) pending = on_done end
    Updater.installed = nil
    local plugin = Plugin:new({ ui = { menu = { registerToMainMenu = function() end } } })
    local ok, err = pcall(function()
        local done_n = 0
        T.eq(plugin.onTascabileCheckUpdates(plugin, function() done_n = done_n + 1 end), true)
        T.eq(done_n, 0, "non prima della risposta")
        pending({ available = false, release = { version = ctx.VERSION } })
        T.eq(done_n, 1, "done a controllo finito, con l'esito già salvato")
        T.eq(plugin:librimelaUpdateStatus().state, "current")
        plugin.onTascabileCheckUpdates(plugin)
        pending(nil, { message = "GitHub non risponde" })
        T.eq(plugin:librimelaUpdateStatus().state, "error", "senza done: come prima")
        -- request 8: over an open window, the settings root
        T.eq(type(plugin.onTascabileOpenSettings), "function")
        local opened
        Plugin._shared.app = { closed = false, open_section = function(_, id) opened = id end }
        T.eq(plugin.onTascabileOpenSettings(plugin), true)
        T.eq(opened, "more")
        -- window closed: opens Tascabile, then the settings
        Plugin._shared.app = nil
        local args
        plugin.open = function(_, key, tab, o) args = { key = key, tab = tab, o = o } end
        plugin.onTascabileOpenSettings(plugin)
        T.eq(args and args.o.host_origin, "explore", "scheda Esplora accesa")
        local root
        args.o.after({ open_section = function(_, id) root = id end })
        T.eq(root, "more")
        -- S-11: LibriMela keeps «Altro» lit (currentTab): «indietro» from the settings goes
        -- back there (the settings page is the entry screen, which closes Tascabile)
        local LM = require("tascabile/ui/librimela")
        local current_tab = LM.current_tab
        LM.current_tab = function() return "more" end
        local ok_more, err_more = pcall(function()
            plugin.onTascabileOpenSettings(plugin)
            T.eq(args.o.host_origin, "more", "Altro resta accesa")
            T.eq(LM.tab_for("more"), "more")
            local settings_page = { title = "Impostazioni Tascabile" }
            local fake = { tab = "explore", stack = function() return { {}, settings_page } end,
                open_section = function() end }
            args.o.after(fake)
            T.ok(fake.entry and fake.entry.screen == settings_page, "la pagina delle impostazioni chiude Tascabile")
            T.eq(fake.entry.tab, "explore")
        end)
        LM.current_tab = current_tab
        assert(ok_more, err_more)
    end)
    Async.run, Updater.installed = run, installed
    Plugin._shared.app = nil
    S.flush()
    T.ok(ok, err)
end)

T.test("LibriMela 4.10.1: icona download di LibriMela (iconFile) nel pulsante Download e nelle righe", function()
    local LM = require("tascabile/ui/librimela")
    local saved = package.loaded[LM.MODULE]
    local rounds = {}
    local api = { API_VERSION = 1, MINOR = 5, active = function() return true end, attach = function() end,
        roundButton = function(o) rounds[#rounds + 1] = o; return C.text(app.theme, "LM:round", 14) end }
    for _, f in ipairs({ "largeTitle", "groupCaption", "searchField", "group", "segmented" }) do
        api[f] = function() return C.text(app.theme, "LM:" .. f, 14) end
    end
    package.loaded[LM.MODULE] = api
    local ok, err = pcall(function()
        C.set_style("librimela")
        -- 4.10.0: no iconFile, Tascabile's button and icon
        C.round_button(app.theme, "download", function() end, { count = 7 })
        T.eq(#rounds, 0, "senza iconFile: pulsante di Tascabile")
        T.eq(C.icon(app.theme, "download", 20).file, C.ICON_DIR .. "/download.svg")
        -- 4.10.1: iconFile("download") exists
        api.iconFile = function(name) return name == "download" and "/lm/icons/lm-download.svg" or nil end
        T.eq(LM.has_icon("download"), true)
        T.eq(LM.has_icon("refresh"), false, "solo le icone previste")
        C.round_button(app.theme, "download", function() end, { count = 7 })
        T.eq(rounds[1] and rounds[1].icon, "download", "pulsante tondo di LibriMela")
        T.eq(rounds[1].count, 7)
        T.eq(rounds[1].badge_outside, true)
        T.eq(C.icon(app.theme, "download", 20).file, "/lm/icons/lm-download.svg", "stesso disegno nelle righe")
        T.eq(C.icon(app.theme, "search", 20).file, C.ICON_DIR .. "/search.svg", "le altre restano di Tascabile")
        -- iconFile that fails: Tascabile's
        api.iconFile = function() error("rotto") end
        rounds = {}
        C.round_button(app.theme, "download", function() end, { count = 7 })
        T.eq(#rounds, 0)
        -- outside LibriMela's style: Tascabile's icon
        api.iconFile = function() return "/lm/icons/lm-download.svg" end
        C.set_style(require("tascabile/ui/style").DEFAULT)
        T.eq(C.icon(app.theme, "download", 20).file, C.ICON_DIR .. "/download.svg")
    end)
    package.loaded[LM.MODULE] = saved
    C.set_style(require("tascabile/ui/style").DEFAULT)
    T.ok(ok, err)
end)

T.test("Conferme: solo per cancellare file; «Togli dalla Libreria» subito con un avviso", function()
    local Series = require("tascabile/ui/screens/series")
    local SUILibrary = require("tascabile/ui/librimela_library")
    local lib = ctx.library
    local key = lib:upsert({ source = "mangaworld", id = "g4/conferme", title = "Conferme", kind = "manga" }).key
    lib:set_chapters(key, {
        { id = "k1", number = 1, order = 1, label = "Capitolo 1" },
        { id = "k2", number = 2, order = 2, label = "Capitolo 2" },
    })
    lib:add(key)
    local cbz = T.tmpdir("g4-conferme") .. "/k1.cbz"
    require("tascabile/util/fs").write_atomic(cbz, "PK")
    T.ok(lib:set_download(key, "k1", { path = cbz, size = 2, pages = 3 }))
    local UIManager = require("ui/uimanager")
    local show, notices = UIManager.show, {}
    UIManager.show = function(um, w, ...) if w.kind == "info" then notices[#notices + 1] = w.text end return show(um, w, ...) end
    local Sheet = require("tascabile/ui/sheet")
    local confirm, asked = Sheet.confirm, nil
    Sheet.confirm = function(text, ok_text, on_ok, opts)
        asked = { text = text, title = opts and opts.title }
        return confirm(text, ok_text, on_ok, opts)
    end
    local ok, err = pcall(function()
        -- long press in LibriMela's Libreria (0.40.0: the only one; TS-UI-06)
        local a = App:new({ ctx = ctx })
        local function menu()
            local by = {}
            for _, it in ipairs(SUILibrary.item_actions(ctx, key)) do if it.text then by[it.text] = it end end
            return by
        end
        local function run(id) return SUILibrary.run(ctx, function() end, key, id) end
        local m = menu()
        T.ok(m["Segna tutto come letto"], "Segna tutto come letto")
        T.ok(m["Elimina capitoli scaricati (1)…"], "Elimina capitoli scaricati")
        T.eq(m["Segna tutto come non letto"], nil, "niente da segnare non letto")
        -- marking is a state (D87): no confirmation, nothing deleted
        asked = nil
        T.eq(run("mark_read").ok, true)
        T.eq(lib:get(key).completed_count, 2)
        T.eq(asked, nil, "«Segna tutto come letto» senza conferma")
        T.eq(m["Segna tutto come letto"].confirm, nil)
        m = menu()
        T.ok(m["Segna tutto come non letto"])
        T.eq(run("mark_unread").ok, true)
        T.eq(lib:get(key).completed_count, 0)
        T.eq(asked, nil, "«Segna tutto come non letto» senza conferma")
        -- deleting files asks (LibriMela shows it), with a title and an explanation
        local del = menu()["Elimina capitoli scaricati (1)…"].confirm
        T.ok(del, "conferma per cancellare i file")
        T.eq(del.title, "Elimina download")
        T.contains(del.text, "Si liberano")
        -- removing from the Library deletes no file: at once, with a notice
        asked = nil
        local res = run("library_remove")
        T.eq(asked, nil, "nessuna conferma")
        T.ok(not lib:get(key).in_library, "tolta")
        T.contains(res.message or "", "Tolta dalla Libreria")
        -- the same from the series page
        lib:add(key)
        local s = Series.new(a, { key = key, source = "mangaworld", id = "g4/conferme", title = "Conferme" })
        asked, notices = nil, {}
        s:toggle_library()
        S.flush()
        T.eq(asked, nil, "scheda: nessuna conferma")
        T.ok(not lib:get(key).in_library)
        T.contains(table.concat(notices, "|"), "Tolta dalla Libreria")
        T.ok(not table.concat(notices, "|"):find("Preferiti", 1, true), "non era tra i preferiti")
        -- a favorite leaves the Favorites too: the notice says so
        lib:set_favorite(key, true)
        asked, notices = nil, {}
        s:toggle_library()
        S.flush()
        T.eq(asked, nil)
        T.contains(table.concat(notices, "|"), "Tolta dalla Libreria e dai Preferiti")
        T.ok(not lib:get(key).favorite)
        -- and in LibriMela's unified Library
        lib:add(key)
        for _, act in ipairs(SUILibrary.item_actions(ctx, key)) do
            if act.id == "library_remove" then
                T.eq(require("librimela_actions").confirm_of(act), nil, "LibriMela: nessuna conferma")
                T.eq(act.text, "Togli dalla Libreria")
            end
        end
        -- «Tutti» (S-03): at once, the notice says how many
        s.entry = lib:get(key)
        local items
        a.menu = function(_, _, it) items = it end
        s:download_menu()
        local all
        for _, it in ipairs(items) do if it.text:match("^Tutti %(") then all = it end end
        local was_paused = ctx.queue.paused
        ctx.queue:pause()
        asked, notices = nil, {}
        all.callback()
        S.flush()
        T.eq(asked, nil, "S-03: «Scarica tutti» senza conferma")
        T.contains(table.concat(notices, "|"), "1 capitolo in coda")
        ctx.queue:cancel(key, "k2")
        if not was_paused then ctx.queue:resume() end
        local cbz2 = cbz:gsub("k1%.cbz$", "k2.cbz")
        require("tascabile/util/fs").write_atomic(cbz2, "PK")
        T.ok(lib:set_download(key, "k2", { path = cbz2, size = 2, pages = 3 }))
        s:download_menu()
        for _, it in ipairs(items) do if it.text:match("^Tutti %(") then all = it end end
        asked, notices = nil, {}
        all.callback()
        S.flush()
        T.eq(asked, nil, "tutto già scaricato: nessuna conferma")
        T.contains(table.concat(notices, "|"), "Nessun capitolo da scaricare")
    end)
    UIManager.show = show
    Sheet.confirm = confirm
    lib:remove(key)
    assert(ok, err)
end)

T.test("S-03: «Dimentica il file», «Togli i non riusciti» e «Rimuovi» del Gateway subito; «Togli dalla cache» chiede", function()
    local Series = require("tascabile/ui/screens/series")
    local Bulk = require("tascabile/ui/bulk")
    local More = require("tascabile/ui/screens/more")
    local Sheet = require("tascabile/ui/sheet")
    local UIManager = require("ui/uimanager")
    local fs = require("tascabile/util/fs")
    local lib, q, st = ctx.library, ctx.queue, ctx.settings
    local key = lib:upsert({ source = "mangaworld", id = "s03/subito", title = "Subito", kind = "manga" }).key
    lib:set_chapters(key, {
        { id = "c1", number = 1, order = 1, label = "Capitolo 1" },
        { id = "c2", number = 2, order = 2, label = "Capitolo 2" },
    })
    local show, confirm = UIManager.show, Sheet.confirm
    local notices, asked = {}, nil
    UIManager.show = function(um, w, ...) if w.kind == "info" then notices[#notices + 1] = w.text end return show(um, w, ...) end
    Sheet.confirm = function(text, ok_text, on_ok, opts)
        asked = { text = text, title = opts and opts.title, ok = on_ok }
        return confirm(text, ok_text, on_ok, opts)
    end
    local gw = { st:get("gateway_url"), st:get("gateway_token") }
    local a = App:new({ ctx = ctx })
    local ok, err = pcall(function()
        a:show()
        local s = Series.new(a, { key = key, source = "mangaworld", id = "s03/subito", title = "Subito" })
        local function item(ch, label)
            local items
            local real = a.menu
            a.menu = function(_, _, it) items = it end
            s:chapter_menu(ch)
            a.menu = real
            for _, it in ipairs(items) do if it.text == label then return it end end
            error("voce mancante: " .. label)
        end
        local ch1 = lib:find_chapter(key, "c1")
        local dir = T.tmpdir("s03")
        -- a file that is gone: forgotten at once
        T.ok(lib:set_download(key, "c1", { path = dir .. "/sparito.cbz" }))
        asked, notices = nil, {}
        item(ch1, "Dimentica il file").callback()
        S.flush()
        T.eq(asked, nil, "«Dimentica il file» senza conferma")
        T.eq(lib:file_state(key, "c1"), "online")
        T.contains(table.concat(notices, "|"), "File dimenticato")
        -- «Togli dalla cache» deletes a file: it asks first
        fs.mkdirp(ctx:online_dir())
        local cached = ctx:online_dir() .. "/s03-cache.cbz"
        T.ok(require("tascabile/downloads/zip").write(cached, { { name = "001.jpg", data = "x" } }))
        T.ok(lib:set_download(key, "c1", { path = cached, temporary = true }))
        asked = nil
        item(ch1, "Togli dalla cache").callback()
        T.ok(asked, "«Togli dalla cache» chiede conferma")
        T.eq(asked.title, "Togli dalla cache")
        T.ok(fs.is_file(cached), "prima della conferma il file resta")
        asked.ok()
        T.ok(not fs.is_file(cached), "confermato: il file si cancella")
        -- failed downloads leave the queue at once
        table.insert(q.store.data.jobs, { key = key, chapter = "c2", state = "failed" })
        asked, notices = nil, {}
        Bulk.remove_failed(a)
        S.flush()
        T.eq(asked, nil, "«Togli i non riusciti» senza conferma")
        T.eq(q:failed_count(), 0)
        T.contains(table.concat(notices, "|"), "tolto dalla coda")
        T.ok(not table.concat(notices, "|"):find("pagine parziali"), "senza pagine parziali non le nomina")
        -- 0.43.3: temporary pages, no confirmation; the notice says they went too
        table.insert(q.store.data.jobs, { key = key, chapter = "c2", state = "failed" })
        local work = require("tascabile/downloads/worker").work_path(ctx:work_dir(), key, "c2")
        fs.mkdirp(work)
        T.ok(fs.write_atomic(work .. "/0001.jpg", T.JPEG))
        asked, notices = nil, {}
        Bulk.remove_failed(a)
        S.flush()
        T.eq(asked, nil, "pagine temporanee: sempre senza conferma")
        T.ok(not fs.exists(work))
        T.contains(table.concat(notices, "|"), "1 capitolo non riuscito tolto dalla coda, con le pagine parziali")
        -- the Gateway's address and token: removed at once
        T.ok(st:save_gateway("https://gw.example.org", nil))
        local remove
        for _, r in ipairs(More.new(a, "gateway"):rows()) do if r.title == "Rimuovi indirizzo e token del Gateway" then remove = r end end
        asked, notices = nil, {}
        remove.callback()
        S.flush()
        T.eq(asked, nil, "«Rimuovi indirizzo e token del Gateway» senza conferma")
        T.eq(st:get("gateway_url"), nil)
        T.contains(table.concat(notices, "|"), "Network Gateway rimosso")
    end)
    UIManager.show, Sheet.confirm = show, confirm
    st:save_gateway(gw[1], gw[2])
    pcall(a.close, a)
    S.flush()
    assert(ok, err)
end)

T.test("S-03: AniList, fonti e raccolte senza conferma; l'avviso solo se è riuscito", function()
    local Tracking = require("tascabile/ui/screens/tracking")
    local Account = require("tascabile/ui/screens/anilist")
    local SeriesSources = require("tascabile/ui/screens/series_sources")
    local More = require("tascabile/ui/screens/more")
    local asked, notices, alerts, calls = 0, {}, {}, {}
    local tracker = {
        tracking = function() return { media = 1 } end,
        track = function(_, _, media) calls[#calls + 1] = "track " .. media.id return true end,
        untrack = function(_, key) calls[#calls + 1] = "untrack " .. key end,
        account = { clear = function() calls[#calls + 1] = "clear" return true end },
    }
    local unlink_err
    local lib = {
        get = function() return { source = "mangaworld" } end,
        primary_key = function(_, key) return key end,
        members = function(_, key) return { key } end,
        unlink = function(_, key) calls[#calls + 1] = "unlink " .. key if unlink_err then return nil, unlink_err end return true end,
        delete_collection = function(_, name) calls[#calls + 1] = "delete " .. name return true end,
    }
    local menu
    local fake = {
        ctx = { tracker = tracker, library = lib, source = function() return { name = "MangaWorld" } end },
        confirm = function() asked = asked + 1 end,
        notice = function(_, t) notices[#notices + 1] = t end,
        alert = function(_, t) alerts[#alerts + 1] = t end,
        refresh = function() end,
        save_ctx = function() return true end,
        save_data = function() return true end,
        menu = function(_, _, items) menu = items end,
    }
    local function said() return table.concat(notices, "|") .. "|" .. table.concat(alerts, "|") end
    local function of(M, t) t.app = fake return setmetatable(t, { __index = M }) end
    of(Tracking, { key = "k" }):choose({ id = 2, title = "Altra" })
    T.eq(asked, 0, "«Cambia collegamento» senza conferma")
    T.eq(calls[#calls], "track 2")
    T.contains(said(), "Collegata a «Altra»")
    of(Tracking, { key = "k" }):untrack()
    T.eq(asked, 0, "«Scollega da AniList» senza conferma")
    T.eq(calls[#calls], "untrack k")
    T.contains(said(), "Scollegata da AniList")
    of(Account, {}):logout()
    T.eq(asked, 0, "«Esci da AniList» senza conferma")
    T.eq(calls[#calls], "clear")
    T.contains(said(), "Uscito da AniList")
    -- a failure says so in a short message, never the success notice
    tracker.account.clear = function() return nil, "disco pieno" end
    notices, alerts = {}, {}
    of(Account, {}):logout()
    T.ok(not said():find("Uscito", 1, true), "non riuscito: nessun avviso di riuscita")
    T.contains(said(), "disco pieno")
    notices = {}
    of(SeriesSources, {}):unlink("k")
    T.eq(asked, 0, "«Scollega fonte» senza conferma")
    T.eq(calls[#calls], "unlink k")
    T.contains(said(), "MangaWorld scollegata")
    unlink_err, notices, alerts = "la serie non ha altre fonti", {}, {}
    of(SeriesSources, {}):unlink("k")
    T.ok(not said():find("download restano", 1, true), "non riuscito: nessun avviso di riuscita")
    T.contains(said(), "non ha altre fonti")
    notices = {}
    of(More, {}):collection_actions("R")
    for _, it in ipairs(menu) do if it.text == "Elimina" then it.callback() end end
    T.eq(asked, 0, "«Elimina raccolta» senza conferma")
    T.eq(calls[#calls], "delete R")
    T.contains(said(), "Raccolta eliminata")
end)

T.test("Conferme: ogni dialogo di conferma ha un titolo, oltre alla spiegazione", function()
    local bad = {}
    local root = T.root .. "/tascabile.koplugin/tascabile/"
    for _, file in ipairs({ "ui/bulk.lua", "ui/screens/anilist.lua", "ui/librimela_library.lua", "ui/screens/more.lua",
        "ui/screens/series.lua", "ui/screens/series_sources.lua", "ui/screens/sources.lua", "ui/screens/tracking.lua",
        "reader/bridge.lua", "core/updater.lua" }) do
        local f = assert(io.open(root .. file))
        local src = f:read("*a")
        f:close()
        local pos = 1
        while true do
            local s, e = src:find("[%w_%.]+[:%.]confirm%(", pos)
            if not s then break end
            if not src:sub(math.max(1, s - 9), s - 1):find("function", 1, true) then
                -- the call's text up to its closing parenthesis, skipping strings
                local depth, i, quote = 1, e + 1, nil
                while i <= #src and depth > 0 do
                    local c = src:sub(i, i)
                    if quote then
                        if c == "\\" then i = i + 1 elseif c == quote then quote = nil end
                    elseif c == '"' or c == "'" then quote = c
                    elseif c == "(" then depth = depth + 1
                    elseif c == ")" then depth = depth - 1 end
                    i = i + 1
                end
                local call = src:sub(s, i)
                if not call:find("title%s*=") then
                    local line = select(2, src:sub(1, s):gsub("\n", "")) + 1
                    bad[#bad + 1] = file .. ":" .. line
                end
            end
            pos = e + 1
        end
    end
    T.eq(table.concat(bad, ", "), "", "conferme senza titolo")
end)

T.test("Menu «…» della serie: foglio Mela anche in orizzontale, nessuna voce nascosta", function()
    local Series = require("tascabile/ui/screens/series")
    local Style = require("tascabile/ui/style")
    local lib = ctx.library
    local key = "mangaworld:2278/berserk"
    lib:add(key)
    local W, H = S.SCREEN_W, S.SCREEN_H
    local style = ctx.settings:get("style")
    local ok, err = pcall(function()
        for _, size in ipairs({ { "Colorsoft", 1696, 1272 }, { "Paperwhite", 1448, 1072 }, { "Colorsoft verticale", 1272, 1696 } }) do
            S.SCREEN_W, S.SCREEN_H = size[2], size[3]
            ctx.settings:set("style", Style.DEFAULT)
            local a = App:new({ ctx = ctx })
            a:show()
            local s = Series.new(a, { key = key, source = "mangaworld", id = "2278/berserk", title = "Berserk" })
            a:push(s)
            S.shown = {}
            s:more_menu()
            local seen, pages = {}, 0
            local w = S.last("buttons")
            while w do
                pages = pages + 1
                T.ok(w.card, size[1] .. ": foglio Mela, non il dialogo di KOReader")
                T.ok(w.oy >= 0, size[1] .. ": il foglio entra nello schermo")
                local more
                for _, row in ipairs(w.buttons) do
                    local b = row[1]
                    if b.text:match("^Altre azioni") then more = b else seen[b.text] = true end
                end
                if not more then break end
                S.shown = {}
                more.callback()
                S.flush()
                w = S.last("buttons")
                T.ok(pages < 4, size[1] .. ": al massimo 3 fogli")
            end
            for _, label in ipairs({ "Aggiorna informazioni", "Stato di lettura…", "Raccolte…", "Seleziona capitoli…",
                "Togli dalla Libreria" }) do
                T.ok(seen[label], size[1] .. ": voce raggiungibile: " .. label)
            end
            T.eq(seen["Ricontrolla la cartella"], nil, size[1] .. ": solo le voci che valgono per questa serie")
            a:close()
            S.flush()
        end
    end)
    S.SCREEN_W, S.SCREEN_H = W, H
    ctx.settings:set("style", style)
    assert(ok, err)
end)

T.test("T-06: all'apertura, Libreria recuperata o in sola lettura: un avviso, una volta", function()
    local store = ctx.library.store
    local ok, err = pcall(function()
        for _, case in ipairs({ { "recovered", "backup" }, { "reset", "vuoto" }, { "read_only", "sola lettura" } }) do
            store.load_state, store.problem_shown = case[1], nil
            S.shown = {}
            local a = App:new({ ctx = ctx })
            a:show()
            S.flush()
            local box = S.last("info")
            T.ok(box, case[1] .. ": avviso mostrato")
            T.contains(box and box.text or "", case[2])
            T.contains(box and box.text or "", "Libreria")
            if box then require("ui/uimanager"):close(box) end
            a:close()
            S.flush()
            -- not again in the same session
            S.shown = {}
            a = App:new({ ctx = ctx })
            a:show()
            S.flush()
            T.eq(S.last("info"), nil, case[1] .. ": una volta sola")
            a:close()
            S.flush()
        end
    end)
    store.load_state, store.problem_shown = nil, nil
    assert(ok, err)
end)

T.test("T-06: impostazioni e file dei capitoli guasti: avviso con il soggetto giusto", function()
    local lib = ctx.library
    local key = "mangaworld:2278/berserk"
    local ok, err = pcall(function()
        ctx.settings.store.load_state, ctx.settings.store.problem_shown = "recovered", nil
        lib.chapter_problems_found = { [key] = "reset" }
        S.shown = {}
        local a = App:new({ ctx = ctx })
        a:show()
        S.flush()
        local box = S.last("info")
        local text = box and box.text or ""
        T.contains(text, "Il file delle impostazioni era danneggiato")
        T.contains(text, "Il file dei capitoli di «" .. lib:get(key).title .. "» era illeggibile")
        if box then require("ui/uimanager"):close(box) end
        a:close()
        S.flush()
        S.shown = {}
        a = App:new({ ctx = ctx })
        a:show()
        S.flush()
        T.eq(S.last("info"), nil, "una volta sola")
        -- a series opened later finds its chapter file damaged: said at the push
        lib.chapter_problems_found[key .. "-altra"] = "recovered"
        a:push(require("tascabile/ui/screens/more").new(a))
        S.flush()
        box = S.last("info")
        T.contains(box and box.text or "", "Il file dei capitoli di «", "detto all'apertura della schermata dopo")
        if box then require("ui/uimanager"):close(box) end
        a:close()
        S.flush()
    end)
    ctx.settings.store.load_state, ctx.settings.store.problem_shown = nil, nil
    lib.chapter_problems_found, lib.chapter_problems_shown = nil, nil
    assert(ok, err)
end)

T.test("S-07: parole uniche (Numero nei fumetti, Libreria, stati al singolare, Novità, percorsi giusti)", function()
    local Series = require("tascabile/ui/screens/series")
    local Library = require("tascabile/storage/library")
    local Updates = require("tascabile/ui/screens/updates")
    local text = require("tascabile/util/text")
    local lib = ctx.library
    -- a series is one: singular states
    -- X-5 (0.48.0): the same names in both plugins
    T.eq(Library.STATUS_LABELS.completed, "Completata")
    T.eq(Library.STATUS_LABELS.dropped, "Abbandonata")
    T.eq(Library.STATUS_LABELS.paused, "In pausa")
    -- words of a kind of series
    T.eq(text.unit_word("comic"), "Numero")
    T.eq(text.unit_word("manga"), "Capitolo")
    T.eq(text.chapter_end_title("comic", true), "Numero finito")
    T.eq(text.chapter_end_title("comic", false), "Numero finito. È l'ultimo numero disponibile.")
    T.eq(text.chapter_end_title("manga", false), "Capitolo finito. È l'ultimo capitolo disponibile.")
    local key = lib:upsert({ source = "batcave", id = "s07/fumetto", title = "Fumetto S07", kind = "comic" }).key
    lib:set_chapters(key, { { id = "i1", number = 1, order = 1, label = "Issue 1" } })
    local a = App:new({ ctx = ctx })
    local notices, titles = {}, {}
    a.notice = function(_, t) notices[#notices + 1] = t end
    a.menu = function(_, title, items) titles[#titles + 1] = { title = title, items = items } end
    local ok, err = pcall(function()
        local s = Series.new(a, { key = key, source = "batcave", id = "s07/fumetto", title = "Fumetto S07" })
        s:download_menu()
        T.eq(titles[#titles].title, "Scarica numeri", "un fumetto ha numeri")
        T.eq(titles[#titles].items[#titles[#titles].items].text, "Seleziona numeri…")
        s:list_menu()
        T.eq(titles[#titles].title, "Elenco dei numeri")
        T.eq(Series.queued_text(1, "comic"), "1 numero in coda")
        T.eq(Series.queued_text(3, "comic"), "3 numeri in coda")
        T.eq(Series.queued_text(3), "3 capitoli in coda")
        s:delete_menu()
        T.eq(notices[#notices], "Nessun numero scaricato in questa serie")
        -- adding and removing say «Libreria» the same way
        s:toggle_library()
        T.contains(notices[#notices], "Aggiunta alla Libreria")
        s.entry = lib:get(key)
        s:status_menu()
        local remove
        for _, it in ipairs(titles[#titles].items) do if it.text:find("Libreria", 1, true) then remove = it.text end end
        T.eq(remove, "Togli dalla Libreria", "stesso verbo e niente puntini: è immediato")
        -- standalone, Novità is called Novità
        local hub = a.hub
        a.hub, a.integrated = function() return false end, nil
        T.eq(Updates.new(a).title, "Novità")
        -- the settings path inside LibriMela in the messages
        a.hub = function() return true end
        lib.interrupted_restore, lib.interrupted_restore_shown = "rolled_back", nil
        local said
        a.alert = function(_, t) said = t end
        a:_store_problems()
        S.flush()
        T.contains(said or "", "Impostazioni Tascabile › Backup e dati")
        a.hub = hub
    end)
    lib.interrupted_restore, lib.interrupted_restore_shown = nil, nil
    lib:remove(key)
    assert(ok, err)
end)

T.test("T-08: all'apertura, un ripristino interrotto e annullato si dice", function()
    local lib = ctx.library
    local ok, err = pcall(function()
        for _, case in ipairs({ { "rolled_back", "com'era prima" }, { "failed", "Backup e dati" } }) do
            lib.interrupted_restore, lib.interrupted_restore_shown = case[1], nil
            lib.interrupted_restore_error = case[1] == "failed" and "annullamento incompleto: x" or nil
            S.shown = {}
            local a = App:new({ ctx = ctx })
            a:show()
            S.flush()
            local box = S.last("info")
            T.ok(box, case[1] .. ": avviso")
            T.contains(box and box.text or "", "ripristino")
            T.contains(box and box.text or "", case[2])
            if box then require("ui/uimanager"):close(box) end
            a:close()
            S.flush()
        end
    end)
    lib.interrupted_restore, lib.interrupted_restore_error, lib.interrupted_restore_shown = nil, nil, nil
    assert(ok, err)
end)

T.test("Elenchi di scelte (31 generi) in orizzontale: un solo elenco, niente «Altre azioni»", function()
    local Style = require("tascabile/ui/style")
    local W, H = S.SCREEN_W, S.SCREEN_H
    local style = ctx.settings:get("style")
    local ok, err = pcall(function()
        local choices = {}
        for i = 1, 31 do choices[i] = { text = "Genere " .. i, callback = function() end } end
        for _, size in ipairs({ { "Mela Colorsoft", 1696, 1272 }, { "Mela Paperwhite", 1448, 1072 } }) do
            S.SCREEN_W, S.SCREEN_H = size[2], size[3]
            ctx.settings:set("style", Style.DEFAULT)
            local a = App:new({ ctx = ctx })
            a:show()
            S.shown = {}
            a:menu("Generi", choices)
            S.flush()
            local w = S.last("buttons")
            T.ok(w, size[1] .. ": elenco mostrato")
            local texts = {}
            for _, row in ipairs(w and w.buttons or {}) do texts[#texts + 1] = row[1].text end
            T.eq(#texts, 31, size[1] .. ": tutte le scelte nello stesso elenco")
            T.ok(not table.concat(texts, "|"):find("Altre azioni", 1, true), size[1] .. ": niente «Altre azioni»")
            a:close()
            S.flush()
        end
    end)
    S.SCREEN_W, S.SCREEN_H = W, H
    ctx.settings:set("style", style)
    assert(ok, err)
end)

T.test("Menu «…» della serie dentro LibriMela: foglio di LibriMela, ultime voci in «Altre azioni»", function()
    local Series = require("tascabile/ui/screens/series")
    local Sheet = require("tascabile/ui/sheet")
    local LM = require("tascabile/ui/librimela")
    local key = "mangaworld:2278/berserk"
    ctx.library:add(key)
    local W, H = S.SCREEN_W, S.SCREEN_H
    local saved = package.loaded[LM.MODULE]
    local specs = {}
    local api = { API_VERSION = 1, MINOR = 2, active = function() return true end, attach = function() return {} end,
        menu = function(spec) specs[#specs + 1] = spec return {} end }
    for _, f in ipairs({ "largeTitle", "groupCaption", "searchField", "group", "segmented", "roundButton" }) do
        api[f] = function() return nil end
    end
    local ok, err = pcall(function()
        S.SCREEN_W, S.SCREEN_H = 1696, 1272
        package.loaded[LM.MODULE] = api
        -- Tascabile opened inside LibriMela (only the menu, nothing drawn)
        local a = App:new({ ctx = ctx })
        a.host = "librimela"
        local s = Series.new(a, { key = key, source = "mangaworld", id = "2278/berserk", title = "Berserk" })
        s.entry = ctx.library:get(key)
        s:more_menu()
        S.flush()
        local seen, pages = {}, 0
        while specs[#specs] and pages < 4 do
            pages = pages + 1
            local spec = specs[#specs]
            T.ok(#spec.items <= Sheet.capacity(true, true), "foglio " .. pages .. ": " .. #spec.items .. " voci")
            local more
            for _, it in ipairs(spec.items) do
                if it.text:match("^Altre azioni") then more = it else seen[it.text] = true end
            end
            if not more then break end
            local n = #specs
            more.callback()
            S.flush()
            T.ok(#specs > n, "«Altre azioni» apre un altro foglio di LibriMela")
        end
        T.ok(pages >= 1, "foglio di LibriMela mostrato")
        for _, label in ipairs({ "Aggiorna informazioni", "Stato di lettura…", "Seleziona capitoli…", "Togli dalla Libreria" }) do
            T.ok(seen[label], "voce raggiungibile: " .. label)
        end
    end)
    package.loaded[LM.MODULE] = saved
    S.SCREEN_W, S.SCREEN_H = W, H
    assert(ok, err)
end)

T.test("UI: in orizzontale Esplora, Altro, Download, catalogo e scheda serie entrano nello schermo", function()
    local Grid = require("tascabile/ui/grid")
    T.eq(Grid.columns(1272, 3, 1500), 3, "verticale: la scelta dell'utente")
    local W, H = S.SCREEN_W, S.SCREEN_H
    S.SCREEN_W, S.SCREEN_H = 1696, 1272
    local ok, err = pcall(function()
        T.eq(Grid.columns(1696, 3, 900), 4, "orizzontale (Colorsoft): 3 colonne diventano 4")
        T.eq(Grid.columns(1696, 2, 900), 3)
        local a = App:new({ ctx = ctx })
        a:show()
        local function fits(label)
            local content = a[1][1][2]
            local inner = content[1]:getSize()
            T.ok(inner.h <= content:getSize().h + 2, label .. ": contenuto " .. inner.h .. " > " .. content:getSize().h)
            T.ok(inner.w <= S.SCREEN_W + 2, label .. ": largo " .. inner.w)
        end
        for _, tab in ipairs({ "explore", "more" }) do
            a:switch(tab)
            fits(tab)
        end
        a:push(require("tascabile/ui/screens/downloads").new(a))
        fits("download")
        a:pop()
        local key = "mangaworld:2278/berserk"
        a:open_series(ctx.library:get(key))
        fits("scheda serie")
        local screen = a:current()
        T.ok((screen.first_rows or 0) >= 3, "almeno tre capitoli per pagina: " .. tostring(screen.first_rows))
        a:pop()
        a:close()
    end)
    S.SCREEN_W, S.SCREEN_H = W, H
    S.flush()
    T.ok(ok, err)
end)

T.test("UI: la verifica del Network Gateway dice quale passo non è riuscito, senza token", function()
    local More = require("tascabile/ui/screens/more")
    local TOKEN = string.rep("ab12", 16)
    local err = { kind = "gateway", code = "UNAUTHORIZED", status = 401, message = "Il Network Gateway ha rifiutato il token." }
    local text = More.gateway_failure({ step = "token", err = err })
    T.contains(text, "verifica del token")
    T.contains(text, "codice UNAUTHORIZED")
    T.contains(text, "HTTP 401")
    T.eq(text:find(TOKEN, 1, true), nil)
    T.contains(More.gateway_failure({ step = "server" }), "non risponde")
    T.contains(More.gateway_failure(nil), "Errore sconosciuto")
end)

T.test("Pagina della fonte cambiata: stato d'errore con il suo titolo, non «nessun risultato»", function()
    local err = { kind = "parse", message = "MangaWorld: pagina dell'archivio non riconosciuta. La pagina della fonte è cambiata." }
    T.eq(C.error_title(err), "Pagina della fonte cambiata")
    local text = S.render(C.error_state(app.theme, 600, 800, err, { retry = function() end }))
    T.contains(text, "Pagina della fonte cambiata")
    T.eq(text:find("Nessun risultato", 1, true), nil)
end)

-- ------------------------------------------------------------ AniList --

T.test("AniList: fonti collegate, Tracking, account, Gestisci fonti e manga non aggiunti", function()
    local saved_w, saved_h = S.SCREEN_W, S.SCREEN_H
    local ok, err = pcall(function()
        local root, now = T.tmpdir("ui-anilist"), 100
        local list, saves = {}, {}
        local fake = {
            viewer = function() return { id = 7, name = "lettore" } end,
            list_entry = function(_, _, media) local e = list[media] return e and { media = media, progress = e.progress, status = e.status } or false end,
            save = function(_, media, fields)
                saves[#saves + 1] = media
                local e = list[media] or { progress = 0 }
                for k, v in pairs(fields) do e[k] = v end
                list[media] = e
                return { media = media, progress = e.progress, status = e.status }
            end,
            collection = function()
                local out = {}
                for media, e in pairs(list) do out[media] = { media = media, progress = e.progress, status = e.status } end
                return out
            end,
            media_by_id = function(_, id) return { id = id, title = "Berserk", chapters = 380 } end,
            search = function() return { { id = 30002, title = "Berserk", chapters = 380, year = 1989 } } end,
        }
        local test_ctx = Context.new({
            data_dir = root .. "/tascabile", download_dir = root .. "/Tascabile", transport = transport,
            clock = function() return now end, sleep = function(seconds) now = now + seconds end,
            online = function() return true end, anilist_client = function() return fake end, soon = function(fn) fn() end,
        })
        local lib = test_ctx.library
        test_ctx.tracker.account:set_token("eyJhbGciOiJSUzI1NiJ9.eyJzdWIiOiIxMjMifQ.c2lnbmF0dXJlLWRpLXByb3Zh", { id = 7, name = "lettore" })
        local mw = lib:upsert({ source = "mangaworld", id = "2278/berserk", title = "Berserk", lang = "it", kind = "manga", anilist_id = 30002 }).key
        lib:add(mw)
        local wc = lib:upsert({ source = "weebcentral", id = "01J76XY/berserk", title = "Berserk", lang = "en", kind = "manga", anilist_id = 30002 }).key
        lib:link(mw, wc)
        T.eq(#lib:members(mw), 2, "due fonti unite")
        for _, size in ipairs({ { 1272, 1696 }, { 1072, 1448 } }) do
            S.SCREEN_W, S.SCREEN_H = size[1], size[2]
            local label = size[1] .. "x" .. size[2]
            local a = App:new({ ctx = test_ctx })
            a:show()
            a:open_series(lib:get(mw))
            local text = S.render(a)
            -- 0.48.0: the source in the bar opens the sources and the tracking
            T.contains(text, "MANGAWORLD +1", label)
            local series_screen = a:current()
            S.shown = {}
            S.tap(a, "MANGAWORLD +1")
            local said = {}
            for _, row in ipairs(S.last("buttons").buttons) do for _, b in ipairs(row) do said[#said + 1] = b.text end end
            said = table.concat(said, "|")
            T.contains(said, "✓ MangaWorld", label)
            T.contains(said, "WeebCentral", label)
            T.contains(said, "Gestisci fonti…", label)
            T.contains(said, "Tracking AniList…", label)
            S.shown = {}
            series_screen:open_tracking()
            text = S.render(a)
            T.contains(text, "AniList n. 30002", label .. ": id trovato nella pagina della fonte")
            a:current():link_known()
            text = S.render(a)
            T.contains(text, "Su questo Kindle", label)
            T.contains(text, "Scollega da AniList", label)
            T.ok(test_ctx.tracker:tracking(mw), label .. ": collegata dall'id della fonte")
            a:pop()
            text = S.render(a)
            T.contains(series_screen:tracking_label(), "AniList · Cap. 0", label .. ": collegata")
            series_screen:manage_sources()
            text = S.render(a)
            T.contains(text, "COLLEGATE", label)
            T.contains(text, "PRINCIPALE", label) -- 0.45.0: the black tag
            a:pop()
            a:pop()
            a:push(require("tascabile/ui/screens/anilist").new(a))
            text = S.render(a)
            T.contains(text, "Collegato come lettore", label)
            T.contains(text, "Importa", label)
            a:pop()
            -- everything added: no row for the manga not added
            test_ctx.tracker.data.last_import = { added = 3, english = 1, merged = { "Berserk" }, linked = 0, missing = {} }
            local acc = require("tascabile/ui/screens/anilist").new(a)
            a:push(acc)
            local function all_pages()
                acc.page = 1
                a:rebuild()
                local out = S.render(a)
                for p = 2, acc.pages or 1 do
                    acc.page = p
                    a:rebuild()
                    out = out .. S.render(a)
                end
                acc.page = 1
                return out
            end
            T.ok(not all_pages():find("Non aggiunti", 1, true), label .. ": niente da cercare")
            -- manga not added: Altro › AniList › Non aggiunti leads to their list (0.40.0;
            -- before, the summary in Tascabile's Libreria)
            local missing = {}
            for i = 1, 12 do missing[i] = "Manga mancante " .. i end
            test_ctx.tracker.data.last_import = { added = 0, english = 0, merged = {}, linked = 0,
                missing = missing, unreachable = { "Senza rete" }, media = { ["Manga mancante 1"] = 99901 } }
            text = all_pages()
            T.contains(text, "Non aggiunti", label)
            T.contains(text, "13", label .. ": 12 non trovati e 1 da riprovare")
            a:pop()
            local ImportMissing = require("tascabile/ui/screens/import_missing")
            local list = ImportMissing.new(a)
            a:push(list)
            text = S.render(a)
            T.contains(text, "Manga mancante 1", label)
            T.contains(text, "NON TROVATI · 12", label)
            assert(list.pages and list.pages >= 1, label .. ": pagine della lista")
            list:on_page(list.pages - 1)
            text = S.render(a)
            T.contains(text, "Senza rete", label .. ": da riprovare nell'ultima pagina")
            a:pop()
            test_ctx.tracker.data.last_import = nil
            a:close()
            test_ctx.tracker:untrack(mw)
            T.eq(test_ctx.tracker:tracking(mw), nil, label .. ": scollegata")
        end
    end)
    S.SCREEN_W, S.SCREEN_H = saved_w, saved_h
    S.flush()
    T.ok(ok, err)
end)

T.test("AniList: anilist.txt copiato a finestra aperta si importa aprendo la schermata AniList", function()
    local root = T.tmpdir("ui-anilist-file")
    local test_ctx = new_context(root)
    local a = App:new({ ctx = test_ctx })
    a:show()
    T.eq(test_ctx.tracker:logged_in(), false)
    local token = "eyJhbGciOiJSUzI1NiJ9.eyJzdWIiOiIxMjMifQ.c2lnbmF0dXJlLWRpLXByb3Zh"
    local f = assert(io.open(test_ctx.data_dir .. "/anilist.txt.txt", "wb"))
    f:write(token .. "\n")
    f:close()
    a:push(require("tascabile/ui/screens/anilist").new(a))
    T.eq(test_ctx.tracker:logged_in(), true, "token importato all'apertura della schermata")
    T.eq(require("tascabile/util/fs").exists(test_ctx.data_dir .. "/anilist.txt.txt"), false, "file eliminato")
    a:close()
    S.flush()
end)

T.test("Pulizia gruppo 2 (0.37.5): AniList si collega solo col file anilist.txt, niente codice QR", function()
    -- the QR login needed routes that no Network Gateway has (inventario delle funzioni, 13/12/2026)
    local test_ctx = new_context(T.tmpdir("ui-anilist-noqr"))
    local a = App:new({ ctx = test_ctx })
    a:show()
    a:push(require("tascabile/ui/screens/anilist").new(a))
    local text = S.render(a)
    T.contains(text, "anilist.txt")
    T.ok(not text:find("codice QR", 1, true), "nessuna riga del codice QR")
    local Gateway = require("tascabile/network/gateway")
    T.eq(Gateway.anilist_login, nil)
    T.eq(Gateway.anilist_poll, nil)
    T.eq(require("tascabile/ui/screens/anilist").start_qr, nil)
    a:close()
    S.flush()
end)

T.test("UI: le serie MangaDot restano come fonte che non c'è più, con tutti i loro dati (0.39.0)", function()
    -- 0.39.0: the move to Atsumaru is gone; a library from the Kindle still has MangaDot series
    local root = T.tmpdir("ui-retired")
    local test_ctx = new_context(root)
    local lib = test_ctx.library
    local model = require("tascabile/core/model")
    local key = lib:upsert({ source = "mangadot", id = "501", title = "Lanterna del Porto", kind = "manga", lang = "en",
        anilist_id = 424242, cover_url = "https://mangadot.example/cover/501.jpg" }).key
    lib:add(key)
    lib:set_status(key, "reading")
    lib:set_chapters(key, model.normalize_chapters({ { id = "u9001", number = 1 }, { id = "u9002", number = 2 } }, "asc", "manga"))
    lib:set_read(key, "u9001", true)
    assert(lib:save())
    T.eq(test_ctx:source("mangadot"), nil, "MangaDot non è più nel registro")
    T.eq(test_ctx:gone("mangadot").name, "MangaDot", "il nome resta, per i messaggi")
    T.eq(test_ctx:gone("mangadot").successor, nil, "nessuno spostamento")
    T.eq((pcall(require, "tascabile/ui/source_move")), false, "lo spostamento non c'è più")
    T.eq((pcall(require, "tascabile/core/source_move")), false)
    T.eq(require("tascabile/sources/registry").RETIRED, nil)
    -- the library holds nothing about a move (main.lua no longer offers one at opening:
    -- that path is not run here)
    local before = lib:get(key)
    T.eq(before.anilist_id, 424242)
    T.eq(lib.data.source_moves, nil)
    T.eq(test_ctx:gone("mangaworld"), nil)
    T.eq(test_ctx:gone("local"), nil)
    T.eq(test_ctx:gone("sconosciuta").name, "sconosciuta", "un id sconosciuto è una fonte tolta, non una serie locale")

    local a = App:new({ ctx = test_ctx })
    a:show()
    local requested = {}
    local real_request = test_ctx.covers.request
    test_ctx.covers.request = function(c, url, ...) requested[#requested + 1] = url return real_request(c, url, ...) end
    a:open_series(lib:get(key))
    local txt = S.render(a)
    T.contains(txt, "MangaDot · non più disponibile")
    a:refresh()
    T.same(requested, {}, "nessuna richiesta della copertina a una fonte tolta (P2)")
    test_ctx.covers.request = nil
    T.ok(not txt:find("File locali", 1, true), "non è una serie locale")
    T.contains(txt, "Collega una fonte", "il capitolo da leggere non è scaricato: il pulsante porta a Gestisci fonti")
    T.ok(not txt:find("Ricontrolla", 1, true), "niente «Ricontrolla»: non è una cartella")
    T.ok(not txt:find("Nessun file", 1, true), "i capitoli non sono file locali dimenticati")
    -- the row says it in words, and so does its menu
    local gone_tile = chapter_rows(a)[1]
    T.contains(S.render(gone_tile), "NON SCARICATO")
    S.shown = {}
    gone_tile.hold_callback()
    T.contains(S.last("buttons").title or "", "Non scaricato")
    -- no source, nothing to download: «Scarica» hidden or off in every style
    local C = require("tascabile/ui/components")
    for _, style in ipairs({ require("tascabile/ui/style").DEFAULT, "librimela" }) do
        C.set_style(style)
        a:refresh()
        T.contains(S.render(a), "non più disponibile", "stile " .. style)
        T.eq(#S.find_taps(a, "Scarica"), 0, "nessun «Scarica» da toccare nello stile " .. style)
        T.eq(#S.find_taps(a, "download.svg"), 0, "nessuna icona di download da toccare nello stile " .. style)
    end
    C.set_style(require("tascabile/ui/style").DEFAULT)
    a:refresh()
    a:current():manage_sources()
    T.contains(S.render(a), "non più disponibile", "anche in Gestisci fonti")
    a:pop()
    T.ok(lib:is_read(key, "u9001"), "le letture restano")
    local said
    a.notice = function(_, t) said = t end
    a:current():download_menu()
    T.contains(said, "MangaDot non è più disponibile")
    T.contains(said, "Gestisci")
    T.contains(said, "toglila dalla Libreria")
    a.notice = nil
    -- the data stay: AniList id, status, readings, in the library
    local e = lib:get(key)
    T.eq(e.anilist_id, 424242, "anilist_id resta")
    T.eq(e.in_library, true)
    T.eq(e.reading_status, "reading", "lo stato in Libreria resta")
    T.ok(lib:is_read(key, "u9001"))
    -- it can be taken out of the library by hand, like any series
    a:current():toggle_library()
    T.eq(lib:get(key).in_library, false, "tolta dalla Libreria a mano")
    T.eq(lib:get(key).anilist_id, 424242, "senza perdere i dati")
    lib:add(key)
    lib:set_status(key, "reading")
    a:pop()

    local Updates = require("tascabile/ui/screens/updates")
    local u = Updates.new(a)
    a:push(u)
    u:start()
    S.flush()
    T.eq(#u.gone, 1, "la serie non si salta in silenzio")
    T.eq(u.gone[1].key, key)
    T.contains(S.render(a), "1 serie da una fonte non più disponibile")
    a:close()
    S.flush()
end)

T.test("UI: una fonte che non si è caricata dice «non caricata», col suo nome, senza invitare a collegare (0.40.0)", function()
    local test_ctx = new_context(T.tmpdir("ui-unloaded"))
    local lib = test_ctx.library
    local key = lib:upsert({ source = "weebcentral", id = "u1", title = "Serie Ferma", kind = "manga", lang = "en" }).key
    lib:add(key)
    lib:set_chapters(key, require("tascabile/core/model").normalize_chapters({ { id = "c1", number = 1 } }, "asc", "manga"))
    -- as in a session where weebcentral.lua did not load
    local Registry = require("tascabile/sources/registry")
    local real_source, real_gone, real_message = test_ctx.source, test_ctx.gone, Registry.gone_message
    test_ctx.source = function(c, id) if id == "weebcentral" then return nil end return real_source(c, id) end
    test_ctx.gone = function(c, id)
        if id == "weebcentral" then return { name = "WeebCentral", status = "non caricata", unloaded = true } end
        return real_gone(c, id)
    end
    Registry.gone_message = function(id)
        if id == "weebcentral" then return "WeebCentral non si è caricata per un errore: riavvia KOReader." end
        return real_message(id)
    end
    local a = App:new({ ctx = test_ctx })
    a:show()
    local said
    a.notice = function(_, text) said = text end
    local ok, err = pcall(function()
        a:open_series(lib:get(key))
        local txt = S.render(a)
        T.contains(txt, "WeebCentral · non caricata")
        T.contains(txt, "Fonte non caricata")
        T.ok(not txt:find("Collega una fonte", 1, true), "niente «Collega una fonte»")
        T.ok(not txt:find("non più disponibile", 1, true))
        S.tap(a, "Fonte non caricata")
        T.contains(said or "", "riavvia KOReader")
    end)
    Registry.gone_message = real_message
    a:close()
    S.flush()
    assert(ok, err)
end)

T.test("UI: collegare Atsumaru a una serie MangaDot da Gestisci fonti basta per continuarla (0.39.2)", function()
    local test_ctx = new_context(T.tmpdir("ui-gone-link"))
    local lib = test_ctx.library
    local model = require("tascabile/core/model")
    local md = lib:upsert({ source = "mangadot", id = "501", title = "Lanterna del Porto", kind = "manga", lang = "en",
        anilist_id = 424242 }).key
    lib:add(md)
    lib:set_status(md, "reading")
    lib:set_chapters(md, model.normalize_chapters({ { id = "u1", number = 1 }, { id = "u2", number = 2 } }, "asc", "manga"))
    lib:set_read(md, "u1", true)
    lib:set_progress(md, "u2", 4, 12)
    -- Atsumaru answers with the series and its chapters (no network)
    local fake = setmetatable({ series = function(_, id)
        return { source = "atsu", id = id, key = "atsu:" .. id, title = "Lanterna del Porto", kind = "manga", lang = "en",
            anilist_id = 424242, chapters = model.normalize_chapters({ { id = "a1", number = 1 }, { id = "a2", number = 2 },
                { id = "a3", number = 3 } }, "asc", "manga") }
    end }, { __index = test_ctx:source("atsu") })
    local real_source = test_ctx.source
    test_ctx.source = function(c, id) if id == "atsu" then return fake end return real_source(c, id) end
    local a = App:new({ ctx = test_ctx })
    a:show()
    a.online = function(_, fn) return fn() end
    a.task = function(_, _, work, done) done(work()) end
    a:open_series(lib:get(md))
    local series = a:current()
    series:manage_sources()
    a:current():link({ source = "atsu", id = "aB3dE", key = "atsu:aB3dE" })
    T.eq(lib:primary_key(md), "atsu:aB3dE", "Atsumaru diventa principale")
    a:pop() -- back to the series page
    T.eq(series.key, "atsu:aB3dE", "la scheda passa alla fonte nuova")
    local txt = S.render(a)
    T.ok(not txt:find("non più disponibile", 1, true), "la scheda non dice più «non più disponibile»")
    T.ok(not txt:find("Collega una fonte", 1, true))
    -- «Continua a leggere» resumes chapter 2 on Atsumaru, page 4
    local cont = lib:continue_reading(5)
    T.eq(cont[1] and cont[1].key, "atsu:aB3dE")
    local info = require("tascabile/ui/resume").for_series(lib, cont[1].key)
    T.eq(info.action, "resume")
    local r = lib:resume(cont[1].key)
    T.eq(r.chapter.id, "a2", "capitolo 2 di Atsumaru")
    T.eq(r.progress and r.progress.page, 4, "alla pagina giusta")
    -- 0.39.3: in «Gestisci fonti» MangaDot can only be unlinked, not made primary again
    series:manage_sources()
    local txt2 = S.render(a)
    T.contains(txt2, "non più disponibile")
    T.ok(not txt2:find("Rendi principale", 1, true), "niente «Rendi principale» per MangaDot")
    a:pop()
    a:close()
    S.flush()
    -- 0.39.3: a work linked in 0.39.0 with MangaDot primary passes to Atsumaru when Tascabile opens
    local root = T.tmpdir("ui-gone-heal")
    local old = require("tascabile/storage/library").open(root .. "/tascabile/library")
    local md2 = old:upsert({ source = "mangadot", id = "9", title = "Vecchia", kind = "manga", lang = "en" }).key
    local at2 = old:upsert({ source = "atsu", id = "V9", title = "Vecchia", kind = "manga", lang = "en" }).key
    old:add(md2)
    old:_works().w1 = { primary = md2, members = { md2, at2 } }
    old:get(md2).work, old:get(at2).work = "w1", "w1"
    old.store:mark_dirty()
    old:save()
    local healed = new_context(root)
    T.eq(healed.library:primary_key(md2), at2, "all'apertura la principale è Atsumaru")
    T.eq(healed.library:get(at2).in_library, true)
end)

T.test("Ultimi aggiornamenti: un errore su una serie non blocca il giro (resta l'errore, «Aggiorna» riparte)", function()
    local Async = require("tascabile/network/async")
    local test_ctx = new_context(T.tmpdir("ui-updates-err"))
    local lib = test_ctx.library
    for _, id in ipairs({ "a", "b" }) do lib:add(lib:upsert({ source = "mangaworld", id = id, title = "Serie " .. id }).key) end
    local fake = { id = "mangaworld", chapters = function() return { { id = "c1", number = 1, order = 1 } } end }
    test_ctx.source = function() return fake end
    local set_chapters, calls = lib.set_chapters, 0
    lib.set_chapters = function(l, key, ...)
        calls = calls + 1
        if key == "mangaworld:a" then error("guasto di prova") end
        return set_chapters(l, key, ...)
    end
    local raise = Async.raise_callback_errors
    Async.raise_callback_errors = false -- as on the device: the error goes to the log
    local a = App:new({ ctx = test_ctx })
    local ok, err = pcall(function()
        a:show()
        local u = require("tascabile/ui/screens/updates").new(a)
        a:push(u)
        u:start()
        S.flush()
        T.eq(u.running, false, "il giro finisce")
        T.eq(u.done, 2)
        T.eq(#u.errors, 1, "la serie non riuscita è fra gli errori")
        T.eq(u.errors[1].key, "mangaworld:a")
        T.eq(#lib:chapter_data("mangaworld:b").chapters, 1, "l'altra serie è aggiornata")
        u:start()
        S.flush()
        T.eq(calls, 4, "«Aggiorna» riparte")
    end)
    Async.raise_callback_errors = raise
    lib.set_chapters = set_chapters
    a:close()
    S.flush()
    assert(ok, err)
end)

T.test("Gestione delle fonti (Mela): al massimo 3 pagine, senza interruttori 18+", function()
    local Style = require("tascabile/ui/style")
    local saved_w, saved_h = S.SCREEN_W, S.SCREEN_H
    local saved_style = ctx.settings:get("style")
    local enabled = {}
    for _, def in ipairs(require("tascabile/sources/registry").definitions()) do
        enabled[def.id] = ctx.settings:source_enabled(def.id)
        ctx.settings:set_source_enabled(def.id, true)
    end
    local ok, err = pcall(function()
        for _, size in ipairs({ { "Colorsoft", 1272, 1696 }, { "Paperwhite", 1236, 1648 }, { "Paperwhite 7", 1072, 1448 } }) do
            S.SCREEN_W, S.SCREEN_H = size[2], size[3]
            ctx.settings:set("style", Style.DEFAULT)
            local a = App:new({ ctx = ctx })
            a:switch("more")
            a:push(require("tascabile/ui/screens/sources").new(a))
            S.render(a)
            local screen = a:current()
            local all = S.render(a)
            for _ = 2, screen.pages or 1 do screen:on_page(1) all = all .. S.render(a) end
            T.ok((screen.pages or 1) <= 3, size[1] .. ": " .. tostring(screen.pages) .. " pagine")
            T.ok(not all:find("adulti", 1, true), size[1] .. ": nessun interruttore 18+")
            a:close()
        end
    end)
    for id, on in pairs(enabled) do ctx.settings:set_source_enabled(id, on) end
    ctx.settings:set("style", saved_style)
    S.SCREEN_W, S.SCREEN_H = saved_w, saved_h
    assert(ok, err)
end)

T.test("§1.2: ogni schermata sta nell'altezza che riceve (stili, Paperwhite, orizzontale, dentro LibriMela)", function()
    local Style = require("tascabile/ui/style")
    local LM = require("tascabile/ui/librimela")
    local saved_w, saved_h = S.SCREEN_W, S.SCREEN_H
    local saved_lm = package.loaded[LM.MODULE]
    local enabled = {}
    for _, def in ipairs(require("tascabile/sources/registry").definitions()) do
        enabled[def.id] = ctx.settings:source_enabled(def.id)
        ctx.settings:set_source_enabled(def.id, true) -- every source: the longest Esplora
    end
    -- LibriMela 4 with its building blocks at their real heights (row_h 52, margin 28)
    local function lm_api()
        local function box(w, h) return C.box(w, h, app.theme.text) end
        return {
            API_VERSION = 1, MINOR = 2,
            active = function() return true end,
            attach = function()
                local top, bottom = C.px(36), C.px(74)
                return { x = 0, y = top, w = S.SCREEN_W, h = S.SCREEN_H - top - bottom }
            end,
            update = function() return true end,
            setTab = function() return true end,
            tokens = function() return { colors = {}, fonts = {}, lengths = { margin = C.px(28), radius_card = C.px(22) } } end,
            menu = function() return {} end,
            largeTitle = function() return box(S.SCREEN_W, C.px(56)) end,
            groupCaption = function(_, w) return box(w or 100, C.px(40)) end,
            searchField = function(o) return box(o.width or 100, C.px(52)) end,
            group = function(o)
                local g = box(o.width, #o.rows * C.px(52) + 2)
                g.lm_rows = o.rows
                return g
            end,
            segmented = function(o) return box(o.width or 100, C.px(44)) end,
            roundButton = function() return box(C.px(48), C.px(48)) end,
        }
    end
    local fails = {}
    local function check(a, label)
        local content = a[1][1][2] -- top bar, content, nav
        local inner, room = content[1]:getSize().h, content:getSize().h
        if inner > room + 2 then fails[#fails + 1] = string.format("%s: %d > %d", label, inner, room) end
    end
    local function screens(a, label)
        local tabs = a.integrated and a.host == "librimela" and { "explore", "updates", "more" }
            or { "updates", "explore", "more" }
        for _, tab in ipairs(tabs) do
            a:switch(tab)
            check(a, label .. " " .. tab)
            -- every page of a paged screen
            local cur = a:current()
            for p = 2, math.min(cur.pages or 1, 5) do
                cur.page = p
                a:refresh()
                check(a, label .. " " .. tab .. " pagina " .. p)
            end
            cur.page = 1
        end
        for _, item in ipairs({ { "downloads" }, { "sources" }, { "more", "fonti" }, { "more", "dati" },
            { "more", "aspetto" }, { "more", "lettura" }, { "more", "archivio" }, { "more", "aggiornamenti" } }) do
            a:push(require("tascabile/ui/screens/" .. item[1]).new(a, item[2]))
            check(a, label .. " " .. table.concat(item, "/"))
            a:pop()
        end
    end
    local sizes = { { "Colorsoft", 1272, 1696 }, { "Paperwhite", 1236, 1648 }, { "orizzontale", 1696, 1272 } }
    for _, size in ipairs(sizes) do
        S.SCREEN_W, S.SCREEN_H = size[2], size[3]
        for _, style in ipairs({ Style.DEFAULT }) do
            ctx.settings:set("style", style)
            local a = App:new({ ctx = ctx })
            a:show()
            C.set_style(style)
            a:refresh()
            screens(a, size[1] .. " " .. style)
            a:close()
        end
        package.loaded[LM.MODULE] = lm_api()
        local a = App:new({ ctx = ctx, origin = "explore" })
        a:show()
        T.ok(a.integrated and a.host == "librimela", "dentro LibriMela")
        if size[1] == "Colorsoft" then
            -- the case seen in LibriMela's Home: the last source (BatCave) under its bar
            T.eq(a.theme.margin, C.px(28), "margine dal token lengths.margin di LibriMela")
            -- title row and search field start at LibriMela's margin, as its own pages
            local bar = a[1][1][1]
            T.eq(bar[2][1].width, C.px(28), "titolo al margine di LibriMela")
            local all = ctx:enabled_sources()
            local last = all[#all]
            a:switch("explore")
            -- 0.44.0: every source is a card above the search, the last one too
            local txt = S.render(a)
            for _, s in ipairs(all) do T.contains(txt, s.name, "scheda di " .. s.name) end
            S.tap(a, last.name)
            T.eq(#a:stack(), 1, "l'ultima fonte si sceglie")
            check(a, "LibriMela Esplora con l'ultima fonte scelta")
            S.tap(a, last.name)
            T.eq(a:current().source.id, last.id, "e si apre")
            a:pop()
            ctx.settings:set("explore_source", nil)
        end
        screens(a, size[1] .. " LibriMela")
        a:close()
        package.loaded[LM.MODULE] = saved_lm
    end
    S.SCREEN_W, S.SCREEN_H = saved_w, saved_h
    for id, on in pairs(enabled) do ctx.settings:set_source_enabled(id, on) end
    ctx.settings:set("style", nil)
    C.set_style(Style.DEFAULT)
    app:refresh()
    S.flush()
    T.eq(#fails, 0, "schermate che sforano:\n" .. table.concat(fails, "\n"))
end)

T.test("TS-UI-03: offline, rifiutato il Wi-Fi, verifica fonte e collegamento non restano «in corso»", function()
    local NetworkMgr = require("ui/network/manager")
    local orig_run, orig_conn, orig_online = NetworkMgr.runWhenOnline, NetworkMgr.isConnected, NetworkMgr.isOnline
    NetworkMgr.isConnected = function() return false end
    NetworkMgr.isOnline = function() return false end
    NetworkMgr.runWhenOnline = function() end -- the user says «No» to the Wi-Fi
    local test_ctx = new_context(T.tmpdir("ts-ui-03"))
    local a = App:new({ ctx = test_ctx })
    local ok, err = pcall(function()
        a:show()
        -- the state seen by the last redraw of each screen
        local seen = {}
        local function watch(screen, read)
            local refresh, refresh_if = a.refresh, a.refresh_if_current
            a.refresh = function(self, ...) seen[screen] = read() return refresh(self, ...) end
            a.refresh_if_current = function(self, s, ...) if s == screen then seen[screen] = read() end
                return refresh_if(self, s, ...) end
            return function() a.refresh, a.refresh_if_current = refresh, refresh_if end
        end
        local Sources = require("tascabile/ui/screens/sources")
        local s = Sources.new(a)
        a:push(s)
        local source = test_ctx:source("mangaworld")
        local stop = watch(s, function() return s.checks[source.id] and s.checks[source.id].running end)
        s:check(source)
        stop()
        T.ok(not seen[s], "verifica fonte: ridisegnata dopo l'errore")
        local SeriesSources = require("tascabile/ui/screens/series_sources")
        local ss = setmetatable({ app = a, key = "mangaworld:x" }, { __index = SeriesSources })
        a.alert = function() end
        stop = watch(ss, function() return ss.linking end)
        a.current = function() return ss end
        ss:link({ source = "mangaworld", id = "x", key = "mangaworld:x" })
        stop()
        T.eq(seen[ss], nil, "collegamento: ridisegnato senza «in corso»")
    end)
    NetworkMgr.runWhenOnline, NetworkMgr.isConnected, NetworkMgr.isOnline = orig_run, orig_conn, orig_online
    a.current = nil
    pcall(a.close, a)
    S.flush()
    assert(ok, err)
end)

T.test("TS-UI-03: Wi-Fi accettato dopo l'avviso offline: di nuovo «in corso», e un lavoro solo", function()
    local NetworkMgr = require("ui/network/manager")
    local orig_run, orig_conn, orig_online = NetworkMgr.runWhenOnline, NetworkMgr.isConnected, NetworkMgr.isOnline
    local waiting = {}
    NetworkMgr.isConnected = function() return false end
    NetworkMgr.isOnline = function() return false end
    NetworkMgr.runWhenOnline = function(_, fn) waiting[#waiting + 1] = fn end -- KOReader asks, then runs fn
    local test_ctx = new_context(T.tmpdir("ts-ui-03b"))
    local a = App:new({ ctx = test_ctx })
    local ok, err = pcall(function()
        a:show()
        local tasks, seen = {}, {}
        a.task = function(_, screen, _, _) tasks[#tasks + 1] = screen seen[#seen + 1] = screen.__state() end
        local alerts = 0
        a.alert = function() alerts = alerts + 1 end
        local function wifi_on()
            local list = waiting
            waiting = {}
            for _, fn in ipairs(list) do fn() end
        end
        -- check of a source
        local Sources = require("tascabile/ui/screens/sources")
        local s = Sources.new(a)
        a:push(s)
        local source = test_ctx:source("mangaworld")
        s.__state = function() return s.checks[source.id] and s.checks[source.id].running end
        s:check(source)
        s:check(source) -- tapped twice while offline
        T.ok(not s.checks[source.id].running, "offline: non in corso")
        wifi_on()
        T.eq(#tasks, 1, "verifica partita col Wi-Fi, una volta sola")
        T.eq(seen[1], true, "di nuovo «in corso» prima del lavoro")
        -- link from «Fonti della serie», tapped twice while offline
        local SeriesSources = require("tascabile/ui/screens/series_sources")
        local ss = setmetatable({ app = a, key = "mangaworld:x" }, { __index = SeriesSources })
        ss.__state = function() return ss.linking end
        local item = { source = "mangaworld", id = "x", key = "mangaworld:x" }
        ss:link(item)
        ss:link(item)
        T.eq(alerts, 0, "nessun «Collegamento non riuscito» prima della risposta sul Wi-Fi")
        T.eq(ss.linking, nil)
        wifi_on()
        T.eq(#tasks, 2, "un collegamento solo, non due")
        T.eq(seen[2], "mangaworld:x", "collegamento di nuovo «in corso»")
        -- revisione della 0.36.0: searches tapped twice while offline start once
        local key = test_ctx.library:upsert({ source = "mangaworld", id = "1/b", title = "B", kind = "manga", lang = "it" }).key
        local tr = require("tascabile/ui/screens/tracking").new(a, key)
        a:push(tr)
        tr.__state = function() return tr.searching end
        tr:search("Uno")
        tr:search("Due")
        wifi_on()
        T.eq(#tasks, 3, "Tracking: una ricerca sola, non tre")
        T.eq(tr.query, "Due")
        local ss2 = require("tascabile/ui/screens/series_sources").new(a, { key = key, entry = test_ctx.library:get(key) })
        a:push(ss2)
        ss2.__state = function() return ss2.searching end
        ss2:search("Uno")
        ss2:search("Due")
        wifi_on()
        T.eq(#tasks, 4, "Fonti della serie: una ricerca sola, non due")
    end)
    NetworkMgr.runWhenOnline, NetworkMgr.isConnected, NetworkMgr.isOnline = orig_run, orig_conn, orig_online
    pcall(a.close, a)
    S.flush()
    assert(ok, err)
end)

T.test("TS-UI-07: nessun lavoro di rete parte per una schermata lasciata o una finestra chiusa", function()
    local test_ctx = new_context(T.tmpdir("ts-ui-07"))
    local a = App:new({ ctx = test_ctx })
    a:show()
    local Sources = require("tascabile/ui/screens/sources")
    local s = Sources.new(a)
    a:push(s)
    a:pop()
    T.ok(s.left, "ogni schermata lasciata lo sa")
    local ran = 0
    a:task(s, function() ran = ran + 1 return true end, function() ran = ran + 10 end)
    T.eq(ran, 0, "schermata lasciata: niente lavoro")
    -- pushed again (same object): it works again
    a:push(s)
    T.ok(not s.left)
    a:task(s, function() ran = ran + 1 return true end, function() end)
    T.eq(ran, 1)
    a:close()
    S.flush()
    a:task({}, function() ran = ran + 1 return true end, function() end)
    T.eq(ran, 1, "finestra chiusa: niente lavoro")
end)

T.test("TS-UI-08: dopo la lettura AniList e Tracking si aggiornano ancora", function()
    local test_ctx = new_context(T.tmpdir("ts-ui-08"))
    local tracker = test_ctx.tracker
    local a = App:new({ ctx = test_ctx })
    a:show()
    local key = test_ctx.library:upsert({ source = "mangaworld", id = "1/b", title = "B", kind = "manga", lang = "it" }).key
    a:push(require("tascabile/ui/screens/anilist").new(a))
    a:push(require("tascabile/ui/screens/tracking").new(a, key))
    local with_window = #tracker.listeners
    local saved = a:snapshot()
    a:close(true)
    S.flush()
    T.ok(#tracker.listeners < with_window, "alla chiusura i listener si tolgono")
    local b = App:new({ ctx = test_ctx })
    b:show()
    T.ok(b:restore(saved))
    T.eq(#tracker.listeners, with_window, "di nuovo attaccate al tracker")
    b:close()
    S.flush()
end)

T.test("TS-UI-07/08: dopo la lettura nessuna schermata resta «in corso»", function()
    local test_ctx = new_context(T.tmpdir("ts-ui-08b"))
    local a = App:new({ ctx = test_ctx })
    a:show()
    local key = test_ctx.library:upsert({ source = "mangaworld", id = "1/b", title = "B", kind = "manga", lang = "it" }).key
    local acc = require("tascabile/ui/screens/anilist").new(a)
    a:push(acc)
    local tr = require("tascabile/ui/screens/tracking").new(a, key)
    a:push(tr)
    -- work in flight when the window closes (a chapter opened from another tab)
    tr.searching = true
    local saved = a:snapshot()
    a:close(true)
    S.flush()
    local b = App:new({ ctx = test_ctx })
    b:show()
    T.ok(b:restore(saved))
    T.ok(not tr.searching, "Tracking non resta su «Cerco…»")
    T.ok(acc.listener, "Account di nuovo in ascolto di AniList")
    b:close(true)
    S.flush()
end)

T.test("TS-UI-01: il ridisegno libera l'albero dei widget di prima", function()
    app:refresh()
    local old = app.root[1]
    local freed = 0
    old.free = function() freed = freed + 1 end
    app:refresh()
    T.ok(app.root[1] ~= old, "albero nuovo")
    T.eq(freed, 1, "il vecchio va liberato una volta")
end)

-- a fake decoder: counts decodes and the images freed (TS-UI-10)
local function fake_render()
    local log = { decoded = 0, freed = 0, live = 0 }
    local function bb(w, h)
        log.live = log.live + 1
        return { w = w, h = h, getWidth = function(s) return s.w end, getHeight = function(s) return s.h end,
            getType = function() return 5 end,
            free = function(s)
                if s.done then return end
                s.done = true
                log.freed = log.freed + 1
                log.live = log.live - 1
            end }
    end
    local R = {}
    function R:renderImageFile(_path, _frames) log.decoded = log.decoded + 1 return bb(600, 900) end
    function R:scaleBlitBuffer(src, w, h, free_orig)
        if src:getWidth() == w and src:getHeight() == h then return src end
        local out = bb(w, h)
        if free_orig ~= false then src:free() end
        return out
    end
    return R, log
end

local function cover_screen(paths)
    return { title = "Copertine", build = function(_, w)
        local row = {}
        for _, p in ipairs(paths) do row[#row + 1] = C.cover(app.theme, p, C.px(100), C.px(150), "x") end
        return C.vgroup(row)
    end }
end

T.test("TS-UI-02: dithering hardware chiesto con le copertine e con i colori", function()
    local UIManager = require("ui/uimanager")
    local real = UIManager.setDirty
    local asked
    UIManager.setDirty = function(_, _w, fn) asked = { fn() } end
    local was = S.COLOR
    S.COLOR = false
    app:_load_theme()
    app:refresh()
    T.ok(not app.dithered and not asked[3], "senza copertine e senza colori niente dithering")
    local dir = T.tmpdir("ts-ui-02")
    local f = io.open(dir .. "/c.jpg", "wb") f:write("x") f:close()
    app:push(cover_screen({ dir .. "/c.jpg" }))
    T.ok(app.dithered and asked[3], "con una copertina: dithering")
    app:pop()
    T.ok(not app.dithered, "tornati alla Home senza copertine")
    S.COLOR = true
    app:_load_theme()
    app:refresh()
    T.ok(app.dithered and asked[3], "con i colori: dithering")
    S.COLOR = was
    app:_load_theme()
    UIManager.setDirty = real
end)

T.test("TS-UI-10: una copertina si decodifica una volta finché resta a schermo", function()
    local R, log = fake_render()
    local real = package.loaded["ui/renderimage"]
    package.loaded["ui/renderimage"] = R
    local dir = T.tmpdir("ts-ui-10")
    local paths = {}
    for i = 1, 3 do
        paths[i] = dir .. "/c" .. i .. ".jpg"
        local f = io.open(paths[i], "wb") f:write("img" .. i) f:close()
    end
    local shown = { paths[1], paths[2], paths[3] }
    app:push(cover_screen(shown))
    T.eq(log.decoded, 3)
    app:refresh()
    app:refresh()
    T.eq(log.decoded, 3, "i ridisegni non decodificano di nuovo")
    T.eq(log.live, 3, "una miniatura per copertina")
    -- another page of the same screen: the covers no longer shown are freed
    shown[1], shown[2] = nil, nil
    shown[1] = paths[3]
    shown[3] = nil
    app:refresh()
    T.eq(log.decoded, 3, "la copertina ancora visibile resta")
    T.eq(log.live, 1, "le altre sono liberate")
    app:pop()
    T.eq(log.live, 0, "uscendo non resta nulla")
    -- closing the window frees what is still cached
    app:push(cover_screen({ paths[1] }))
    T.eq(log.live, 1)
    local test_ctx = new_context(T.tmpdir("ts-ui-10b"))
    local a = App:new({ ctx = test_ctx })
    a:show()
    a:push(cover_screen({ paths[2] }))
    T.eq(log.live, 2)
    a:close()
    T.eq(log.live, 1, "la finestra chiusa libera le sue copertine, non quelle di un'altra")
    app:pop()
    T.eq(log.live, 0)
    package.loaded["ui/renderimage"] = real
end)

-- LibriMela 4.10.29 (UI API MINOR 7, «Correzione colori»): a fake host whose level the test changes
local function fake_colorfix(minor)
    local st = { level = "medium", saturated = {}, modes = {}, calls = 0 }
    local SAT = { off = 1.0, light = 1.2, medium = 1.35, strong = 1.5 }
    st.api = {
        API_VERSION = 1, MINOR = minor or 7,
        active = function() return true end, available = function() return true end,
        attach = function(_, o) st.opts = o return { x = 0, y = 36, w = S.SCREEN_W, h = S.SCREEN_H - 110 } end,
        update = function() return true end, setTab = function() return true end,
        tokens = function() return { colors = {}, fonts = {} } end,
        colorFix = function()
            return { level = st.level, saturation = SAT[st.level],
                screen_refresh = st.level == "strong" and "flashui" or "ui" }
        end,
        saturate = function(bb)
            st.calls = st.calls + 1
            if st.level ~= "off" then st.saturated[#st.saturated + 1] = st.level bb.saturation = SAT[st.level] end
            return bb
        end,
        refreshMode = function(mode, has_images, page_change)
            st.modes[#st.modes + 1] = { mode, has_images, page_change }
            if mode == "ui" and has_images and page_change ~= false and st.level == "strong" then return "flashui" end
            return mode
        end,
    }
    return st
end

T.test("0.38.0: copertine in cache saturate col livello di LibriMela, il livello nella chiave", function()
    local LM = require("tascabile/ui/librimela")
    local saved, real = package.loaded[LM.MODULE], package.loaded["ui/renderimage"]
    local R, log = fake_render()
    package.loaded["ui/renderimage"] = R
    local was = S.COLOR
    S.COLOR = true
    app:_load_theme()
    local dir = T.tmpdir("cf-cache")
    local paths = {}
    for i = 1, 2 do
        paths[i] = dir .. "/c" .. i .. ".jpg"
        local f = io.open(paths[i], "wb") f:write("img" .. i) f:close()
    end
    local st = fake_colorfix(7)
    package.loaded[LM.MODULE] = st.api
    app:push(cover_screen(paths))
    T.eq(log.decoded, 2)
    T.eq(#st.saturated, 2, "Media: le due copertine saturate")
    app:refresh()
    T.eq(log.decoded, 2, "un ridisegno allo stesso livello non decodifica")
    T.eq(#st.saturated, 2, "e non satura di nuovo (già saturate in cache)")
    -- the user picks Spenta: new cache entries, never saturated; the old ones are freed
    st.level = "off"
    app:refresh()
    T.eq(log.decoded, 4, "il livello è nella chiave della cache")
    T.eq(#st.saturated, 2, "Spenta: niente saturazione")
    T.eq(st.calls, 2, "a Spenta Tascabile non chiede nemmeno la saturazione")
    T.eq(log.live, 2, "le copertine del livello di prima liberate")
    st.level = "strong"
    app:refresh()
    T.eq(log.decoded, 6)
    T.eq(st.saturated[3], "strong")
    T.eq(#st.saturated, 4)
    -- a level Tascabile does not know (a newer LibriMela): as Spenta
    st.level = "ultra"
    app:refresh()
    T.eq(st.calls, 4, "livello sconosciuto: niente saturazione")
    app:pop()
    -- LibriMela 4.10.27 or older (MINOR 6; the 4.10.28 is already MINOR 7): no colour correction
    S.COLOR = true
    app:_load_theme()
    local old = fake_colorfix(6)
    old.level = "strong"
    package.loaded[LM.MODULE] = old.api
    app:push(cover_screen(paths))
    T.eq(#old.saturated, 0, "MINOR 6: niente saturazione")
    app:pop()
    -- a LibriMela that fails: covers drawn as they are, no error
    local bad = fake_colorfix(7)
    bad.api.colorFix = function() error("rotto") end
    bad.api.saturate = function() error("rotto") end
    package.loaded[LM.MODULE] = bad.api
    local okp, errp = pcall(function() app:push(cover_screen(paths)) end)
    T.ok(okp, errp)
    app:pop()
    T.eq(log.live, 0)
    -- gray theme: the covers are gray (the stub's images count as gray already), never
    -- saturated, and the level is not in their key (a new level decodes nothing)
    local BB = package.loaded["ffi/blitbuffer"]
    local bb8 = BB.TYPE_BB8
    BB.TYPE_BB8 = 5
    package.loaded[LM.MODULE] = st.api
    S.COLOR = false
    app:_load_theme()
    st.level = "medium"
    local calls, decoded = st.calls, log.decoded
    app:push(cover_screen(paths))
    T.eq(log.decoded, decoded + 2, "copertine grigie in cache")
    T.eq(st.calls, calls, "tema grigio: saturate non chiesta")
    st.level = "strong"
    app:refresh()
    T.eq(log.decoded, decoded + 2, "tema grigio: il livello non è nella chiave")
    T.eq(st.calls, calls)
    app:pop()
    T.eq(log.live, 0)
    BB.TYPE_BB8 = bb8
    package.loaded["ui/renderimage"] = real
    package.loaded[LM.MODULE] = saved
    S.COLOR = was
    app:_load_theme()
end)

T.test("0.38.0: refresh a colori delle griglie solo a Forte, solo al cambio pagina con copertine", function()
    local LM = require("tascabile/ui/librimela")
    local UIManager = require("ui/uimanager")
    local saved, real, realR = package.loaded[LM.MODULE], UIManager.setDirty, package.loaded["ui/renderimage"]
    package.loaded["ui/renderimage"] = (fake_render())
    local was = S.COLOR
    S.COLOR = true
    app:_load_theme()
    local asked
    UIManager.setDirty = function(_, _w, fn) asked = { fn() } end
    local st = fake_colorfix(7)
    st.level = "strong"
    package.loaded[LM.MODULE] = st.api
    local dir = T.tmpdir("cf-refresh")
    local f = io.open(dir .. "/c.jpg", "wb") f:write("x") f:close()
    -- opening a screen with covers is not a page change: no colour flash, nothing asked
    app.refresh_count = 0
    app:push(cover_screen({ dir .. "/c.jpg" }))
    T.ok(asked[1] ~= "flashui", "aprire una schermata non lampeggia")
    T.eq(#st.modes, 0, "refreshMode non chiesto aprendo una schermata")
    app.refresh_count = 0
    app:refresh("page")
    T.eq(asked[1], "flashui", "Forte, cambio pagina con copertine: refresh a colori")
    T.eq(st.modes[#st.modes][1], "ui")
    T.eq(st.modes[#st.modes][2], true)
    T.eq(st.modes[#st.modes][3], true, "la regola la decide LibriMela, con page_change")
    app.refresh_count = 0
    app:refresh("flip")
    T.eq(asked[1], "partial", "un cambio di schermata o di filtro non lampeggia")
    T.eq(#st.modes, 1, "e non chiede refreshMode")
    app:refresh()
    T.eq(asked[1], "ui", "un ridisegno qualsiasi resta ui")
    app:refresh("full")
    T.eq(asked[1], "full", "il refresh completo resta completo")
    st.level = "medium"
    app.refresh_count = 0
    app:refresh("page")
    T.eq(asked[1], "partial", "Media: nessun refresh a colori")
    -- gray theme («bianco e nero»): gray covers, never a colour flash
    st.level = "strong"
    S.COLOR = false
    app:_load_theme()
    local n = #st.modes
    app.refresh_count = 0
    app:refresh("page")
    T.eq(asked[1], "partial", "tema grigio: niente flashui")
    T.eq(#st.modes, n, "tema grigio: refreshMode non chiesto")
    S.COLOR = true
    app:_load_theme()
    app.refresh_count = 0
    app:pop()
    T.ok(asked[1] ~= "flashui", "tornare indietro non lampeggia")
    app.refresh_count = 0
    app:refresh("page")
    T.eq(asked[1], "partial", "senza copertine: nessun refresh a colori")
    -- MINOR 6: Tascabile's refreshes as before
    local old = fake_colorfix(6)
    old.level = "strong"
    package.loaded[LM.MODULE] = old.api
    app:push(cover_screen({ dir .. "/c.jpg" }))
    app.refresh_count = 0
    app:refresh("page")
    T.eq(asked[1], "partial")
    T.eq(#old.modes, 0)
    app:pop()
    package.loaded[LM.MODULE] = saved
    package.loaded["ui/renderimage"] = realR
    UIManager.setDirty = real
    S.COLOR = was
    app:_load_theme()
end)

T.test("0.38.2: solo il vero cambio pagina è un «page»; schede, aprire e indietro no", function()
    local modes = {}
    app.refresh = function(self, m)
        modes[#modes + 1] = m or "ui"
        return getmetatable(self).__index.refresh(self, m)
    end
    local ok, err = pcall(function()
        app:switch("more")
        T.eq(modes[#modes], "flip", "cambio di scheda")
        local more = app:current()
        more.pages = 3
        more:on_page(1)
        T.eq(modes[#modes], "page", "pagina di Altro")
        app:push(cover_screen({}))
        T.eq(modes[#modes], "flip", "aprire una schermata")
        app:pop()
        T.eq(modes[#modes], "flip", "tornare indietro")
    end)
    app.refresh = nil
    app:switch("explore")
    T.ok(ok, err)
    -- every pager of a screen asks "page", never "flip": the whole body of each on_page and
    -- each page callback (`function(pg|p) self.page = … end`), in every screen
    local bad, seen = {}, 0
    local dir = T.root .. "/tascabile.koplugin/tascabile/ui/screens/"
    local p = io.popen('ls "' .. dir .. '"')
    for file in p:lines() do
        if file:match("%.lua$") then
            local fh = assert(io.open(dir .. file))
            local text = fh:read("*a")
            fh:close()
            for body in text:gmatch("\nfunction [%w_]+:on_page%(.-\nend") do
                seen = seen + 1
                -- every refresh of the body, not only the first (Catalog has two)
                local calls, pages = 0, 0
                for _ in body:gmatch("refresh%(") do calls = calls + 1 end
                for _ in body:gmatch('refresh%("page"%)') do pages = pages + 1 end
                if calls ~= pages then bad[#bad + 1] = file .. ": on_page con un refresh che non è «page»" end
            end
            for cb in text:gmatch("function%(pg?%)%s*self%.page = [^\n]-end") do
                seen = seen + 1
                if not cb:find('refresh("page")', 1, true) then bad[#bad + 1] = file .. ": " .. cb end
            end
        end
    end
    p:close()
    T.same(bad, {}, "un cambio pagina che non chiede «page»")
    -- 19 since 0.40.0 (Home, Libreria, Cronologia and the non-Mela Download gone); 18 since
    -- 0.44.0 (Esplora fills its height, no pages of sources)
    T.ok(seen >= 18, "visti tutti i paginatori: " .. seen)
end)

T.test("0.38.3: «page» solo se la pagina cambia; conta per il refresh completo", function()
    local modes = {}
    app.refresh = function(self, m)
        modes[#modes + 1] = m or "ui"
        return getmetatable(self).__index.refresh(self, m)
    end
    local ok, err = pcall(function()
        -- «Vai alla pagina» with the page already shown: nothing happens
        local asked_page
        local real_ask = C.ask
        C.ask = function(_, _, _, fn) fn(tostring(asked_page)) end
        local changes = {}
        local function taps(w, out)
            out = out or {}
            if type(w) ~= "table" then return out end
            if w.callback then out[#out + 1] = w end
            for _, child in ipairs(w) do taps(child, out) end
            return out
        end
        asked_page = 2
        local bar = C.pager(app.theme, 600, 2, 3, function(n) changes[#changes + 1] = n end)
        for _, t in ipairs(taps(bar)) do t.callback() end
        C.ask = real_ask
        T.same(changes, { 1, 3 }, "le frecce cambiano pagina; la stessa pagina no")
        -- Catalogue: past the last page of a finished list nothing is redrawn
        local Catalog = require("tascabile/ui/screens/catalog")
        local fake = setmetatable({ catalog = function() return {
            items = { { key = "mangaworld:x", source = "mangaworld", id = "x", title = "Unico" } },
            has_more = false, site_count = 1 } end }, { __index = ctx:source("mangaworld") })
        local cat = Catalog.new(app, { source = fake, listing = { id = "latest" } })
        app:push(cat)
        S.flush()
        local n = #modes
        cat:on_page(1)
        T.eq(#modes, n, "oltre l'ultima pagina di un elenco finito: niente refresh")
        T.eq(cat.page, 1)
        -- with more on the site, going past the loaded items is a real page change: it loads
        cat.has_more = true
        local loads = 0
        local real_load = cat.load_more
        cat.load_more = function() loads = loads + 1 end
        cat:on_page(1)
        cat.load_more = real_load
        T.eq(cat.page, 2, "oltre gli elementi caricati, con altre pagine sul sito: pagina nuova")
        T.eq(loads, 1, "carica la pagina successiva del sito")
        T.eq(modes[#modes], "page", "ed è un cambio pagina")
        app:pop()
        -- "page" counts for the periodic full refresh, like "flip"
        local UIManager = require("ui/uimanager")
        local real = UIManager.setDirty
        local asked
        UIManager.setDirty = function(_, _w, fn) asked = { fn() } end
        local every = ctx.settings:get("full_refresh_every")
        ctx.settings:set("full_refresh_every", 3)
        app.refresh_count = 0
        local got = {}
        for i = 1, 3 do app:refresh("page") got[i] = asked[1] end
        ctx.settings:set("full_refresh_every", every)
        UIManager.setDirty = real
        T.eq(got[3], "full", "il terzo cambio pagina dà il refresh completo")
        T.ok(got[1] ~= "full" and got[2] ~= "full")
    end)
    app.refresh = nil
    T.ok(ok, err)
end)

T.test("0.38.0: on_refresh di LibriMela ridisegna le copertine col livello nuovo", function()
    local LM = require("tascabile/ui/librimela")
    local saved, real = package.loaded[LM.MODULE], package.loaded["ui/renderimage"]
    local R, log = fake_render()
    package.loaded["ui/renderimage"] = R
    local was = S.COLOR
    S.COLOR = true
    local st = fake_colorfix(7)
    st.level = "off"
    package.loaded[LM.MODULE] = st.api
    local a = App:new({ ctx = new_context(T.tmpdir("cf-onrefresh")) })
    a:show()
    T.ok(a.integrated, "agganciata a LibriMela")
    T.ok(st.opts and st.opts.on_refresh, "on_refresh dato a LibriMela")
    local dir = T.tmpdir("cf-onrefresh-c")
    local f = io.open(dir .. "/c.jpg", "wb") f:write("x") f:close()
    a:push({ title = "Copertine", build = function()
        return C.vgroup({ C.cover(a.theme, dir .. "/c.jpg", C.px(100), C.px(150), "x") })
    end })
    T.eq(#st.saturated, 0, "Spenta")
    st.level = "medium"
    st.opts.on_refresh()
    T.eq(#st.saturated, 1, "dopo on_refresh: copertina saturata a Media")
    T.eq(log.live, 1, "la copertina di prima liberata")
    a:close()
    T.eq(log.live, 0)
    package.loaded[LM.MODULE] = saved
    package.loaded["ui/renderimage"] = real
    S.COLOR = was
    app:_load_theme()
    require("tascabile/ui/components").set_style(require("tascabile/ui/style").DEFAULT)
end)

T.test("TS-UI-12: il tema di LibriMela riparte dai valori predefiniti, non da quelli letti prima", function()
    local Theme = require("tascabile/ui/theme")
    local default_bg, default_hl = Theme.PALETTES.librimela.bg, Theme.HIGHLIGHTS.librimela
    local test_ctx = new_context(T.tmpdir("ts-ui-12"))
    local a = App:new({ ctx = test_ctx })
    local tokens = { colors = { bg = "#112233", highlight = "#445566" } }
    a.integrated, a.host = true, "librimela"
    a.lm_api = { tokens = function() return tokens end }
    a:_load_theme()
    T.eq(Theme.PALETTES.librimela.bg, "#112233")
    T.eq(Theme.HIGHLIGHTS.librimela, "#445566")
    -- LibriMela stops sending the two fields: back to Tascabile's defaults
    tokens = { colors = {} }
    a:_load_theme()
    T.eq(Theme.PALETTES.librimela.bg, default_bg)
    T.eq(Theme.HIGHLIGHTS.librimela, default_hl)
    a.integrated, a.host, a.lm_api = nil, nil, nil
    a:_load_theme()
end)

T.test("T-23: il messaggio «No reader engine» si chiude con l'API pubblica di UIManager", function()
    local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
    local UIManager = require("ui/uimanager")
    local InfoMessage = require("ui/widget/infomessage")
    local saved_gettext = package.loaded["gettext"]
    package.loaded["gettext"] = function(text) return text end
    local _ = require("gettext")
    local under = InfoMessage:new({ text = "altro" })
    UIManager:show(under)
    for _i = 1, 2 do UIManager:show(InfoMessage:new({ text = _("No reader engine for this file or invalid file.") })) end
    Plugin._close_reader_engine_message()
    package.loaded["gettext"] = saved_gettext
    T.eq(S.shown[#S.shown], under, "chiusi i messaggi del lettore, non gli altri")
    UIManager:close(under)
    local f = io.open(T.root .. "/tascabile.koplugin/main.lua", "rb")
    local src = f:read("*a")
    f:close()
    T.ok(not src:find("_window_stack", 1, true), "niente campi privati di UIManager")
end)

T.test("revisione della 0.36.0: una ricerca vecchia che finisce dopo non sostituisce la nuova (Tracking, Fonti della serie)", function()
    local test_ctx = new_context(T.tmpdir("g5c-stale"))
    local a = App:new({ ctx = test_ctx })
    a:show()
    local entry = test_ctx.library:upsert({ source = "mangaworld", id = "1/b", title = "B", kind = "manga", lang = "it" })
    local done = {}
    a.task = function(_, _, _, on_done) done[#done + 1] = on_done return { done = false, cancel = function() end } end
    -- Tracking (opening it may already start a search)
    local tr = require("tascabile/ui/screens/tracking").new(a, entry.key)
    a:push(tr)
    local n = #done
    tr:search("Primo titolo")
    tr:search("Secondo titolo")
    T.eq(#done, n + 2, "due ricerche partite")
    done[n + 2]({ { id = 2, title = "Risultato del secondo" } })
    done[n + 1]({ { id = 1, title = "Risultato del primo" } })
    T.eq(tr.results[1].title, "Risultato del secondo", "Tracking: risultati della ricerca mostrata")
    T.eq(tr.searching, false)
    -- the old one finishing first does not end the new one's «Cerco…»
    tr:search("Terzo")
    tr:search("Quarto")
    done[n + 3]({ { id = 3, title = "Risultato del terzo" } })
    T.eq(tr.searching, true, "la ricerca nuova è ancora in corso")
    T.eq(tr.results, nil)
    done[n + 4]({ { id = 4, title = "Risultato del quarto" } })
    T.eq(tr.results[1].title, "Risultato del quarto")
    a:pop()
    -- Fonti della serie
    local ss = require("tascabile/ui/screens/series_sources").new(a, { key = entry.key, entry = entry })
    a:push(ss)
    n = #done
    ss:search("Primo")
    ss:search("Secondo")
    T.eq(#done, n + 2)
    done[n + 2]({ items = { { key = "x:2", title = "Secondo" } }, errors = {} })
    done[n + 1]({ items = { { key = "x:1", title = "Primo" } }, errors = {} })
    T.eq(ss.found[1].title, "Secondo", "Fonti della serie: risultati della ricerca mostrata")
    a:close()
end)

T.test("revisione della 0.36.0: al ritorno dalla lettura nessuna schermata resta «in corso»", function()
    local test_ctx = new_context(T.tmpdir("g5c-restore"))
    local a = App:new({ ctx = test_ctx })
    a:show()
    a.task = function() return { done = false, cancel = function() end } end
    local entry = test_ctx.library:upsert({ source = "mangaworld", id = "1/b", title = "B", kind = "manga", lang = "it" })
    local Sources = require("tascabile/ui/screens/sources")
    local s = Sources.new(a)
    a:push(s)
    s.checks = s.checks or {}
    s.checks.mangaworld = { running = true }
    s.checks.atsu = { running = false, ok = true }
    local ss = require("tascabile/ui/screens/series_sources").new(a, { key = entry.key, entry = entry })
    a:push(ss)
    ss.found, ss.searching, ss.linking = {}, true, "mangaworld:x"
    local saved = a:snapshot()
    a:close()
    S.flush()
    local b = App:new({ ctx = test_ctx })
    b.task = a.task
    b:show()
    T.ok(b:restore(saved))
    T.eq(ss.searching, false, "Fonti della serie: ricerca non più in corso")
    T.eq(ss.linking, nil, "Fonti della serie: collegamento non più in corso")
    T.eq(s.checks.mangaworld, nil, "Fonti: verifica annullata tolta")
    T.ok(s.checks.atsu and s.checks.atsu.ok, "una verifica finita resta")
    b:close()
    S.flush()
end)

T.test("Contenuti per adulti: opzione tolta (0.36.2), nessun testo la nomina in Altro", function()
    local a = App:new({ ctx = ctx })
    a:show()
    a:switch("more")
    local text = S.render(a)
    a:push(require("tascabile/ui/screens/more").new(a, "fonti"))
    text = text .. S.render(a)
    T.ok(not text:find("adulti", 1, true), "nessuna voce sui contenuti per adulti")
    a:close()
end)

T.test("T-06: progressi non salvati leggendo da fuori (LibriMela, cronologia): un avviso, una volta", function()
    local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
    Plugin._shared.ctx = ctx
    local reader_ui = {
        menu = { registerToMainMenu = function() end },
        document = { getPageCount = function() return 24 end },
        getCurrentPage = function() return 1 end,
        handleEvent = function() end,
    }
    local store = ctx.library.store
    S.flush()
    local ok, err = pcall(function()
        store.read_only = true
        S.shown = {}
        for i = 1, 2 do
            local plugin = Plugin:new({ ui = reader_ui })
            plugin.tracking = function() return { key = "mangaworld:2278/berserk", chapter = "x", page = 10 + i } end
            plugin:save_progress()
            S.flush()
            if i == 1 then
                local box = S.last("info")
                T.ok(box, "avviso mostrato")
                T.contains(box and box.text or "", "non sono stati salvati")
                if box then require("ui/uimanager"):close(box) end
                S.shown = {}
            else
                T.eq(S.last("info"), nil, "una volta per sessione")
            end
        end
    end)
    store.read_only = nil
    assert(ok, err)
end)

T.test("0.44.2: dentro LibriMela 4.11+ gruppi piatti e testata «‹ titolo» come le sue schermate", function()
    local LMod = require("tascabile/ui/librimela")
    local previous, v19 = C.style.id, LMod.v19
    local theme = app.theme
    local heads = {}
    local api = {
        tokens = function() return { lengths = { margin = 60 } } end,
        groupCaption = function(label, w) return C.text(theme, "CAPTION " .. label, 13, { max_width = w }) end,
        screenHead = function(text, w, o) heads[#heads + 1] = { text = text, w = w, o = o }; return C.text(theme, "HEAD " .. text, 20) end,
    }
    LMod.v19 = function(name) if name and not api[name] then return nil end return api end
    C.set_style("librimela")
    local ok, err = pcall(function()
        T.eq(C.group_inner_w(1272), 1272 - 120, "righe larghe quanto la pagina meno il margine di LibriMela")
        local g = C.group(theme, 1272, { C.text(theme, "Lettura", 17) })
        T.eq(g[1].width, 60, "il gruppo parte dal margine di LibriMela")
        T.eq(g[2].radius, nil, "niente scheda arrotondata")
        T.contains(S.render(g), "Lettura")
        T.contains(S.render(C.group_header(theme, 1272, "Preferenze")), "CAPTION Preferenze", "didascalia di LibriMela")
        local back = function() end
        T.contains(S.render(C.large_header(theme, 1272, { title = "Aspetto", back = back })), "HEAD Aspetto")
        T.eq(#heads, 1)
        T.eq(heads[1].o.back, back, "il titolo fa da indietro")
        T.eq(C.large_header(theme, 1272, { title = "", back = back, keep_height = true }) ~= nil, true)
        T.eq(#heads, 1, "la pagina di una serie tiene la sua testata")
        -- 0.44.5: testo grigio e pulsanti insieme (Download «3 elementi»)
        local act = { { icon = "search", callback = function() end } }
        C.large_header(theme, 1272, { title = "Download", back = back, trailing = "3 elementi", actions = act })
        T.eq(#heads, 2)
        local right = heads[2].o.right
        T.ok(right ~= nil and type(right) ~= "string", "a destra un gruppo")
        T.contains(right and S.render(right) or "", "3 elementi", "il testo grigio resta accanto ai pulsanti")
        C.large_header(theme, 1272, { title = "Download", back = back, trailing = "3 elementi" })
        T.eq(heads[3].o.right, "3 elementi", "solo testo: lo disegna LibriMela")
        -- il limite del 40%: una parte destra più larga torna alla testata di Tascabile
        local wide = string.rep("risultati di MangaWorld ", 6)
        local h = C.large_header(theme, 1272, { title = "Cerca", back = back, trailing = wide, actions = act })
        T.eq(#heads, 3, "parte destra oltre il 40%: niente testata di LibriMela")
        T.ok(h ~= nil, "resta la testata di Tascabile")
        T.contains(h and S.render(h) or "", "Cerca")
        LMod.v19 = function() return nil end
        g = C.group(theme, 1272, { C.text(theme, "Lettura", 17) })
        T.eq(g[1].width, C.px(16), "LibriMela più vecchio: le schede di prima")
        T.ok(g[2].radius ~= nil, "LibriMela più vecchio: scheda arrotondata")
    end)
    LMod.v19 = v19
    C.set_style(previous)
    assert(ok, err)
end)

-- ------------------------------------------------------------------ 0.46.0 --

--- Una serie di prova con `n` capitoli già letti dalla fonte (niente richiesta aprendola).
local function series_046(n, title, id)
    local model = require("tascabile/core/model")
    local key = ctx.library:upsert({ source = "mangaworld", id = id or "9046/prova", title = title or "Prova 046",
        kind = "manga", description = "Trama di prova." }).key
    local list = {}
    for i = 1, n do list[#list + 1] = { id = "p" .. i, label = "Capitolo " .. i, number = i } end
    ctx.library:set_chapters(key, model.normalize_chapters(list, "asc", "manga"))
    ctx.library:chapter_data(key).fetched_at = os.time()
    ctx.library:add(key)
    return key
end

local function open_046(key)
    app:switch("explore")
    S.shown = {}
    app:open_series(ctx.library:get(key))
    S.flush()
    local screen = app:current()
    T.eq(screen.key, key)
    return screen
end

local function reads_of(key)
    local n = 0
    for _ in pairs(ctx.library:chapter_data(key).read) do n = n + 1 end
    return n
end

T.test("0.46.0 A-9: la barra della selezione ha i nomi e «Non letti»; A-8: «Annulla» dopo le azioni in blocco", function()
    local key = series_046(30)
    local screen = open_046(key)
    screen.selecting, screen.selected = true, {}
    app:refresh()
    local labels = {}
    for _, a in ipairs(screen:top_bar().actions) do labels[#labels + 1] = a.label end
    T.eq(table.concat(labels, "|"), "Scarica|Elimina|Letti|Non letti|Fine")
    T.contains(screen_text(), "Non letti", "i nomi sotto i pulsanti")
    assert_fits("selezione con i nomi")
    -- «Non letti» on a group of read chapters, then «Annulla»
    ctx.library:set_read(key, "p1", true)
    ctx.library:set_read(key, "p2", true)
    screen.selected = { p1 = true, p2 = true }
    for _, a in ipairs(screen:top_bar().actions) do if a.label == "Non letti" then a.callback() end end
    T.eq(reads_of(key), 0, "segnati non letti, subito (niente conferma)")
    S.flush(1)
    local notice = S.shown[#S.shown]
    T.eq(notice and notice.kind, "undo")
    T.eq(notice and notice.text, "2 capitoli segnati come non letti")
    notice.undo_callback()
    S.flush()
    T.eq(reads_of(key), 2, "«Annulla»: di nuovo letti")
    screen.selecting, screen.selected = false, {}
    -- «Segna tutto come letto» (menu «…»): at once, with «Annulla»
    S.shown = {}
    screen:mark_all(true)
    T.eq(reads_of(key), 30)
    S.flush(1)
    notice = S.shown[#S.shown]
    T.eq(notice and notice.kind, "undo")
    T.eq(notice and notice.text, "Tutti i capitoli segnati come letti")
    notice.undo_callback()
    S.flush()
    T.eq(reads_of(key), 2, "come prima")
    -- the notice closes by itself: the change stays
    S.shown = {}
    screen:mark_all(false)
    S.flush()
    T.eq(reads_of(key), 0)
    S.shown = {}
    app:pop()
end)

T.test("0.46.2 (revisione 0.46.1, U-A): il foglio vero chiama on_close quando l'avviso con «Annulla» si chiude", function()
    local Sheet = require("tascabile/ui/sheet")
    -- closes by itself: on_close once, «Annulla» not run
    local closed, undone = 0, 0
    S.shown = {}
    Sheet.undo("Fatto", function() undone = undone + 1 end,
        { app = app, on_close = function() closed = closed + 1 end })
    S.flush(1)
    local notice = S.shown[#S.shown]
    T.eq(notice and notice.kind, "undo")
    T.eq(closed, 0, "aperto: on_close non ancora")
    S.flush()
    T.eq(closed, 1, "chiuso da solo: on_close una volta")
    T.eq(undone, 0)
    -- a second dismiss (tap after the timeout) does not call it again
    notice:dismiss()
    T.eq(closed, 1)
    S.shown = {}
end)

T.test("T-2/T-3 (0.48.0): numeri, ordine e filtro, stato a parole, riepilogo dei download", function()
    local key = series_046(30)
    local screen = open_046(key)
    local W = S.SCREEN_W
    -- «CAPITOLI ⌄» opens order and filter; opening it changes nothing
    local order = ctx.settings:get("chapter_order")
    S.shown = {}
    S.tap(screen:chapters_head(W, screen:chapters()), "CAPITOLI")
    local menu = S.last("buttons")
    T.ok(menu ~= nil, "si apre una scelta")
    T.eq(menu.title, "Elenco dei capitoli")
    T.eq(ctx.settings:get("chapter_order"), order, "l'ordine non cambia")
    S.shown = {}
    -- «LETTO» is the share of the chapters read
    ctx.library:set_read(key, "p1", true)
    ctx.library:set_read(key, "p2", true)
    ctx.library:set_read(key, "p3", true)
    local stats = "\n" .. S.render(screen:stats_row(app.theme, W)) .. "\n"
    T.contains(stats, "\n30\n")
    T.contains(stats, "\n10%\n")
    local entry = ctx.library:get(key)
    entry.new_chapters = 1
    stats = S.render(screen:stats_row(app.theme, W))
    T.contains(stats, "NUOVO")
    entry.new_chapters = nil
    -- the state in words, one per row
    local data = ctx.library:chapter_data(key)
    local by = {}
    for _, ch in ipairs(data.chapters) do by[ch.id] = ch end
    local L = screen:row_layout(W, data.chapters, 1, 30)
    local function row(id) return S.render(screen:chapter_row(by[id], data, L, C.px(46))) end
    T.contains(row("p9"), "ONLINE")
    data.new.p30 = true
    T.contains(row("p30"), "NUOVO")
    data.new.p30 = nil
    data.progress.p4 = { page = 3, pages = 9, percent = 0.34 }
    T.contains(row("p4"), "IN LETTURA · 34%")
    T.contains(row("p1"), "letto", "un capitolo letto lo dice")
    local real = screen.app.ctx.queue.find
    ctx.queue.find = function(_, k, id) if k == key and id == "p9" then return { state = "failed", key = key } end return real(ctx.queue, k, id) end
    T.contains(row("p9"), "ERRORE")
    ctx.queue.find = nil
    -- a file on the device while the word says something else: beside the date
    local p = T.tmpdir("t2-file") .. "/c.cbz"
    T.ok(require("tascabile/downloads/zip").write(p, { { name = "001.jpg", data = "x" } }))
    T.ok(ctx.library:set_download(key, "p4", { path = p }))
    local said = row("p4")
    T.contains(said, "IN LETTURA · 34%")
    T.contains(said, "scaricato")
    -- the summary over the list: what is on the device, queued and failed
    screen.entry = ctx.library:get(key)
    T.eq(screen:summary(), "1 scaricato")
    local jobs = ctx.queue.jobs
    ctx.queue.jobs = function() return { { key = key, state = "queued" }, { key = key, state = "running" },
        { key = key, state = "failed" }, { key = "altra", state = "queued" } } end
    T.eq(screen:summary(), "1 scaricato · 2 in coda · 1 errore")
    app:refresh()
    T.contains(screen_text(), "1 scaricato · 2 in coda · 1 errore ›")
    S.tap(app, "1 scaricato · 2 in coda")
    ctx.queue.jobs = jobs
    T.ok(app:current() ~= screen, "il riepilogo apre Download")
    app:pop()
    data.progress.p4 = nil
    ctx.queue:delete_download(key, "p4")
    ctx.library:set_read(key, "p3", false)
    assert_fits("scheda 0.48.0")
    -- (c 2) the volume in the long-press sheet
    data.chapters[3].volume = 98
    S.shown = {}
    screen:chapter_menu(data.chapters[3])
    T.contains(S.last("buttons").title, "Capitolo 3 · Vol. 98")
    data.chapters[3].volume = nil
    S.shown = {}
    ctx.library:set_read(key, "p1", false)
    ctx.library:set_read(key, "p2", false)
    app:pop()
end)

T.test("T-2 (0.48.0): la lista si apre alla pagina del capitolo in lettura, con la parte alta", function()
    local key = series_046(60, "Prova apertura", "9048/apertura")
    local order = ctx.settings:get("chapter_order")
    for _, o in ipairs({ "asc", "desc" }) do
        ctx.settings:set("chapter_order", o)
        ctx.library:set_progress(key, "p20", 3, 10)
        local screen = open_046(key)
        local list = screen:chapters()
        local shown = chapter_rows(app)
        T.eq(shown[1].chapter_row, "p20", o .. ": la prima riga è il capitolo in lettura")
        T.ok(screen:on_home_page(), o)
        T.contains(screen_text(), "Trama di prova", o .. ": con la parte alta da rivista")
        T.contains(screen_text(), "Continua · Cap. 20")
        T.ok(screen.page > 1 and screen.page < screen:page_count(), o .. ": pagine prima e dopo")
        -- every chapter once, in order
        local next_i = 1
        for p = 1, screen:page_count() do
            local s, e = screen:page_range(p, #list)
            T.eq(s, next_i, o .. ": pagina " .. p)
            for i = s, e do T.eq(screen:page_of(i), p, o .. ": page_of " .. i) end
            next_i = e + 1
        end
        T.eq(next_i, #list + 1, o)
        -- the page before: only the list, ending where the opening page starts
        screen:on_page(-1)
        shown = chapter_rows(app)
        T.eq(shown[#shown].chapter_row, o == "asc" and "p19" or "p21", o)
        T.ok(not screen_text():find("Trama di prova", 1, true), o .. ": senza la parte alta")
        screen:on_page(1)
        T.eq(chapter_rows(app)[1].chapter_row, "p20", o)
        -- back from the reader with another chapter read: it starts there
        ctx.library:set_read(key, "p20", true)
        screen:on_restore()
        app:refresh()
        T.eq(chapter_rows(app)[1].chapter_row, "p21", o .. ": dopo la lettura")
        ctx.library:set_read(key, "p20", false)
        app:pop()
    end
    -- in reading the last one: the opening page stays full
    ctx.settings:set("chapter_order", "asc")
    ctx.library:set_progress(key, "p60", 3, 10)
    local screen = open_046(key)
    T.eq(#chapter_rows(app), screen.first_rows, "mai mezza vuota")
    T.eq(screen.page, screen:page_count())
    app:pop()
    ctx.settings:set("chapter_order", order)
end)

T.test("0.46.0 (revisione §5): una parte della scheda in errore ha il suo ripiego, la scheda resta", function()
    local Series = require("tascabile/ui/screens/series")
    local key = series_046(30)
    local saved = { Series.plot, Series.stats_row, Series.chapter_row }
    Series.plot = function() error("trama rotta") end
    Series.stats_row = function() error("numeri rotti") end
    Series.chapter_row = function() error("riga rotta") end
    local ok, err = pcall(function()
        open_046(key)
        local txt = screen_text()
        T.contains(txt, "CAPITOLI", "i capitoli ci sono")
        T.ok(not txt:find("Trama e dettagli", 1, true), "senza la trama")
        local tiles = chapter_rows(app)
        T.ok(#tiles > 0, "righe di ripiego")
        T.ok(S.render(tiles[1]):match("%d+") ~= nil, "con il numero")
        assert_fits("scheda con parti di ripiego")
        app:pop()
    end)
    Series.plot, Series.stats_row, Series.chapter_row = saved[1], saved[2], saved[3]
    assert(ok, err)
end)

T.test("0.46.0 G-2: titolo lungo della serie: più piccolo, poi «…», mai fuori; testata alta uguale", function()
    local theme, W = app.theme, S.SCREEN_W
    local back = function() end
    local acts = { { icon = "more", callback = back } }
    local long = string.rep("Titolo lunghissimo di una serie ", 8)
    local short = C.large_header(theme, W, { title = "Berserk", title_size = 30, min_title_size = 24, keep_height = true, back = back, actions = acts })
    local tall = C.large_header(theme, W, { title = long, title_size = 30, min_title_size = 24, keep_height = true, back = back, actions = acts })
    T.eq(tall:getSize().h, short:getSize().h, "stessa altezza")
    T.ok(tall:getSize().w <= W, "non esce dallo schermo")
    -- inside LibriMela (UI API 9+): its head, title 42 down to 30, then cut
    local LMod = require("tascabile/ui/librimela")
    local previous, v19 = C.style.id, LMod.v19
    local heads = {}
    local api = {
        FONT_SIZES = { title_large = 42 }, LENGTHS = { rule_heavy = 3 },
        tokens = function() return { lengths = { margin = 60 } } end,
        groupCaption = function(label, w) return C.text(theme, "CAPTION " .. label, 13, { max_width = w }) end,
        screenHead = function(text, w, o)
            heads[#heads + 1] = { text = text, o = o }
            return C.box(w, C.px(72), theme.bg)
        end,
    }
    LMod.v19 = function(name) if name and not api[name] then return nil end return api end
    C.set_style("librimela")
    local ok, err = pcall(function()
        local H = C.large_header(theme, W, { title = "Berserk", keep_height = true, back = back, actions = acts }):getSize().h
        local used = false
        for _, h in ipairs(heads) do if h.text == "Berserk" then used = true end end
        T.ok(used, "titolo corto: la screenHead di LibriMela")
        heads = {}
        local head = C.large_header(theme, W, { title = long, keep_height = true, back = back, actions = acts })
        T.eq(head:getSize().h, H, "titolo lungo: stessa altezza")
        T.ok(head:getSize().w <= W, "dentro lo schermo")
        for _, h in ipairs(heads) do T.ok(h.text ~= long, "non passato intero alla screenHead (lo taglierebbe a 42)") end
        local sel = { { icon = "download", label = "Scarica", callback = back }, { icon = "close", label = "Fine", callback = back } }
        T.eq(C.large_header(theme, W, { title = "2 selezionati", keep_height = true, back = back, actions = sel }):getSize().h, H,
            "selezione: stessa altezza")
    end)
    LMod.v19 = v19
    C.set_style(previous)
    assert(ok, err)
end)

T.test("0.46.0 G-4: le frecce delle pagine finiscono sul margine del contenuto", function()
    local theme, W = app.theme, S.SCREEN_W
    local pager = C.pager(theme, W, 2, 3, function() end)
    T.eq(pager:getSize().w, W)
    T.eq(pager[#pager].width, 0, "fuori da LibriMela: come prima")
    local flat = C.flat_groups
    C.flat_groups = function() return { margin = C.px(30) } end
    local ok, err = pcall(function()
        local p = C.pager(theme, W, 2, 3, function() end)
        T.eq(p:getSize().w, W, "larga uguale")
        T.eq(p[#p].width, C.px(30) - math.floor((C.px(80) - C.px(40)) / 2), "la freccia finisce sul margine")
    end)
    C.flat_groups = flat
    assert(ok, err)
end)

T.test("0.46.0 G-5: Esplora dentro LibriMela 4.15 (UI MINOR 11) usa la screenHead con «grow»", function()
    local theme, W = app.theme, S.SCREEN_W
    local LMod = require("tascabile/ui/librimela")
    local minor_api = LMod.minor_api
    local calls = {}
    local api = { MINOR = 10 }
    api.screenHead = function(text, w, o)
        calls[#calls + 1] = { text = text, w = w, o = o }
        if api.broken then error("rotta") end
        return C.text(theme, "HEAD " .. text, 20)
    end
    LMod.minor_api = function(minor, name)
        if api.MINOR < minor or (name and not api[name]) then return nil end
        return api
    end
    local acts = { { icon = "download", label = "Download", callback = function() end },
        { icon = "settings", label = "Impostazioni", callback = function() end } }
    local ok, err = pcall(function()
        local h = C.large_header(theme, W, { title = "Esplora", grow = true, actions = acts })
        T.eq(#calls, 0, "MINOR 10: la testata di oggi")
        T.contains(S.render(h), "Esplora")
        api.MINOR = 11
        h = C.large_header(theme, W, { title = "Esplora", grow = true, actions = acts })
        T.eq(#calls, 1)
        T.eq(calls[1].text, "Esplora")
        T.eq(calls[1].o.grow, true, "con grow")
        T.ok(calls[1].o.right ~= nil, "Download e Impostazioni a destra")
        local right = S.render(calls[1].o.right)
        T.contains(right, "Download")
        T.contains(right, "Impostazioni")
        T.contains(S.render(h), "HEAD Esplora")
        -- without `grow` (other pages): nothing changes
        C.large_header(theme, W, { title = "Altro", actions = acts })
        T.eq(#calls, 1)
        -- an error inside LibriMela: today's head
        api.broken = true
        h = C.large_header(theme, W, { title = "Esplora", grow = true, actions = acts })
        T.contains(S.render(h), "Esplora")
        T.ok(not S.render(h):find("HEAD", 1, true))
    end)
    LMod.minor_api = minor_api
    assert(ok, err)
    -- Esplora asks for it only as LibriMela's tab
    local Explore = require("tascabile/ui/screens/explore")
    local hub = app.hub
    local stack = app.stack
    app.hub = function() return true end
    app.stack = function() return { Explore.new(app) } end
    local ok2, err2 = pcall(function() T.eq(Explore.new(app):top_bar().grow, true) end)
    app.hub, app.stack = hub, stack
    assert(ok2, err2)
    T.ok(not Explore.new(app):top_bar().grow, "da solo: niente")
end)

T.test("0.47.0 L-1: testata più bassa di LibriMela 4.16 (UI MINOR 12): pulsanti piccoli, nomi accanto", function()
    local theme, W = app.theme, S.SCREEN_W
    local LMod = require("tascabile/ui/librimela")
    local minor_api, v19 = LMod.minor_api, LMod.v19
    local calls = {}
    local api = { MINOR = 11, LENGTHS = { head_button = 30, head_row = 32, rule_heavy = 3 } }
    api.screenHead = function(text, w, o)
        calls[#calls + 1] = { text = text, w = w, o = o }
        return C.text(theme, "HEAD " .. text, 20)
    end
    LMod.minor_api = function(minor, name)
        if api.MINOR < minor or (name and not api[name]) then return nil end
        return api
    end
    LMod.v19 = function(name) return LMod.minor_api(9, name) end
    local acts = { { icon = "download", label = "Download", callback = function() end },
        { icon = "settings", label = "Impostazioni", callback = function() end } }
    local ok, err = pcall(function()
        -- LibriMela 4.15 (MINOR 11): as before, the names under the buttons
        T.eq(C.lm_head_button(), nil, "MINOR 11: nessuna misura")
        C.large_header(theme, W, { title = "Esplora", grow = true, actions = acts })
        local old_h = calls[#calls].o.right:getSize().h
        T.ok(old_h > C.px(C.ROUND), "MINOR 11: nomi sotto i pulsanti")
        -- LibriMela 4.16 (MINOR 12): buttons 30 across, the names beside them, as low as the row
        api.MINOR = 12
        T.eq(C.lm_head_button(), 30)
        C.large_header(theme, W, { title = "Esplora", grow = true, actions = acts })
        local right = calls[#calls].o.right
        T.ok(right:getSize().h <= C.px(30), "MINOR 12: alta quanto un pulsante della testata")
        T.ok(right:getSize().h < old_h)
        local r = S.render(right)
        T.contains(r, "Download")
        T.contains(r, "Impostazioni")
        -- a page with «indietro» (inside LibriMela): its round buttons 30 across
        local style_id = C.style.id
        C.style.id = "librimela"
        local okb, errb = pcall(C.large_header, theme, W, { title = "Download", back = function() end,
            actions = { { icon = "search", callback = function() end } } })
        C.style.id = style_id
        assert(okb, errb)
        T.eq(calls[#calls].text, "Download")
        T.ok(calls[#calls].o.right:getSize().h <= C.px(30), "pulsante tondo della testata: 30")
        -- head_action without a size: action_button; a round button of a given size
        T.eq(C.head_action(theme, acts[1], nil):getSize().h, C.action_button(theme, acts[1]):getSize().h)
        T.eq(C.round_button(theme, "star", nil, { diameter = 30 }):getSize().w, C.px(30))
        T.eq(C.round_button(theme, "star", nil, {}):getSize().w, C.px(C.ROUND))
        -- no head_button in LENGTHS: as before
        api.LENGTHS = {}
        T.eq(C.lm_head_button(), nil)
    end)
    LMod.minor_api, LMod.v19 = minor_api, v19
    assert(ok, err)
    -- the series title: down to 3/4 of LibriMela's (26 -> 19), never below 30 with 42
    local f = assert(io.open(T.root .. "/tascabile.koplugin/tascabile/ui/components.lua"))
    local src = f:read("*a")
    f:close()
    T.ok(src:find("local min = math.min(C.SERIES_TITLE_MIN, math.floor(L * 0.75))", 1, true) ~= nil)
end)

T.test("0.47.0 L-5: in fondo alle impostazioni «Altre impostazioni: LibriMela › · KOReader ›» (UI MINOR 12)", function()
    local More = require("tascabile/ui/screens/more")
    local LMod = require("tascabile/ui/librimela")
    local minor_api = LMod.minor_api
    local opened = {}
    local api = { MINOR = 11, openSettings = function(which) opened[#opened + 1] = which return true end }
    LMod.minor_api = function(minor, name)
        if api.MINOR < minor or (name and not api[name]) then return nil end
        return api
    end
    local a = App:new({ ctx = ctx })
    local ok, err = pcall(function()
        a:show()
        a:switch("more")
        local root = a:current()
        local function last_links() local rows = root:rows() return rows[#rows].links and rows[#rows] end
        -- outside LibriMela, or LibriMela 4.15 (MINOR 11): no row
        a.hub = function() return false end
        T.eq(last_links(), nil, "fuori da LibriMela: niente")
        a.hub = function() return true end
        T.eq(More.other_settings(), nil, "MINOR 11: niente")
        T.eq(last_links(), nil)
        api.MINOR = 12
        local r = last_links()
        T.ok(r, "MINOR 12: la riga in fondo")
        T.eq(r.label, "Altre impostazioni:")
        T.eq(r.links[1].text .. "|" .. r.links[2].text, "LibriMela ›|KOReader ›")
        r.links[1].callback()
        r.links[2].callback()
        T.eq(table.concat(opened, ","), "librimela,koreader")
        -- drawn on one line, outside the groups, with the page's margin
        local line = More.links_line(a.theme, S.SCREEN_W, r)
        local txt = S.render(line)
        T.contains(txt, "Altre impostazioni:")
        T.contains(txt, "LibriMela ›")
        T.contains(txt, "KOReader ›")
        T.ok(line:getSize().h >= C.px(44), "alta almeno 44")
        T.contains(S.render(root:build(S.SCREEN_W, S.SCREEN_H * 3)), "KOReader ›")
        -- an older LibriMela without openSettings
        api.openSettings = nil
        T.eq(More.other_settings(), nil)
    end)
    LMod.minor_api = minor_api
    a:close()
    assert(ok, err)
end)

T.test("0.46.1 (revisione, problema 5): «Riprova» su una serie tolta dice perché", function()
    local Bridge = require("tascabile/reader/bridge")
    local ctx2 = {
        settings = ctx.settings,
        library = {
            file_state = function() return "online" end,
            get = function() return nil end,
            find_chapter = function() return nil end,
        },
    }
    S.shown = {}
    Bridge.read_failed(ctx2, "mangaworld:tolta", "7", "Impossibile aprire il capitolo.", {})
    local sheet = S.last("choice")
    T.ok(sheet, "il foglio con «Riprova»")
    for _, b in ipairs(sheet.buttons_list) do
        if b.text == "Riprova" then b.callback() end
    end
    S.flush()
    local info = S.last("info")
    T.ok(info and info.text:find("non è più sul dispositivo", 1, true), "dice che il file non c'è più")
end)

T.test("0.51.0: un capitolo che KOReader non legge si apre da una fonte collegata", function()
    local Bridge = require("tascabile/reader/bridge")
    local root = T.tmpdir("ui-unreadable")
    local c = Context.new({ data_dir = root .. "/tascabile", download_dir = root .. "/Tascabile", transport = transport })
    local lib = c.library
    local at = lib:upsert({ source = "atsu", id = "op", title = "One Piece", lang = "en", kind = "manga" }).key
    local mw = lib:upsert({ source = "mangaworld", id = "1708/one-piece", title = "One Piece", lang = "it", kind = "manga" }).key
    local wc = lib:upsert({ source = "weebcentral", id = "01OP", title = "One Piece", lang = "en", kind = "manga" }).key
    lib:set_chapters(at, { { id = "1203", number = 1203, order = 1 }, { id = "1204", number = 1204, order = 2 }, { id = "xS", label = "Extra", order = 3 } })
    lib:set_chapters(mw, { { id = "mwA", number = 1202, order = 1 }, { id = "mwB", number = 1203, order = 2 } })
    lib:set_chapters(wc, { { id = "wcA", number = 1203, order = 1 }, { id = "wcX", label = "Extra", order = 2 } })
    lib:add(at)

    local reads, dropped = {}, {}
    local real_read, queue = Bridge.read, c.queue
    local err = { kind = "unreadable", message = "Solo in AVIF." }
    local function fail(chapter, e, opts)
        S.shown = {}
        Bridge.read_failed(c, at, chapter, "Impossibile aprire il capitolo.\n\n" .. e.message, opts or {}, nil, e)
        local sheet, names = S.last("choice"), {}
        for _, b in ipairs(sheet.buttons_list) do names[#names + 1] = b.text end
        return sheet, table.concat(names, "|")
    end
    local ok, why = pcall(function()
        -- no other source linked: how to get one, and no «Riprova» (the answer is the same)
        local sheet, names = fail("1203", err)
        T.eq(names, "Scheda della serie|Annulla")
        T.contains(sheet.text, "Gestisci fonti")

        lib:link(at, mw, { primary = at })
        lib:link(at, wc, { primary = at })
        sheet, names = fail("1203", err)
        T.eq(names, "Leggi da MangaWorld · IT|Leggi da WeebCentral · EN|Scheda della serie|Annulla")
        T.ok(not sheet.text:find("Gestisci fonti", 1, true), sheet.text)

        -- the same number only; a chapter without a number has no twin
        -- (its saved list can be old: opening that source updates it)
        sheet, names = fail("1204", err)
        T.eq(names, "Scheda della serie|Annulla")
        T.contains(sheet.text, "Potrebbe essere su MangaWorld o WeebCentral")
        T.eq(select(2, fail("xS", err)), "Scheda della serie|Annulla")

        -- a source that is not there any more: only what is on the device
        local real_source, real_download = c.source, lib.download
        c.source = function(self, id) if id == "mangaworld" then return nil end return real_source(self, id) end
        T.eq(select(2, fail("1203", err)), "Leggi da WeebCentral · EN|Scheda della serie|Annulla")
        lib.download = function(_, key) return key == mw and { path = "x" } or nil end
        T.eq(select(2, fail("1203", err)), "Leggi da MangaWorld · IT|Leggi da WeebCentral · EN|Scheda della serie|Annulla")
        c.source, lib.download = nil, nil
        T.eq(c.source, real_source)
        T.eq(lib.download, real_download)

        -- any other error: as before
        T.eq(select(2, fail("1203", { kind = "network", message = "Rete." })), "Riprova|Scheda della serie|Annulla")

        -- the button reads the twin with the same options; the failed reading leaves the queue
        Bridge.read = function(_, key, chapter, opts) reads[#reads + 1] = { key, chapter, opts } return true end
        queue.cancel = function(_, key, chapter) dropped[#dropped + 1] = key .. " " .. chapter return true end
        local job = { state = "failed", temporary = true }
        queue.find = function(_, key) return key == at and job or nil end
        local opts = { permanent = false }
        sheet = fail("1203", err, opts)
        sheet.buttons_list[1].callback()
        T.same(reads[1], { mw, "mwB", opts })
        T.same(dropped, { at .. " 1203" })
        -- a download asked by the user stays in the list, with its reason
        job.temporary = nil
        sheet = fail("1203", err, opts)
        sheet.buttons_list[2].callback()
        T.eq(reads[2][2], "wcA")
        T.eq(#dropped, 1)
    end)
    Bridge.read, queue.cancel, queue.find = real_read, nil, nil
    assert(ok, why)
end)

T.test("0.46.2 (revisione 0.46.1, problema 3): ogni modulo vero si carica (il precaricamento non ferma un aggiornamento normale)", function()
    local Updater = require("tascabile/core/updater")
    local before = {}
    for k, v in pairs(_G.package.loaded) do
        -- a require that failed in an earlier test (a source opened without socket.http)
        -- leaves LuaJIT's marker, not a module: load again
        local module = type(v) == "table" or type(v) == "function" or v == true
        if type(k) == "string" and k:find("^tascabile/") and not module then
            _G.package.loaded[k] = nil
        else
            before[k] = true
        end
    end
    -- the network libraries KOReader ships (absent from the test runner)
    local libs = { ["socket.http"] = {}, ["ssl.https"] = {}, socketutil = {} }
    local stubbed = {}
    for name, lib in pairs(libs) do
        local v = _G.package.loaded[name]
        if v ~= nil and type(v) ~= "table" then _G.package.loaded[name] = nil end
        if not _G.package.loaded[name] and not _G.package.preload[name] then
            _G.package.preload[name] = function() return lib end
            stubbed[#stubbed + 1] = name
        end
    end
    local done, failed = Updater.preload("tascabile.koplugin")
    for _, name in ipairs(stubbed) do _G.package.preload[name], _G.package.loaded[name] = nil, nil end
    -- the modules loaded only for this check are unloaded again (later tests stub some)
    for k in pairs(_G.package.loaded) do
        if not before[k] then _G.package.loaded[k] = nil end
    end
    T.eq(table.concat(failed, ","), "", "nessun modulo che non si carica")
    T.eq(done, true)
end)

T.test("0.46.1 (revisione G5): minor_api confronta la MINOR di LibriMela", function()
    local LMod = require("tascabile/ui/librimela")
    local blocks = LMod.blocks
    local api = { MINOR = 10, screenHead = function() end }
    LMod.blocks = function() return api end
    local ok, err = pcall(function()
        T.eq(LMod.minor_api(11, "screenHead"), nil, "LibriMela 4.14.8 (MINOR 10): niente grow")
        T.eq(LMod.minor_api(10, "screenHead"), api)
        api.MINOR = 11
        T.eq(LMod.minor_api(11, "screenHead"), api, "LibriMela 4.15 (MINOR 11)")
        T.eq(LMod.minor_api(11, "nonEsiste"), nil, "funzione mancante")
        api.MINOR = "11"
        T.eq(LMod.minor_api(11), api, "MINOR scritta come testo")
        LMod.blocks = function() return nil end
        T.eq(LMod.minor_api(1), nil, "senza LibriMela")
    end)
    LMod.blocks = blocks
    assert(ok, err)
end)

T.test("0.46.0 G-1: la pagina di una fonte è piena come Esplora (tue serie, cataloghi, primo catalogo)", function()
    local SourceScreen = require("tascabile/ui/screens/source")
    local source = ctx:source("mangaworld")
    series_046(30)
    app:switch("explore")
    S.shown = {}
    app:push(SourceScreen.new(app, source))
    S.flush()
    local screen = app:current()
    local pv_ok, pv = pcall(screen.preview_block, screen, S.SCREEN_W, S.SCREEN_W - 100, 50, C.px(700))
    T.ok(pv_ok and pv ~= nil, "il primo catalogo si disegna: " .. tostring(pv))
    local txt = screen_text()
    T.contains(txt, C.upper("Le tue serie qui"))
    T.contains(txt, C.upper("Cataloghi"), "G-3: etichetta con il quadratino")
    for _, listing in ipairs(source.listings) do T.contains(txt, listing.title) end
    T.contains(txt, C.upper(source.listings[1].title), "il primo catalogo in fondo")
    T.contains(txt, "Tutti ›")
    T.ok(#screen._preview.items > 0, "caricato aprendo la pagina")
    T.ok(#S.find_taps(app, "Prova 046") > 0, "le tue serie in copertina")
    assert_fits("pagina della fonte")
    -- «Tutti ›»: the whole catalogue
    S.tap(app, "Tutti ›")
    T.eq(app:current().listing, source.listings[1])
    app:pop()
    T.eq(app:current(), screen)
    app:pop()
    -- offline: no Wi-Fi question, the rest of the page is there
    local NetworkMgr = require("ui/network/manager")
    local orig_run, orig_conn = NetworkMgr.runWhenOnline, NetworkMgr.isConnected
    local asked = 0
    NetworkMgr.isConnected = function() return false end
    NetworkMgr.runWhenOnline = function() asked = asked + 1 end
    local ok, err = pcall(function()
        app:push(SourceScreen.new(app, source))
        S.flush()
        T.eq(asked, 0, "nessuna domanda sul Wi-Fi")
        local t = screen_text()
        T.contains(t, C.upper("Cataloghi"))
        T.contains(t, "Riprova", "il primo catalogo dice perché manca")
        assert_fits("pagina della fonte offline")
        -- 0.46.1 (revisione, problema 3): the tap on «Riprova» asks for the Wi-Fi
        S.tap(app, "Riprova")
        T.eq(asked, 1, "il tocco chiede il Wi-Fi")
        T.eq(app:current()._preview.quiet, true, "l'apertura resta senza domanda")
        -- 0.46.2 (revisione 0.46.1, punto 8): an error in the load leaves it quiet too
        NetworkMgr.runWhenOnline = function() error("guasto di prova") end
        S.flush()
        if not screen_text():find("Riprova", 1, true) then
            local p = app:current()._preview
            p.error, p.loading = "offline", false
            app:refresh()
        end
        T.eq(pcall(S.tap, app, "Riprova"), false, "l'errore arriva")
        T.eq(app:current()._preview.quiet, true, "dopo un errore, ancora senza domanda")
        app:pop()
    end)
    NetworkMgr.runWhenOnline, NetworkMgr.isConnected = orig_run, orig_conn
    assert(ok, err)
end)

T.test("0.46.0 (giro nell'emulatore): primo catalogo grande come le tue serie, niente righe doppie", function()
    local SourceScreen = require("tascabile/ui/screens/source")
    local source = ctx:source("mangaworld")
    series_046(30)
    app:switch("explore")
    app:push(SourceScreen.new(app, source))
    S.flush()
    local screen = app:current()
    local W = S.SCREEN_W
    local pad = C.page_pad(C.px(20))
    local cap = C.px(300)
    -- the first catalogue is one row of covers no taller than «Le tue serie qui» (cap),
    -- never a grid with the Library's columns squeezed into the room left
    local pv = screen:preview_block(W, W - pad * 2, pad, C.px(1200), cap)
    T.ok(pv ~= nil, "il primo catalogo c'è")
    T.ok(pv:getSize().h <= C.section_label_h() + C.px(10) + cap,
        "alto al massimo come la fila delle tue serie: " .. pv:getSize().h)
    local row = screen:shelf(W - pad * 2, screen._preview.items, cap)
    T.ok(row ~= nil and pv:getSize().h >= row:getSize().h, "le stesse copertine della fila")
    -- too little room for covers of 80: no catalogue (the page stays without it)
    T.eq(screen:preview_block(W, W - pad * 2, pad, C.px(1200), C.px(60)), nil)
    app:pop()
    -- «Dettagli» over its group: no line under the label (the group has its own)
    local with = C.section_label(app.theme, C.px(400), "Dettagli")
    local without = C.section_label(app.theme, C.px(400), "Dettagli", nil, nil, nil, { no_rule = true })
    T.ok(without:getSize().h < with:getSize().h, "senza la riga sotto")
end)

T.test("0.46.0 G-3/G-9: Trama e dettagli con le etichette col quadratino; una riga che entra prende il posto", function()
    local Details = require("tascabile/ui/screens/details")
    local key = series_046(5)
    local entry = ctx.library:get(key)
    entry.author = "Autrice di prova"
    app:push(Details.new(app, entry, ctx:source("mangaworld")))
    local txt = screen_text()
    T.contains(txt, C.upper("Trama"))
    T.contains(txt, C.upper("Dettagli"))
    assert_fits("trama e dettagli")
    app:pop()
    -- G-9: the long row waits for the next page, the short one after it fills this one
    local d = Details.new(app, entry, nil)
    local W = S.SCREEN_W
    local facts = { { label = "Autore", value = "X" },
        { label = "Altri titoli", value = string.rep("titolo alternativo ", 300) },
        { label = "Stato", value = "In corso" } }
    local room = C.group(app.theme, W, { d:fact_row(W, "Stato", "In corso") }):getSize().h + 2
    T.eq(d:pull_fitting(facts, 2, W, {}, room), true)
    T.eq(facts[2].label, "Stato")
    T.eq(facts[3].label, "Altri titoli")
    T.eq(d:pull_fitting({ { label = "A", value = string.rep("x ", 900) } }, 1, W, {}, room), false, "niente da spostare")
end)

T.test("0.46.0 B-1: Novità — «Segna tutte come viste» con «Annulla» e l'ora dell'ultimo controllo", function()
    local Updates = require("tascabile/ui/screens/updates")
    local key = series_046(30)
    local data = ctx.library:chapter_data(key)
    data.new.p30 = true
    ctx.library:get(key).new_chapters = 1
    ctx.settings:set("updates_checked_at", os.time())
    app:switch("explore")
    app:push(Updates.new(app))
    local txt = screen_text()
    T.contains(txt, "Segna tutte come viste")
    T.contains(txt, "Ultimo controllo: oggi alle ")
    assert_fits("novità")
    S.shown = {}
    S.tap(app, "Segna tutte come viste")
    T.eq(ctx.library:get(key).new_chapters, nil, "viste")
    T.eq(reads_of(key), 0, "non lette")
    S.flush(1)
    local notice = S.shown[#S.shown]
    T.eq(notice and notice.kind, "undo")
    notice.undo_callback()
    S.flush()
    T.eq(ctx.library:get(key).new_chapters, 1, "«Annulla»: di nuovo nuove")
    ctx.library:mark_new_seen(key)
    S.shown = {}
    app:pop()
    -- the words of the time
    local now = os.time({ year = 2026, month = 12, day = 16, hour = 12 })
    local function at(t) return { get = function() return t end } end
    T.eq(Updates.checked_label(at(now - 3600), now), "Ultimo controllo: oggi alle " .. os.date("%H:%M", now - 3600))
    T.eq(Updates.checked_label(at(now - 86400), now), "Ultimo controllo: ieri alle " .. os.date("%H:%M", now - 86400))
    T.eq(Updates.checked_label(at(now - 5 * 86400), now):sub(1, 23), "Ultimo controllo: il 11")
    T.eq(Updates.checked_label(at(nil), now), nil)
end)

T.test("0.46.0 B-9/B-3/B-4: tocco lungo su una copertina, nomi degli stati, cestino con il nome", function()
    local Grid = require("tascabile/ui/grid")
    local Library = require("tascabile/storage/library")
    T.eq(Library.STATUS_LABELS.completed, "Completata")
    T.eq(Library.STATUS_LABELS.paused, "In pausa")
    T.eq(Library.STATUS_LABELS.dropped, "Abbandonata")
    local item = { key = "mangaworld:9047/nuova", source = "mangaworld", id = "9047/nuova", title = "Nuova 047", kind = "manga" }
    S.shown = {}
    Grid.hold_menu(app, item)
    local menu = S.last("buttons")
    T.eq(menu.title, "Aggiungi alla Libreria come…")
    local picked = false
    for _, row in ipairs(menu.buttons) do
        for _, b in ipairs(row) do
            if b.text == "Da leggere" then picked = true b.callback() end
        end
    end
    T.ok(picked, "gli stati di LibriMela")
    local e = ctx.library:get(item.key)
    T.ok(e and e.in_library, "in Libreria senza aprire la scheda")
    T.eq(e.reading_status, "plan")
    S.shown = {}
    Grid.hold_menu(app, item)
    T.eq(S.last("buttons").title, "Stato di lettura", "già in Libreria: lo stato")
    S.shown = {}
    ctx.library:remove(item.key)
    -- the Download trash says what it does
    local Downloads = require("tascabile/ui/screens/downloads")
    T.eq(Downloads.new(app):top_bar().actions[1].label, "Libera spazio")
end)

T.test("0.46.0 (revisione, facoltativi): numeri di Novità e coppie dei dettagli in errore hanno un ripiego", function()
    local Updates = require("tascabile/ui/screens/updates")
    local Details = require("tascabile/ui/screens/details")
    local key = series_046(30)
    ctx.library:chapter_data(key).new.p30 = true
    ctx.library:get(key).new_chapters = 1
    local stats, pairs_ = Updates.stats, Details.pairs
    Updates.stats = function() error("numeri rotti") end
    Details.pairs = function() error("coppie rotte") end
    local ok, err = pcall(function()
        app:switch("explore")
        app:push(Updates.new(app))
        T.contains(screen_text(), "Prova 046", "la lista c'è")
        assert_fits("novità senza numeri")
        app:pop()
        app:push(Details.new(app, ctx.library:get(key), ctx:source("mangaworld")))
        T.contains(screen_text(), C.upper("Dettagli"))
        app:pop()
        -- a label wider than its row: never a negative width
        local l = C.section_label(app.theme, C.px(60), "Etichetta", string.rep("molto a destra ", 4))
        T.ok(l:getSize().w >= 0)
    end)
    Updates.stats, Details.pairs = stats, pairs_
    ctx.library:mark_new_seen(key)
    assert(ok, err)
end)

-- the next files count what is scheduled: nothing left over from here (undo notices,
-- waits that poll, refresh timers)
S.flush()
S.scheduled = {}
S.shown = {}

T.test("C6: gli eventi di rete ridisegnano solo se la schermata cambia; il risveglio sempre", function()
    local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
    Plugin._shared.ctx = ctx
    local Status = require("tascabile/network/status")
    local drawn = 0
    local fake = { drawn_offline = true }
    function fake:refresh() drawn, self.drawn_offline = drawn + 1, Status.offline() end
    local flush = ctx.tracker.flush
    ctx.tracker.flush = function() end
    local ok, err = pcall(function()
        local plugin = Plugin:new({ ui = { menu = { registerToMainMenu = function() end } } })
        Plugin._shared.app = fake
        Status.set(false)
        plugin:onNetworkConnected()
        plugin:onNetworkConnected()
        T.eq(drawn, 1)
        plugin:onNetworkDisconnected()
        T.eq(drawn, 1, "ancora in rete")
        Status.set(true)
        plugin:onNetworkDisconnected()
        T.eq(drawn, 2)
        plugin:onResume()
        T.eq(drawn, 3, "al risveglio: l'ora nella barra")
    end)
    Plugin._shared.app = nil
    Status.set(nil)
    ctx.tracker.flush = flush
    assert(ok, err)
end)
