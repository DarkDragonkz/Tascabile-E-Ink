-- Integrazione con la Home e la Library di SimpleUI (v0.11.0), SIMULATA:
-- - il fornitore di Tascabile (`ui/simpleui_library.lua`) contro un'estensione finta
--   che rispetta il contratto API 1;
-- - il modulo "Continua a leggere" (`ui/simpleui_continue.lua`) con una cronologia
--   di KOReader finta;
-- - se c'è un checkout di SimpleUI con l'estensione (variabile TASCABILE_SUI_DIR),
--   anche `features/library/sui_external_content.lua` vero, con stub minimi.
-- Usa gli stub di KOReader installati da test_ui_smoke (che gira prima).
local T = require("t")
local fs = require("tascabile/util/fs")
local model = require("tascabile/core/model")

local Context = require("tascabile/core/context")
local function new_context(name)
    local root = T.tmpdir(name)
    local now = 5000
    local ctx = Context.new({
        data_dir = root .. "/tascabile", download_dir = root .. "/Tascabile",
        transport = T.fake_transport({}),
        clock = function() return now end, sleep = function(s) now = now + s end,
    })
    ctx._now = function(v) now = v end
    return ctx, root
end

local function chapters(n, kind)
    local list = {}
    for i = 1, n do list[#list + 1] = { id = "c" .. i, label = (kind == "comic" and "Issue #" or "Capitolo ") .. i, number = i, date = i } end
    return model.normalize_chapters(list, "asc", kind or "manga")
end

local function add_series(ctx, source, id, title, kind, n)
    local key = ctx.library:upsert({ source = source, id = id, title = title, kind = kind or "manga",
        cover_url = "https://example.org/" .. id .. ".jpg" }).key
    ctx.library:add(key)
    ctx.library:set_chapters(key, chapters(n or 10, kind))
    return key
end

local function download(ctx, root, key, chapter_id)
    local path = root .. "/Tascabile/" .. key:gsub("[^%w]", "_") .. "/" .. chapter_id .. ".cbz"
    fs.mkdirp(path:match("^(.*)/"))
    local f = assert(io.open(path, "wb")); f:write("PK"); f:close()
    assert(ctx.library:set_download(key, chapter_id, { path = path, pages = 3 }))
    return path
end

-- Finta estensione di SimpleUI: solo il contratto (API 1).
local function fake_ext()
    local ext = { API_VERSION = 1, providers = {}, changes = 0 }
    function ext.register(p) ext.providers[p.id] = p; return true end
    function ext.changed() ext.changes = ext.changes + 1 end
    return ext
end

local function with_fake_simpleui(ext, fn)
    local saved_core, saved_ext = package.loaded["infra/sui_core"], package.loaded["features/library/sui_external_content"]
    package.loaded["infra/sui_core"] = { BarInjection = { register = function() end, unregister = function() end } }
    package.loaded["features/library/sui_external_content"] = ext
    local SUILibrary = require("tascabile/ui/simpleui_library")
    SUILibrary._reset()
    local ok, err = pcall(fn, SUILibrary)
    SUILibrary._reset()
    package.loaded["infra/sui_core"] = saved_core
    package.loaded["features/library/sui_external_content"] = saved_ext
    if not ok then error(err, 0) end
end

T.test("Library di SimpleUI: senza l'estensione non si registra niente", function()
    local SUILibrary = require("tascabile/ui/simpleui_library")
    SUILibrary._reset()
    local saved = package.loaded["infra/sui_core"]
    package.loaded["infra/sui_core"] = nil
    T.eq(SUILibrary.available(), false, "SimpleUI spento")
    T.eq(SUILibrary.register(function() end, function() end), false)
    -- SimpleUI acceso ma senza l'estensione (o con un'altra versione dell'API)
    package.loaded["infra/sui_core"] = { BarInjection = {} }
    SUILibrary._reset()
    package.loaded["features/library/sui_external_content"] = { API_VERSION = 2, register = function() end, changed = function() end }
    T.eq(SUILibrary.available(), false, "API diversa: si resta come prima")
    package.loaded["features/library/sui_external_content"] = nil
    package.loaded["infra/sui_core"] = saved
    SUILibrary._reset()
end)

T.test("Library di SimpleUI: una voce per serie, anche senza download; offline solo con file veri", function()
    local ctx, root = new_context("sui-lib-items")
    local op = add_series(ctx, "mangaworld", "1/one-piece", "One Piece", "manga", 300)
    local bz = add_series(ctx, "weebcentral", "01ABC", "Berserk", "manga", 5)
    local bm = add_series(ctx, "batcave", "batman", "Batman", "comic", 4)
    -- One Piece: 120 chapters on the Kindle, still one item
    for i = 1, 120 do download(ctx, root, op, "c" .. i) end
    -- Batman: a registered download whose file was deleted
    local gone = download(ctx, root, bm, "c1")
    os.remove(gone)
    ctx.library:set_progress(op, "c181", 2, 20)
    local ext = fake_ext()
    with_fake_simpleui(ext, function(SUILibrary)
        T.ok(SUILibrary.register(function() return ctx end, function() end))
        local p = ext.providers.tascabile
        T.ok(p and p.items and p.open and p.owns and p.actions and p.menu and p.search_online, "contratto completo")
        local items = p.items()
        T.eq(#items, 3, "tre serie, tre voci (One Piece una volta sola)")
        local by = {}
        for _, it in ipairs(items) do by[it.key] = it end
        T.eq(by[op].offline, true, "capitoli scaricati")
        T.eq(by[bz].offline, false, "serie senza download: c'è, ma non offline")
        T.eq(by[bm].offline, false, "file registrato ma cancellato: non è disponibile")
        T.eq(by[bm].kind, "comic")
        T.eq(by[op].kind, "manga")
        T.eq(by[op].caption, "Cap. 181 · 10%", "capitolo e percentuale del capitolo")
        T.eq(by[bz].caption, "Da leggere")
        T.ok(not tostring(by[op].caption):find("40%", 1, true), "mai la percentuale della serie")
        T.eq(by[op].recent_time ~= nil, true, "ultima lettura per l'ordinamento")
        T.eq(by[op].source, "MangaWorld", "nome della fonte (LibriMela: serie omonime distinte)")
        T.eq(by[bz].source, "WeebCentral")
        T.eq(by[op].new_count, 0, "nessun capitolo nuovo")
    end)
end)

T.test("Library di SimpleUI: file della serie riconosciuti solo per percorso registrato", function()
    local ctx, root = new_context("sui-lib-owns")
    local a = add_series(ctx, "mangaworld", "9/naruto", "Naruto", "manga", 3)
    local b = add_series(ctx, "weebcentral", "XYZ", "Naruto", "manga", 3) -- same title, other source
    local pa = download(ctx, root, a, "c1")
    local pb = download(ctx, root, b, "c1")
    -- a local CBZ with the same name, not managed by Tascabile
    local loose = root .. "/Fumetti/c1.cbz"
    fs.mkdirp(root .. "/Fumetti")
    local f = assert(io.open(loose, "wb")); f:write("PK"); f:close()
    local ext = fake_ext()
    with_fake_simpleui(ext, function(SUILibrary)
        SUILibrary.register(function() return ctx end, function() end)
        local p = ext.providers.tascabile
        T.eq(p.owns(pa), true)
        T.eq(p.owns(pb), true)
        T.eq(p.owns(loose), false, "fumetto locale indipendente: resta un documento")
        -- moved file: the old path was registered, the new one is not
        local moved = root .. "/Fumetti/spostato.cbz"
        os.rename(pb, moved)
        T.eq(p.owns(moved), false, "file spostato: torna un documento locale")
        -- same title, two sources: two items with different keys
        local keys = {}
        for _, it in ipairs(p.items()) do keys[#keys + 1] = it.key end
        T.eq(#keys, 2)
        T.ok(keys[1] ~= keys[2], "titoli uguali da fonti diverse non si uniscono")
        -- series removed from Tascabile's library: its files are local documents again
        ctx.library:remove(a)
        T.eq(p.owns(pa), false, "serie tolta: i file restano visibili come documenti")
        T.eq(#p.items(), 1)
    end)
end)

T.test("Library di SimpleUI: tocco, azioni e voci del menu aprono Tascabile con la provenienza", function()
    local ctx = new_context("sui-lib-open")
    local key = add_series(ctx, "mangaworld", "2/berserk", "Berserk", "manga", 5)
    ctx.library:set_progress(key, "c2", 1, 10)
    local ext, calls = fake_ext(), {}
    with_fake_simpleui(ext, function(SUILibrary)
        SUILibrary.register(function() return ctx end, function(k, tab, opts) calls[#calls + 1] = { k, tab, opts } end)
        local p = ext.providers.tascabile
        local fc = { path = "/books", page = 3 }
        p.open(key, { fc = fc, origin = "library" })
        T.eq(calls[1][1], key)
        T.eq(calls[1][3].origin, "library", "la scheda Library resta accesa")
        T.eq(calls[1][3].library_state.page, 3, "pagina della Library ricordata")
        T.eq(calls[1][3].library_state.path, "/books")
        local rows = p.actions(key, { fc = fc })
        T.contains(rows[1].text, "Riprendi · Cap. 2", "stessa regola di Continua")
        T.eq(rows[2].text, "Apri la scheda della serie")
        local labels = {}
        for _, e in ipairs(p.menu()) do labels[#labels + 1] = e.text end
        T.eq(table.concat(labels, "|"), "Esplora fonti|Novità|Download|Impostazioni di Tascabile")
        p.search_online("berserk")
        T.eq(calls[#calls][2], "search")
        T.eq(calls[#calls][3].query, "berserk", "ricerca nelle fonti separata, con la parola cercata")
        -- changes reach SimpleUI
        local before = ext.changes
        SUILibrary.changed()
        T.eq(ext.changes, before + 1)
    end)
end)

T.test("Continua a leggere: libri e serie insieme, per ultima lettura, senza doppioni", function()
    local ctx, root = new_context("sui-continue")
    local op = add_series(ctx, "mangaworld", "1/one-piece", "One Piece", "manga", 200)
    local bz = add_series(ctx, "mangaworld", "2/berserk", "Berserk", "manga", 50)
    local done = add_series(ctx, "mangaworld", "3/done", "Finita", "manga", 3)
    local ch = download(ctx, root, op, "c181")
    ctx._now(1000); ctx.library:set_progress(bz, "c12", 3, 10)
    ctx._now(2000); ctx.library:set_progress(op, "c181", 2, 20)
    ctx._now(2500); ctx.library:set_progress(done, "c1", 1, 1)
    ctx.library:set_status(done, "completed")
    -- reading times on one scale with KOReader's history
    ctx.library:get(bz).last_read_at = 1000
    ctx.library:get(op).last_read_at = 2000
    ctx.library:get(done).last_read_at = 2500
    local history = {
        { file = ch, time = 3000 },                         -- a chapter: its series, not a book
        { file = "/books/dune.epub", time = 2600 },
        { file = "/books/finito.epub", time = 2400 },        -- finished book
        { file = "/books/cancellato.epub", time = 2300 },    -- file gone
        { file = "/books/lontano.epub", time = 10 },
    }
    local progress = {
        ["/books/dune.epub"] = { percent = 0.42 },
        ["/books/finito.epub"] = { percent = 1, status = "complete" },
        ["/books/lontano.epub"] = { percent = 0.05 },
    }
    local Continue = require("tascabile/ui/simpleui_continue")
    local items = Continue.items(ctx, 4, {
        history = history,
        progress = function(p) return progress[p] end,
        exists = function(p) return p ~= "/books/cancellato.epub" end,
        title = function(p) return p:match("([^/]+)%.epub$") end,
    })
    local names = {}
    for _, it in ipairs(items) do names[#names + 1] = it.kind == "book" and it.title or it.entry.title end
    T.eq(table.concat(names, "|"), "One Piece|dune|Berserk|lontano",
        "ordine comune; il capitolo nella cronologia porta avanti la sua serie")
    for _, it in ipairs(items) do
        T.ok(not (it.kind == "book" and it.path == ch), "nessun capitolo come libro")
        T.ok(not (it.kind == "series" and it.key == done), "serie completata fuori")
    end
    T.eq(Continue.book_caption(items[2]), "42%", "avanzamento nel documento")
    -- a series removed from Tascabile: its chapter is a local book again
    ctx.library:remove(op)
    items = Continue.items(ctx, 4, { history = history, progress = function(p) return progress[p] end,
        exists = function() return true end, title = function(p) return p:match("([^/]+)%.%w+$") end })
    T.eq(items[1].kind, "book", "capitolo di una serie tolta: documento locale")
end)

T.test("Continua a leggere: il modulo si disegna con libri e serie e rispetta l'altezza", function()
    local ctx = new_context("sui-continue-build")
    local key = add_series(ctx, "mangaworld", "2/berserk", "Berserk", "manga", 5)
    ctx.library:set_progress(key, "c2", 1, 10)
    local Modules = require("tascabile/ui/simpleui_modules")
    local Continue = require("tascabile/ui/simpleui_continue")
    local mod = Continue.module(function() return ctx end, function() end, Modules.layout,
        function(fn) return fn(require("tascabile/ui/components"), require("tascabile/ui/theme").new("simpleui", true,
            require("ffi/blitbuffer"), false)) end,
        function(c) return c and c.col_w or 1000 end)
    T.eq(mod.id, "tascabile_continue")
    T.eq(mod.default_on, false, "non cambia il layout dell'utente")
    for _, w in ipairs({ 1216, 600, 300 }) do
        local widget = mod.build(w, { col_w = w })
        T.ok(widget, "si disegna a " .. w)
        T.ok(widget:getSize().h <= mod.getHeight({ col_w = w }) + 2, "altezza dichiarata a " .. w)
    end
end)

-- ------------------------------------------- estensione vera di SimpleUI --

local sui_dir = os.getenv("TASCABILE_SUI_DIR")
local sui_file = sui_dir and (sui_dir .. "/features/library/sui_external_content.lua")
if sui_file and fs.is_file(sui_file) then
    local function load_real()
        local settings = {}
        package.loaded["infra/sui_i18n"] = { translate = function(s) return s end }
        package.loaded["infra/sui_store"] = {
            readSetting = function(_, k) return settings[k] end,
            saveSetting = function(_, k, v) settings[k] = v end,
            isTrue = function(_, k) return settings[k] == true end,
        }
        package.loaded["infra/sui_hook_state"] = dofile(sui_dir .. "/infra/sui_hook_state.lua")
        package.loaded["features/library/sui_virtual_path"] = {
            isVirtual = function(p) return p:find("/.simpleui-browse", 1, true) ~= nil end,
            isFlat = function(p) return p:find("/.simpleui-browse/flat", 1, true) ~= nil end,
            getBaseDir = function(p) return (p:match("^(.-)/%.simpleui%-browse")) or p end,
        }
        local util = package.loaded["util"] or {}
        util.stringLower = util.stringLower or string.lower
        package.loaded["util"] = util
        _G.G_reader_settings = _G.G_reader_settings or { readSetting = function() return nil end }
        local saved = G_reader_settings.readSetting
        G_reader_settings.readSetting = function(self, k) if k == "home_dir" then return "/home" end return saved(self, k) end
        package.loaded["features/library/sui_external_content"] = nil
        local ext = dofile(sui_file)
        return ext, function() G_reader_settings.readSetting = saved end
    end

    T.test("SimpleUI (estensione vera): unione, filtri, file nascosti e libro sintetico", function()
        local ext, restore = load_real()
        local fc = { name = "filemanager", getCollate = function() return {} end }
        local files = {
            { path = "/home/dune.epub", text = "dune.epub" },
            { path = "/home/Watchmen.cbz", text = "Watchmen.cbz" },
            { path = "/home/Tascabile/op/c1.cbz", text = "c1.cbz" },
        }
        local dirs = { { path = "/home/Libri", text = "Libri/" } }
        -- without providers the listing is untouched
        local d0, f0 = ext.filterAndMerge(fc, dirs, files, "/home")
        T.eq(#d0 + #f0, 4, "senza fornitori non cambia nulla")
        T.eq(ext.register({ id = "bad" }), nil, "contratto controllato")
        T.ok(ext.register({
            id = "tascabile", label = "Tascabile",
            items = function() return {
                { key = "mw:1", title = "One Piece", kind = "manga", caption = "Cap. 181 · 10%", offline = true, recent_time = 50 },
                { key = "wc:2", title = "Berserk", kind = "manga", offline = false },
                { key = "bc:3", title = "Batman", kind = "comic", offline = true },
            } end,
            open = function() end,
            owns = function(p) return p == "/home/Tascabile/op/c1.cbz" end,
        }))
        local d, f = ext.filterAndMerge(fc, dirs, files, "/home")
        T.eq(#d, 1)
        T.eq(#f, 5, "2 file + 3 serie; il capitolo posseduto non si ripete")
        local one = f[3]
        T.eq(one.text, "One Piece")
        T.eq(one.recent_time, 50)
        T.eq(one.percent_finished, nil, "nessuna percentuale della serie")
        -- elsewhere (another folder) nothing is added
        local _, f2 = ext.filterAndMerge(fc, {}, files, "/home/Tascabile/op")
        T.eq(#f2, 3, "solo la radice della Library")
        -- type filter
        ext.setKind("book")
        d, f = ext.filterAndMerge(fc, dirs, files, "/home")
        T.eq(#d, 0, "con un filtro di tipo le cartelle restano in Tutti")
        T.eq(#f, 1, "Libri: solo dune.epub")
        ext.setKind("manga")
        _, f = ext.filterAndMerge(fc, dirs, files, "/home")
        T.eq(#f, 2, "Manga: le due serie manga")
        ext.setKind("comic")
        _, f = ext.filterAndMerge(fc, dirs, files, "/home")
        T.eq(#f, 2, "Comics: il CBZ locale e Batman")
        ext.setKind("all")
        ext.setOfflineOnly(true)
        _, f = ext.filterAndMerge(fc, dirs, files, "/home")
        T.eq(#f, 4, "offline: i file e le serie con capitoli disponibili")
        ext.setOfflineOnly(false)
        -- synthetic book info: title and caption, no cover file
        local info = ext._bookInfo(one.path, true)
        T.eq(info.title, "One Piece")
        T.eq(info.authors, "Cap. 181 · 10%")
        T.eq(info.has_cover, false)
        T.eq(ext.isExternalPath("/home/dune.epub"), false)
        -- search: words in title
        local hits = ext.searchItems({ "berserk" })
        T.eq(#hits, 1)
        T.eq(hits[1].item.key, "wc:2")
        ext.unregister("tascabile")
        T.eq(ext.hasProviders(), false)
        restore()
        package.loaded["features/library/sui_external_content"] = nil
    end)
else
    io.write("  (estensione vera di SimpleUI non provata: TASCABILE_SUI_DIR non impostata)\n")
end

-- LibriMela 4 (stesso contratto API 1, modulo `librimela/content/registry`):
-- senza SimpleUI la serie compare in LibriMela; con entrambi, in tutti e due.
local function fake_librimela()
    local reg = { API_VERSION = 1, providers = {}, changes = 0 }
    function reg.register(p) reg.providers[p.id] = p; return true end
    function reg.changed() reg.changes = reg.changes + 1 end
    return reg
end

T.test("LibriMela: senza SimpleUI il fornitore si registra in LibriMela", function()
    local ctx, root = new_context("lm-lib")
    local op = add_series(ctx, "mangaworld", "1/one-piece", "One Piece", "manga", 30)
    local path = download(ctx, root, op, "c1")
    local SUILibrary = require("tascabile/ui/simpleui_library")
    SUILibrary._reset()
    local saved_core = package.loaded["infra/sui_core"]
    package.loaded["infra/sui_core"] = nil
    local lm = fake_librimela()
    package.loaded["librimela/content/registry"] = lm
    local ok, err = pcall(function()
        T.eq(SUILibrary.available(), false, "SimpleUI spento")
        T.eq(SUILibrary.register(function() return ctx end, function() end), true)
        local p = lm.providers.tascabile
        T.ok(p and p.items and p.owns and p.open and p.describe, "contratto completo")
        T.eq(#p.items(), 1, "una voce per serie")
        T.eq(p.owns(path), true, "capitolo scaricato: di Tascabile")
        T.eq(p.owns(ctx:online_dir() .. "/addf0fed629797a7.cbz"), true, "lettura online: file temporaneo di Tascabile")
        T.eq(p.owns(ctx:online_dir() .. "x.cbz"), false, "solo dentro la cartella")
        SUILibrary.changed()
        T.eq(lm.changes, 1, "LibriMela avvisata dei cambiamenti")
        T.eq(SUILibrary.register(function() return ctx end, function() end), true, "seconda init: nessun doppione")
        -- another API version: ignored
        SUILibrary._reset()
        package.loaded["librimela/content/registry"] = { API_VERSION = 2, register = function() error("no") end, changed = function() end }
        T.eq(SUILibrary.register(function() return ctx end, function() end), false, "API diversa: niente")
    end)
    package.loaded["librimela/content/registry"] = nil
    package.loaded["infra/sui_core"] = saved_core
    SUILibrary._reset()
    if not ok then error(err, 0) end
end)

T.test("LibriMela: describe() per la tendina del lettore (serie, capitolo, fonte)", function()
    local ctx, root = new_context("lm-describe")
    local op = add_series(ctx, "mangaworld", "1/one-piece", "One Piece", "manga", 30)
    local path = download(ctx, root, op, "c3")
    local SUILibrary = require("tascabile/ui/simpleui_library")
    local d = SUILibrary.describe(ctx, path)
    T.ok(d, "file scaricato descritto")
    T.eq(d.series, "One Piece")
    T.eq(d.chapter, "Capitolo 3")
    T.eq(d.source, "MangaWorld", "nome della fonte, non l'id")
    T.eq(d.percent, nil, "mai una percentuale della serie")
    T.eq(SUILibrary.describe(ctx, root .. "/altro.cbz"), nil, "file non di Tascabile: nil")
    -- capitolo letto online: il lettore registra cosa sta leggendo
    local Bridge = require("tascabile/reader/bridge")
    local online = ctx:online_dir() .. "/addf0fed629797a7.cbz"
    T.eq(SUILibrary.describe(ctx, online), nil, "online senza lettura in corso: niente da dire")
    Bridge.state.reading = { path = online, key = op, chapter = "c7" }
    local o = SUILibrary.describe(ctx, online)
    Bridge.state.reading = nil
    T.ok(o and o.series == "One Piece" and o.chapter == "Capitolo 7", "online: serie e capitolo dal lettore")
    T.eq(SUILibrary.describe(ctx, nil), nil)
end)

T.test("LibriMela e SimpleUI insieme: stesso fornitore in tutti e due", function()
    local ctx = new_context("lm-sui")
    add_series(ctx, "weebcentral", "01ABC", "Berserk", "manga", 5)
    local ext, lm = fake_ext(), fake_librimela()
    package.loaded["librimela/content/registry"] = lm
    local ok, err = pcall(with_fake_simpleui, ext, function(SUILibrary)
        T.eq(SUILibrary.register(function() return ctx end, function() end), true)
        T.ok(ext.providers.tascabile and lm.providers.tascabile, "registrato in entrambi")
        T.ok(ext.providers.tascabile == lm.providers.tascabile, "lo stesso fornitore")
        SUILibrary.changed()
        T.eq(ext.changes, 1)
        T.eq(lm.changes, 1)
    end)
    package.loaded["librimela/content/registry"] = nil
    if not ok then error(err, 0) end
end)

-- LibriMela 4.3 (Content API 1.1): azioni dichiarate, stato, avanzamento, provenienza
local function fake_librimela11()
    local reg = fake_librimela()
    reg.MINOR = 1
    return reg
end

T.test("LibriMela 1.1: voci con stato, avanzamento, provenienza e serie scaricate fuori dalla libreria", function()
    local ctx, root = new_context("lm11-items")
    local op = add_series(ctx, "mangaworld", "1/one-piece", "One Piece", "manga", 4)
    ctx.library:upsert({ key = op, chapter_count = 4 })
    download(ctx, root, op, "c1")
    ctx.library:set_read(op, "c1", true)
    ctx.library:set_read(op, "c2", true)
    local saved_only = add_series(ctx, "weebcentral", "01B", "Berserk", "manga", 3)
    local outside = ctx.library:upsert({ source = "mangaworld", id = "2/blue-lock", title = "Blue Lock", kind = "manga" }).key
    ctx.library:set_chapters(outside, chapters(3))
    local outside_path = download(ctx, root, outside, "c1")
    ctx.library:set_status(saved_only, "completed")
    local SUILibrary = require("tascabile/ui/simpleui_library")
    SUILibrary._reset()
    local saved_core = package.loaded["infra/sui_core"]
    package.loaded["infra/sui_core"] = nil
    local lm = fake_librimela11()
    package.loaded["librimela/content/registry"] = lm
    local ok, err = pcall(function()
        T.eq(SUILibrary.register(function() return ctx end, function() end), true)
        local p = lm.providers.tascabile
        T.eq(p.actions, nil, "niente righe 1.0: LibriMela 4.3 le mostrerebbe due volte")
        T.ok(type(p.item_actions) == "function" and type(p.run) == "function", "azioni dichiarate")
        T.ok(p.capabilities and #p.capabilities > 0, "capacità")
        local by = {}
        for _, it in ipairs(p.items()) do by[it.key] = it end
        T.ok(by[op] and by[saved_only] and by[outside], "anche la serie scaricata fuori dalla libreria")
        T.eq(by[op].storage, "downloaded")
        T.eq(by[op].status, "reading")
        T.eq(by[op].progress, 0.5, "2 capitoli completati su 4")
        T.eq(by[saved_only].storage, "saved", "in libreria senza file")
        T.eq(by[saved_only].status, "finished", "stato scelto in Tascabile: Completati")
        T.eq(by[saved_only].progress, nil, "nessun capitolo letto: niente barra")
        T.eq(by[outside].storage, "downloaded")
        T.eq(p.owns(outside_path), true, "i file della serie fuori libreria sono di Tascabile")
        T.eq(ctx.library:get(outside).in_library, false, "elencarla non la aggiunge alla libreria")
    end)
    package.loaded["librimela/content/registry"] = nil
    package.loaded["infra/sui_core"] = saved_core
    SUILibrary._reset()
    if not ok then error(err, 0) end
end)

T.test("LibriMela 1.1: SimpleUI resta con le righe 1.0 e solo la libreria", function()
    local ctx, root = new_context("lm11-sui")
    add_series(ctx, "weebcentral", "01ABC", "Berserk", "manga", 5)
    local outside = ctx.library:upsert({ source = "mangaworld", id = "2/blue-lock", title = "Blue Lock" }).key
    ctx.library:set_chapters(outside, chapters(3))
    local outside_path = download(ctx, root, outside, "c1")
    local ext, lm = fake_ext(), fake_librimela11()
    package.loaded["librimela/content/registry"] = lm
    local ok, err = pcall(with_fake_simpleui, ext, function(SUILibrary)
        T.eq(SUILibrary.register(function() return ctx end, function() end), true)
        local sp, lp = ext.providers.tascabile, lm.providers.tascabile
        T.ok(sp ~= lp, "fornitori distinti per ospite")
        T.ok(type(sp.actions) == "function" and sp.item_actions == nil, "SimpleUI: righe 1.0")
        T.eq(#sp.items(), 1, "SimpleUI: solo la libreria")
        T.eq(sp.items()[1].storage, nil, "SimpleUI: niente campi 1.1")
        T.eq(sp.owns(outside_path), false)
        T.eq(#lp.items(), 2)
    end)
    package.loaded["librimela/content/registry"] = nil
    if not ok then error(err, 0) end
end)

T.test("LibriMela 1.1: azioni della serie e loro esecuzione", function()
    local ctx, root = new_context("lm11-run")
    local op = add_series(ctx, "mangaworld", "1/one-piece", "One Piece", "manga", 4)
    ctx.library:get(op).new_chapters = 2
    local outside = ctx.library:upsert({ source = "mangaworld", id = "2/blue-lock", title = "Blue Lock" }).key
    ctx.library:set_chapters(outside, chapters(3))
    download(ctx, root, outside, "c1")
    local SUILibrary = require("tascabile/ui/simpleui_library")
    local function ids(list)
        local out = {}
        for _, a in ipairs(list) do out[a.id] = a end
        return out
    end
    local a = ids(SUILibrary.item_actions(ctx, op))
    T.ok(a.info and a.x_news and a.download and a.favorite and a.x_status and a.library_remove, "azioni della serie in libreria")
    T.eq(a.collections, nil, "nessuna raccolta: niente voce Raccolte")
    T.eq(a.library_add, nil)
    T.contains(a.x_news.text, "(2)")
    -- what LibriMela really does with it: `library_remove` is destructive by default there
    local LM = require("librimela_actions")
    T.eq(LM.confirm_of(a.library_remove), nil, "togliere dalla Libreria non cancella file: LibriMela non chiede conferma")
    T.ok(LM.confirm_of(a.x_delete or { id = "x_delete", destructive = true }), "cancellare file chiede conferma")
    ctx.library:create_collection("Preferiti estivi")
    T.ok(ids(SUILibrary.item_actions(ctx, op)).collections, "con una raccolta: Raccolte…")
    local b = ids(SUILibrary.item_actions(ctx, outside))
    T.ok(b.library_add and not b.library_remove and not b.x_status, "serie fuori libreria: Aggiungi")
    -- run
    local opened = {}
    local function open(key, tab, opts) opened[#opened + 1] = { key = key, tab = tab, opts = opts } end
    local r = SUILibrary.run(ctx, open, op, "info", { origin = "home" })
    T.eq(r.ok, true)
    T.eq(opened[1].key, op)
    T.eq(opened[1].opts.host_origin, "home", "scheda di LibriMela da tenere accesa")
    SUILibrary.run(ctx, open, op, "x_news", { origin = "library" })
    T.eq(opened[2].opts.chapter_filter, "new")
    SUILibrary.run(ctx, open, op, "download", { origin = "library" })
    T.eq(type(opened[3].opts.after), "function", "apre la scheda e poi il foglio «Scarica capitoli»")
    local shown
    opened[3].opts.after({ stack = function() return { { download_menu = function() shown = true end } } end })
    T.ok(shown, "foglio di download")
    r = SUILibrary.run(ctx, open, op, "favorite", {})
    T.ok(r.ok and r.changed, "preferito")
    T.eq(ctx.library:get(op).favorite, true)
    r = SUILibrary.run(ctx, open, op, "unfavorite", {})
    T.eq(ctx.library:get(op).favorite, false)
    -- status: a Tascabile sheet, result through done()
    local Sheet = require("tascabile/ui/sheet")
    local menu = Sheet.menu
    local got_title, got_items
    Sheet.menu = function(title, items) got_title, got_items = title, items end
    local result
    local okm, errm = pcall(function()
        T.eq(SUILibrary.run(ctx, open, outside, "library_add", {}, function(res) result = res end), nil, "asincrono")
        T.eq(got_title, "Aggiungi alla Libreria come…")
        got_items[2].callback() -- Da leggere
    end)
    Sheet.menu = menu
    T.ok(okm, errm)
    T.ok(result and result.ok and result.changed, "done con il risultato")
    T.contains(result.message, "Aggiunta alla Libreria")
    T.eq(ctx.library:get(outside).in_library, true)
    r = SUILibrary.run(ctx, open, outside, "library_remove", {})
    T.ok(r.ok and r.changed)
    T.eq(ctx.library:get(outside).in_library, false)
    T.eq(ctx.library:download(outside, "c1") ~= nil, true, "i capitoli scaricati restano")
    r = SUILibrary.run(ctx, open, "manca", "info", {})
    T.eq(r.ok, false)
    r = SUILibrary.run(ctx, open, op, "sconosciuta", {})
    T.eq(r.ok, false)
end)

T.test("Didascalia: capitolo letto e poi segnato non letto non dice più «letto»", function()
    local ctx = new_context("didascalia-non-letto")
    local SUILibrary = require("tascabile/ui/simpleui_library")
    local k = add_series(ctx, "mangaworld", "3/dandadan", "Dandadan", "manga", 4)
    local lib = ctx.library
    local function caption() return SUILibrary.caption(lib:get(k)) end
    -- partly read chapters on the way, the last one read to the end
    lib:set_progress(k, "c1", 5, 20)
    lib:set_progress(k, "c2", 20, 20)
    T.contains(caption(), "letto", "capitolo finito")
    lib:set_read_upto(k, nil, false)
    T.eq(caption():find("letto", 1, true), nil, "«Segna tutto come non letto»: niente più «letto»")
    T.eq(lib:progress(k, "c2"), nil, "il capitolo finito riparte dall'inizio")
    T.eq(lib:progress(k, "c1").page, 5, "un capitolo letto a metà tiene il segno")
    T.eq(SUILibrary.untouched(lib:get(k)), false, "è stata aperta: non è «Da leggere»")
    -- a chapter read halfway keeps its percentage
    lib:set_progress(k, "c3", 5, 20)
    lib:set_read_upto(k, nil, false)
    T.contains(caption(), "25%")
    -- the single chapter marked unread (series screen) also stops saying «letto»
    lib:set_progress(k, "c4", 20, 20)
    T.contains(caption(), "letto")
    lib:set_read(k, "c4", false)
    T.eq(caption():find("letto", 1, true), nil, "capitolo singolo segnato non letto")
end)

-- Riconciliazione con LibriMela 4.10.9 (KNOWN_LIMITATIONS di LibriMela, §5, T-02…T-06).
T.test("LibriMela 1.1: describe come owns, «Da leggere», azioni con conferma, data, fonte locale", function()
    local ctx, root = new_context("lm11-t0x")
    local op = add_series(ctx, "mangaworld", "1/one-piece", "One Piece", "manga", 4)
    local op_path = download(ctx, root, op, "c1")
    download(ctx, root, op, "c2")
    local outside = ctx.library:upsert({ source = "mangaworld", id = "2/blue-lock", title = "Blue Lock" }).key
    ctx.library:set_chapters(outside, chapters(3))
    local outside_path = download(ctx, root, outside, "c1")
    local imported = ctx.library:upsert({ source = "local", id = "berserk", title = "Berserk", kind = "manga" }).key
    ctx.library:add(imported)
    local SUILibrary = require("tascabile/ui/simpleui_library")
    SUILibrary._reset()
    local saved_core = package.loaded["infra/sui_core"]
    package.loaded["infra/sui_core"] = nil
    local lm = fake_librimela11()
    package.loaded["librimela/content/registry"] = lm
    local ok, err = pcall(function()
        T.eq(SUILibrary.register(function() return ctx end, function() end), true)
        local p = lm.providers.tascabile
        -- T-02: a file it owns is also described (series downloaded outside the library)
        T.eq(p.owns(outside_path), true)
        local d = p.describe(outside_path)
        T.ok(d and d.series == "Blue Lock", "describe della serie fuori libreria")
        T.eq(d.source, "MangaWorld")
        T.eq(SUILibrary.describe(ctx, outside_path), nil, "senza device (SimpleUI): come owns, niente")
        T.eq(p.describe(op_path).series, "One Piece")
        local by = {}
        for _, it in ipairs(p.items()) do by[it.key] = it end
        -- T-03: «Da leggere» (plan) without chapters read = status unread
        T.eq(ctx.library:get(op).reading_status, "plan")
        T.eq(by[op].status, "unread", "Da leggere")
        T.eq(by[op].caption, "Da leggere", "mai toccata")
        T.eq(by[op].unread, true)
        local function item(k)
            for _, it in ipairs(p.items()) do if it.key == k then return it end end
        end
        -- T-05: last chapter date
        T.eq(by[op].updated_time, 4, "data dell'ultimo capitolo")
        -- T-06: the imported folders have a source name
        T.eq(by[imported].source, SUILibrary.LOCAL_SOURCE_NAME)
        T.eq(by[op].source, "MangaWorld")
        -- T-04: declared actions with confirmation
        local function ids(list)
            local out = {}
            for _, a in ipairs(list) do out[a.id] = a end
            return out
        end
        local a = ids(p.item_actions(op))
        T.ok(a.mark_read and a.mark_read.confirm == nil, "Segna tutto come letto, senza conferma (reversibile)")
        T.eq(a.mark_unread, nil, "nessun capitolo letto: niente «non letto»")
        T.ok(a.x_delete and a.x_delete.destructive and a.x_delete.confirm, "Elimina capitoli, distruttiva")
        T.contains(a.x_delete.text, "(2)")
        T.contains(a.x_delete.confirm.text, "2 capitoli scaricati")
        T.contains(a.x_delete.confirm.text, "progressi restano")
        T.eq(ids(p.item_actions(imported)).x_delete, nil, "cartella importata: mai Elimina")
        local r = p.run(op, "mark_read", { origin = "library" })
        T.ok(r.ok and r.changed)
        T.eq(ctx.library:get(op).completed_count, 4)
        -- never opened but marked read: not «Da leggere» any more (caption chosen by the user)
        local it = item(op)
        T.eq(it.caption, "4 di 4 letti", "segnata letta senza aprirla")
        T.eq(it.unread, false)
        T.eq(it.status, "finished")
        T.eq(item(imported).caption, "Da leggere", "un'altra serie mai toccata resta «Da leggere»")
        T.eq(item(imported).unread, true)
        a = ids(p.item_actions(op))
        T.ok(a.mark_unread and a.mark_unread.confirm == nil and not a.mark_read, "tutto letto: solo «non letto», senza conferma")
        r = p.run(op, "mark_unread", { origin = "library" })
        T.ok(r.ok and r.changed)
        T.eq(ctx.library:get(op).completed_count or 0, 0)
        T.eq(item(op).caption, "Da leggere", "di nuovo mai toccata")
        T.eq(item(op).unread, true)
        T.eq(item(op).status, "unread")
        r = p.run(op, "x_delete", { origin = "library" })
        T.ok(r.ok and r.changed, "eliminati")
        T.contains(r.message, "2 capitoli eliminati")
        T.eq(fs.is_file(op_path), false, "file cancellato")
        T.eq(ctx.library:get(op).in_library, true, "la serie resta in libreria")
        T.eq(ids(p.item_actions(op)).x_delete, nil, "niente più da eliminare")
        r = p.run(op, "x_delete", { origin = "library" })
        T.eq(r.ok, false)
    end)
    package.loaded["librimela/content/registry"] = nil
    package.loaded["infra/sui_core"] = saved_core
    SUILibrary._reset()
    if not ok then error(err, 0) end
end)

-- P0 della 0.22.0 (FIN-001): «Riprendi» da LibriMela apre il contenuto della serie
-- indicata, non una con lo stesso id di capitolo. Tre serie con gli stessi id di
-- capitolo: due della stessa fonte e una di un'altra fonte con lo stesso id di serie.
T.test("LibriMela: «Riprendi» apre il file della serie indicata anche con id di capitolo uguali", function()
    local ctx, root = new_context("lm-identity")
    local alfa = add_series(ctx, "readcomicsonline", "prova-alfa", "Alfa di prova", "comic", 6)
    local beta = add_series(ctx, "readcomicsonline", "prova-beta", "Beta di prova", "comic", 6)
    local omonima = add_series(ctx, "batcave", "prova-alfa", "Alfa di prova", "comic", 6)
    T.ok(alfa ~= omonima, "stesso id di serie su fonti diverse: chiavi diverse")
    local files = {
        [alfa] = download(ctx, root, alfa, "c3"),
        [beta] = download(ctx, root, beta, "c3"),
        [omonima] = download(ctx, root, omonima, "c3"),
    }
    T.ok(files[alfa] ~= files[beta] and files[alfa] ~= files[omonima], "un file per serie")
    -- real archives: «Riprendi» checks the file before opening it
    local zip = require("tascabile/downloads/zip")
    for key, path in pairs(files) do
        T.ok(zip.write(path, { { name = "001.jpg", data = T.JPEG }, { name = "serie.txt", data = key } }))
    end
    local t = 6000
    ctx.library.clock = function() return t end
    ctx.library:set_progress(beta, "c3", 2, 8)
    t = 6100; ctx.library:set_progress(omonima, "c3", 6, 8)
    t = 6200; ctx.library:set_progress(alfa, "c3", 3, 8)
    local SUILibrary = require("tascabile/ui/simpleui_library")
    local Bridge = require("tascabile/reader/bridge")
    -- the order the host shows: last read first (the grid of LibriMela moves)
    local order = {}
    for _, item in ipairs(SUILibrary.items(ctx, { v11 = true })) do order[#order + 1] = item.key end
    T.eq(order[1], alfa, "l'ultima letta per prima")
    T.eq(order[2], omonima)
    T.eq(order[3], beta)
    local orig_open = Bridge.open_file
    local opened
    Bridge.open_file = function(_, path, key, chapter_id)
        opened = { path = path, key = key, chapter = chapter_id }
        return true
    end
    local ok, err = pcall(function()
        for key, pct in pairs({ [alfa] = "37%", [beta] = "25%", [omonima] = "75%" }) do
            local resume
            for _, a in ipairs(SUILibrary.item_actions(ctx, key)) do
                if a.id == "resume" then resume = a end
            end
            T.ok(resume, "Riprendi per " .. key)
            T.contains(resume.text, pct, "l'avanzamento della serie stessa")
            opened = nil
            local r = SUILibrary.run(ctx, function() error("non deve aprire la scheda") end, key, "resume", { origin = "library" })
            T.eq(r.ok, true)
            T.ok(opened, "documento aperto")
            T.eq(opened.key, key, "la serie indicata")
            T.eq(opened.chapter, "c3")
            T.eq(opened.path, files[key], "il file di quella serie")
            local inside
            for _, e in ipairs(assert(zip.list(opened.path))) do
                if e.name == "serie.txt" then inside = zip.read(opened.path, e) end
            end
            T.eq(inside, key, "il contenuto aperto è di quella serie")
        end
    end)
    Bridge.open_file = orig_open
    require("tascabile/reader/bridge").state.origin = nil
    T.ok(ok, err)
end)

T.test("LibriMela 1.4: tendina sulle finestre a tutto schermo, scheda accesa, ripieghi", function()
    local LM = require("tascabile/ui/librimela")
    local saved = package.loaded[LM.MODULE]
    local enabled = {}
    local api = { API_VERSION = 1, MINOR = 4, active = function() return true end, attach = function() end,
        enableTopDrawer = function(w) enabled[#enabled + 1] = w; return true end,
        currentTab = function() return "search" end }
    package.loaded[LM.MODULE] = api
    local ok, err = pcall(function()
        local win = {}
        T.eq(LM.enable_top_drawer(win), true)
        T.ok(enabled[1] == win)
        T.eq(LM.current_tab(), "search")
        T.eq(LM.tab_for("search"), "search", "ricerca da Cerca: Cerca accesa")
        T.eq(LM.tab_for(nil), "explore")
        api.MINOR = 3
        T.eq(LM.enable_top_drawer({}), false, "LibriMela 4.1: niente")
        T.eq(LM.current_tab(), nil)
        api.MINOR = 4
        api.enableTopDrawer = function() error("rotto") end
        T.eq(LM.enable_top_drawer({}), false, "errore di LibriMela: ignorato")
        package.loaded[LM.MODULE] = nil
        T.eq(LM.enable_top_drawer({}), false, "senza LibriMela: niente")
    end)
    package.loaded[LM.MODULE] = saved
    if not ok then error(err, 0) end
end)

T.test("I-05: dentro LibriMela «Altro» di Tascabile si chiama «Impostazioni Tascabile»", function()
    local More = require("tascabile/ui/screens/more")
    T.eq(More.new({ hub = function() return true end }):top_bar().title, "Impostazioni Tascabile")
    T.eq(More.new({ hub = function() return false end }):top_bar().title, "Altro", "da solo e in SimpleUI: Altro")
end)

T.test("SimpleUI/LibriMela: le serie di una fonte tolta (MangaDot) tengono il nome della fonte", function()
    local SUILibrary = require("tascabile/ui/simpleui_library")
    T.eq(SUILibrary.source_name("mangadot"), "MangaDot", "resta nel filtro «Fonte» di LibriMela")
    T.eq(SUILibrary.source_name("mangaworld"), "MangaWorld")
    T.eq(SUILibrary.source_name("local"), "File locali")
    T.eq(SUILibrary.source_name(nil), nil)
end)
