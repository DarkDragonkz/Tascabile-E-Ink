local T = require("t")
local Library = require("tascabile/storage/library")
local Settings = require("tascabile/storage/settings")
local Store = require("tascabile/storage/store")
local fs = require("tascabile/util/fs")
local model = require("tascabile/core/model")

local function sample_chapters()
    return model.normalize_chapters({
        { id = "c3", label = "Capitolo 3", number = 3, date = 300 },
        { id = "c2", label = "Capitolo 2", number = 2, date = 200 },
        { id = "c1", label = "Capitolo 1", number = 1, date = 100 },
    }, "desc", "manga")
end

local function new_library(dir, now)
    local clock = now or { t = 1000 }
    return Library.open(dir, { clock = function() return clock.t end }), clock
end

T.test("store: scrittura atomica, rilettura e backup giornaliero", function()
    local dir = T.tmpdir("store")
    local s = Store.open({ path = dir .. "/doc.lua", schema = 1 })
    s.data.x = 1
    s:mark_dirty()
    T.ok(s:save())
    s.data.x = 2
    s:mark_dirty()
    T.ok(s:save())
    local again = Store.open({ path = dir .. "/doc.lua", schema = 1 })
    T.eq(again.data.x, 2)
    T.ok(fs.is_file(dir .. "/doc.lua.bak"), "backup creato prima della sovrascrittura")
    T.eq(fs.is_file(dir .. "/doc.lua.tmp"), false, "nessun file temporaneo residuo")
end)

T.test("store: file corrotto → ripristino dal backup", function()
    local dir = T.tmpdir("store-corrupt")
    local s = Store.open({ path = dir .. "/doc.lua", schema = 1 })
    s.data.value = "buono"
    s:save(true)
    s.data.value = "nuovo"
    s:save(true) -- creates .bak containing "buono"
    local f = io.open(dir .. "/doc.lua", "wb")
    f:write("return { value = ") -- truncated write
    f:close()
    local r = Store.open({ path = dir .. "/doc.lua", schema = 1 })
    T.eq(r.data.value, "buono")
    T.ok(r.recovered)
    T.ok(fs.is_file(dir .. "/doc.lua.corrupt"), "file danneggiato conservato")
end)

