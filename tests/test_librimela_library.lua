-- Il fornitore di Tascabile per la Home e la Libreria di LibriMela
-- (`ui/librimela_library.lua`, Content API 1 e 1.1), SIMULATO contro un registro finto
-- che rispetta il contratto. Fino alla 0.36 lo stesso fornitore andava anche nella
-- Library di SimpleUI: tolto nella 0.37.0.
-- Usa gli stub di KOReader: nella suite li installa test_ui_smoke (che gira prima), da solo
-- (TASCABILE_TEST) tests/run.lua.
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

-- Registro finto di LibriMela: solo il contratto (API 1; MINOR 0 = LibriMela fino alla 4.2).
local function fake_librimela()
    local reg = { API_VERSION = 1, providers = {}, changes = 0 }
    function reg.register(p) reg.providers[p.id] = p; return true end
    function reg.changed() reg.changes = reg.changes + 1 end
    return reg
end

-- Estensione finta della Library di SimpleUI (stesso contratto): deve restare ignorata.
local function fake_ext()
    local ext = { API_VERSION = 1, providers = {}, changes = 0 }
    function ext.register(p) ext.providers[p.id] = p; return true end
    function ext.changed() ext.changes = ext.changes + 1 end
    return ext
end

local function with_librimela(reg, fn)
    local saved = package.loaded["librimela/content/registry"]
    package.loaded["librimela/content/registry"] = reg
    local Provider = require("tascabile/ui/librimela_library")
    Provider._reset()
    local ok, err = pcall(fn, Provider)
    Provider._reset()
    package.loaded["librimela/content/registry"] = saved
    if not ok then error(err, 0) end
end

T.test("Fornitore: senza LibriMela (o con un'altra versione dell'API) non si registra niente", function()
    local Provider = require("tascabile/ui/librimela_library")
    Provider._reset()
    local saved = package.loaded["librimela/content/registry"]
    package.loaded["librimela/content/registry"] = nil
    T.eq(Provider.register(function() end, function() end), false, "LibriMela assente")
    package.loaded["librimela/content/registry"] = { API_VERSION = 2, register = function() end, changed = function() end }
    T.eq(Provider.register(function() end, function() end), false, "API diversa: si resta come prima")
    package.loaded["librimela/content/registry"] = saved
    Provider._reset()
end)

