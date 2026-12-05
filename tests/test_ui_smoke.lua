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
local function new_context(root)
    local now = 100
    return Context.new({
        data_dir = root .. "/tascabile", download_dir = root .. "/Tascabile", transport = transport,
        clock = function() return now end, sleep = function(seconds) now = now + seconds end,
    })
end
local ctx = new_context(data_dir)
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

T.test("UI: il widget di Tascabile non usa campi riservati di UIManager (toast, modal)", function()
    -- a `toast` method made KOReader treat Tascabile as a toast: dialogs opened under it
    for _, field in ipairs({ "toast", "modal", "invisible" }) do
        T.eq(app[field], nil, "campo riservato: " .. field)
    end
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
    T.contains(screen_text(), "403 capitoli")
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
    S.tap(app, "search.svg")
    local dialog = S.last("input")
    T.ok(dialog, "finestra Vai al capitolo")
    T.contains(dialog.input_hint, "Numero")
    S.next_input = "100"
    dialog.buttons[1][2].callback()
    local idx = Series.find_chapter(list, "100")
    T.eq(screen.page, screen:page_of(idx))
    T.ok(screen.page > 1)
    local txt = screen_text()
    T.contains(txt, "▶")
    T.contains(txt, "Capitolo 100")
    assert_fits("scheda serie dopo Vai al capitolo")
    -- pager: tap on "N / M" asks the page
    S.tap(app, " / ")
    local pd = S.last("input")
    S.next_input = "1"
    pd.buttons[1][2].callback()
    T.eq(screen.page, 1)
    -- download menu after "Vai al capitolo": from the chapter found
    S.tap(app, "download.svg")
    local menu = S.last("buttons")
    T.contains(menu.buttons[1][1].text, "5 da Capitolo 100")
    screen.highlight = nil
    S.shown = {}
end)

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
    T.eq(S.docsettings[cbz_path].kopt_page_scroll, 0, "una pagina per schermata, non scorrimento continuo")
    T.eq(S.docsettings[cbz_path].zoom_mode, "page", "tavola intera, non adattata alla larghezza")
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
    local app2 = App:new({ ctx = new_context(data_dir) })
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
    T.ok(info and info.path:find("/Tascabile/Manga/Berserk [", 1, true), info and info.path)
    T.contains(screen_text(), "Scaricati")
    app:pop()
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
    -- trash icon in the series top bar → "Già letti (1)"
    S.tap(app, "delete.svg")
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

T.test("UI: widget a tutto schermo con nome (come se lo aspetta SimpleUI)", function()
    T.eq(app._sui_keep_homescreen, nil, "nessun flag interno di SimpleUI")
    T.eq(app.covers_fullscreen, true)
    T.eq(app.name, "tascabile")
end)