T.test("store: migrazioni in ordine e blocco dei downgrade", function()
    local dir = T.tmpdir("store-migr")
    local path = dir .. "/doc.lua"
    fs.write_atomic(path, "return { _schema = 1, old = 'v' }")
    local steps = {}
    local s = Store.open({
        path = path, schema = 3,
        migrations = {
            [2] = function(d) steps[#steps + 1] = 2 d.new = d.old d.old = nil end,
            [3] = function(d) steps[#steps + 1] = 3 d.extra = true end,
        },
    })
    T.same(steps, { 2, 3 })
    T.eq(s.data.new, "v")
    T.eq(s.data._schema, 3)
    fs.write_atomic(path, "return { _schema = 9 }")
    local future = Store.open({ path = path, schema = 3 })
    local ok, err = future:save(true)
    T.eq(ok, nil)
    T.contains(err, "più recente")
end)

T.test("settings: valori predefiniti e validazione", function()
    local dir = T.tmpdir("settings")
    local st = Settings.open(dir .. "/settings.lua")
    T.eq(st:get("theme"), "paper")
    T.eq(st:set("theme", "neon"), nil)
    T.ok(st:set("theme", "sepia"))
    T.ok(st:source_enabled("weebcentral"))
    st:set_source_enabled("weebcentral", false)
    st:save()
    local again = Settings.open(dir .. "/settings.lua")
    T.eq(again:get("theme"), "sepia")
    T.eq(again:source_enabled("weebcentral"), false)
end)

T.test("library: aggiunta, stati, preferiti e raccolte", function()
    local lib = new_library(T.tmpdir("lib"))
    local e = lib:upsert({ source = "mangaworld", id = "2278/berserk", title = "Berserk", kind = "manga" })
    T.eq(e.key, "mangaworld:2278/berserk")
    T.eq(e.in_library, false)
    lib:add(e.key)
    T.eq(lib:get(e.key).reading_status, "plan")
    lib:set_favorite(e.key, true)
    T.ok(lib:create_collection("Classici"))
    T.eq(lib:create_collection("Classici"), nil, "nessun duplicato")
    lib:set_in_collection(e.key, "Classici", true)
    T.eq(#lib:list("favorites"), 1)
    T.eq(#lib:list("collection:Classici"), 1)
    T.eq(#lib:list("comic"), 0)
    lib:delete_collection("Classici")
    T.eq(#lib:list("collection:Classici"), 0)
    lib:remove(e.key)
    T.eq(#lib:list("all"), 0)
    T.ok(lib:get(e.key), "i dati restano dopo la rimozione")
end)

T.test("library: progressi, letti, non letti e continua a leggere", function()
    local lib, clock = new_library(T.tmpdir("lib-progress"))
    local key = lib:upsert({ source = "weebcentral", id = "01J", title = "Berserk", kind = "manga" }).key
    lib:add(key)
    lib:set_chapters(key, sample_chapters())
    T.eq(lib:get(key).unread_count, 3)
    T.eq(lib:get(key).chapter_count, 3)
    clock.t = 2000
    lib:set_progress(key, "c1", 5, 20)
    local entry = lib:get(key)
    T.eq(entry.reading_status, "reading")
    T.eq(entry.last_chapter.id, "c1")
    T.eq(entry.last_chapter.label, "Capitolo 1")
    T.near(entry.last_chapter.percent, 0.25)
    T.eq(entry.unread_count, 3, "a metà non è letto")
    lib:set_progress(key, "c1", 20, 20)
    T.eq(lib:get(key).unread_count, 2, "ultima pagina → letto")
    T.eq(lib:adjacent_chapter(key, "c1").id, "c2")
    T.eq(lib:adjacent_chapter(key, "c1", -1), nil)
    lib:set_read_upto(key, 2, true)
    T.eq(lib:get(key).unread_count, 1)
    local cont = lib:continue_reading(5)
    T.eq(#cont, 1)
    T.eq(cont[1].key, key)
    T.eq(#lib:history(), 1, "la stessa lettura non duplica la cronologia")
end)

T.test("library: nuovi capitoli e ordinamenti", function()
    local lib, clock = new_library(T.tmpdir("lib-sort"))
    local a = lib:upsert({ source = "mangaworld", id = "1/a", title = "Alfa" }).key
    local b = lib:upsert({ source = "weebcentral", id = "B", title = "Beta" }).key
    lib:add(a) clock.t = 1100 lib:add(b)
    lib:set_chapters(a, sample_chapters())
    local more = sample_chapters()
    table.insert(more, { id = "c4", label = "Capitolo 4", number = 4, order = 4, date = 400 })
    T.eq(lib:set_chapters(a, more), 1)
    T.eq(lib:get(a).new_chapters, 1)
    T.eq(lib:list("all", "title")[1].key, a)
    T.eq(lib:list("all", "added")[1].key, b)
    T.eq(lib:list("all", "unread")[1].key, a)
    T.eq(lib:list("all", "source")[1].source, "mangaworld")
end)

T.test("library: persistenza, download e ricerca per percorso", function()
    local dir = T.tmpdir("lib-persist")
    local lib = new_library(dir)
    local key = lib:upsert({ source = "mangaworld", id = "2278/berserk", title = "Berserk" }).key
    lib:add(key)
    lib:set_chapters(key, sample_chapters())
    local cbz = dir .. "/Capitolo 001.cbz"
    fs.write_atomic(cbz, "PK")
    lib:set_download(key, "c1", { path = cbz, size = 2, pages = 10 })
    lib:set_progress(key, "c1", 3, 10)
    T.ok(lib:save())
    local again = new_library(dir)
    T.eq(again:get(key).title, "Berserk")
    T.eq(again:get(key).downloaded_count, 1)
    local k, ch = again:find_by_path(cbz)
    T.eq(k, key)
    T.eq(ch, "c1")
    T.eq(again:progress(key, "c1").page, 3)
    os.remove(cbz)
    T.eq(again:download(key, "c1"), nil, "file eliminato → non risulta scaricato")
    T.eq(again:progress(key, "c1").page, 3, "progressi conservati dopo l'eliminazione")
end)

T.test("library: backup, ripristino ed esportazione JSON", function()
    local dir = T.tmpdir("lib-backup")
    local lib = new_library(dir)
    local key = lib:upsert({ source = "mangaworld", id = "1/x", title = "X" }).key
    lib:add(key)
    lib:set_chapters(key, sample_chapters())
    lib:set_read(key, "c2", true)
    T.ok(lib:backup_to(dir .. "/backup.lua"))
    lib:remove(key)
    lib:set_read(key, "c2", false)
    lib:save()
    T.ok(lib:restore_from(dir .. "/backup.lua"))
    T.eq(lib:get(key).in_library, true)
    T.ok(lib:is_read(key, "c2"))
    local restarted = new_library(dir)
    T.ok(restarted:is_read(key, "c2"), "ripristino salvato su disco")
    T.ok(lib:export_json(dir .. "/export.json"))
    local exported = fs.read(dir .. "/export.json")
    T.contains(exported, '"key":"mangaworld:1/x"')
    T.contains(exported, '"read_chapters":["c2"]')
    local bad = dir .. "/bad.lua"
    fs.write_atomic(bad, "return { kind = 'altro' }")
    T.eq(lib:restore_from(bad), nil, "backup non valido rifiutato")
end)

T.test("importer: cartelle → serie locali, file → capitoli già scaricati", function()
    local Importer = require("tascabile/storage/importer")
    local dir = T.tmpdir("import")
    fs.mkdirp(dir .. "/One Piece")
    fs.write_atomic(dir .. "/One Piece/Capitolo 002.cbz", "PK")
    fs.write_atomic(dir .. "/One Piece/Capitolo 001.cbz", "PK")
    fs.write_atomic(dir .. "/One Piece/note.txt", "x")
    fs.write_atomic(dir .. "/Watchmen.pdf", "%PDF")
    local lib = new_library(T.tmpdir("import-lib"))
    local series, files = Importer.import_folder(lib, dir)
    T.eq(series, 2)
    T.eq(files, 3)
    local key = "local:" .. dir .. "/One Piece"
    local data = lib:chapter_data(key)
    T.eq(#data.chapters, 2)
    T.eq(data.chapters[1].id, "Capitolo 001.cbz", "ordinati per numero")
    T.ok(lib:download(key, "Capitolo 002.cbz"))
    T.eq(lib:find_by_path(dir .. "/Watchmen.pdf"), "local:" .. dir .. "/Watchmen.pdf")
    T.eq(lib:get(key).in_library, true)
end)
