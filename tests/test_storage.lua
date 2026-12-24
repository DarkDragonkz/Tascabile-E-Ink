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
    T.eq(st:get("theme"), "mela")
    T.eq(st:set("theme", "neon"), nil)
    T.ok(st:set("theme", "bianco"))
    T.ok(st:source_enabled("weebcentral"))
    st:set_source_enabled("weebcentral", false)
    st:save()
    local again = Settings.open(dir .. "/settings.lua")
    T.eq(again:get("theme"), "bianco")
    T.eq(again:source_enabled("weebcentral"), false)
end)

T.test("contenuti per adulti: opzione tolta (0.36.2); chi l'aveva accesa torna a spento", function()
    local dir = T.tmpdir("settings-adult")
    local path = dir .. "/settings.lua"
    -- settings of a 0.36.1 with the switch on (one per source, and the old one for all)
    T.ok(fs.write_atomic(path, 'return { _schema = 1, mela_v012 = true, theme = "dark", show_adult = true,'
        .. ' adult_sources = { atsu = true, mangaworld = true, weebcentral = false } }'))
    local st = Settings.open(path)
    T.ok(st.store.dirty, "da salvare: le chiavi vecchie non restano nel file")
    T.eq(st.store.data.show_adult, nil, "chiave vecchia tolta")
    T.eq(st.store.data.adult_sources, nil, "interruttori per fonte tolti")
    T.eq(st:get("theme"), "dark", "le altre impostazioni restano")
    T.eq(Settings.show_adult, nil, "nessuna fonte chiede più se mostrare i 18+")
    T.eq(Settings.set_show_adult, nil)
    T.eq(Settings.DEFAULTS.show_adult, nil)
    T.ok(st:save())
    T.ok(not fs.read(path):find("adult", 1, true), "salvato senza le chiavi")
    local again = Settings.open(path)
    T.eq(again:get("theme"), "dark")
    T.eq(again.store.dirty, false, "la seconda apertura non riscrive le impostazioni")
end)

