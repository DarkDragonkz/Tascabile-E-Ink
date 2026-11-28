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
    if u:find("readcomicsonline%.ru") then
        return { status = 403, headers = { ["cf-mitigated"] = "challenge" }, body = "<title>Just a moment...</title>" }
    end
    return nil
end
local transport = T.fake_transport(setmetatable({}, { __index = function(_, u) return route(u) end }))

local Context = require("tascabile/core/context")
local ctx = Context.new({ data_dir = data_dir .. "/tascabile", download_dir = data_dir .. "/Tascabile", transport = transport })
local C = require("tascabile/ui/components")
C.ICON_DIR = T.root .. "/tascabile.koplugin/icons"
local App = require("tascabile/ui/app")

local app = App:new({ ctx = ctx })
app:show()

local function screen_text() return S.render(app) end

T.test("UI: Home vuota con barra di navigazione e accessi rapidi", function()
    local txt = screen_text()
    for _, needle in ipairs({ "Tascabile", "Continua a leggere", "Esplora", "Manga in italiano", "Manga in inglese",
        "Comics in inglese", "Ultimi aggiornamenti", "Download", "Gestione delle fonti", "Home", "Libreria", "Altro" }) do
        T.contains(txt, needle)
    end
    T.contains(txt, "Qui compariranno i capitoli")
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
    for _, tab in ipairs({ "home", "library", "explore", "more" }) do
        app:switch(tab)
        assert_fits(tab)
    end
    app:switch("home")
end)

T.test("UI: Esplora mostra le tre fonti e l'avviso Cloudflare", function()
    app:switch("explore")
    local txt = screen_text()
    T.contains(txt, "MangaWorld")
    T.contains(txt, "WeebCentral")
    T.contains(txt, "Read Comics Online")
    T.contains(txt, "accesso limitato")
    S.tap(app, "Read Comics Online")
    T.contains(screen_text(), "Cloudflare")
    assert_fits("fonte RCO")
    app:pop()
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
    T.contains(txt, "1 / ")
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
    T.contains(txt, "MangaWorld")
    T.contains(txt, "Berserk")
    T.contains(txt, "WeebCentral")
    T.contains(txt, "verifica anti-bot")
    assert_fits("ricerca")
end)

T.test("UI: scheda serie con 403 capitoli, stati e paginazione", function()
    local search = app:current()
    app:open_series(search.groups[1].result.items[1])
    local screen = app:current()
    T.eq(screen.key, "mangaworld:2278/berserk")
    local txt = screen_text()
    T.contains(txt, "Berserk")
    T.contains(txt, "403 capitoli")
    T.contains(txt, "Inizia: Capitolo 00.01")
    T.contains(txt, "Capitolo 386", "ordine dal più recente")
    assert_fits("scheda serie")
    T.ok(screen.first_rows >= 3, "capitoli nella prima pagina: " .. tostring(screen.first_rows))
    T.ok(screen.rest_rows >= 8, "capitoli nelle pagine successive: " .. tostring(screen.rest_rows))
    T.ok(screen:page_count() > 10)
    screen:on_page(1)
    T.contains(screen_text(), "403 · dal più recente")
    assert_fits("scheda serie pagina 2")
    screen:on_page(-1)
end)

local cbz_path
T.test("UI: lettura online → CBZ temporaneo → lettore KOReader (manga RTL)", function()
    local screen = app:current()
    S.tap(app, "Inizia: Capitolo 00.01")
    S.flush()
    local entry = ctx.library:get("mangaworld:2278/berserk")
    T.ok(entry.last_read_at, "lettura registrata")
    T.eq(#S.opened, 1, "showReader chiamato")
    cbz_path = S.opened[1]
    T.ok(cbz_path:find("/cache/online/", 1, true), cbz_path)
    T.ok(require("tascabile/downloads/zip").verify(cbz_path))
    T.eq(S.docsettings[cbz_path].inverse_reading_order, true, "manga da destra a sinistra")
    T.ok(app.closed, "Tascabile si chiude per lasciare spazio al lettore")
    local _ = screen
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
end)

T.test("UI: Home riaperta mostra Continua a leggere con progresso", function()
    local app2 = App:new({ ctx = require("tascabile/core/context").new({
        data_dir = data_dir .. "/tascabile", download_dir = data_dir .. "/Tascabile", transport = transport }) })
    app2:show()
    local txt = S.render(app2)
    T.contains(txt, "Berserk")
    T.contains(txt, "Capitolo 00.01")
    app = app2
    ctx = app2.ctx
end)

T.test("UI: libreria, filtri, elenco e raccolte", function()
    local key = "mangaworld:2278/berserk"
    ctx.library:add(key)
    ctx.library:save()
    app:switch("library")
    local txt = screen_text()
    T.contains(txt, "Berserk")
    T.contains(txt, "1 serie")
    local screen = app:current()
    ctx.settings:set("library_view", "list")
    app:refresh()
    T.contains(screen_text(), "Berserk")
    ctx.settings:set("library_filter", "comic")
    app:refresh()
    T.contains(screen_text(), "Nessuna serie con questo filtro")
    ctx.settings:set("library_filter", "all")
    ctx.settings:set("library_view", "grid")
    app:refresh()
    local _ = screen
end)

T.test("UI: download in coda, pausa e ripresa", function()
    local key = "mangaworld:2278/berserk"
    local chapters = ctx.library:chapter_data(key).chapters
    ctx.queue:pause()
    ctx.queue:enqueue(key, { chapters[2].id, chapters[3].id })
    app:push(require("tascabile/ui/screens/downloads").new(app))
    local txt = screen_text()
    T.contains(txt, "In coda (2)")
    T.contains(txt, "Riprendi")
    ctx.queue:resume()
    S.flush()
    T.eq(#ctx.queue:jobs(), 0, "coda completata")
    local info = ctx.library:download(key, chapters[2].id)
    T.ok(info and info.path:find("/Tascabile/Manga/Berserk/", 1, true), info and info.path)
    T.contains(screen_text(), "Scaricati")
    app:pop()
end)

T.test("UI: impostazioni, temi e gestione fonti", function()
    app:switch("more")
    local txt = screen_text()
    T.contains(txt, "Tema")
    T.contains(txt, "Paper")
    for _, theme in ipairs({ "sepia", "contrast", "dark", "paper" }) do
        app:set_theme(theme)
        T.eq(app.theme.id, theme)
        screen_text()
    end
    app:push(require("tascabile/ui/screens/sources").new(app))
    T.contains(screen_text(), "non aggira verifiche anti-bot")
    app:pop()
end)

T.test("UI: tocco sulla barra di navigazione", function()
    app:switch("home")
    S.tap(app, "Libreria")
    T.eq(app.tab, "library")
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