T.test("LibriMela: una voce per serie, anche senza download; offline solo con file veri", function()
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
    local ext = fake_librimela()
    with_librimela(ext, function(Provider)
        T.ok(Provider.register(function() return ctx end, function() end))
        local p = ext.providers.tascabile
        T.ok(p and p.items and p.open and p.owns and p.item_actions and p.run and p.search_online, "contratto completo")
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

T.test("LibriMela: file della serie riconosciuti solo per percorso registrato", function()
    local ctx, root = new_context("sui-lib-owns")
    local a = add_series(ctx, "mangaworld", "9/naruto", "Naruto", "manga", 3)
    local b = add_series(ctx, "weebcentral", "XYZ", "Naruto", "manga", 3) -- same title, other source
    local pa = download(ctx, root, a, "c1")
    local pb = download(ctx, root, b, "c1")
    -- a local CBZ with the same name, not managed by Tascabile
    local loose = root .. "/Fumetti/c1.cbz"
    fs.mkdirp(root .. "/Fumetti")
    local f = assert(io.open(loose, "wb")); f:write("PK"); f:close()
    local ext = fake_librimela()
    with_librimela(ext, function(Provider)
        Provider.register(function() return ctx end, function() end)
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
        -- series removed from Tascabile's library with its chapters still on the Kindle:
        -- still Tascabile's (Content API 1.1, T-02), one item each
        ctx.library:remove(a)
        T.eq(p.owns(pa), true, "serie scaricata fuori dalla libreria: resta di Tascabile")
        T.eq(#p.items(), 2)
    end)
end)

T.test("LibriMela: tocco e ricerca aprono Tascabile con la provenienza", function()
    local ctx = new_context("sui-lib-open")
    -- never opened: the tap opens the series page (S-01 reads an opened one at once)
    local key = add_series(ctx, "mangaworld", "2/berserk", "Berserk", "manga", 5)
    local ext, calls = fake_librimela(), {}
    with_librimela(ext, function(Provider)
        Provider.register(function() return ctx end, function(k, tab, opts) calls[#calls + 1] = { k, tab, opts } end)
        local p = ext.providers.tascabile
        p.open(key, { origin = "home" })
        T.eq(calls[1][1], key)
        T.eq(calls[1][3].origin, "library")
        T.eq(calls[1][3].host_origin, "home", "LibriMela: la scheda da cui si è partiti resta accesa")
        T.eq(calls[1][3].library_state, nil, "niente stato della Library di SimpleUI")
        p.search_online("berserk")
        T.eq(calls[#calls][2], "search")
        T.eq(calls[#calls][3].query, "berserk", "ricerca nelle fonti separata, con la parola cercata")
        -- changes reach LibriMela
        local before = ext.changes
        Provider.changed()
        T.eq(ext.changes, before + 1)
    end)
end)

T.test("S-01: il tocco su una serie già aperta riprende subito il capitolo; una mai aperta apre la scheda", function()
    local ctx = new_context("lm-s01")
    local started = add_series(ctx, "batcave", "s01-a", "Alfa", "comic", 6)
    local fresh = add_series(ctx, "batcave", "s01-b", "Beta", "comic", 6)
    local caught = add_series(ctx, "batcave", "s01-c", "Gamma", "comic", 2)
    ctx.library:set_progress(started, "c2", 3, 24)
    ctx.library:set_progress(caught, "c2", 24, 24)
    ctx.library:set_read_upto(caught, nil, true)
    local ext, opened, reads = fake_librimela(), {}, {}
    with_librimela(ext, function(Provider)
        local orig_read = Provider.read
        Provider.read = function(_, k, chapter, origin) reads[#reads + 1] = { k, chapter, origin } return true end
        local ok, err = pcall(function()
            Provider.register(function() return ctx end, function(k, tab, opts) opened[#opened + 1] = { k, tab, opts } end)
            local p = ext.providers.tascabile
            p.open(started, { origin = "home" })
            T.eq(#opened, 0, "niente scheda: il capitolo si apre subito")
            T.eq(#reads, 1)
            T.eq(reads[1][1], started)
            T.eq(reads[1][2], "c2", "il capitolo di «Riprendi»")
            T.eq(reads[1][3].origin, "library")
            T.eq(reads[1][3].host_origin, "home")
            T.eq(reads[1][3].direct, true, "chiuso il capitolo si torna a LibriMela, come per un libro")
            p.open(fresh, { origin = "library" })
            T.eq(#reads, 1, "serie mai aperta: niente lettura")
            T.eq(opened[1][1], fresh, "si apre la scheda")
            T.eq(opened[1][3].direct, nil)
            p.open(caught, { origin = "home" })
            T.eq(#reads, 1, "niente da riprendere (in pari): la scheda")
            T.eq(opened[2][1], caught)
            -- the long-press «Riprendi» opens it the same way
            local actions = p.item_actions(started)
            T.eq(actions[1].id, "resume")
            T.eq(actions[2].id, "info", "la scheda resta col tocco lungo")
            p.run(started, "resume", { origin = "library" }, function() end)
            T.eq(#reads, 2)
            T.eq(reads[2][3].direct, true)
            -- a reading that does not start (no file and no source): the series page
            Provider.read = function() return nil, "Il file di questo capitolo non è più sul dispositivo." end
            p.open(started, { origin = "home" })
            T.eq(opened[3][1], started, "lettura non partita: la scheda, con il motivo")
        end)
        Provider.read = orig_read
        assert(ok, err)
    end)
end)

T.test("Pulizia gruppo 2 (0.37.5): solo il contratto 1.1, senza le righe actions e menu della 1.0", function()
    -- LibriMela reads item_actions/run since 4.3 (Content API 1.1) and no longer reads
    -- actions/menu: a host that does not say its MINOR gets the 1.1 provider too
    local ctx = new_context("lm-no10")
    add_series(ctx, "mangaworld", "2/berserk", "Berserk", "manga", 5)
    for _, host in ipairs({ fake_librimela(), (function() local r = fake_librimela() r.MINOR = 7 return r end)() }) do
        with_librimela(host, function(Provider)
            Provider.register(function() return ctx end, function() end)
            local p = host.providers.tascabile
            T.eq(p.actions, nil, "niente actions (1.0)")
            T.eq(p.menu, nil, "niente menu (1.0)")
            T.ok(p.item_actions and p.run and p.capabilities, "azioni dichiarate (1.1)")
        end)
    end
end)

T.test("LibriMela: il fornitore si registra in LibriMela", function()
    local ctx, root = new_context("lm-lib")
    local op = add_series(ctx, "mangaworld", "1/one-piece", "One Piece", "manga", 30)
    local path = download(ctx, root, op, "c1")
    local Provider = require("tascabile/ui/librimela_library")
    Provider._reset()
    local lm = fake_librimela()
    package.loaded["librimela/content/registry"] = lm
    local ok, err = pcall(function()
        T.eq(Provider.register(function() return ctx end, function() end), true)
        local p = lm.providers.tascabile
        T.ok(p and p.items and p.owns and p.open and p.describe, "contratto completo")
        T.eq(#p.items(), 1, "una voce per serie")
        T.eq(p.owns(path), true, "capitolo scaricato: di Tascabile")
        T.eq(p.owns(ctx:online_dir() .. "/addf0fed629797a7.cbz"), true, "lettura online: file temporaneo di Tascabile")
        T.eq(p.owns(ctx:online_dir() .. "x.cbz"), false, "solo dentro la cartella")
        Provider.changed()
        T.eq(lm.changes, 1, "LibriMela avvisata dei cambiamenti")
        T.eq(Provider.register(function() return ctx end, function() end), true, "seconda init: nessun doppione")
        -- another API version: ignored
        Provider._reset()
        package.loaded["librimela/content/registry"] = { API_VERSION = 2, register = function() error("no") end, changed = function() end }
        T.eq(Provider.register(function() return ctx end, function() end), false, "API diversa: niente")
    end)
    package.loaded["librimela/content/registry"] = nil
    Provider._reset()
    if not ok then error(err, 0) end
end)

T.test("0.49.1: KOReader riparte dentro un capitolo online: il fornitore si registra già dal lettore", function()
    local ctx = new_context("lm-reader-first")
    local op = add_series(ctx, "mangaworld", "1/one-piece", "One Piece", "manga", 30)
    local path = ctx:online_dir() .. "/" .. require("tascabile/storage/online_names").file_name(op, "c2")
    ctx:online_names():remember(path, op, "c2", 5000, "Capitolo 2")
    local reg = fake_librimela()
    with_librimela(reg, function()
        local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
        Plugin._shared.ctx = ctx
        local function ui(file)
            return { menu = { registerToMainMenu = function() end }, handleEvent = function() end,
                document = file and { file = file, getPageCount = function() return 24 end } or nil }
        end
        local reader = Plugin:new({ ui = ui(path) })
        local p = reg.providers.tascabile
        T.ok(p, "registrato senza passare dal FileManager")
        T.eq(p.owns(path), true)
        local d = p.describe(path)
        T.eq(d and d.series, "One Piece")
        T.eq(d and d.chapter, "Capitolo 2")
        T.eq(Plugin._shared.host, nil, "il lettore non viene trattenuto")
        -- then the file manager: the same registration, and LibriMela opens from its window
        local opened = {}
        reader.open = function() opened[#opened + 1] = "lettore" end
        local fm = Plugin:new({ ui = ui() })
        fm.open = function(_, key, tab) opened[#opened + 1] = key or tab end
        T.eq(reg.providers.tascabile, p, "una registrazione sola")
        p.open(op, { origin = "home" })
        T.eq(table.concat(opened, ","), op)
    end)
    require("tascabile/reader/bridge").state.reopen = false
end)

T.test("Senza SimpleUI (0.37.0): il fornitore va solo in LibriMela, l'estensione di SimpleUI è ignorata", function()
    local ctx = new_context("lm-no-sui")
    add_series(ctx, "weebcentral", "01ABC", "Berserk", "manga", 5)
    local ext, lm = fake_ext(), fake_librimela()
    lm.MINOR = 1
    local saved_core = package.loaded["infra/sui_core"]
    local saved_ext = package.loaded["features/library/sui_external_content"]
    package.loaded["infra/sui_core"] = { BarInjection = {} }
    package.loaded["features/library/sui_external_content"] = ext
    local Provider = require("tascabile/ui/librimela_library")
    Provider._reset()
    local ok, err = pcall(function()
        -- SimpleUI alone: nothing registers anywhere
        T.eq(Provider.register(function() return ctx end, function() end), false, "senza LibriMela niente")
        T.eq(ext.providers.tascabile, nil)
        package.loaded["librimela/content/registry"] = lm
        T.eq(Provider.register(function() return ctx end, function() end), true)
        T.ok(lm.providers.tascabile, "registrato in LibriMela")
        T.eq(ext.providers.tascabile, nil, "mai nella Library di SimpleUI")
        Provider.changed()
        T.eq(lm.changes, 1)
        T.eq(ext.changes, 0, "SimpleUI non viene avvisata")
        T.eq(Provider.keep_library, nil, "niente keepLibrary: serviva solo a SimpleUI")
    end)
    package.loaded["librimela/content/registry"] = nil
    package.loaded["infra/sui_core"] = saved_core
    package.loaded["features/library/sui_external_content"] = saved_ext
    Provider._reset()
    if not ok then error(err, 0) end
end)

T.test("LibriMela: describe() per la tendina del lettore (serie, capitolo, fonte)", function()
    local ctx, root = new_context("lm-describe")
    local op = add_series(ctx, "mangaworld", "1/one-piece", "One Piece", "manga", 30)
    local path = download(ctx, root, op, "c3")
    local Provider = require("tascabile/ui/librimela_library")
    local d = Provider.describe(ctx, path)
    T.ok(d, "file scaricato descritto")
    T.eq(d.series, "One Piece")
    T.eq(d.chapter, "Capitolo 3")
    T.eq(d.source, "MangaWorld", "nome della fonte, non l'id")
    T.eq(d.percent, nil, "mai una percentuale della serie")
    T.eq(Provider.describe(ctx, root .. "/altro.cbz"), nil, "file non di Tascabile: nil")
    -- capitolo letto online: il lettore registra cosa sta leggendo
    local Bridge = require("tascabile/reader/bridge")
    local online = ctx:online_dir() .. "/addf0fed629797a7.cbz"
    T.eq(Provider.describe(ctx, online), nil, "online senza lettura in corso: niente da dire")
    Bridge.state.reading = { path = online, key = op, chapter = "c7" }
    local o = Provider.describe(ctx, online)
    Bridge.state.reading = nil
    T.ok(o and o.series == "One Piece" and o.chapter == "Capitolo 7", "online: serie e capitolo dal lettore")
    T.eq(Provider.describe(ctx, nil), nil)
end)

T.test("S-07: describe() e le azioni dicono «Numero» per i fumetti, anche con l'etichetta inglese", function()
    local ctx, root = new_context("lm-describe-s07")
    local bc = add_series(ctx, "batcave", "x/fumetto", "Fumetto", "comic", 3)
    local path = download(ctx, root, bc, "c2")
    local Provider = require("tascabile/ui/librimela_library")
    T.eq(Provider.describe(ctx, path).chapter, "Numero 2", "non «Issue #2»")
    local by = {}
    for _, it in ipairs(Provider.item_actions(ctx, bc)) do by[it.id or it.text] = it end
    T.eq(by.download and by.download.text, "Scarica numeri…")
    T.eq(by.x_delete and by.x_delete.text, "Elimina numeri scaricati (1)…")
    T.contains(by.x_delete.confirm.text, "1 numero scaricato")
    local S = require("stubs/koreader")
    S.shown = {}
    local r = Provider.run(ctx, function() end, bc, "mark_read")
    -- A-8: Tascabile's notice with «Annulla» says it, not LibriMela's short message
    T.eq(r.ok, true)
    T.eq(r.message, nil)
    S.flush(1)
    local undo = S.shown[#S.shown]
    T.eq(undo and undo.kind, "undo")
    T.eq(undo and undo.text, "Tutti i numeri segnati come letti")
    S.flush()
    -- the reader of a comic says «numero» too
    local Bridge = require("tascabile/reader/bridge")
    local _, why = Bridge.read_adjacent(ctx, bc, "c3", 1)
    T.eq(why, "Questo è l'ultimo numero disponibile.")
    _, why = Bridge.read_adjacent(ctx, bc, "c1", -1)
    T.eq(why, "Questo è il primo numero.")
    _, why = Bridge.open_file(ctx, root .. "/manca.cbz", bc, "c1")
    T.eq(why, "Il file di questo numero non è più sul dispositivo.")
    local op = add_series(ctx, "mangaworld", "1/manga", "Manga", "manga", 3)
    by = {}
    for _, it in ipairs(Provider.item_actions(ctx, op)) do by[it.id or it.text] = it end
    T.eq(by.download and by.download.text, "Scarica capitoli…")
end)

T.test("LibriMela: describe() di un capitolo letto online anche dopo che la cache l'ha tolto", function()
    -- LibriMela asks describe() for every row of its History, also for files that the
    -- online cache has already deleted: their name is hash(serie, capitolo), not registered
    -- anymore. Without this the row showed «22a498a6e414f874» and the stats «Senza titolo».
    local ctx = new_context("lm-describe-online")
    local op = add_series(ctx, "mangaworld", "1/one-piece", "One Piece", "manga", 30)
    local other = add_series(ctx, "mangaworld", "2/berserk", "Berserk", "manga", 5)
    assert(ctx.library:set_progress(op, "c7", 2, 10))
    assert(ctx.library:set_progress(other, "c1", 1, 10))
    local Provider = require("tascabile/ui/librimela_library")
    local hash = require("tascabile/util/hash")
    local name = hash.key(op .. "\0" .. "c7")
    for _, file in ipairs({ name .. ".cbz", name .. " (2).cbz" }) do
        local path = ctx:online_dir() .. "/" .. file
        T.eq(Provider.owns(ctx, path), true)
        local d = Provider.describe(ctx, path)
        T.ok(d, "descritto: " .. file)
        T.eq(d.series, "One Piece")
        T.eq(d.chapter, "Capitolo 7")
        T.eq(d.source, "MangaWorld")
    end
    local b = Provider.describe(ctx, ctx:online_dir() .. "/" .. hash.key(other .. "\0" .. "c1") .. ".cbz")
    T.eq(b and b.series, "Berserk", "anche l'altra serie")
    -- a new reading after the first lookup is found too (the memo follows the history)
    assert(ctx.library:set_progress(op, "c9", 1, 10))
    local c = Provider.describe(ctx, ctx:online_dir() .. "/" .. hash.key(op .. "\0" .. "c9") .. ".cbz")
    T.eq(c and c.chapter, "Capitolo 9")
    T.eq(Provider.describe(ctx, ctx:online_dir() .. "/0123456789abcdef.cbz"), nil, "hash sconosciuto: nil")
end)

T.test("describe(): voci rovinate della cronologia saltate una a una; nomi della 0.8.0 ritrovati", function()
    local ctx = new_context("lm-describe-broken")
    local op = add_series(ctx, "mangaworld", "1/one-piece", "One Piece", "manga", 30)
    assert(ctx.library:set_progress(op, "c7", 2, 10))
    assert(ctx.library:set_progress(op, "c3", 2, 10))
    local h = ctx.library.data.history
    table.insert(h, 1, { key = {}, chapter = "c1", at = 1 })
    table.insert(h, 2, 42)
    table.insert(h, 3, { key = op, chapter = false, at = 2 })
    local Provider = require("tascabile/ui/librimela_library")
    local OnlineNames = require("tascabile/storage/online_names")
    local d = Provider.describe(ctx, ctx:online_dir() .. "/" .. OnlineNames.file_name(op, "c7"))
    T.eq(d and d.chapter, "Capitolo 7", "le voci buone restano trovate")
    -- up to 0.8.0 the online file was hash(key .. "/" .. chapter)
    local old = require("tascabile/util/hash").key(op .. "/" .. "c3") .. ".cbz"
    local o = Provider.describe(ctx, ctx:online_dir() .. "/" .. old)
    T.eq(o and o.chapter, "Capitolo 3", "file della 0.8.0")
end)

T.test("Cronologia di Tascabile: al massimo 200 voci", function()
    local ctx = new_context("lm-history-max")
    local op = add_series(ctx, "mangaworld", "1/one-piece", "One Piece", "manga", 30)
    for i = 1, 201 do assert(ctx.library:set_progress(op, "c" .. (i % 30 + 1), i % 9 + 1, 10)) end
    T.eq(#ctx.library.data.history, 200)
end)

T.test("describe(): con la mappa non carica l'archivio dei capitoli e dà la copertina della serie", function()
    local ctx = new_context("lm-describe-fast")
    local op = add_series(ctx, "mangaworld", "1/one-piece", "One Piece", "manga", 30)
    local entry = ctx.library:get(op)
    entry.cover_url = "https://cdn.mangaworld.me/cover-op.jpg"
    local fs = require("tascabile/util/fs")
    fs.mkdirp(ctx.covers.dir)
    local cover = ctx.covers.dir .. "/" .. require("tascabile/util/hash").key(entry.cover_url) .. ".jpg"
    local f = assert(io.open(cover, "wb")); f:write(T.JPEG); f:close()
    local OnlineNames = require("tascabile/storage/online_names")
    local name = OnlineNames.file_name(op, "c4")
    assert(ctx:online_names():remember(name, op, "c4", 100, "Capitolo 4"))
    local Provider = require("tascabile/ui/librimela_library")
    local saved = ctx.library.chapter_data
    ctx.library.chapter_data = function() error("archivio dei capitoli caricato") end
    local ok, d = pcall(Provider.describe, ctx, ctx:online_dir() .. "/" .. name)
    ctx.library.chapter_data = saved
    T.ok(ok, d)
    T.eq(d.series, "One Piece")
    T.eq(d.chapter, "Capitolo 4")
    T.eq(d.cover_file, cover, "copertina della serie anche per un capitolo già tolto")
end)

T.test("0.43.3: le copertine che mancano si chiedono quando LibriMela legge Libreria e Home", function()
    -- before, only Tascabile's own screens asked for a cover: a series never shown there
    -- (9 Atsumaru series out of 14 on the Kindle copy) stayed without one in LibriMela
    local ctx = new_context("lm-cover-ask")
    local at = add_series(ctx, "atsu", "Y9A0x", "Alfa", "manga", 3)
    local wc = add_series(ctx, "weebcentral", "W1", "Beta", "manga", 3)
    local gone = add_series(ctx, "mangadot", "M1", "Gamma", "manga", 3)
    local none = add_series(ctx, "mangaworld", "1/x", "Delta", "manga", 3)
    ctx.library:get(none).cover_url = nil
    ctx.library:get(at).cover_url = "https://cdn.atsu.moe/static/posters/Y9.jpg"
    ctx.library:get(wc).cover_url = "https://temp.compsci88.com/cover/w1.jpg"
    ctx.library:get(gone).cover_url = "https://mangadot.example/c.jpg"
    local asked, have, ready = {}, {}, {}
    ctx.covers = {
        path = function(_, url) return have[url] end,
        request = function(_, url, referer, on_ready)
            if have[url] then return have[url] end -- like Covers:request: cached, no download
            asked[#asked + 1] = { url = url, referer = referer }
            ready[url] = on_ready
            return have[url]
        end,
    }
    local Provider = require("tascabile/ui/librimela_library")
    local changed = 0
    local orig = Provider.cover_arrived
    Provider.cover_arrived = function() changed = changed + 1 end
    local ok, err = pcall(function()
        local items = Provider.items(ctx, { v11 = true })
        T.eq(#items, 4)
        local urls = {}
        for _, a in ipairs(asked) do urls[a.url] = a.referer or "" end
        T.ok(urls["https://cdn.atsu.moe/static/posters/Y9.jpg"], "Atsumaru chiesta")
        T.eq(urls["https://cdn.atsu.moe/static/posters/Y9.jpg"], "https://atsu.moe/", "col Referer della fonte")
        T.ok(urls["https://temp.compsci88.com/cover/w1.jpg"], "anche le altre fonti")
        T.eq(urls["https://mangadot.example/c.jpg"], nil, "mai una fonte tolta (MangaDot)")
        T.eq(#asked, 2, "senza indirizzo niente")
        -- the cover arrives: LibriMela is told, and the next read finds it without asking
        have["https://cdn.atsu.moe/static/posters/Y9.jpg"] = "/c/y9.webp"
        ready["https://cdn.atsu.moe/static/posters/Y9.jpg"]("/c/y9.webp")
        T.eq(changed, 1, "LibriMela ridisegna")
        asked = {}
        local again = Provider.items(ctx, { v11 = true })
        local cover
        for _, it in ipairs(again) do if it.key == at then cover = it.cover_file end end
        T.eq(cover, "/c/y9.webp")
        for _, a in ipairs(asked) do T.ok(a.url ~= "https://cdn.atsu.moe/static/posters/Y9.jpg", "già in cache: non si chiede") end
    end)
    Provider.cover_arrived = orig
    assert(ok, err)
end)

T.test("S-12 (0.43.3): la percentuale del capitolo resta visibile anche con capitoli nuovi", function()
    -- the review: «1 nuovo · Cap. 182 · 5%» lost its percent in the card (LibriMela drops the
    -- last parts that do not fit). The news goes last; a host that shows `new_count`
    -- itself (`new_badge`) gets the caption without it.
    local ctx = new_context("lm-caption-new")
    local op = add_series(ctx, "mangaworld", "1/one-piece", "One Piece", "manga", 10)
    assert(ctx.library:set_progress(op, "c3", 2, 10))
    local Provider = require("tascabile/ui/librimela_library")
    local entry = ctx.library:get(op)
    entry.new_chapters = 0
    local base = Provider.caption(entry)
    T.ok(base:find("%d+%%$"), "la didascalia finisce con la percentuale del capitolo: " .. base)
    entry.new_chapters = 1
    T.eq(Provider.caption(entry), base .. " · 1 nuovo", "la novità in fondo")
    entry.new_chapters = 3
    T.eq(Provider.caption(entry), base .. " · 3 nuovi")
    T.eq(Provider.caption(entry, { new_badge = true }), base, "LibriMela le mostra da sé: niente novità")
    local function caption_of(opts)
        for _, it in ipairs(Provider.items(ctx, opts)) do if it.key == op then return it.caption end end
    end
    T.eq(caption_of({ v11 = true }), base .. " · 3 nuovi")
    T.eq(caption_of({ v11 = true, new_badge = true }), base)
    T.eq(caption_of(nil), base .. " · 3 nuovi", "senza opzioni: in fondo")
    -- LibriMela 4.11.0 (UI MINOR 9) reads the chapter percent from the LAST part of the
    -- caption (`cardStats`): there the news stays first, as before 0.43.3
    T.eq(Provider.caption(entry, { news_first = true }), "3 nuovi · " .. base)
    T.eq(Provider.caption(entry, { news_first = true, new_badge = true }), base)
    local LM = require("tascabile/ui/librimela")
    local v19 = LM.v19
    LM.v19 = function() return {} end
    local first, badge = caption_of({ v11 = true }), caption_of({ v11 = true, new_badge = true })
    LM.v19 = v19
    T.eq(first, "3 nuovi · " .. base, "LibriMela 4.11.0: novità in testa")
    T.eq(badge, base, "con new_badge mai")
    -- through the provider LibriMela registered: its options reach items() (0.43.4: the
    -- registered `items` dropped them, and LibriMela 4.11.1 showed «2 nuovi» three times)
    local ext = fake_librimela()
    with_librimela(ext, function(P)
        P.register(function() return ctx end, function() end)
        local reg = ext.providers.tascabile
        local function reg_caption(o)
            for _, it in ipairs(reg.items(o)) do if it.key == op then return it.caption end end
        end
        T.eq(reg_caption({ new_badge = true }), base, "new_badge da LibriMela: niente novità")
        T.eq(reg_caption(), base .. " · 3 nuovi", "senza opzioni: come prima")
        local any
        for _, it in ipairs(reg.items({ new_badge = true })) do if it.key == op then any = it end end
        T.ok(any and any.status, "sempre i campi della Content API 1.1")
    end)
    -- never opened, with news: the count stays first-readable
    local un = add_series(ctx, "mangaworld", "2/x", "Mai aperta", "manga", 4)
    ctx.library:get(un).new_chapters = 2
    T.eq(Provider.caption(ctx.library:get(un)), "Da leggere · 2 nuovi")
end)

T.test("Mappa della cache online: 500 voci di serie, voci non valide scartate una a una", function()
    local ctx = new_context("lm-names-valid")
    local OnlineNames = require("tascabile/storage/online_names")
    local path = ctx.data_dir .. "/online_names.lua"
    local names = OnlineNames.open(path)
    T.eq(names.max, 500, "limite predefinito")
    for i = 1, 501 do names:learn(string.format("%016x.cbz", i), "mangaworld:1/a", "c" .. i, i) end
    T.eq(names:count(), 500, "la più vecchia tolta anche senza max esplicito")
    -- a chapter that is not a string or a number is refused, never stored as «table: 0x…»
    T.eq((names:remember(string.format("%016x.cbz", 9999), "mangaworld:1/a", {}, 1)), nil)
    T.eq(names:find(string.format("%016x.cbz", 9999)), nil)
    -- a file with good and bad entries: only the bad ones go
    local fs = require("tascabile/util/fs")
    fs.mkdirp(ctx.data_dir)
    local f = assert(io.open(path, "wb"))
    f:write('return {_schema=1,names={["00000000000000aa"]={"mangaworld:1/a","c1",5,"Capitolo 1"},'
        .. '["00000000000000bb"]="rotta",["00000000000000cc"]={"mangaworld:1/a",{},5},'
        .. '["00000000000000dd"]={{},"c2",5},["non-hex"]={"mangaworld:1/a","c3",5},'
        .. '["00000000000000ee"]={"mangaworld:1/a","c4",5,{}}}}')
    f:close()
    local again = OnlineNames.open(path)
    T.eq(again:count(), 2, "restano la voce buona e quella con un nome non valido, senza il nome")
    local k, c, l = again:find("00000000000000aa.cbz")
    T.eq(k, "mangaworld:1/a"); T.eq(c, "c1"); T.eq(l, "Capitolo 1")
    local _, c4, l4 = again:find("00000000000000ee.cbz")
    T.eq(c4, "c4"); T.eq(l4, nil)
end)

T.test("describe(): i nomi imparati si salvano col timer, che si riprogramma, e tengono la loro data", function()
    local S = require("stubs/koreader")
    S.flush()
    local ctx, root = new_context("lm-names-timer")
    local op = add_series(ctx, "mangaworld", "1/one-piece", "One Piece", "manga", 30)
    assert(ctx.library:save())
    local OnlineNames = require("tascabile/storage/online_names")
    local mapped = OnlineNames.file_name(op, "c4")
    assert(ctx:online_names():remember(mapped, op, "c4", 100)) -- a 0.37.3 entry: no name
    assert(ctx.library:set_progress(op, "c6", 1, 10))
    local read_at = ctx.library.data.history[1].at
    assert(ctx.library:save())
    local Provider = require("tascabile/ui/librimela_library")
    local file = ctx.data_dir .. "/online_names.lua"
    T.eq((Provider.describe(ctx, ctx:online_dir() .. "/" .. mapped)).chapter, "Capitolo 4")
    T.eq(#S.scheduled, 1, "un salvataggio rimandato")
    T.eq((OnlineNames.open(file):find(mapped)), op)
    T.eq(select(3, OnlineNames.open(file):find(mapped)), nil, "non ancora scritto")
    S.flush()
    T.eq(select(3, OnlineNames.open(file):find(mapped)), "Capitolo 4", "il timer scrive il file")
    -- another name learnt later: a new timer (the first one has run)
    local hist = OnlineNames.file_name(op, "c6")
    -- "now" moves on: the reading keeps its own date, not today's
    ctx:online_names().clock = function() return read_at + 4000 end
    T.eq((Provider.describe(ctx, ctx:online_dir() .. "/" .. hist)).chapter, "Capitolo 6")
    T.eq(#S.scheduled, 1, "il timer si riprogramma")
    S.flush()
    local again = OnlineNames.open(file)
    T.eq(select(3, again:find(hist)), "Capitolo 6")
    -- the dates stay those of the download and of the reading (the eviction order)
    T.eq(again.names[OnlineNames.id_of(mapped)][3], 100, "la voce della 0.37.3 tiene la sua data")
    T.eq(again.names[OnlineNames.id_of(hist)][3], read_at, "la lettura dalla cronologia tiene la sua data")
    local _ = root
end)

T.test("describe(): un file ancora nella cache online prende il nome dalla mappa e lo impara", function()
    local ctx, root = new_context("lm-names-cached")
    local op = add_series(ctx, "mangaworld", "1/one-piece", "One Piece", "manga", 30)
    local OnlineNames = require("tascabile/storage/online_names")
    local fs = require("tascabile/util/fs")
    -- a file still in the cache, registered in the library (downloaded before 0.37.3: no map entry)
    local name = OnlineNames.file_name(op, "c8")
    local path = ctx:online_dir() .. "/" .. name
    fs.mkdirp(ctx:online_dir())
    assert(fs.write_atomic(path, "cbz"))
    ctx.library.data.paths[path] = { key = op, chapter = "c8" }
    assert(ctx.library:save())
    local Provider = require("tascabile/ui/librimela_library")
    local later = (fs.mtime(path) or 0) + 1000000
    ctx:online_names().clock = function() return later end -- "now" far from the file's date
    T.eq((Provider.describe(ctx, path)).chapter, "Capitolo 8")
    T.eq(select(3, ctx:online_names():find(name)), "Capitolo 8", "la mappa impara il nome")
    T.eq(ctx:online_names().names[OnlineNames.id_of(name)][3], fs.mtime(path), "con la data del file")
    assert(ctx:save())
    local Context = require("tascabile/core/context")
    local ctx2 = Context.new({ data_dir = root .. "/tascabile", download_dir = root .. "/Tascabile",
        transport = T.fake_transport({}), clock = function() return 6000 end, sleep = function() end })
    ctx2.library.chapter_data = function() error("archivio dei capitoli caricato") end
    local ok, d = pcall(Provider.describe, ctx2, path)
    T.ok(ok, d)
    T.eq(d.chapter, "Capitolo 8", "dal riavvio: dalla mappa, senza archivio")
    -- a map entry for another chapter under the same name is not trusted over the library
    ctx2.library.data.paths[path] = { key = op, chapter = "c9" }
    ctx2.library.chapter_data = nil
    T.eq((Provider.describe(ctx2, path)).chapter, "Capitolo 9")
end)

T.test("Mappa piena di voci più nuove: una voce vecchia non entra e non fa riscrivere il file", function()
    local S = require("stubs/koreader")
    S.flush()
    local ctx = new_context("lm-names-full")
    local OnlineNames = require("tascabile/storage/online_names")
    local names = OnlineNames.open(ctx.data_dir .. "/online_names.lua", { max = 3 })
    for i = 1, 3 do assert(names:remember(string.format("%016x.cbz", i), "mangaworld:1/a", "c" .. i, 1000 + i)) end
    names.dirty = nil
    T.eq(names:learn(string.format("%016x.cbz", 9), "mangaworld:1/a", "c9", 5, "Capitolo 9"), false)
    T.eq(names.dirty, nil, "niente da salvare")
    T.eq(#S.scheduled, 0, "nessun salvataggio rimandato")
    T.eq(names:count(), 3)
    T.eq(names:find(string.format("%016x.cbz", 1)), "mangaworld:1/a", "le voci più nuove restano")
    -- remember of a download older than all: not an error for the queue
    T.ok(names:remember(string.format("%016x.cbz", 8), "mangaworld:1/a", "c8", 4))
    T.eq(names:find(string.format("%016x.cbz", 8)), nil)
    -- a newer one still goes in and the oldest goes out
    T.eq(names:learn(string.format("%016x.cbz", 7), "mangaworld:1/a", "c7", 2000, "Capitolo 7"), true)
    T.eq(names:find(string.format("%016x.cbz", 1)), nil)
    S.flush()
end)

T.test("describe(): le voci vecchie senza nome caricano l'archivio una volta, poi la mappa lo ricorda", function()
    local ctx, root = new_context("lm-names-learn")
    local op = add_series(ctx, "mangaworld", "1/one-piece", "One Piece", "manga", 30)
    assert(ctx.library:save())
    local OnlineNames = require("tascabile/storage/online_names")
    -- a 0.37.3 entry (no name) and a reading known only from the history (before 0.37.3)
    local mapped = OnlineNames.file_name(op, "c4")
    assert(ctx:online_names():remember(mapped, op, "c4", 100))
    assert(ctx.library:set_progress(op, "c6", 1, 10))
    assert(ctx.library:save())
    local Provider = require("tascabile/ui/librimela_library")
    local d1 = Provider.describe(ctx, ctx:online_dir() .. "/" .. mapped)
    local d2 = Provider.describe(ctx, ctx:online_dir() .. "/" .. OnlineNames.file_name(op, "c6"))
    T.eq(d1 and d1.chapter, "Capitolo 4")
    T.eq(d2 and d2.chapter, "Capitolo 6")
    assert(ctx:save())
    -- a new start: the names come from the map, no chapter archive is opened
    local Context = require("tascabile/core/context")
    local ctx2 = Context.new({ data_dir = root .. "/tascabile", download_dir = root .. "/Tascabile",
        transport = T.fake_transport({}), clock = function() return 6000 end, sleep = function() end })
    ctx2.library.chapter_data = function() error("archivio dei capitoli caricato") end
    local ok1, e1 = pcall(Provider.describe, ctx2, ctx2:online_dir() .. "/" .. mapped)
    local ok2, e2 = pcall(Provider.describe, ctx2, ctx2:online_dir() .. "/" .. OnlineNames.file_name(op, "c6"))
    T.ok(ok1, e1); T.ok(ok2, e2)
    T.eq(e1.chapter, "Capitolo 4")
    T.eq(e2.chapter, "Capitolo 6")
end)

T.test("Mappa dei file della cache online: limitata, salvata in modo atomico, letta da describe()", function()
    local ctx = new_context("lm-online-names")
    local op = add_series(ctx, "mangaworld", "1/one-piece", "One Piece", "manga", 30)
    local OnlineNames = require("tascabile/storage/online_names")
    local path = ctx.data_dir .. "/online_names.lua"
    local names = OnlineNames.open(path, { max = 3 })
    for i = 1, 5 do
        assert(names:remember(string.format("%016x.cbz", i), op, "c" .. i, 100 + i))
    end
    T.eq(require("tascabile/util/fs").is_file(path .. ".tmp"), false, "nessun file temporaneo lasciato")
    local reread = OnlineNames.open(path, { max = 3 })
    T.eq(reread:count(), 3, "solo le 3 più recenti")
    T.eq(reread:find(string.format("%016x.cbz", 1)), nil, "la più vecchia tolta")
    local key, chapter = reread:find(string.format("%016x (2).cbz", 5))
    T.eq(key, op, "anche con « (N)»")
    T.eq(chapter, "c5")
    -- describe() reads the map: no history, no registered path
    ctx._online_names = reread
    local Provider = require("tascabile/ui/librimela_library")
    local d = Provider.describe(ctx, ctx:online_dir() .. "/" .. string.format("%016x.cbz", 4))
    T.ok(d, "descritto dalla mappa")
    T.eq(d.series, "One Piece")
    T.eq(d.chapter, "Capitolo 4")
    -- an unreadable file is not an error: the map starts empty
    local f = assert(io.open(path, "wb")); f:write("non è lua"); f:close()
    T.eq(OnlineNames.open(path):count(), 0)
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
    local Provider = require("tascabile/ui/librimela_library")
    Provider._reset()
    local lm = fake_librimela11()
    package.loaded["librimela/content/registry"] = lm
    local ok, err = pcall(function()
        T.eq(Provider.register(function() return ctx end, function() end), true)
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
    Provider._reset()
    if not ok then error(err, 0) end
end)

T.test("LibriMela 1.1: azioni della serie e loro esecuzione", function()
    local ctx, root = new_context("lm11-run")
    local op = add_series(ctx, "mangaworld", "1/one-piece", "One Piece", "manga", 4)
    ctx.library:get(op).new_chapters = 2
    local outside = ctx.library:upsert({ source = "mangaworld", id = "2/blue-lock", title = "Blue Lock" }).key
    ctx.library:set_chapters(outside, chapters(3))
    download(ctx, root, outside, "c1")
    local Provider = require("tascabile/ui/librimela_library")
    local function ids(list)
        local out = {}
        for _, a in ipairs(list) do out[a.id] = a end
        return out
    end
    local a = ids(Provider.item_actions(ctx, op))
    T.ok(a.info and a.x_news and a.download and a.favorite and a.x_status and a.library_remove, "azioni della serie in libreria")
    T.eq(a.collections, nil, "nessuna raccolta: niente voce Raccolte")
    T.eq(a.library_add, nil)
    T.contains(a.x_news.text, "(2)")
    -- what LibriMela really does with it: `library_remove` is destructive by default there
    local LM = require("librimela_actions")
    T.eq(LM.confirm_of(a.library_remove), nil, "togliere dalla Libreria non cancella file: LibriMela non chiede conferma")
    T.ok(LM.confirm_of(a.x_delete or { id = "x_delete", destructive = true }), "cancellare file chiede conferma")
    ctx.library:create_collection("Preferiti estivi")
    T.ok(ids(Provider.item_actions(ctx, op)).collections, "con una raccolta: Raccolte…")
    local b = ids(Provider.item_actions(ctx, outside))
    T.ok(b.library_add and not b.library_remove and not b.x_status, "serie fuori libreria: Aggiungi")
    -- 0.39.2 (P6): a series of a source that is gone (MangaDot) has nothing to download
    local md = ctx.library:upsert({ source = "mangadot", id = "501", title = "Lanterna", kind = "manga", lang = "en" }).key
    ctx.library:add(md)
    local m = ids(Provider.item_actions(ctx, md))
    T.eq(m.download, nil, "niente «Scarica capitoli…» per una fonte tolta")
    T.ok(m.info and m.library_remove, "la scheda e «Togli dalla Libreria» restano")
    -- 0.39.3 (Q4): MangaDot with a downloaded chapter, linked to Atsumaru: one item only
    ctx.library:set_chapters(md, chapters(3))
    download(ctx, root, md, "c1")
    local at = ctx.library:upsert({ source = "atsu", id = "Q4", title = "Lanterna", kind = "manga", lang = "en" }).key
    assert(ctx.library:link(md, at))
    local count = {}
    for _, item in ipairs(Provider.items(ctx, { v11 = true })) do count[item.key] = (count[item.key] or 0) + 1 end
    T.eq(count[md], nil, "la voce MangaDot non compare accanto alla principale")
    T.eq(count[at], 1, "la principale una volta sola")
    -- run
    local opened = {}
    local function open(key, tab, opts) opened[#opened + 1] = { key = key, tab = tab, opts = opts } end
    local r = Provider.run(ctx, open, op, "info", { origin = "home" })
    T.eq(r.ok, true)
    T.eq(opened[1].key, op)
    T.eq(opened[1].opts.host_origin, "home", "scheda di LibriMela da tenere accesa")
    Provider.run(ctx, open, op, "x_news", { origin = "library" })
    T.eq(opened[2].opts.chapter_filter, "new")
    Provider.run(ctx, open, op, "download", { origin = "library" })
    T.eq(type(opened[3].opts.after), "function", "apre la scheda e poi il foglio «Scarica capitoli»")
    local shown
    opened[3].opts.after({ stack = function() return { { download_menu = function() shown = true end } } end })
    T.ok(shown, "foglio di download")
    r = Provider.run(ctx, open, op, "favorite", {})
    T.ok(r.ok and r.changed, "preferito")
    T.eq(ctx.library:get(op).favorite, true)
    r = Provider.run(ctx, open, op, "unfavorite", {})
    T.eq(ctx.library:get(op).favorite, false)
    -- status: a Tascabile sheet, result through done()
    local Sheet = require("tascabile/ui/sheet")
    local menu = Sheet.menu
    local got_title, got_items
    Sheet.menu = function(title, items) got_title, got_items = title, items end
    local result
    local okm, errm = pcall(function()
        T.eq(Provider.run(ctx, open, outside, "library_add", {}, function(res) result = res end), nil, "asincrono")
        T.eq(got_title, "Aggiungi alla Libreria come…")
        got_items[2].callback() -- Da leggere
    end)
    Sheet.menu = menu
    T.ok(okm, errm)
    T.ok(result and result.ok and result.changed, "done con il risultato")
    T.contains(result.message, "Aggiunta alla Libreria")
    T.eq(ctx.library:get(outside).in_library, true)
    r = Provider.run(ctx, open, outside, "library_remove", {})
    T.ok(r.ok and r.changed)
    T.eq(ctx.library:get(outside).in_library, false)
    T.eq(ctx.library:download(outside, "c1") ~= nil, true, "i capitoli scaricati restano")
    r = Provider.run(ctx, open, "manca", "info", {})
    T.eq(r.ok, false)
    r = Provider.run(ctx, open, op, "sconosciuta", {})
    T.eq(r.ok, false)
end)

T.test("Didascalia: capitolo letto e poi segnato non letto non dice più «letto»", function()
    local ctx = new_context("didascalia-non-letto")
    local Provider = require("tascabile/ui/librimela_library")
    local k = add_series(ctx, "mangaworld", "3/dandadan", "Dandadan", "manga", 4)
    local lib = ctx.library
    local function caption() return Provider.caption(lib:get(k)) end
    -- partly read chapters on the way, the last one read to the end
    lib:set_progress(k, "c1", 5, 20)
    lib:set_progress(k, "c2", 20, 20)
    T.contains(caption(), "letto", "capitolo finito")
    lib:set_read_upto(k, nil, false)
    T.eq(caption():find("letto", 1, true), nil, "«Segna tutto come non letto»: niente più «letto»")
    T.eq(lib:progress(k, "c2"), nil, "il capitolo finito riparte dall'inizio")
    T.eq(lib:progress(k, "c1").page, 5, "un capitolo letto a metà tiene il segno")
    T.eq(Provider.untouched(lib:get(k)), false, "è stata aperta: non è «Da leggere»")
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
    local Provider = require("tascabile/ui/librimela_library")
    Provider._reset()
    local lm = fake_librimela11()
    package.loaded["librimela/content/registry"] = lm
    local ok, err = pcall(function()
        T.eq(Provider.register(function() return ctx end, function() end), true)
        local p = lm.providers.tascabile
        -- T-02: a file it owns is also described (series downloaded outside the library)
        T.eq(p.owns(outside_path), true)
        local d = p.describe(outside_path)
        T.ok(d and d.series == "Blue Lock", "describe della serie fuori libreria")
        T.eq(d.source, "MangaWorld")
        T.eq(Provider.describe(ctx, outside_path), nil, "senza device (LibriMela 1.0): come owns, niente")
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
        T.eq(by[imported].source, Provider.LOCAL_SOURCE_NAME)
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
    Provider._reset()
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
    local Provider = require("tascabile/ui/librimela_library")
    local Bridge = require("tascabile/reader/bridge")
    -- the order the host shows: last read first (the grid of LibriMela moves)
    local order = {}
    for _, item in ipairs(Provider.items(ctx, { v11 = true })) do
        order[#order + 1] = item.key
        -- S-12 (Content API MINOR 3): the bar is the series, the caption the chapter
        T.eq(item.progress_label, "serie", "nome della barra")
    end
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
            for _, a in ipairs(Provider.item_actions(ctx, key)) do
                if a.id == "resume" then resume = a end
            end
            T.ok(resume, "Riprendi per " .. key)
            T.contains(resume.text, pct, "l'avanzamento della serie stessa")
            opened = nil
            local r = Provider.run(ctx, function() error("non deve aprire la scheda") end, key, "resume", { origin = "library" })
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
    T.eq(More.new({ hub = function() return false end }):top_bar().title, "Altro", "da solo: Altro")
end)

T.test("LibriMela: le serie di una fonte tolta (MangaDot) tengono il nome della fonte", function()
    local Provider = require("tascabile/ui/librimela_library")
    T.eq(Provider.source_name("mangadot"), "MangaDot", "resta nel filtro «Fonte» di LibriMela")
    T.eq(Provider.source_name("mangaworld"), "MangaWorld")
    T.eq(Provider.source_name("local"), "File locali")
    T.eq(Provider.source_name(nil), nil)
end)

T.test("Mappa della cache online: una data nel futuro vale «adesso»", function()
    local OnlineNames = require("tascabile/storage/online_names")
    local dir = T.tmpdir("names-future")
    local now = 1000
    local names = OnlineNames.open(dir .. "/online_names.lua", { clock = function() return now end, max = 3 })
    for i = 1, 3 do assert(names:learn(string.format("%016x.cbz", i), "mangaworld:1/a", "c" .. i, 900 + i)) end
    -- a file dated a year ahead (the Kindle clock was wrong): it counts as now, not forever on top
    assert(names:learn(string.format("%016x.cbz", 9), "mangaworld:1/a", "c9", now + 365 * 86400))
    T.eq(names.names[OnlineNames.id_of(string.format("%016x.cbz", 9))][3], now, "data limitata ad adesso")
    -- later downloads are newer than it, so it goes out in its turn
    now = 2000
    for i = 10, 12 do assert(names:learn(string.format("%016x.cbz", i), "mangaworld:1/a", "c" .. i)) end
    T.eq(names:find(string.format("%016x.cbz", 9)), nil, "esce quando arrivano voci più nuove")
    T.eq(names:count(), 3)
end)

T.test("0.44.1: sul Kindle (cartella impostazioni relativa) le copertine arrivano a LibriMela", function()
    -- Context.absolute: «./settings/tascabile» on the Kindle, KOReader running in /mnt/us/koreader
    T.eq(Context.absolute("./settings/tascabile", "/mnt/us/koreader"), "/mnt/us/koreader/settings/tascabile")
    T.eq(Context.absolute("settings/tascabile", "/mnt/us/koreader/"), "/mnt/us/koreader/settings/tascabile")
    T.eq(Context.absolute("/mnt/us/koreader/settings/tascabile", "/x"), "/mnt/us/koreader/settings/tascabile")
    -- a context opened with a relative data folder, as KOReader gives it on the Kindle
    local cwd = fs.lfs and fs.lfs.currentdir and fs.lfs.currentdir() or os.getenv("PWD")
    T.ok(cwd and cwd:sub(1, 1) == "/", "cartella corrente nota")
    local root = T.tmpdir("rel-ctx")
    local depth = select(2, cwd:gsub("[^/]+", ""))
    local rel = string.rep("../", depth) .. root:gsub("^/+", "") .. "/tascabile"
    local ctx = Context.new({ data_dir = rel, download_dir = root .. "/Tascabile", transport = T.fake_transport({}) })
    T.eq(ctx.data_dir:sub(1, 1), "/", "cartella dati assoluta: " .. ctx.data_dir)
    T.ok(fs.is_dir(ctx.data_dir .. "/covers"))
    T.eq(ctx:online_dir():sub(1, 1), "/", "anche la cache dei capitoli online (owns)")
    local key = add_series(ctx, "mangaworld", "1/one-piece", "One Piece", "manga", 3)
    -- the cover already in the cache, as on the Kindle
    local Covers = require("tascabile/network/covers")
    local hash = require("tascabile/util/hash")
    local url = ctx.library:get(key).cover_url
    local f = assert(io.open(ctx.data_dir .. "/covers/" .. hash.key(Covers.fix(url)) .. ".jpg", "wb"))
    f:write("x"); f:close()
    -- LibriMela's rule (registry.coverOk, 4.10.29+): absolute, inside the provider's cover folder
    -- (cover_dir, else <KOReader settings>/tascabile = «./settings/tascabile» on the Kindle)
    local reg = fake_librimela()
    with_librimela(reg, function(Provider)
        T.ok(Provider.register(function() return ctx end, function() end))
        local p = reg.providers.tascabile
        local dir = p.cover_dir or "./settings/tascabile"
        T.eq(p.cover_dir, ctx.data_dir, "cartella delle copertine dichiarata, assoluta")
        local item = p.items()[1]
        local cf = item.cover_file
        T.ok(type(cf) == "string" and cf:sub(1, 1) == "/" and cf:sub(1, #dir + 1) == dir .. "/",
            "copertina accettata da LibriMela: " .. tostring(cf))
    end)
    -- 0.44.3 (review of 0.44.1, 5): the context fails at the first registration (LibriMela
    -- registers once): the covers folder is declared at the first items(), when it is there
    local reg2 = fake_librimela()
    with_librimela(reg2, function(Provider)
        local ready = false
        T.ok(Provider.register(function()
            if not ready then error("contesto non pronto") end
            return ctx
        end, function() end))
        local p = reg2.providers.tascabile
        T.eq(p.cover_dir, nil, "nessuna cartella alla prima registrazione")
        ready = true
        local item = p.items()[1]
        T.eq(p.cover_dir, ctx.data_dir, "cartella dichiarata alla prima lettura delle voci")
        T.ok(type(item.cover_file) == "string" and item.cover_file:sub(1, #ctx.data_dir + 1) == ctx.data_dir .. "/",
            "copertina accettata: " .. tostring(item.cover_file))
    end)
end)

T.test("0.46.0: `collections` nelle voci (Content API MINOR 5), ignorato da LibriMela con la MINOR 4", function()
    local S = require("stubs/koreader")
    local ctx = new_context("lm-collections")
    local op = add_series(ctx, "mangaworld", "1/one-piece", "One Piece", "manga", 5)
    local bz = add_series(ctx, "weebcentral", "01ABC", "Berserk", "manga", 5)
    ctx.library:create_collection("Shōnen")
    ctx.library:create_collection("azione")
    ctx.library:create_collection("Classici")
    ctx.library:set_in_collection(op, "Shōnen", true)
    ctx.library:set_in_collection(op, "azione", true)
    ctx.library:set_in_collection(op, "Classici", true)
    for _, minor in ipairs({ 4, 5 }) do
        local reg = fake_librimela()
        reg.MINOR = minor
        with_librimela(reg, function(Provider)
            T.ok(Provider.register(function() return ctx end, function() end), "MINOR " .. minor .. ": si registra")
            local items = reg.providers.tascabile.items()
            local by = {}
            for _, it in ipairs(items) do by[it.key] = it end
            T.eq(type(by[op].collections), "table", "sempre data")
            T.eq(table.concat(by[op].collections, "|"), "azione|Classici|Shōnen", "in ordine, senza badare alle maiuscole")
            for _, name in ipairs(by[op].collections) do T.eq(type(name), "string") end
            T.eq(#by[bz].collections, 0, "nessuna raccolta: lista vuota")
            -- a collection changes: LibriMela is told (once, on the next tick)
            local before = reg.changes
            ctx.library:set_in_collection(bz, "Classici", true)
            S.flush()
            T.ok(reg.changes > before, "MINOR " .. minor .. ": changed() dopo il cambio di raccolta")
            T.eq(table.concat(Provider.collections(ctx.library:get(bz)), "|"), "Classici")
            ctx.library:set_in_collection(bz, "Classici", false)
            S.flush()
            -- 0.46.1 (revisione C6): a renamed collection reaches LibriMela too
            before = reg.changes
            T.ok(ctx.library:rename_collection("Classici", "Grandi classici"))
            S.flush()
            T.ok(reg.changes > before, "MINOR " .. minor .. ": changed() dopo il nome nuovo")
            local renamed
            for _, it in ipairs(reg.providers.tascabile.items()) do
                if it.key == op then renamed = table.concat(it.collections, "|") end
            end
            T.eq(renamed, "azione|Grandi classici|Shōnen")
            T.ok(ctx.library:rename_collection("Grandi classici", "Classici"))
            S.flush()
        end)
    end
end)

T.test("0.46.0: «Segna come letti» da LibriMela si può annullare (A-8), le letture tornano com'erano", function()
    local S = require("stubs/koreader")
    local ctx = new_context("lm-undo")
    local key = add_series(ctx, "mangaworld", "2/undo", "Annullabile", "manga", 6)
    ctx.library:set_read(key, "c1", true)
    local reg = fake_librimela()
    reg.MINOR = 7
    with_librimela(reg, function(Provider)
        T.ok(Provider.register(function() return ctx end, function() end))
        S.shown = {}
        local r = Provider.run(ctx, function() end, key, "mark_read")
        T.ok(r and r.ok, "fatto")
        local read = 0
        for _ in pairs(ctx.library:chapter_data(key).read) do read = read + 1 end
        T.eq(read, 6, "tutti letti")
        S.flush(1)
        local notice = S.shown[#S.shown]
        T.eq(notice and notice.kind, "undo", "avviso con «Annulla»")
        local changes = reg.changes
        notice.undo_callback()
        S.flush()
        read = 0
        for _ in pairs(ctx.library:chapter_data(key).read) do read = read + 1 end
        T.eq(read, 1, "come prima: solo il capitolo 1")
        T.ok(reg.changes > changes, "LibriMela ridisegna")
    end)
end)

T.test("C5: LibriMela ridisegna una volta per più copertine arrivate vicine", function()
    local Provider = require("tascabile/ui/librimela_library")
    local UIManager = require("ui/uimanager")
    local schedule, later = UIManager.scheduleIn, {}
    local ctx = new_context("c5-lm")
    local changed = 0
    local loaded = package.loaded[Provider.LIBRIMELA_MODULE]
    Provider._reset()
    package.loaded[Provider.LIBRIMELA_MODULE] = { API_VERSION = Provider.API_VERSION,
        register = function() return true end, changed = function() changed = changed + 1 end }
    UIManager.scheduleIn = function(_, secs, fn) later[#later + 1] = { secs, fn } end
    local ok, err = pcall(function()
        T.ok(Provider.register(function() return ctx end, function() end))
        changed = 0
        for _ = 1, 5 do Provider.cover_arrived() end
        T.eq(changed, 0)
        T.eq(#later, 1)
        T.eq(later[1][1], 2)
        later[1][2]()
        T.eq(changed, 1)
        Provider.cover_arrived()
        T.eq(#later, 2, "le successive hanno il loro giro")
    end)
    UIManager.scheduleIn = schedule
    package.loaded[Provider.LIBRIMELA_MODULE] = loaded
    Provider._reset()
    assert(ok, err)
end)