T.test("settings: tema Mela una sola volta (0.12.0), le scelte esplicite restano", function()
    local dir = T.tmpdir("mela-once")
    local function saved_as(name, data)
        local s = Settings.open(dir .. "/" .. name .. ".lua")
        for k, v in pairs(data) do s.store.data[k] = v end
        s.store.data.mela_v012 = nil -- as written by 0.12.0-alpha.4 or earlier
        s.store:mark_dirty()
        s:save()
        return Settings.open(dir .. "/" .. name .. ".lua")
    end
    -- the old default (Libreria + Paper) moves to Mela...
    local a = saved_as("a", { theme = "paper" })
    T.eq(a:get("theme"), "mela")
    -- ...only once: choosing Paper again afterwards is kept
    T.ok(a:set("theme", "paper"))
    a:save()
    T.eq(Settings.open(dir .. "/a.lua"):get("theme"), "paper")
    -- another theme, or another style, is left alone
    T.eq(saved_as("b", { theme = "dark" }):get("theme"), "dark")
    T.eq(saved_as("c", { theme = "paper", style = "indice" }):get("theme"), "paper")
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

T.test("T-10: un elenco vuoto non cancella quello salvato", function()
    local lib = new_library(T.tmpdir("lib-empty"))
    local a = lib:upsert({ source = "weebcentral", id = "A", title = "Alfa" }).key
    lib:add(a)
    lib:set_chapters(a, sample_chapters())
    local more = sample_chapters()
    table.insert(more, { id = "c4", label = "Capitolo 4", number = 4, order = 4, date = 400 })
    lib:set_chapters(a, more)
    T.eq(lib:get(a).new_chapters, 1)
    local n, why = lib:set_chapters(a, {})
    T.eq(n, 0)
    T.eq(why, "empty")
    T.eq(#lib:chapter_data(a).chapters, 4, "l'elenco salvato resta")
    T.eq(lib:get(a).chapter_count, 4)
    T.eq(lib:get(a).new_chapters, 1, "i «nuovi» restano")
    -- a series never listed accepts an empty list (nothing to lose)
    local b = lib:upsert({ source = "weebcentral", id = "B", title = "Beta" }).key
    T.eq(lib:set_chapters(b, {}), 0)
    T.eq(#lib:chapter_data(b).chapters, 0)
end)

T.test("T-16: riaprire un capitolo segnato «non letto» non lo segna di nuovo letto", function()
    local lib = new_library(T.tmpdir("lib-unread"))
    local a = lib:upsert({ source = "weebcentral", id = "A", title = "Alfa" }).key
    lib:add(a)
    lib:set_chapters(a, sample_chapters())
    lib:set_progress(a, "c1", 10, 10)
    lib:set_progress(a, "c2", 4, 10)
    T.ok(lib:is_read(a, "c1"))
    lib:set_read_upto(a, nil, false)
    T.ok(not lib:is_read(a, "c1"))
    T.eq(lib:progress(a, "c1"), nil, "letto fino in fondo: riparte dall'inizio")
    T.eq(lib:progress(a, "c2").page, 4, "un capitolo a metà tiene il segno")
    -- reopening, as the reader bridge does: from the saved page, or the first
    local p = lib:progress(a, "c1") or {}
    lib:set_progress(a, "c1", p.page or 1, 10)
    T.ok(not lib:is_read(a, "c1"), "riaperto, non di nuovo letto")
end)

T.test("copertine: oltre il limite si tolgono, mai quelle di Libreria, letture e download", function()
    local Covers = require("tascabile/network/covers")
    local Context = require("tascabile/core/context")
    local hash = require("tascabile/util/hash")
    local dir = T.tmpdir("covers")
    local covers = Covers.new({ data_dir = dir })
    fs.mkdirp(covers.dir)
    local function put(url)
        local p = covers.dir .. "/" .. hash.key(url) .. ".jpg"
        local f = assert(io.open(p, "wb"))
        f:write(string.rep("x", 1024))
        f:close()
        return p
    end
    local lib = new_library(T.tmpdir("covers-lib"))
    local kept = lib:upsert({ source = "weebcentral", id = "A", title = "Alfa", cover_url = "https://x/a.jpg" }).key
    lib:add(kept)
    lib:upsert({ source = "weebcentral", id = "B", title = "Beta", cover_url = "https://x/b.jpg" })
    -- read outside the Library («Continua a leggere») and downloaded outside it, never read
    local read = lib:upsert({ source = "weebcentral", id = "R", title = "Letta", cover_url = "https://x/r.jpg" }).key
    lib:set_chapters(read, sample_chapters())
    lib:set_progress(read, "c1", 3, 10)
    local dl = lib:upsert({ source = "weebcentral", id = "D", title = "Scaricata", cover_url = "https://x/d.jpg" }).key
    lib:set_chapters(dl, sample_chapters())
    local cbz = T.tmpdir("covers-dl") .. "/c1.cbz"
    fs.write_atomic(cbz, "PK")
    T.ok(lib:set_download(dl, "c1", { path = cbz, size = 2, pages = 3 }))
    T.ok(not lib:get(read).in_library and not lib:get(dl).in_library, "fuori dalla Libreria")
    local pa, pb, pc = put("https://x/a.jpg"), put("https://x/b.jpg"), put("https://x/c.jpg")
    local pr, pd = put("https://x/r.jpg"), put("https://x/d.jpg")
    T.eq(Covers.MAX_MB, 60, "limite di 60 MB")
    -- 5 KB in the cache, limit 1.5 KB: Library, read and downloaded covers stay, the others go
    local removed = Context.trim_covers({ library = lib, covers = covers }, 1.5 / 1024)
    T.eq(removed, 2)
    T.ok(fs.is_file(pr), "copertina di una serie letta fuori dalla Libreria")
    T.ok(fs.is_file(pd), "copertina di una serie scaricata fuori dalla Libreria")
    T.ok(fs.is_file(pa), "copertina di una serie in Libreria")
    T.ok(not fs.is_file(pb))
    T.ok(not fs.is_file(pc))
    -- under the limit nothing is touched
    pc = put("https://x/c.jpg")
    T.eq(Context.trim_covers({ library = lib, covers = covers }), 0)
    T.ok(fs.is_file(pc))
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

T.test("library: un backup con «..» nei percorsi viene rifiutato; i percorsi relativi del Kindle no (SEC-002)", function()
    local dir = T.tmpdir("lib-backup-paths")
    local lib = new_library(dir)
    local key = lib:upsert({ source = "mangaworld", id = "1/z", title = "Z" }).key
    lib:add(key)
    lib:set_chapters(key, sample_chapters())
    local good = dir .. "/c1.cbz"
    T.ok(fs.write_atomic(good, "zip"))
    T.ok(lib:set_download(key, "c1", { path = good, pages = 3 }))
    T.ok(lib:backup_to(dir .. "/backup.lua"))
    local serialize = require("tascabile/util/serialize")
    local Backup = require("tascabile/storage/backup")
    local bundle = serialize.decode(fs.read(dir .. "/backup.lua"))
    T.ok(Backup.validate(bundle), "il backup originale è valido")
    local function with_path(path)
        local copy = serialize.decode(fs.read(dir .. "/backup.lua"))
        copy.chapters[key].downloads.c1.path = path
        copy.library.paths[good] = nil
        copy.library.paths[path] = { key = key, chapter = "c1" }
        return Backup.validate(copy)
    end
    for _, bad in ipairs({ dir .. "/../../etc/x.cbz", dir .. "/..", "../x.cbz", "./a/../../x.cbz" }) do
        T.eq(with_path(bad), nil, bad)
    end
    -- on the Kindle KOReader's data folder is ".": online copies have relative paths
    T.ok(with_path("./settings/tascabile/cache/online/ab12.cbz"), "percorso relativo della cache sul Kindle")
end)

T.test("library: un riferimento a file orfano (spegnimento tra due salvataggi) non blocca il backup", function()
    local dir = T.tmpdir("lib-backup-orphans")
    local lib = new_library(dir)
    local key = lib:upsert({ source = "mangaworld", id = "1/y", title = "Y" }).key
    lib:add(key)
    lib:set_chapters(key, sample_chapters())
    local good = dir .. "/c1.cbz"
    T.ok(fs.write_atomic(good, "zip"))
    T.ok(lib:set_download(key, "c1", { path = good, pages = 3 }))
    -- index saved, chapters not: a reference without its download...
    lib.data.paths[dir .. "/c2.cbz"] = { key = key, chapter = "c2" }
    -- ...and a download whose reference was lost
    lib:chapter_data(key).downloads.c3 = { path = dir .. "/c3.cbz", pages = 2 }
    T.ok(lib:backup_to(dir .. "/backup.lua"), "backup riuscito")
    T.ok(lib.data.paths[dir .. "/c2.cbz"], "la libreria in uso non cambia")
    T.ok(lib:chapter_data(key).downloads.c3, "i download in uso non cambiano")
    T.ok(lib:restore_from(dir .. "/backup.lua"), "il backup si ripristina")
    T.eq(lib:download(key, "c1").path, good, "il download coerente resta")
    T.eq(lib.data.paths[dir .. "/c2.cbz"], nil)
    T.eq(lib:chapter_data(key).downloads.c3, nil)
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

local function with_override(target, field, replacement, run)
    local original = target[field]
    target[field] = replacement
    local ok, err = xpcall(run, debug.traceback)
    target[field] = original
    if not ok then error(err, 0) end
end

local replace_target = fs.replace and fs or os
local replace_field = fs.replace and "replace" or "rename"

T.test("fs: apertura, scrittura corta, write, flush, close e rename proteggono il file precedente", function()
    local path = T.tmpdir("fs-errors") .. "/doc.lua"
    T.ok(fs.write_atomic(path, "originale"))
    local open, replace = io.open, replace_target[replace_field]
    for _, failure in ipairs({ "open", "short", "write", "flush", "close", "rename" }) do
        with_override(io, "open", function(name, mode)
            if name ~= path .. ".tmp" then return open(name, mode) end
            if failure == "open" then return nil, "open simulato" end
            local file = assert(open(name, mode))
            return {
                write = function(_, data)
                    if failure == "write" then return nil, "write simulato" end
                    if failure == "short" then
                        assert(file:write(data:sub(1, 1)))
                        return 1
                    end
                    return file:write(data)
                end,
                flush = function()
                    if failure == "flush" then return nil, "flush simulato" end
                    return file:flush()
                end,
                close = function()
                    local ok, err = file:close()
                    if failure == "close" then return nil, "close simulato" end
                    return ok, err
                end,
            }
        end, function()
            with_override(replace_target, replace_field, function(src, dst)
                if dst == path and failure == "rename" then return nil, "rename simulato" end
                return replace(src, dst)
            end, function()
                local ok, err = fs.write_atomic(path, "nuovo")
                T.eq(ok, nil, failure)
                T.contains(err, failure == "short" and "incompleta" or failure)
            end)
        end)
        T.eq(fs.read(path), "originale", failure)
        T.eq(fs.exists(path .. ".tmp"), false, failure)
    end
end)

T.test("store: errore di backup distinto dal salvataggio e ritentato senza altre modifiche", function()
    local path = T.tmpdir("store-backup-retry") .. "/doc.lua"
    local s = Store.open({ path = path, clock = function() return 1700000000 end })
    s.data.value = "originale"
    T.ok(s:save())
    s.data.value = "nuovo"
    s:mark_dirty()
    with_override(fs, "copy", function() return nil, "spazio esaurito" end, function()
        local ok, warning = s:save()
        T.ok(ok)
        T.contains(warning, "Backup giornaliero")
        T.contains(warning, "spazio esaurito")
    end)
    T.eq(s.data._backup_day, nil)
    T.eq(s.dirty, false)
    T.eq(fs.exists(path .. ".bak"), false)
    T.eq(Store.open({ path = path }).data.value, "nuovo")
    T.ok(s:save())
    T.ok(s.data._backup_day)
    T.ok(fs.is_file(path .. ".bak"))
    T.eq(Store.open({ path = path .. ".bak" }).data.value, "nuovo")
    T.ok(os.remove(path .. ".bak"))
    s.data.value = "aggiornato"
    s:mark_dirty()
    T.ok(s:save())
    T.ok(fs.is_file(path .. ".bak"), "recupera anche un backup mancante con _backup_day già registrato")
end)

T.test("store: salvataggio fallito se il percorso della cartella è un file", function()
    local base = T.tmpdir("store-mkdir") .. "/file"
    T.ok(fs.write_atomic(base, "non sono una cartella"))
    local s = Store.open({ path = base .. "/doc.lua" })
    local ok, err = s:save()
    T.eq(ok, nil)
    T.ok(err)
    T.ok(s.dirty)
    T.eq(fs.read(base), "non sono una cartella")
end)

T.test("library: backup parziali, tipi e riferimenti errati sono rifiutati prima di scrivere", function()
    local serialize = require("tascabile/util/serialize")
    local dir = T.tmpdir("lib-invalid-backup")
    local lib = new_library(dir)
    local key = lib:upsert({ source = "mangaworld", id = "1/x", title = "X" }).key
    lib:add(key)
    lib:set_chapters(key, sample_chapters())
    lib:set_progress(key, "c1", 2, 10)
    local cbz = dir .. "/c1.cbz"
    T.ok(fs.write_atomic(cbz, "PK"))
    lib:set_download(key, "c1", { path = cbz })
    T.ok(lib:save())
    local path = dir .. "/backup.lua"
    T.ok(lib:backup_to(path))
    local good = assert(fs.read(path))
    local old_index = assert(fs.read(dir .. "/library.lua"))
    local mutations = {
        function(bundle) bundle.library = { _schema = 1 }; bundle.chapters = {} end,
        function(bundle) bundle.version = 2 end,
        function(bundle) bundle.chapters = nil end,
        function(bundle) bundle.chapters[key] = nil end,
        function(bundle) bundle.chapters[key]._schema = 3 end,
        function(bundle) bundle.chapters[key].new = { c1 = "sì" } end,
        function(bundle) bundle.chapters[key].progress.c1.page = "due" end,
        function(bundle) bundle.library.paths[cbz].chapter = "c3" end,
        function(bundle) bundle.library.paths[cbz] = nil end,
    }
    for _, mutate in ipairs(mutations) do
        local bundle = assert(serialize.decode(good))
        mutate(bundle)
        local invalid = serialize.encode(bundle)
        T.ok(fs.write_atomic(path, invalid))
        local ok, err = lib:restore_from(path)
        T.eq(ok, nil)
        T.ok(err)
        T.eq(lib:progress(key, "c1").page, 2)
        T.eq(fs.read(dir .. "/library.lua"), old_index)
        T.eq(fs.read(path), invalid)
        T.eq(fs.exists(dir .. "/before-restore.lua"), false)
    end
end)

T.test("library: ripristino annullato se fallisce la copia di sicurezza o la sostituzione finale", function()
    local dir = T.tmpdir("lib-restore-io")
    local lib = new_library(dir)
    local key = lib:upsert({ source = "mangaworld", id = "1/x", title = "X" }).key
    lib:add(key)
    lib:set_chapters(key, sample_chapters())
    lib:set_progress(key, "c1", 2, 10)
    local path = dir .. "/backup.lua"
    T.ok(lib:backup_to(path))
    local source_backup = assert(fs.read(path))

    lib:set_progress(key, "c1", 5, 10)
    T.ok(lib:save())
    lib:set_progress(key, "c1", 6, 10) -- modifiche ancora in memoria
    local index = dir .. "/library.lua"
    local before = dir .. "/before-restore.lua"
    local chapter = lib:_chapter_path(key)
    local disk_index, disk_chapter = fs.read(index), fs.read(chapter)
    T.ok(fs.write_atomic(before, "backup di sicurezza precedente"))

    local write = fs.write_atomic
    with_override(fs, "write_atomic", function(name, data)
        if name == before or name == before .. ".restore-new" then return nil, "disco pieno" end
        return write(name, data)
    end, function()
        local ok, err = lib:restore_from(path)
        T.eq(ok, nil)
        T.contains(err, "disco pieno")
    end)
    T.eq(lib:progress(key, "c1").page, 6)
    T.eq(fs.read(index), disk_index)
    T.eq(fs.read(chapter), disk_chapter)
    T.eq(fs.read(before), "backup di sicurezza precedente")

    local replace = replace_target[replace_field]
    with_override(replace_target, replace_field, function(from, to)
        if to == index and (from == index .. ".restore-new" or from == index .. ".tmp") then
            return nil, "rinomina finale fallita"
        end
        return replace(from, to)
    end, function()
        local ok, err = lib:restore_from(path)
        T.eq(ok, nil)
        T.contains(err, "rinomina finale fallita")
    end)
    T.eq(lib:progress(key, "c1").page, 6)
    T.eq(new_library(dir):progress(key, "c1").page, 5)
    T.eq(fs.read(index), disk_index)
    T.eq(fs.read(chapter), disk_chapter)
    T.eq(fs.read(before), "backup di sicurezza precedente")
    T.eq(fs.read(path), source_backup)
    T.ok(lib:restore_from(path))
    T.eq(lib:progress(key, "c1").page, 2)
    T.eq(new_library(dir):progress(key, "c1").page, 2)
    T.ok(lib:restore_from(before))
    T.eq(lib:progress(key, "c1").page, 6)
end)

T.test("library: il ripristino di un backup precedente non riattiva progressi rimossi", function()
    local dir = T.tmpdir("lib-restore-removed")
    local lib = new_library(dir)
    local old = dir .. "/backup.lua"
    T.ok(lib:backup_to(old))
    local meta = { source = "mangaworld", id = "1/x", title = "X" }
    local key = lib:upsert(meta).key
    lib:add(key)
    lib:set_chapters(key, sample_chapters())
    lib:set_progress(key, "c1", 4, 10)
    T.ok(lib:save())
    T.ok(lib:restore_from(old))
    local reopened = new_library(dir)
    T.eq(reopened:get(key), nil)
    reopened:upsert(meta)
    T.eq(reopened:progress(key, "c1"), nil)
    T.ok(reopened:restore_from(dir .. "/before-restore.lua"))
    T.eq(reopened:progress(key, "c1").page, 4)
end)

T.test("library: una collisione ereditata conserva associazione e progressi corretti", function()
    local dir = T.tmpdir("lib-old-collision")
    local lib = new_library(dir)
    local a = lib:upsert({ source = "mangaworld", id = "1/x", title = "X" }).key
    local b = lib:upsert({ source = "weebcentral", id = "1/y", title = "X" }).key
    local path = dir .. "/Titolo.cbz"
    T.ok(fs.write_atomic(path, "PK"))
    lib:set_download(b, "c1", { path = path })
    lib:set_progress(a, "c1", 3, 10)
    local ok, err = lib:set_download(a, "c1", { path = path })
    T.eq(ok, nil)
    T.ok(err)
    lib:chapter_data(a).downloads.c1 = { path = path } -- vecchia collisione ancora su disco
    T.eq(lib:download(a, "c1"), nil)
    T.ok(lib:download(b, "c1"))
    T.ok(lib:set_download(a, "c1", nil))
    T.eq(lib:find_by_path(path), b)
    T.eq(lib:progress(a, "c1").page, 3)
    T.eq(fs.read(path), "PK")
end)

-- N-04/N-05/N-06: stati distinti dei file e conteggi veri ------------------

T.test("library N-04/N-06: stati dei file (scaricato, cache, importato, mancante, danneggiato)", function()
    local zip = require("tascabile/downloads/zip")
    local dir = T.tmpdir("lib-file-states")
    local lib = new_library(dir)
    local key = lib:upsert({ source = "mangaworld", id = "1/a", title = "A" }).key
    lib:set_chapters(key, sample_chapters())
    local good, cache, broken = dir .. "/c1.cbz", dir .. "/c2.cbz", dir .. "/c3.cbz"
    T.ok(zip.write(good, { { name = "001.jpg", data = "x" } }))
    T.ok(zip.write(cache, { { name = "001.jpg", data = "y" } }))
    fs.write_atomic(broken, "PK\3\4 troncato")
    lib:set_download(key, "c1", { path = good })
    lib:set_download(key, "c2", { path = cache, temporary = true })
    lib:set_download(key, "c3", { path = broken })
    T.eq(lib:file_state(key, "c1"), "downloaded")
    T.eq(lib:file_state(key, "c2"), "cached")
    local state, _, reason = lib:file_state(key, "c3")
    T.eq(state, "damaged")
    T.ok(reason, "il motivo del danno è indicato")
    os.remove(good)
    T.eq(lib:file_state(key, "c1"), "missing", "file cancellato fuori da Tascabile")
    -- un capitolo senza file è soltanto online
    lib:set_download(key, "c1", nil)
    T.eq(lib:file_state(key, "c1"), "online")
    -- importato: distinto dal downloader
    local lkey = lib:upsert({ source = "local", id = dir .. "/L", title = "L" }).key
    lib:set_chapters(lkey, { { id = "x.cbz", label = "x", order = 1 } })
    local imported = dir .. "/x.cbz"
    T.ok(zip.write(imported, { { name = "001.jpg", data = "z" } }))
    lib:set_download(lkey, "x.cbz", { path = imported, local_file = true })
    T.eq(lib:file_state(lkey, "x.cbz"), "imported")
end)

T.test("library N-04/N-05: conteggi per tipo, solo file presenti, e verifica sul disco", function()
    local dir = T.tmpdir("lib-counts")
    local lib = new_library(dir)
    local key = lib:upsert({ source = "mangaworld", id = "1/a", title = "A" }).key
    lib:set_chapters(key, sample_chapters())
    for i, id in ipairs({ "c1", "c2", "c3" }) do
        local p = dir .. "/" .. id .. ".cbz"
        fs.write_atomic(p, "PK")
        lib:set_download(key, id, { path = p, temporary = i == 3 or nil })
    end
    lib:set_read(key, "c1", true)
    local e = lib:get(key)
    T.eq(e.downloaded_count, 2, "la cache non conta come scaricato")
    T.eq(e.cached_count, 1)
    T.eq(e.offline_count, 3)
    T.eq(e.completed_count, 1)
    T.eq(Library.on_device(e), 2)
    T.eq(Library.device_kind(e), "downloaded", "non in Libreria ma con capitoli scaricati")
    T.eq(#lib:with_downloads("title"), 1)
    lib:add(key)
    T.eq(Library.device_kind(e), "library")
    -- a file deleted outside Tascabile stops counting after the check
    os.remove(dir .. "/c2.cbz")
    T.eq(lib:verify_files(), 1)
    T.eq(e.downloaded_count, 1)
    T.eq(e.missing_count, 1)
    T.eq(lib:progress(key, "c1"), nil)
    T.eq(lib:is_read(key, "c1"), true, "la verifica non tocca le letture")
    -- only the cache left: reachable from «Sul dispositivo», not as a download
    lib:set_download(key, "c1", nil)
    lib:set_download(key, "c2", nil)
    T.eq(Library.device_kind(e), "cached")
    T.eq(#lib:with_downloads("title"), 0)
    T.eq(#lib:with_downloads("title", { cached = true }), 1)
end)

T.test("library N-05: migrazione dalla 0.14 (downloaded_count con cache e importati)", function()
    local dir = T.tmpdir("lib-counts-migr")
    local lib = new_library(dir)
    local key = lib:upsert({ source = "mangaworld", id = "1/a", title = "A" }).key
    lib:set_chapters(key, sample_chapters())
    local p = dir .. "/c1.cbz"
    fs.write_atomic(p, "PK")
    lib:set_download(key, "c1", { path = p, temporary = true })
    lib:set_progress(key, "c1", 2, 10)
    local e = lib:get(key)
    -- as 0.14 left it: the cache counted as downloaded, no new fields
    e.downloaded_count, e.cached_count, e.offline_count, e.completed_count = 1, nil, nil, nil
    T.ok(lib:save())
    local again = new_library(dir)
    T.eq(Library.offline_chapters(again:get(key)), 1, "prima della verifica: vale il vecchio conteggio")
    again:verify_files()
    local e2 = again:get(key)
    T.eq(e2.downloaded_count, 0)
    T.eq(e2.cached_count, 1)
    T.eq(e2.offline_count, 1)
    T.eq(again:progress(key, "c1").page, 2, "progressi conservati")
end)

T.test("library N-06: dimenticare un file non lo cancella e non tocca i progressi", function()
    local dir = T.tmpdir("lib-forget")
    local lib = new_library(dir)
    local key = lib:upsert({ source = "mangaworld", id = "1/a", title = "A" }).key
    lib:set_chapters(key, sample_chapters())
    local p = dir .. "/c1.cbz"
    fs.write_atomic(p, "rotto")
    lib:set_download(key, "c1", { path = p })
    lib:set_progress(key, "c1", 4, 10)
    T.ok(lib:forget_file(key, "c1"))
    T.eq(lib:file_state(key, "c1"), "online")
    T.ok(fs.is_file(p), "il file resta dov'è")
    T.eq(lib:progress(key, "c1").page, 4)
    T.eq(lib:find_by_path(p), nil)
end)

T.test("text.bytes: dimensioni leggibili con la virgola", function()
    local text = require("tascabile/util/text")
    T.eq(text.bytes(0), "0 KB")
    T.eq(text.bytes(500), "1 KB")
    T.eq(text.bytes(820 * 1024), "820 KB")
    T.eq(text.bytes(3.5 * 1024 * 1024), "3,5 MB")
    T.eq(text.bytes(35 * 1024 * 1024), "35 MB")
    T.eq(text.bytes(1.2 * 1024 * 1024 * 1024), "1,2 GB")
end)

T.test("importer N-06: «Ricontrolla la cartella» ricollega file dimenticati e segue quelli rinominati", function()
    local Importer = require("tascabile/storage/importer")
    local dir = T.tmpdir("rescan")
    local zip = require("tascabile/downloads/zip")
    fs.mkdirp(dir .. "/Serie")
    T.ok(zip.write(dir .. "/Serie/Capitolo 001.cbz", { { name = "1.jpg", data = "a" } }))
    T.ok(zip.write(dir .. "/Serie/Capitolo 002.cbz", { { name = "1.jpg", data = "b" } }))
    local lib = new_library(T.tmpdir("rescan-lib"))
    Importer.import_folder(lib, dir)
    local key = "local:" .. dir .. "/Serie"
    lib:set_progress(key, "Capitolo 001.cbz", 3, 9)
    T.ok(lib:forget_file(key, "Capitolo 001.cbz"))
    os.rename(dir .. "/Serie/Capitolo 002.cbz", dir .. "/Serie/Capitolo 003.cbz")
    T.eq(lib:file_state(key, "Capitolo 002.cbz"), "missing")
    T.eq(Importer.rescan(lib, key), 2)
    T.eq(lib:file_state(key, "Capitolo 001.cbz"), "imported", "file dimenticato di nuovo collegato")
    T.eq(lib:progress(key, "Capitolo 001.cbz").page, 3, "progressi conservati")
    T.ok(lib:find_chapter(key, "Capitolo 003.cbz"), "file rinominato trovato")
    T.eq(lib:find_chapter(key, "Capitolo 002.cbz"), nil)
    T.ok(fs.is_file(dir .. "/Serie/Capitolo 003.cbz"), "nessun file toccato")
    -- the folder went away: a clear reason, nothing removed from the library
    os.remove(dir .. "/Serie/Capitolo 001.cbz")
    os.remove(dir .. "/Serie/Capitolo 003.cbz")
    os.remove(dir .. "/Serie")
    local n, err = Importer.rescan(lib, key)
    T.eq(n, nil)
    T.contains(err, "non c'è più")
    T.ok(lib:get(key).in_library)
    T.eq(select(2, Importer.rescan(lib, "mangaworld:1/x")), "Non è una serie importata.")
end)

T.test("T-09: Store:save con un valore non salvabile restituisce nil, errore e non lancia", function()
    local dir = T.tmpdir("t09")
    local store = Store.open({ path = dir .. "/dati.lua" })
    store.data.rotto = function() end
    store:mark_dirty()
    local ok, res, err = pcall(store.save, store)
    T.ok(ok, "nessuna eccezione: " .. tostring(res))
    T.eq(res, nil, "salvataggio non riuscito")
    T.ok(type(err) == "string" and err ~= "", "con il motivo")
    T.ok(store.dirty, "i dati restano da salvare")
    -- the value removed, the next save works
    store.data.rotto = nil
    T.ok(store:save())
end)

T.test("T-06: Libreria recuperata, azzerata o in sola lettura: riga nel registro e problema visibile", function()
    local Log = require("tascabile/util/log")
    local dir = T.tmpdir("t06")
    local path = dir .. "/dati.lua"
    -- healthy file and its backup
    local s = Store.open({ path = path })
    s.data.n = 1
    s:mark_dirty()
    T.ok(s:save())
    T.ok(fs.copy(path, path .. ".bak"))
    T.eq(Store.open({ path = path }):problem(), nil, "file sano: nessun problema")
    -- damaged main file, backup present: recovered, logged
    Log.recent = {}
    T.ok(fs.write_atomic(path, "return { rotto"))
    s = Store.open({ path = path })
    T.eq(s:problem(), "recovered")
    T.eq(s.data.n, 1, "dati del backup")
    T.ok(Log.has("dati.lua"), "riga nel registro")
    T.ok(fs.is_file(path .. ".corrupt"), "file guasto conservato")
    -- a second damage does not overwrite the first .corrupt
    T.ok(fs.write_atomic(path, "return { rotto due"))
    Store.open({ path = path })
    local corrupt = 0
    for _, name in ipairs(fs.list(dir)) do if name:find("%.corrupt") then corrupt = corrupt + 1 end end
    T.eq(corrupt, 2, "due file guasti conservati")
    -- damaged and no backup: reset, logged
    os.remove(path .. ".bak")
    T.ok(fs.write_atomic(path, "return { rotto tre"))
    Log.recent = {}
    s = Store.open({ path = path })
    T.eq(s:problem(), "reset")
    T.ok(Log.has("dati.lua"))
    -- a brand new file is not a problem
    T.eq(Store.open({ path = dir .. "/nuovo.lua" }):problem(), nil, "primo avvio: nessun problema")
    -- written by a newer Tascabile: read only, logged
    T.ok(fs.write_atomic(path, "return { _schema = 99 }"))
    Log.recent = {}
    s = Store.open({ path = path })
    T.eq(s:problem(), "read_only")
    T.ok(Log.has("dati.lua"))
end)

T.test("T-08: un ripristino interrotto si annulla all'avvio e non blocca i successivi", function()
    local dir = T.tmpdir("t08")
    local lib = new_library(dir)
    local key = lib:upsert({ source = "mangaworld", id = "1/x", title = "X" }).key
    lib:add(key)
    lib:set_chapters(key, sample_chapters())
    lib:set_progress(key, "c1", 2, 10)
    local path = dir .. "/backup.lua"
    T.ok(lib:backup_to(path))
    lib:set_progress(key, "c1", 7, 10)
    T.ok(lib:save())
    local index, chapter = dir .. "/library.lua", lib:_chapter_path(key)
    local disk_index, disk_chapter = fs.read(index), fs.read(chapter)
    -- KOReader closes halfway through the installation: the second file never arrives
    local replace, n = replace_target[replace_field], 0
    local crashed = false
    with_override(replace_target, replace_field, function(from, to)
        if from:find("%.restore%-new$") then
            n = n + 1
            if n == 2 then error("KOReader chiuso") end
        end
        return replace(from, to)
    end, function()
        crashed = not pcall(lib.restore_from, lib, path)
    end)
    T.ok(crashed, "installazione interrotta a metà")
    local leftovers = 0
    for _, name in ipairs(fs.list(dir)) do if name:find("restore%-") then leftovers = leftovers + 1 end end
    T.ok(leftovers > 0, "restano i file del ripristino")
    -- next start: the restore is undone, the Library is as before it
    lib = new_library(dir)
    T.eq(lib.interrupted_restore, "rolled_back", "ripristino interrotto annullato")
    T.eq(fs.read(index), disk_index, "indice com'era prima del ripristino")
    T.eq(fs.read(chapter), disk_chapter, "capitoli com'erano")
    T.eq(lib:progress(key, "c1").page, 7)
    for _, d in ipairs({ dir, dir .. "/chapters" }) do
        for _, name in ipairs(fs.list(d)) do
            T.ok(not name:find("restore%-"), "nessun resto: " .. name)
        end
    end
    -- and a new restore works
    T.ok(lib:restore_from(path), "ripristino di nuovo possibile")
    T.eq(lib:progress(key, "c1").page, 2)
end)

T.test("T-08: resti di un ripristino di una versione vecchia (senza giornale) messi da parte, non bloccano", function()
    local dir = T.tmpdir("t08b")
    local lib = new_library(dir)
    local key = lib:upsert({ source = "mangaworld", id = "1/x", title = "X" }).key
    lib:add(key)
    lib:set_progress(key, "c1", 2, 10)
    T.ok(lib:save())
    local path = dir .. "/backup.lua"
    T.ok(lib:backup_to(path))
    local index = dir .. "/library.lua"
    T.ok(fs.write_atomic(index .. ".restore-old", "copia vecchia"))
    T.ok(fs.write_atomic(index .. ".restore-new", "copia nuova"))
    lib = new_library(dir)
    T.ok(lib:restore_from(path), "il ripristino non è bloccato")
    local kept
    for _, name in ipairs(fs.list(dir)) do
        if name:find("library%.lua%.restore%-old%-") then kept = name end
        T.ok(name ~= "library.lua.restore-new" and name ~= "library.lua.restore-old", "resto tolto: " .. name)
    end
    T.ok(kept, "la copia vecchia è conservata con la data")
    T.eq(fs.read(dir .. "/" .. kept), "copia vecchia")
end)

T.test("T-08: un annullamento non riuscito si tenta una volta sola e non tocca i dati scritti dopo", function()
    local dir = T.tmpdir("t08c")
    local lib = new_library(dir)
    local key = lib:upsert({ source = "mangaworld", id = "1/x", title = "X" }).key
    lib:add(key)
    lib:set_chapters(key, sample_chapters())
    lib:set_progress(key, "c1", 2, 10)
    local path = dir .. "/backup.lua"
    T.ok(lib:backup_to(path))
    lib:set_progress(key, "c1", 7, 10)
    T.ok(lib:save())
    local replace, n = replace_target[replace_field], 0
    with_override(replace_target, replace_field, function(from, to)
        if from:find("%.restore%-new$") then
            n = n + 1
            if n == 2 then error("KOReader chiuso") end
        end
        return replace(from, to)
    end, function() pcall(lib.restore_from, lib, path) end)
    -- next start: putting a file back fails (an I/O error)
    with_override(replace_target, replace_field, function(from, to)
        if from:find("%.restore%-old$") then return nil, "errore di I/O" end
        return replace(from, to)
    end, function() lib = new_library(dir) end)
    T.eq(lib.interrupted_restore, "failed")
    T.contains(lib.interrupted_restore_error or "", "restore-old", "dice dove sono le copie di prima")
    -- the user goes on: reads, adds a series again, saves
    lib:set_progress(key, "c1", 9, 10)
    local y = lib:upsert({ source = "mangaworld", id = "2/y", title = "Y" }).key
    lib:add(y)
    lib:set_chapters(y, sample_chapters())
    lib:set_progress(y, "c4", 8, 10)
    T.ok(lib:save())
    local y_file = lib:_chapter_path(y)
    -- the start after: no second attempt, nothing written meanwhile goes back
    lib = new_library(dir)
    T.eq(lib.interrupted_restore, nil, "nessun secondo annullamento")
    T.eq(lib:progress(key, "c1").page, 9)
    T.ok(lib:get(y) and lib:get(y).in_library, "la serie riaggiunta resta")
    T.ok(fs.is_file(y_file), "il suo file dei capitoli resta")
    T.eq(lib:progress(y, "c4").page, 8)
    local kept = false
    for _, name in ipairs(fs.list(dir)) do if name:find("restore%-journal%.lua%.failed") then kept = true end end
    T.ok(kept, "il giornale resta da parte, con la data")
    -- a new restore is possible again
    T.ok(lib:restore_from(path))
end)

T.test("T-08: un giornale del ripristino illeggibile va da parte e non si rilegge a ogni avvio", function()
    local Backup = require("tascabile/storage/backup")
    local dir = T.tmpdir("t08-garbled")
    local journal = dir .. "/restore-journal.lua"
    T.ok(fs.write_atomic(journal, "return { rotto"))
    local state, message = Backup.recover(journal)
    T.eq(state, "failed")
    T.contains(message or "", "illeggibile")
    T.ok(not fs.is_file(journal), "il giornale non resta al suo posto")
    local aside = false
    for _, name in ipairs(fs.list(dir)) do
        if name:find("restore-journal.lua.failed-", 1, true) then aside = true end
    end
    T.ok(aside, "conservato da parte")
    T.eq(Backup.recover(journal), nil, "all'avvio dopo non c'è più niente da annullare")
end)

T.test("T-08: recover, un ripristino finito si completa; all'annullamento i file nati dal ripristino si tolgono", function()
    local Backup = require("tascabile/storage/backup")
    local serialize = require("tascabile/util/serialize")
    local dir = T.tmpdir("t08d")
    local a, b = dir .. "/a.lua", dir .. "/b.lua"
    local function journal(state)
        T.ok(fs.write_atomic(dir .. "/j.lua", serialize.encode({ state = state,
            files = { { path = a, existed = true }, { path = b, existed = false } } }, false)))
    end
    -- interrupted while installing: a goes back, b (new with the restore) goes away
    T.ok(fs.write_atomic(a, "ripristinato")) T.ok(fs.write_atomic(a .. ".restore-old", "di prima"))
    T.ok(fs.write_atomic(b, "nato dal ripristino"))
    journal("installing")
    T.eq(Backup.recover(dir .. "/j.lua"), "rolled_back")
    T.eq(fs.read(a), "di prima")
    T.ok(not fs.exists(b), "il file nato dal ripristino si toglie")
    -- finished, only the cleanup missing: the restored files stay
    T.ok(fs.write_atomic(a, "ripristinato")) T.ok(fs.write_atomic(a .. ".restore-old", "di prima"))
    T.ok(fs.write_atomic(b, "nato dal ripristino"))
    journal("done")
    T.eq(Backup.recover(dir .. "/j.lua"), "completed")
    T.eq(fs.read(a), "ripristinato", "un ripristino finito non si annulla")
    T.eq(fs.read(b), "nato dal ripristino")
    T.ok(not fs.exists(a .. ".restore-old"), "solo la pulizia")
    T.ok(not fs.exists(dir .. "/j.lua"))
end)

T.test("T-05: un salvataggio della Libreria fa un fsync per file e uno per cartella, il .bak senza", function()
    local dir = T.tmpdir("t05-batch")
    local day = 0
    local lib = Library.open(dir, { clock = function() return 1797000000 + day * 86400 end })
    for s = 1, 5 do
        local key = lib:upsert({ source = "mangaworld", id = s .. "/x", title = "S" .. s }).key
        lib:add(key)
        lib:set_chapters(key, sample_chapters())
    end
    T.ok(lib:save())
    local files, dirs = 0, {}
    local saved = { file = fs.sync.file, dir = fs.sync.dir }
    fs.sync.file = function() files = files + 1 return true end
    fs.sync.dir = function(path) dirs[#dirs + 1] = path return true end
    local ok, err = pcall(function()
        day = 1 -- first save of the day: the .bak copies too
        for key in pairs(lib.data.series) do local _, store = lib:chapter_data(key) store:mark_dirty() end
        lib.store:mark_dirty()
        T.ok(lib:save())
    end)
    fs.sync.file, fs.sync.dir = saved.file, saved.dir
    assert(ok, err)
    T.eq(files, 6, "un fdatasync per file salvato (indice + 5 capitoli), nessuno per i .bak")
    T.eq(#dirs, 2, "un fsync per cartella (Libreria e capitoli), alla fine")
end)

T.test("T-05: «Aggiorna» senza capitoli nuovi non riscrive il file della serie", function()
    local dir = T.tmpdir("t05-same")
    local now = 1797000000
    local lib = Library.open(dir, { clock = function() return now end })
    local key = lib:upsert({ source = "mangaworld", id = "1/x", title = "X" }).key
    lib:add(key)
    T.eq(lib:set_chapters(key, sample_chapters()), 0)
    T.ok(lib:save())
    local _, store = lib:chapter_data(key)
    T.ok(not store.dirty)
    now = now + 3600
    T.eq(lib:set_chapters(key, sample_chapters()), 0, "stessa lista")
    T.ok(not store.dirty, "stessa lista: niente da riscrivere")
    T.eq(lib:chapter_data(key).fetched_at, now, "l'ora del controllo resta in memoria")
    -- a changed list is saved
    local list = sample_chapters()
    list[#list + 1] = { id = "c-nuovo", label = "Nuovo", number = 99 }
    T.eq(lib:set_chapters(key, list), 1)
    T.ok(store.dirty, "lista cambiata: si salva")
    T.ok(lib:save())
    local fixed = sample_chapters()
    fixed[#fixed + 1] = { id = "c-nuovo", label = "Nuovo (titolo corretto)", number = 99 }
    lib:set_chapters(key, fixed)
    T.ok(store.dirty, "anche un titolo cambiato si salva")
end)

T.test("T-06: un file ripreso dal backup si riscrive, e l'avviso non torna a ogni avvio", function()
    local dir = T.tmpdir("t06-rewrite")
    local path = dir .. "/impostazioni.lua"
    local s = Store.open({ path = path })
    s.data.n = 1
    s:mark_dirty()
    T.ok(s:save())
    T.ok(fs.copy(path, path .. ".bak"))
    T.ok(fs.write_atomic(path, "return { rotto"))
    s = Store.open({ path = path })
    T.eq(s:problem(), "recovered")
    T.ok(s:save(), "salvataggio senza modifiche")
    T.ok(fs.is_file(path), "il file principale è di nuovo sul disco")
    s = Store.open({ path = path })
    T.eq(s:problem(), nil, "all'avvio dopo nessun problema")
    T.eq(s.data.n, 1)
    -- the same with the main file missing (not unreadable)
    os.remove(path)
    s = Store.open({ path = path })
    T.eq(s:problem(), "recovered")
    T.ok(s:save(), "salvataggio senza modifiche")
    T.ok(fs.is_file(path), "file mancante: di nuovo sul disco")
    s = Store.open({ path = path })
    T.eq(s:problem(), nil)
    T.eq(s.data.n, 1)
end)

T.test("T-06: un file dei capitoli guasto sale alla Libreria", function()
    local dir = T.tmpdir("t06-chapters")
    local lib = new_library(dir)
    local key = lib:upsert({ source = "mangaworld", id = "1/x", title = "X" }).key
    lib:add(key)
    lib:set_chapters(key, sample_chapters())
    T.ok(lib:save())
    T.ok(fs.write_atomic(lib:_chapter_path(key), "return { rotto"))
    lib = new_library(dir)
    T.eq(lib:chapter_problems()[key], nil, "i file dei capitoli si aprono quando servono")
    lib:peek_chapter_data(key)
    T.eq(lib:chapter_problems()[key], "reset", "illeggibile e senza backup")
    lib:chapter_data(key)
    T.eq(lib:chapter_problems()[key], "reset", "riportato una volta per serie")
end)

T.test("C4: la verifica dei file non apre i capitoli delle serie a posto", function()
    local dir = T.tmpdir("c4")
    local lib = new_library(dir)
    local keys = {}
    for i = 1, 3 do
        local key = lib:upsert({ source = "mangaworld", id = i .. "/a", title = "S" .. i }).key
        lib:set_chapters(key, sample_chapters())
        fs.write_atomic(dir .. "/" .. i .. ".cbz", "PK")
        lib:set_download(key, "c1", { path = dir .. "/" .. i .. ".cbz", temporary = i == 3 or nil })
        keys[i] = key
    end
    T.ok(lib:save())
    local again = new_library(dir)
    T.eq(again:verify_files(), 0)
    T.eq(next(again.chapter_stores), nil, "nessun elenco di capitoli in memoria")
    os.remove(dir .. "/2.cbz")
    T.eq(again:verify_files(), 1)
    T.eq(again:get(keys[2]).missing_count, 1)
    T.eq(again.chapter_stores[keys[1]], nil, "solo la serie cambiata")
    T.eq(again:verify_files(), 0)
    fs.write_atomic(dir .. "/2.cbz", "PK")
    T.eq(again:verify_files(), 1, "il file è tornato")
    T.eq(again:get(keys[2]).downloaded_count, 1)
end)
