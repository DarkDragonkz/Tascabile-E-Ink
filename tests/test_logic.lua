-- Revisione della logica di tutto il codice (0.51.0): un test per ogni difetto trovato.
-- Schermate con una finestra finta: qui conta che cosa succede ai dati.
local T = require("t")
local data_dir = T.tmpdir("logic")
local S = require("stubs/koreader").install(data_dir)
local Library = require("tascabile/storage/library")
local model = require("tascabile/core/model")
local fs = require("tascabile/util/fs")
local text = require("tascabile/util/text")

local function chapters(prefix, from, to)
    local list = {}
    for n = from, to do list[#list + 1] = { id = prefix .. n, label = "Capitolo " .. n, number = n } end
    return model.normalize_chapters(list, "asc", "manga")
end

local function new_library(name)
    return Library.open(T.tmpdir(name), { clock = function() return 1000 end })
end

local function add(lib, source, id, title, list)
    local key = lib:upsert({ source = source, id = id, title = title, lang = "it", kind = "manga" }).key
    lib:set_chapters(key, list)
    lib:add(key)
    return key
end

--- Finestra finta: la rete risponde quando lo dice il test (`app.answer`).
local function fake_app(lib, more)
    local app = { refreshed = 0, cancelled = 0, tasks = {}, saved_settings = {} }
    app.ctx = {
        library = lib,
        source = function(_, id) return { id = id, chapters = function() end, series = function() end } end,
        gone = function() end,
        settings = { set = function(_, k, v) app.saved_settings[k] = v end, save = function() end, get = function() end },
        trim_covers = function() end,
    }
    function app:online(fn, off) self.go, self.off = fn, off if self.offline then off({ kind = "offline" }) else fn() end end
    function app:task(_, _, done) self.tasks[#self.tasks + 1] = done return { cancel = function() end } end
    function app:cancel_tasks() self.cancelled = self.cancelled + 1 end
    function app:refresh() self.refreshed = self.refreshed + 1 end
    function app:refresh_soon() end
    app.refresh_if_current = app.refresh
    function app:save_data() return true end
    function app:notice() end
    for k, v in pairs(more or {}) do app[k] = v end
    return app
end

local function as(module, fields) return setmetatable(fields, { __index = require(module) }) end

T.test("logica: cambiando fonte durante l'aggiornamento i capitoli non finiscono nell'altra", function()
    local lib = new_library("fonte")
    local a = add(lib, "weebcentral", "A", "Berserk", chapters("a", 1, 5))
    local b = add(lib, "mangaworld", "1/b", "Berserk", chapters("b", 1, 60))
    local app = fake_app(lib)
    local page = as("tascabile/ui/screens/series", { app = app, key = a, entry = lib:get(a), selected = {},
        source = {}, on_enter = function() end, reset_home = function() end, unit = function() return "capitoli" end })
    page:fetch()
    T.eq(#app.tasks, 1)
    page:switch_source(b)
    T.ok(app.cancelled > 0, "l'aggiornamento lasciato si annulla")
    -- even an answer that was already on its way
    app.tasks[1]({ source = "weebcentral", id = "A", title = "Berserk", chapters = chapters("a", 1, 50) })
    T.eq(#lib:chapter_data(b).chapters, 60)
    T.eq(lib:chapter_data(b).chapters[1].id, "b1")
    T.eq(lib:get(b).new_chapters, nil, "nessun falso capitolo nuovo")
    -- the normal way still works
    page:fetch()
    app.tasks[2]({ source = "mangaworld", id = "1/b", title = "Berserk", chapters = chapters("b", 1, 61) })
    T.eq(#lib:chapter_data(b).chapters, 61)
    T.eq(page.loading, false)
end)

T.test("logica: «Prologue 5», «Side Story 2», «Vol. 3 Extra 1» non sono capitoli numerati", function()
    local n = text.listed_chapter_number
    for _, label in ipairs({ "Prologue 5", "Prologo 1", "Side Story 2", "Vol. 3 Extra 1", "Volume 3 - Extra 1", "Special 4",
        "Epilogue 1", "Capitolo Extra 5", "Extras 2", "Spin-off 3", "S2 Special 1",
        "Speciale 1", "Capitolo Speciale 2", "Interludio 1", "Vol.TBD Extra 2" }) do
        T.eq(n(label), nil, label)
    end
    T.eq(n("Chapter 12"), 12)
    T.eq(n("Capitolo 12.5"), 12.5)
    T.eq(n("Chapter 12 - Special"), 12)
    T.eq(n("Vol. 14 - Capitolo 118"), 118)
    T.eq(n("Vol.TBD Capitolo 7"), 7)
    T.eq(n("S2 Chapter 4"), 4)
    T.eq(n("Extraordinary 3"), 3, "solo la parola intera")
    -- the real page: 16 prologues, then the chapters in order
    local WeebCentral = require("tascabile/sources/weebcentral")
    local list = model.normalize_chapters(WeebCentral.parse_chapters(T.fixture("weebcentral/chapters-berserk-2026-11.html")),
        "desc", "manga")
    local numbered, last = 0, 0
    for i, ch in ipairs(list) do
        if ch.label:find("Prologue", 1, true) then
            T.eq(ch.number, nil)
            T.ok(i <= 16, "i prologhi restano prima: " .. ch.label .. " è " .. i)
        elseif ch.number then
            T.ok(ch.number >= last, "in ordine: " .. ch.label)
            numbered, last = numbered + 1, ch.number
        end
    end
    T.eq(numbered, 387)
end)

T.test("logica: il backup riesce anche dopo «segna non letto» di un capitolo finito", function()
    local lib = new_library("backup-non-letto")
    local key = add(lib, "mangaworld", "1/x", "X", chapters("c", 1, 3))
    local path = lib.dir .. "/copia.lua"
    lib:set_progress(key, "c2", 20, 20)
    lib:set_read(key, "c2", false)
    T.eq(lib:get(key).last_chapter.page, nil)
    T.eq(select(2, lib:backup_to(path)), nil)
    T.ok(lib:restore_from(path), "e si ripristina")
    lib:set_progress(key, "c2", 20, 20)
    lib:set_read_upto(key, nil, false)
    T.ok(lib:backup_to(path))
    -- a chapter in progress with neither page nor percent (moved from another source)
    lib:get(key).last_chapter = { id = "c1", label = "Capitolo 1", order = 1, number = 1 }
    T.ok(lib:backup_to(path))
    -- wrong types are still refused
    lib:get(key).last_chapter = { id = "c1", page = "due" }
    T.eq(lib:backup_to(path), nil)
end)

T.test("logica: più capitoli scelti segnati insieme, un solo conteggio e un solo evento", function()
    local lib = new_library("tanti")
    local key = add(lib, "mangaworld", "1/x", "X", chapters("c", 1, 40))
    local events, counts = {}, 0
    lib:on_event(function(kind, _, info) if kind == "read" then events[#events + 1] = info end end)
    local refresh = lib._refresh_counts
    lib._refresh_counts = function(...) counts = counts + 1 return refresh(...) end
    lib:set_read_many(key, { "c1", "c2", "c7" }, true)
    T.eq(counts, 1)
    T.eq(#events, 1)
    T.eq(#events[1].ids, 3)
    T.eq(lib:get(key).unread_count, 37)
    lib:set_progress(key, "c7", 9, 9)
    lib:set_read_many(key, { "c7", "c8" }, false)
    T.eq(lib:is_read(key, "c7"), false)
    T.eq(lib:progress(key, "c7"), nil, "riparte dall'inizio")
    T.eq(events[#events].value, false)
    T.same(events[#events].ids, { "c7" }, "solo quelli cambiati")
end)

T.test("logica: un capitolo scaricato che la fonte non elenca più conta ancora, e il successivo si trova", function()
    local lib = new_library("tolto")
    local key = add(lib, "mangaworld", "1/x", "X", chapters("c", 1, 4))
    local path = lib.dir .. "/2.cbz"
    fs.write_atomic(path, "PK")
    lib:set_download(key, "c2", { path = path, size = 2 })
    lib:set_progress(key, "c2", 3, 10)
    -- the source gives chapter 2 another id
    local renamed = chapters("c", 1, 4)
    renamed[2].id = "nuovo2"
    lib:set_chapters(key, renamed)
    T.eq(lib:get(key).downloaded_count, 1)
    T.eq(lib:get(key).offline_count, 1)
    T.eq(lib:verify_files(), 0, "i conteggi tornano con i file")
    T.eq(lib:adjacent_chapter(key, "c2").id, "c3")
    T.eq(lib:adjacent_chapter(key, "c2", -1).id, "c1")
    -- the source drops it
    local dropped = chapters("c", 1, 4)
    table.remove(dropped, 2)
    lib:set_chapters(key, dropped)
    T.eq(lib:adjacent_chapter(key, "c2").id, "c3")
    T.eq(lib:adjacent_chapter(key, "c2", -1).id, "c1")
    T.eq(lib:adjacent_chapter(key, "mai-visto"), nil)
    T.eq(lib:adjacent_chapter(key, "c4"), nil)
    T.eq(lib:adjacent_chapter(key, "c1", -1), nil)
    -- numbers that start again with a new season: the neighbours are those of its season
    local seasons = { { id = "p", label = "Prologue" } }
    for season = 1, 2 do
        for n = 1, 5 do
            seasons[#seasons + 1] = { id = "s" .. season .. "-" .. n, label = "S" .. season .. " Chapter " .. n, number = n }
        end
    end
    local two = add(lib, "weebcentral", "S", "Stagioni", model.normalize_chapters(seasons, "asc", "manga"))
    lib:set_progress(two, "s1-5", 3, 10)
    table.remove(seasons, 6)
    lib:set_chapters(two, model.normalize_chapters(seasons, "asc", "manga"))
    T.eq(lib:adjacent_chapter(two, "s1-5").id, "s2-1")
    T.eq(lib:adjacent_chapter(two, "s1-5", -1).id, "s1-4")
end)

T.test("logica: MangaWorld, i capitoli sciolti restano dove li mette il sito", function()
    local MangaWorld = require("tascabile/sources/mangaworld")
    local function row(n) return '<li class="ch-row" data-chapter="c' .. n .. '"><a href="/read/c' .. n
        .. '"><span class="ch-name">' .. n .. '</span></a></li>' end
    local page = '<div id="panel-capitoli"><ul>' .. row("Capitolo 5") .. row("Capitolo 4") .. '</ul>'
        .. '<div class="volume"><span class="volume-name">Volume 1</span><ul>' .. row("Capitolo 3") .. row("Extra 1")
        .. '</ul></div><ul>' .. row("Capitolo 1") .. '</ul></div>'
    local labels = {}
    for i, ch in ipairs(MangaWorld.parse_chapters(page)) do labels[i] = ch.label end
    T.eq(table.concat(labels, "|"), "Capitolo 5|Capitolo 4|Capitolo 3|Extra 1|Capitolo 1")
end)

local function downloads_setup(name, count)
    local Context = require("tascabile/core/context")
    local root = T.tmpdir(name)
    local ctx = Context.new({ data_dir = root .. "/tascabile", download_dir = root .. "/Tascabile",
        transport = T.fake_transport({}), sleep = function() end })
    local key = add(ctx.library, "mangaworld", "1/x", "X", chapters("c", 1, count))
    fs.mkdirp(ctx:download_dir())
    fs.mkdirp(ctx:online_dir())
    return ctx, key
end

local function put(ctx, key, i, temporary)
    local path = (temporary and ctx:online_dir() or ctx:download_dir()) .. "/" .. i .. ".cbz"
    fs.write_atomic(path, "PK")
    ctx.library:set_download(key, "c" .. i, { path = path, size = 2, at = i, temporary = temporary })
    return path
end

T.test("logica: eliminare tanti capitoli salva e conta una volta sola", function()
    local ctx, key = downloads_setup("elimina", 30)
    local paths = {}
    for i = 1, 30 do paths[i] = put(ctx, key, i) end
    ctx.library:save()
    ctx.queue:pin_file(paths[5])
    local saves, stats, told = 0, 0, 0
    local save, is_file = ctx.library.save, fs.is_file
    ctx.library.save = function(...) saves = saves + 1 return save(...) end
    ctx.queue:on_change(function(e) if e and e.type == "delete" then told = told + 1 end end)
    fs.is_file = function(p) stats = stats + 1 return is_file(p) end
    local ok, n, err = pcall(ctx.queue.delete_downloads, ctx.queue, key)
    fs.is_file = is_file
    T.ok(ok, n)
    T.eq(n, 29)
    T.contains(err, "in uso")
    T.eq(saves, 1)
    T.eq(told, 1)
    T.ok(stats < 10, "file riguardati: " .. stats)
    T.eq(ctx.library:get(key).downloaded_count, 1)
    T.eq(fs.exists(paths[5]), true, "quello aperto resta")
    T.eq(fs.exists(paths[6]), false)
    -- the cache of online reading: the oldest first, down to the limit
    for i = 11, 14 do put(ctx, key, i, true) end
    saves = 0
    T.eq((ctx.queue:evict_online(4 / 1024 / 1024)), 2)
    T.eq(saves, 1)
    T.eq(ctx.library:download(key, "c12"), nil)
    T.ok(ctx.library:download(key, "c13"))
end)

T.test("logica: un errore durante molti cambi non lascia i conteggi fermi", function()
    local lib = new_library("lotto")
    local key = add(lib, "mangaworld", "1/x", "X", chapters("c", 1, 3))
    T.eq(pcall(lib.batch, lib, function() lib:set_read(key, "c1", true) error("guasto") end), false)
    T.eq(lib:get(key).unread_count, 2)
    lib:set_read(key, "c2", true)
    T.eq(lib:get(key).unread_count, 1)
end)

T.test("logica: importando una cartella i file nascosti non diventano capitoli", function()
    local Importer = require("tascabile/storage/importer")
    local lib = new_library("importa-lib")
    local dir = T.tmpdir("importa")
    fs.mkdirp(dir .. "/One Piece")
    for i = 1, 20 do fs.write_atomic(string.format("%s/One Piece/Cap %d.cbz", dir, i), "PK") end
    fs.write_atomic(dir .. "/One Piece/._Cap 1.cbz", "x")
    local counts, refresh = 0, lib._refresh_counts
    lib._refresh_counts = function(...) if not lib._batch then counts = counts + 1 end return refresh(...) end
    local _, files = Importer.import_folder(lib, dir)
    T.eq(files, 20)
    T.ok(counts < 5, "conteggi: " .. counts)
    local key = "local:" .. dir .. "/One Piece"
    T.eq(lib:get(key).imported_count, 20)
    -- a file renamed outside Tascabile, then «Ricontrolla la cartella»: no error left behind
    os.rename(dir .. "/One Piece/Cap 20.cbz", dir .. "/One Piece/Cap 21.cbz")
    T.eq(lib:verify_files(), 1)
    T.eq(lib:get(key).missing_count, 1)
    T.eq(Importer.rescan(lib, key), 20)
    T.eq(lib:get(key).imported_count, 20)
    T.eq(lib:get(key).missing_count, nil)
end)

T.test("logica: annullata la lettura, senza rete il download in coda aspetta invece di fallire", function()
    local ctx, key = downloads_setup("aspetta", 3)
    local Async = require("tascabile/network/async")
    local run, finish = Async.run, nil
    Async.run = function(_, cb) finish = cb return { cancel = function() end } end
    local ok, err = pcall(function()
        local queue = ctx.queue
        queue:enqueue(key, { "c1" })
        queue:enqueue(key, { "c1" }, { temporary = true, interactive = true, front = true, on_done = function() end })
        queue:drop_interactive(key, "c1")
        finish(nil, { kind = "network", message = "rete assente" })
        T.eq(queue:state(key, "c1"), "queued")
        T.ok(queue.waiting, "aspetta la rete")
    end)
    Async.run = run
    T.ok(ok, err)
end)

T.test("logica: «Riprova» e poi «Annulla»: il capitolo non resta in download", function()
    local Bridge = require("tascabile/reader/bridge")
    local cancelled, dropped = 0, 0
    -- the first attempt failed: its job is still in the queue
    local job = { temporary = true, state = "failed" }
    local ctx = {
        library = { download = function() end, file_state = function() return "online" end,
            get = function() return { source = "mangaworld" } end },
        queue = { find = function() return job end, enqueue = function() job.state = "queued" end,
            cancel = function() cancelled = cancelled + 1 end, drop_interactive = function() dropped = dropped + 1 end },
    }
    Bridge.read(ctx, "mangaworld:1/a", "1")
    S.flush()
    S.last("wait"):cancel()
    T.eq(cancelled, 1)
    T.eq(dropped, 0)
end)

T.test("logica: aggiornamento da completare: la lettura online dice di riavviare", function()
    local Bridge = require("tascabile/reader/bridge")
    local ctx = { update_installing = true, library = { file_state = function() return "online" end,
        get = function() return { source = "mangaworld" } end },
        queue = { find = function() end, enqueue = function() error("i download sono fermi") end } }
    local Updater = require("tascabile/core/updater")
    local installed = Updater.installed
    Updater.installed = nil
    local ok, why = Bridge.read(ctx, "mangaworld:1/a", "1")
    T.eq(ok, nil)
    T.contains(why, "riprova tra poco", "ancora in corso")
    Updater.installed = "9.9.9"
    ok, why = Bridge.read(ctx, "mangaworld:1/a", "1")
    Updater.installed = installed
    T.eq(ok, nil)
    T.contains(why, "riavvia KOReader")
end)

T.test("logica: un altro libro aperto dal capitolo, chiuso, non riporta alla scheda del manga", function()
    local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
    local ctx, key = downloads_setup("altro-libro", 3)
    Plugin._shared.ctx = ctx
    local path = put(ctx, key, 1)
    local state = require("tascabile/reader/bridge").state
    local function open(file)
        local plugin = Plugin:new({ ui = { menu = { registerToMainMenu = function() end },
            document = { file = file, getPageCount = function() return 24 end },
            getCurrentPage = function() return 1 end, handleEvent = function() end } })
        plugin:onReaderReady()
        return plugin
    end
    local chapter = open(path)
    chapter:onCloseDocument()
    T.eq(state.reopen, true, "dal capitolo si torna alla scheda")
    -- a copy of the cache kept with «Scarica» while it is read, then KOReader reloads it
    local kept = data_dir .. "/copia-tenuta.cbz"
    ctx.queue.promoted_cache[kept] = true
    open(kept)
    T.eq(state.reopen, true, "è ancora il capitolo")
    ctx.queue.promoted_cache[kept] = nil
    local book = open(data_dir .. "/un-libro.epub")
    T.eq(state.reopen, false)
    T.eq(state.reopen_series, nil)
    book:onCloseDocument()
    T.eq(state.reopen, false)
    S.flush()
end)

T.test("logica: Novità dopo una lettura non resta «in corso», e un solo controllo alla volta", function()
    local lib = new_library("novita")
    local key = add(lib, "mangaworld", "1/x", "X", chapters("c", 1, 3))
    local app = fake_app(lib)
    local Updates = require("tascabile/ui/screens/updates")
    local page = Updates.new(app)
    page:start()
    T.eq(page.running, true)
    page:on_restore() -- a chapter was read meanwhile: the requests are gone
    T.eq(page.running, false)
    T.eq(page.stopped, true)
    page:start()
    T.eq(#app.tasks, 2, "«Aggiorna» riparte")
    app.tasks[1](chapters("c", 1, 9)) -- a late answer of the first check
    T.eq(page.done, 0)
    app.tasks[2](nil, { message = "errore" })
    T.eq(page.running, false)
    T.eq(app.saved_settings.updates_checked_at, nil, "tutte non riuscite: la data non cambia")
    page:retry_failed()
    app.tasks[3](chapters("c", 1, 4))
    T.eq(#lib:chapter_data(key).chapters, 4)
    page:start()
    app.tasks[4](chapters("c", 1, 4))
    T.ok(app.saved_settings.updates_checked_at)
    -- offline: two taps, then the Wi-Fi comes on for both
    app.offline = true
    page:start()
    T.eq(page.running, false)
    local first = app.go
    page:start()
    local second = app.go
    first()
    second()
    T.eq(#app.tasks, 5, "un controllo solo")
    T.eq(page.running, true, "con avanzamento e «Annulla»")
    -- waiting for the Wi-Fi, then a chapter is read: that check does not start later
    page:cancel_check()
    page:start()
    local late = app.go
    page:on_restore()
    late()
    T.eq(#app.tasks, 5)
    T.ok(page.offline, "resta scritto che non è partito")
end)

T.test("logica: l'anteprima di una fonte riparte dopo una lettura", function()
    local loads, asked = 0, nil
    local old_app, new_app = { name = "vecchia" }, { name = "nuova" }
    local preview = { items = {}, loading = true, app = old_app,
        load_more = function(p) loads, asked = loads + 1, p.app end }
    local page = as("tascabile/ui/screens/source", { app = new_app, source = { listings = { {} } }, _preview = preview })
    page:on_restore()
    T.eq(loads, 1)
    T.eq(asked, new_app)
end)

T.test("logica: i filtri di una ricerca non cambiano quelli del catalogo da cui parte", function()
    local Catalog = require("tascabile/ui/screens/catalog")
    local source = { name = "Fonte" }
    local first = Catalog.new({}, { source = source, listing = { title = "Tutti" }, filters = { genre = "azione" } })
    local search = Catalog.new({}, { source = source, query = "x", filters = first.filters })
    T.eq(search.filters.genre, "azione")
    search.filters.genre = "horror"
    T.eq(first.filters.genre, "azione")
end)

T.test("logica: «Vai al capitolo» con parole e numero cerca prima le parole", function()
    local find = require("tascabile/ui/screens/series").find_chapter
    local list = { { label = "Issue 10", number = 10 }, { label = "Issue 1", number = 1 }, { label = "Issue 24", number = 24 },
        { label = "Annual 2025" } }
    T.eq(find(list, "annual 2025"), 4)
    T.eq(find(list, "issue 1"), 2, "non «Issue 10»")
    T.eq(find(list, "#1"), 2)
    T.eq(find(list, "cap. 24"), 3)
    T.eq(find(list, "23"), 3, "il più vicino")
    T.eq(select(2, find(list, "vol 23")), false)
    T.eq(find(list, "niente"), nil)
    T.eq(find({ { label = "Prologue 1" }, { label = "Prologue 12" } }, "1"), 1)
    T.eq(find({ { label = "Prologue 12" }, { label = "Prologue 2" } }, "2"), 2)
end)

T.test("logica: scollegata la fonte sulla pagina, la scheda torna all'opera", function()
    local lib = new_library("scollega")
    local main = add(lib, "mangaworld", "1/x", "X", chapters("m", 1, 3))
    local other = lib:upsert({ source = "weebcentral", id = "W", title = "X", lang = "en", kind = "manga" }).key
    lib:set_chapters(other, chapters("w", 1, 3))
    T.ok(lib:link(main, other, { primary = main }))
    local app = fake_app(lib, { save_ctx = function() end })
    local switched
    local series = { key = other, switch_source = function(self, k) switched, self.key = k, k end }
    local page = as("tascabile/ui/screens/series_sources", { app = app, series = series })
    page:unlink(other)
    page:on_leave()
    T.eq(switched, main)
    -- another source unlinked: the page stays where it is
    T.ok(lib:link(main, other, { primary = main }))
    switched, series.key = nil, main
    page = as("tascabile/ui/screens/series_sources", { app = app, series = series })
    page:unlink(other)
    page:on_leave()
    T.eq(switched, nil)
end)

T.test("logica: copertine dal gateway, un errore passeggero si riprova", function()
    local Covers = require("tascabile/network/covers")
    local covers = Covers.new({ data_dir = T.tmpdir("copertine"), http = {} })
    covers.clock = function() return 1000 end
    for _, code in ipairs({ "TIMEOUT", "NETWORK", "BUSY" }) do
        covers:_arrived({ url = code, callbacks = {} }, nil, { kind = "gateway", code = code })
        T.eq(covers.failed[code], nil, code)
        T.ok(covers.retry_at[code], code .. ": più tardi")
    end
    covers:_arrived({ url = "x", callbacks = {} }, nil, { kind = "gateway", code = "TLS_INVALID" })
    T.eq(covers.failed.x, true)
end)

T.test("logica: due importazioni da AniList chieste senza rete ne avviano una sola", function()
    local Import = require("tascabile/core/anilist_import")
    local pulls, waiting = 0, {}
    local Registry = require("tascabile/sources/registry")
    local app = { ctx = { tracker = { logged_in = function() return true end,
        pull = function() pulls = pulls + 1 end },
        source = function(_, id) return { id = id, kind = "manga", search = function() end } end,
        enabled_sources = function() return Registry.definitions() end,
        settings = { get = function() return true end } },
        notice = function() end, alert = function(_, t) error(t) end,
        online = function(_, fn) waiting[#waiting + 1] = fn end }
    local ok, err = pcall(function()
        Import.start(app)
        T.eq(Import.running or false, false, "niente è ancora partito")
        Import.start(app)
        for _, fn in ipairs(waiting) do fn() end
        T.eq(#waiting, 2)
        T.eq(pulls, 1)
    end)
    Import.running = false
    T.ok(ok, err)
end)

T.test("logica: con una rete muta la prova della connessione non si ripete a ogni disegno", function()
    local Status = require("tascabile/network/status")
    local NetworkMgr = require("ui/network/manager")
    local saved, clock, now, probes = NetworkMgr.isOnline, Status.clock, 0, 0
    Status.clock = function() return now end
    NetworkMgr.isOnline = function() probes, now = probes + 1, now + 8 return false end
    local ok, err = pcall(function()
        Status.set(nil)
        Status.reset()
        T.eq(Status.offline(1000), true)
        T.eq(Status.offline(1100), true)
        T.eq(probes, 1)
        Status.offline(1400)
        T.eq(probes, 2)
        Status.reset()
        NetworkMgr.isOnline = function() probes = probes + 1 return true end
        T.eq(Status.offline(1401), false, "l'evento di rete la rifà subito")
        Status.offline(1430)
        T.eq(probes, 4, "una prova veloce vale come prima")
    end)
    NetworkMgr.isOnline, Status.clock = saved, clock
    Status.reset()
    T.ok(ok, err)
end)
