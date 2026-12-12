-- v0.10.0: regola unica di "Continua", capitoli nuovi per capitolo, migrazione.
local T = require("t")
local Library = require("tascabile/storage/library")
local Resume = require("tascabile/ui/resume")
local fs = require("tascabile/util/fs")
local model = require("tascabile/core/model")
local serialize = require("tascabile/util/serialize")

-- 1..n plus an extra "181.5" between 181 and 182 (so "next" is not number + 1)
local function chapters(n, extra)
    local list = {}
    for i = 1, n do
        list[#list + 1] = { id = "c" .. i, label = "Capitolo " .. i, number = i, date = i }
        if extra and i == 181 then
            list[#list + 1] = { id = "c181.5", label = "Capitolo 181.5", number = 181.5, date = i }
        end
    end
    return model.normalize_chapters(list, "asc", "manga")
end

local function new_library(name)
    local clock = { t = 1000 }
    local dir = T.tmpdir(name)
    return Library.open(dir, { clock = function() return clock.t end }), clock, dir
end

local function series(lib, list)
    local key = lib:upsert({ source = "mangaworld", id = "1/berserk", title = "Berserk", kind = "manga", status = "In corso" }).key
    lib:add(key)
    lib:set_chapters(key, list)
    return key
end

T.test("Continua: dal 181 al successivo per ID e ordine, senza segnare i precedenti", function()
    local lib, clock = new_library("resume-181")
    local key = series(lib, chapters(200, true))
    local r = lib:resume(key)
    T.eq(r.action, "start")
    T.eq(r.chapter.id, "c1")
    T.eq(Resume.describe(r, lib:get(key)).text, "Inizia · Cap. 1")

    clock.t = 2000
    lib:set_progress(key, "c181", 2, 20)
    r = lib:resume(key)
    T.eq(r.action, "resume")
    T.eq(r.chapter.id, "c181")
    T.eq(Resume.describe(r, lib:get(key)).text, "Riprendi · Cap. 181 · 10%")

    lib:set_progress(key, "c181", 20, 20)
    r = lib:resume(key)
    T.eq(r.action, "next")
    T.eq(r.chapter.id, "c181.5", "il successivo nell'ordine della fonte, non 181 + 1")
    T.eq(Resume.describe(r, lib:get(key)).text, "Leggi il successivo · Cap. 181.5")
    T.eq(lib:is_read(key, "c1"), false, "i capitoli precedenti non diventano letti")
    T.eq(lib:is_read(key, "c180"), false)
    T.eq(lib:get(key).unread_count, 200, "solo il 181 è letto")
    T.eq(lib:resume(key).chapter.id ~= "c1", true, "mai di nuovo al capitolo 1")
end)

T.test("Continua: in pari, serie completata, capitolo tolto dalla fonte", function()
    local lib = new_library("resume-edge")
    local key = series(lib, chapters(3))
    lib:set_progress(key, "c3", 10, 10)
    local r = lib:resume(key)
    T.eq(r.action, "caught_up")
    local info = Resume.describe(r, lib:get(key))
    T.eq(info.text, "Sei in pari")
    T.eq(info.enabled, false)
    lib:upsert({ source = "mangaworld", id = "1/berserk", status = "Completato" })
    T.eq(Resume.describe(lib:resume(key), lib:get(key)).text, "Serie completata")

    -- unfinished chapter removed by the source (not downloaded): next after its place
    local lib2 = new_library("resume-dropped")
    local key2 = series(lib2, chapters(200, true))
    lib2:set_progress(key2, "c181", 3, 20)
    local without = {}
    for _, ch in ipairs(chapters(200, true)) do
        if ch.id ~= "c181" then without[#without + 1] = { id = ch.id, label = ch.label, number = ch.number } end
    end
    lib2:set_chapters(key2, model.normalize_chapters(without, "asc", "manga"))
    r = lib2:resume(key2)
    T.eq(r.action, "next")
    T.eq(r.chapter.id, "c181.5", "posizionato per numero, nessun capitolo saltato")

    -- without numbers: by its old position (the chapter now in its place comes next)
    local lib3 = new_library("resume-dropped-order")
    local plain = {}
    for i = 1, 5 do plain[i] = { id = "x" .. i, label = "Speciale " .. i } end
    local key3 = series(lib3, model.normalize_chapters(plain, "asc", "manga"))
    lib3:set_progress(key3, "x3", 1, 9)
    table.remove(plain, 3)
    local copy = {}
    for i, ch in ipairs(plain) do copy[i] = { id = ch.id, label = ch.label } end
    lib3:set_chapters(key3, model.normalize_chapters(copy, "asc", "manga"))
    T.eq(lib3:resume(key3).chapter.id, "x4")

    -- no chapters at all
    local lib4 = new_library("resume-empty")
    local key4 = lib4:upsert({ source = "mangaworld", id = "9/x", title = "Vuoto" }).key
    T.eq(lib4:resume(key4), nil)
    T.eq(Resume.describe(nil).enabled, false)
end)

T.test("Continua: segnato letto solo l'ultimo capitolo, il pulsante va al primo non letto", function()
    local lib = new_library("resume-marked-last")
    local key = series(lib, chapters(6))
    lib:set_read(key, "c6", true)
    local r = lib:resume(key)
    T.eq(r.action, "unread")
    T.eq(r.chapter.id, "c1", "il primo non letto, non «Sei in pari»")
    local info = Resume.describe(r, lib:get(key))
    T.eq(info.text, "Primo non letto · Cap. 1")
    T.eq(info.enabled, true)
    -- 1-3 marked too: the 4th
    for i = 1, 3 do lib:set_read(key, "c" .. i, true) end
    T.eq(lib:resume(key).chapter.id, "c4")
    -- everything marked: caught up
    for i = 4, 5 do lib:set_read(key, "c" .. i, true) end
    T.eq(lib:resume(key).action, "caught_up")
    -- a reading of the last chapter (not a mark) keeps «Sei in pari»: never back to 1
    local lib2 = new_library("resume-read-last")
    local key2 = series(lib2, chapters(6))
    lib2:set_progress(key2, "c6", 10, 10)
    T.eq(lib2:resume(key2).action, "caught_up")
end)

T.test("Continua: etichette brevi dei capitoli", function()
    T.eq(Resume.short_label("Capitolo 181"), "Cap. 181")
    T.eq(Resume.short_label("Chapter 12.5"), "Cap. 12.5")
    T.eq(Resume.short_label("Issue 7"), "Numero 7", "lo stesso nome della scheda (text.chapter_label)")
    T.eq(Resume.short_label("Serie lunga di prova - Capitolo 003.cbz"), "Cap. 003", "senza l'estensione del file")
    T.eq(Resume.short_label("003.cbr"), "003")
    T.eq(Resume.short_label("#12"), "Numero 12")
    T.eq(Resume.short_label("Oneshot"), "Oneshot")
    T.eq(Resume.short_label("Manga di prova - Capitolo 002 (file danneggiato)"), "Cap. 002", "dopo il nome della serie")
    T.eq(Resume.short_label("Il capitolone"), "Il capitolone")
    T.eq(Resume.percent({ percent = 0.004 }), 1)
    T.eq(Resume.percent({ percent = 0 }), nil)
end)

T.test("Home: le serie completate o abbandonate escono da Continua ma restano in cronologia", function()
    local lib, clock = new_library("resume-home")
    local a = series(lib, chapters(5))
    local b = lib:upsert({ source = "weebcentral", id = "B", title = "Beta" }).key
    lib:add(b)
    lib:set_chapters(b, chapters(5))
    local c = lib:upsert({ source = "weebcentral", id = "C", title = "Gamma" }).key
    lib:add(c)
    lib:set_chapters(c, chapters(5))
    clock.t = 2000 lib:set_progress(a, "c2", 1, 10)
    clock.t = 2100 lib:set_progress(b, "c2", 1, 10)
    clock.t = 2200 lib:set_progress(c, "c2", 1, 10)
    lib:set_status(b, "completed")
    lib:set_status(c, "dropped")
    local cont = lib:continue_reading(10)
    T.eq(#cont, 1)
    T.eq(cont[1].key, a)
    T.eq(#lib:history(), 3, "la cronologia non cambia")
end)

T.test("Novità: per capitolo, non azzerate leggendo un capitolo vecchio, niente doppi conteggi", function()
    local lib = new_library("news")
    local key = series(lib, chapters(10))
    T.eq(lib:get(key).new_chapters, nil, "il primo elenco non è una novità")
    local more = chapters(12)
    T.eq(lib:set_chapters(key, more), 2)
    T.eq(lib:get(key).new_chapters, 2)
    T.eq(lib:is_new(key, "c11"), true)
    lib:set_progress(key, "c3", 1, 10)
    T.eq(lib:get(key).new_chapters, 2, "leggere un capitolo vecchio non toglie le novità")
    lib:set_progress(key, "c11", 1, 10)
    T.eq(lib:get(key).new_chapters, 1, "aprire un capitolo nuovo toglie solo quello")
    T.eq(lib:set_chapters(key, chapters(12)), 0, "aggiornamento ripetuto: nessun nuovo")
    T.eq(lib:get(key).new_chapters, 1)
    -- a chapter that disappears and comes back is not new again
    T.eq(lib:set_chapters(key, chapters(11)), 0)
    T.eq(lib:get(key).new_chapters, nil, "c12 tolto dalla fonte non è più una novità")
    T.eq(lib:set_chapters(key, chapters(12)), 0)
    T.eq(lib:get(key).new_chapters, nil)
    T.eq(lib:set_chapters(key, chapters(14)), 2)
    lib:set_read_upto(key, 13, true)
    T.eq(lib:get(key).new_chapters, 1, "segnati come letti fino al 13")
    lib:mark_new_seen(key)
    T.eq(lib:get(key).new_chapters, nil)
    T.eq(lib:is_read(key, "c14"), false, "visto non vuol dire letto")
end)

T.test("Novità: migrazione dallo schema 1 (contatore per serie) allo schema 2", function()
    local lib, _, dir = new_library("news-migrate")
    local key = series(lib, chapters(10))
    lib:set_read(key, "c10", true)
    lib:get(key).new_chapters = 2
    T.ok(lib:save())
    -- rewrite the chapter file as v0.9.x left it
    local path = lib:_chapter_path(key)
    local data = assert(serialize.decode(assert(fs.read(path))))
    data._schema, data.known, data.new = 1, nil, nil
    T.ok(fs.write_atomic(path, serialize.encode(data, false)))

    local again = Library.open(dir, { clock = function() return 3000 end })
    T.eq(again:get(key).new_chapters, 2, "il contatore resta")
    T.eq(again:is_new(key, "c9"), true, "i due più recenti non letti")
    T.eq(again:is_new(key, "c8"), true)
    T.eq(again:is_new(key, "c10"), false, "letto: non è nuovo")
    T.eq(again:is_new(key, "c7"), false)
    T.eq(again:get(key).unread_count, 9, "progressi e letti intatti")
    T.ok(again:save())
    local saved = assert(serialize.decode(assert(fs.read(path))))
    T.eq(saved._schema, 2)
    T.eq(saved.known.c1, true)
    T.eq(saved.new_from_count, nil)
    -- nothing new after the migration when the same list comes back
    T.eq(again:set_chapters(key, chapters(10)), 0)
    T.eq(again:get(key).new_chapters, 2)
end)