T.test("UI: le schermate principali si chiudono con la X (il Kindle non ha il tasto Indietro)", function()
    app:switch("home")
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
    local txt = screen_text()
    T.contains(txt, "Tema")
    T.contains(txt, "Paper")
    for _, theme in ipairs({ "bianco", "contrast", "dark", "paper" }) do
        app:set_theme(theme)
        T.eq(app.theme.id, theme)
        screen_text()
    end
    app:push(require("tascabile/ui/screens/sources").new(app))
    T.contains(screen_text(), "Network Gateway")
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

T.test("tema: modalità notte di KOReader → tema Scuro con colori pre-invertiti", function()
    local Theme = require("tascabile/ui/theme")
    local BB = {
        gray = function(v) return { gray = v } end,
        ColorRGB32 = function(r, g, b) return { r = r, g = g, b = b } end,
    }
    T.eq(Theme.invert_hex("#EAE6DA"), "#151925")
    local night = Theme.new("paper", true, BB, true)
    T.eq(night.id, "dark")
    T.eq(night.night, true)
    local dark_bg = Theme.PALETTES.dark.bg
    local r, g, b = tonumber(dark_bg:sub(2, 3), 16), tonumber(dark_bg:sub(4, 5), 16), tonumber(dark_bg:sub(6, 7), 16)
    T.same(night.bg, { r = 255 - r, g = 255 - g, b = 255 - b }, "lo schermo invertito mostra lo sfondo Scuro")
    -- text: dark theme text is light, pre-inverted it is drawn dark
    T.ok(night.text.gray > 0.5, "testo disegnato scuro, appare chiaro")
    local day = Theme.new("dark", true, BB, false)
    T.ok(day.text.gray < 0.5)
    -- icons: not inverted by us and not re-inverted by KOReader in night mode
    local C = require("tascabile/ui/components")
    local icon = C.icon(night, "home", 40)
    T.eq(icon.invert, nil)
    T.eq(icon.original_in_nightmode, false)
    local day_icon = C.icon(day, "home", 40)
    T.eq(day_icon.invert, true)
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
    T.same(footer_modes, { 0 }, "barra nascosta una volta sola")
    T.eq(reader_ui.view.footer_visible, false)
    if G then T.eq(G:readSetting("reader_footer_mode"), saved_mode, "impostazione globale invariata") end
    ctx.settings:set("reader_footer", "show")
    reader_ui.view.footer_visible = true
    plugin:onReaderReady()
    S.flush()
    T.eq(#footer_modes, 1, "con «Come KOReader» la barra resta")
    ctx.settings:set("reader_footer", "hide")
    reader_ui.status:onEndOfBook()
    T.eq(native_calls, 0, "l'azione di fine documento di KOReader non parte")
    S.flush()
    local dialog = S.shown[#S.shown]
    T.eq(dialog.name, "tascabile_chapter_end")
    T.contains(dialog.buttons[1][1].text, "Capitolo successivo: Capitolo 00.02")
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

T.test("SimpleUI: icona di Tascabile copiata tra le icone personali solo se SimpleUI c'è", function()
    local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
    package.loaded["libs/libkoreader-lfs"] = package.loaded["libs/libkoreader-lfs"] or require("lfs")
    local fs = require("tascabile/util/fs")
    local settings_dir = require("datastorage"):getSettingsDir()
    local target = settings_dir .. "/simpleui/sui_icons/tascabile.svg"
    local source = fs.read(T.root .. "/tascabile.koplugin/icons/tascabile.svg")
    T.ok(source and source:find("<svg", 1, true), "icona nel plugin")
    fs.remove_tree(settings_dir .. "/simpleui", settings_dir)
    Plugin._shared.simpleui_icon_done = nil
    Plugin._offer_simpleui_icon()
    T.eq(fs.is_file(target), false, "senza SimpleUI non si crea niente")
    fs.mkdirp(settings_dir .. "/simpleui")
    Plugin._shared.simpleui_icon_done = nil
    Plugin._offer_simpleui_icon()
    T.eq(fs.read(target), source)
    fs.remove_tree(settings_dir .. "/simpleui", settings_dir)
end)

T.test("UI: tre stili × Colorsoft e Paperwhite, a colori e in bianco e nero: tutto entra nello schermo", function()
    local sizes = { { 1264, 1680, "Colorsoft" }, { 1072, 1448, "Paperwhite" } }
    local saved_w, saved_h = S.SCREEN_W, S.SCREEN_H
    local saved = { style = ctx.settings:get("style"), theme = ctx.settings:get("theme"), color_mode = ctx.settings:get("color_mode"),
        library_view = ctx.settings:get("library_view"), library_columns = ctx.settings:get("library_columns") }
    for _, size in ipairs(sizes) do
        S.SCREEN_W, S.SCREEN_H = size[1], size[2]
        for _, style in ipairs(require("tascabile/ui/style").ORDER) do
            for _, mode in ipairs({ "auto", "gray" }) do
                local label = size[3] .. " " .. style .. " " .. mode
                require("tascabile/ui/style").apply_preset(ctx.settings, style)
                ctx.settings:set("style", style)
                ctx.settings:set("color_mode", mode)
                local a = App:new({ ctx = ctx })
                T.eq(a.style.id, style, label)
                T.eq(a.theme.color, mode == "auto", label .. ": colori")
                for _, tab in ipairs({ "home", "library", "explore", "more" }) do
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
    local UIManager = require("ui/uimanager")
    local original_online = NetworkMgr.runWhenOnline
    local connect, enqueued, cancelled = nil, 0, 0
    local job, defer_result
    NetworkMgr.runWhenOnline = function(_, callback) connect = callback end
    local test_ctx = {
        library = {
            download = function() end,
            get = function() return { source = "mangaworld" } end,
        },
        queue = {
            find = function() return job end,
            enqueue = function(_, _, _, opts)
                enqueued = enqueued + 1
                if defer_result then
                    job = job or { temporary = opts.temporary }
                else
                    opts.on_done(nil, { message = "Download interrotto" })
                end
            end,
            cancel = function() cancelled = cancelled + 1 job = nil end,
        },
    }
    S.shown = {}
    Bridge.read(test_ctx, "mangaworld:1/a", "1")
    UIManager:close(S.last("info"))
    connect()
    local after_cancel = enqueued
    Bridge.read(test_ctx, "mangaworld:1/a", "2")
    S.flush()
    connect()
    local after_error = cancelled
    local error_message = S.last("info").text
    local permanent_job = { temporary = false }
    job, defer_result = permanent_job, true
    Bridge.read(test_ctx, "mangaworld:1/a", "3")
    S.flush()
    connect()
    UIManager:close(S.last("info"))
    local after_existing = job
    job = nil
    Bridge.read(test_ctx, "mangaworld:1/a", "4")
    S.flush()
    connect()
    UIManager:close(S.last("info"))
    NetworkMgr.runWhenOnline = original_online
    T.eq(after_cancel, 0, "la callback Wi-Fi rispetta l'annullamento")
    T.eq(after_error, 0, "la chiusura del messaggio di avanzamento non annulla il lavoro fallito")
    T.contains(error_message, "Download interrotto")
    T.eq(after_existing, permanent_job, "annullare la lettura non cancella un download preesistente")
    T.eq(cancelled, 1, "si annulla solo il download aggiunto dalla lettura")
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
        a.ctx = { covers = { clear_pending = function() end }, save = function() return saved, err end }
        S.shown = {}
        a:show()
        a:close(for_reader)
        return S.last("info")
    end
    local failed = close_app(nil, "spazio esaurito")
    T.ok(failed)
    T.contains(failed.text, "Salvataggio non riuscito: spazio esaurito")
    local warning = close_app(true, "Backup giornaliero non riuscito")
    T.eq(warning.text, "Backup giornaliero non riuscito")
    T.eq(warning.timeout, 4)
    T.eq(close_app(true, "Backup giornaliero non riuscito", true), nil, "nessun dialogo durante l'apertura del lettore")
end)

T.test("tema: niente seppia (v0.8.2): grigi neutri e chi aveva Sepia torna a Paper", function()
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
    T.eq(st:get("theme"), "paper")
end)

T.test("SimpleUI: senza SimpleUI non si registra nulla e Tascabile resta com'era", function()
    local SUI = require("tascabile/ui/simpleui")
    SUI._reset()
    package.loaded["infra/sui_core"] = nil
    T.eq(SUI.available(), false)
    T.eq(SUI.register(function() end), false)
    T.eq(require("tascabile/ui/simpleui_modules").register(function() return ctx end, function() end), false)
    local a = App:new({ ctx = ctx })
    T.eq(a.integrated, nil)
    T.contains(S.render(a), "Home", "barra di Tascabile con la Home")
    a:close()
end)

T.test("SimpleUI: dentro le sue barre (Bar Injection) e moduli per la sua Home", function()
    local SUI = require("tascabile/ui/simpleui")
    local Modules = require("tascabile/ui/simpleui_modules")
    SUI._reset()
    Modules._reset()
    local desc, active, registered = nil, nil, {}
    local CONTENT_TOP, BAR_H = 82, 194
    package.loaded["infra/sui_core"] = {
        BarInjection = { register = function(d) desc = d end, unregister = function() end },
        getContentHeight = function() return S.SCREEN_H - CONTENT_TOP - BAR_H end,
        getTopInset = function() return CONTENT_TOP end,
    }
    package.loaded["infra/sui_store"] = { readSetting = function(_, key)
        if key == "simpleui_qa_list" then return { "custom_qa_1", "custom_qa_2" } end
        if key == "simpleui_qa_custom_qa_2" then return { plugin_key = "tascabile", plugin_method = "open" } end
        return nil
    end }
    package.loaded["screens/sui_bottombar"] = { setActiveTab = function(_, action) active = action end }
    package.loaded["modules/moduleregistry"] = { register = function(m) registered[#registered + 1] = m end }
    T.ok(SUI.register(function(widget) widget:on_simpleui_inject() end))
    T.eq(desc.widget_name, "tascabile")
    T.eq(desc.is_pageable, false)
    T.eq(SUI.tab_action(), "custom_qa_2")
    -- what SimpleUI does on show: keep self[1] as the inner widget and call on_inject
    local a = App:new({ ctx = ctx })
    local inner = a[1]
    desc.on_inject(a, { tabs = {} })
    T.eq(active, "custom_qa_2", "scheda di Tascabile accesa nella barra di SimpleUI")
    T.eq(a.integrated, true)
    T.eq(a.tab, "library", "senza Home dentro SimpleUI")
    T.eq(a[1], inner, "la radice resta quella avvolta da SimpleUI")
    T.eq(inner:getSize().h, S.SCREEN_H - CONTENT_TOP - BAR_H, "altezza dello spazio tra le barre")
    local txt = S.render(a)
    for _, tab in ipairs({ "Libreria", "Novità", "Esplora", "Altro" }) do T.contains(txt, tab) end
    for _, tab in ipairs({ "updates", "explore", "more", "library" }) do
        a:switch(tab)
        local content = a[1][1][2]
        T.ok(content[1]:getSize().h <= content:getSize().h + 2, tab .. ": troppo alta")
    end
    a:switch("more")
    T.contains(S.render(a), "Cronologia", "Altro: la cronologia prende il posto della Home")
    a:close()
    -- modules for SimpleUI's Home
    T.ok(Modules.register(function() return ctx end, function() end))
    T.eq(#registered, 2)
    local C = require("tascabile/ui/components")
    for _, m in ipairs(registered) do
        T.ok(m.id and m.name and m.enabled_key and m.default_on == false, "contratto del modulo " .. tostring(m.id))
        local before = C.style
        local widget = m.build(S.SCREEN_W - 100, {})
        T.eq(C.style, before, m.id .. ": lo stile di Tascabile resta quello di prima")
        T.ok(widget, "il modulo si disegna: " .. m.id)
        T.ok(widget:getSize().h <= m.getHeight({}) + 2, m.id .. ": altezza dichiarata")
    end
    for _, name in ipairs({ "infra/sui_core", "infra/sui_store", "screens/sui_bottombar", "modules/moduleregistry" }) do
        package.loaded[name] = nil
    end
    SUI._reset()
    Modules._reset()
end)
