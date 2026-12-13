-- Opere con più fonti (storage/works.lua): collegamento, letture per numero,
-- unione automatica per id AniList, scollegamento senza perdere dati.
local T = require("t")
local Library = require("tascabile/storage/library")
local model = require("tascabile/core/model")
local fs = require("tascabile/util/fs")

local function chapters(prefix, from, to)
    local list = {}
    for n = from, to do list[#list + 1] = { id = prefix .. n, label = "Capitolo " .. n, number = n } end
    return model.normalize_chapters(list, "asc", "manga")
end

local function new_library(name)
    local clock = { t = 1000 }
    local lib = Library.open(T.tmpdir(name), { clock = function() return clock.t end })
    return lib, clock
end

local function add_series(lib, source, id, lang, opts)
    opts = opts or {}
    local entry = lib:upsert({ source = source, id = id, title = opts.title or "Berserk", lang = lang,
        kind = opts.kind or "manga", anilist_id = opts.anilist_id })
    if opts.chapters then lib:set_chapters(entry.key, opts.chapters) end
    if opts.library then lib:add(entry.key) end
    return entry.key
end

T.test("Opere: collegare due fonti unisce le letture per numero", function()
    local lib = new_library("works-link")
    local mw = add_series(lib, "mangaworld", "1/berserk", "it", { chapters = chapters("mw", 1, 10), library = true })
    local wc = add_series(lib, "weebcentral", "W1", "en", { chapters = chapters("wc", 1, 12) })
    lib:set_read_upto(mw, 3, true)
    lib:set_read(wc, "wc7", true)
    T.ok(lib:link(mw, wc))
    T.eq(lib:primary_key(wc), mw, "la principale resta quella in Libreria")
    T.ok(lib:is_secondary(wc))
    for n = 1, 3 do T.ok(lib:is_read(wc, "wc" .. n), "letto su MangaWorld → letto su WeebCentral " .. n) end
    T.ok(lib:is_read(mw, "mw7"), "letto su WeebCentral → letto su MangaWorld")
    T.eq(lib:is_read(mw, "mw5"), false)
    T.eq(lib:work_progress(wc), 7, "capitolo più avanti su tutte le fonti")
    -- read on one source, read on the other
    lib:set_read(mw, "mw9", true)
    T.ok(lib:is_read(wc, "wc9"))
    -- unread is explicit and follows too
    lib:set_read(wc, "wc9", false)
    T.eq(lib:is_read(mw, "mw9"), false)
    -- the end of a chapter in the reader
    lib:set_progress(wc, "wc11", 20, 20)
    T.ok(lib:is_read(wc, "wc11"))
    T.eq(lib:work_progress(mw), 11)
    T.eq(#lib:members(mw), 2)
    T.eq(lib:members(wc)[1], mw, "la principale per prima")
end)

T.test("Opere: la Libreria mostra solo la principale; stato e preferito sono dell'opera", function()
    local lib = new_library("works-list")
    local mw = add_series(lib, "mangaworld", "1/berserk", "it", { chapters = chapters("mw", 1, 5), library = true })
    local wc = add_series(lib, "weebcentral", "W1", "en", { chapters = chapters("wc", 1, 5), library = true })
    lib:set_status(wc, "completed")
    lib:link(mw, wc)
    local list = lib:list("all")
    T.eq(#list, 1, "una sola voce per l'opera")
    T.eq(list[1].key, mw)
    T.eq(lib:get(mw).reading_status, "plan", "lo stato della principale vince")
    lib:set_status(wc, "reading")
    T.eq(lib:get(mw).reading_status, "reading", "stato cambiato dalla scheda di un'altra fonte")
    T.eq(lib:get(wc).reading_status, "reading", "copiato nelle altre fonti")
    lib:set_favorite(wc, true)
    T.ok(lib:get(mw).favorite)
    lib:create_collection("Seinen")
    lib:set_in_collection(wc, "Seinen", true)
    T.ok(lib:get(mw).collections.Seinen)
    T.eq(#lib:list("collection:Seinen"), 1)
    lib:remove(wc)
    T.eq(lib:get(mw).in_library, false, "togliere dalla Libreria toglie l'opera")
    T.eq(#lib:list("all"), 0)
end)

T.test("Opere: unione automatica con lo stesso id AniList (solo manga in Libreria)", function()
    local lib = new_library("works-auto")
    local mw = add_series(lib, "mangaworld", "1/berserk", "it",
        { chapters = chapters("mw", 1, 5), library = true, anilist_id = 30002 })
    lib:set_read_upto(mw, 2, true)
    -- found in the catalogue but not saved: no merge
    local wc = add_series(lib, "weebcentral", "W1", "en", { anilist_id = 30002 })
    T.eq(lib:work(wc), nil, "una serie solo aperta non si unisce")
    -- added to the Library: merged on its own
    lib:add(wc)
    T.ok(lib:work(wc), "aggiunta alla Libreria: unita da sola")
    T.eq(lib:primary_key(wc), mw)
    lib:set_chapters(wc, chapters("wc", 1, 8))
    T.ok(lib:is_read(wc, "wc2"), "capitoli elencati dopo: prendono le letture")
    -- a comic never
    local comic = add_series(lib, "readcomicsonline", "x", "en", { kind = "comic", anilist_id = 30002, library = true })
    T.eq(lib:work(comic), nil)
    -- the most recent reading decides the main source for two separate series
    local lib2, clock = new_library("works-auto2")
    local a = add_series(lib2, "mangaworld", "2/x", "it", { chapters = chapters("a", 1, 3), library = true })
    local b = add_series(lib2, "weebcentral", "W2", "en", { chapters = chapters("b", 1, 3), library = true })
    clock.t = 2000
    lib2:set_progress(b, "b1", 3, 10)
    lib2:upsert({ key = a, source = "mangaworld", id = "2/x", anilist_id = 7 })
    lib2:upsert({ key = b, source = "weebcentral", id = "W2", anilist_id = 7 })
    T.eq(lib2:primary_key(a), b, "la fonte letta più di recente diventa la principale")
end)

T.test("Opere: scollegare e cambiare principale non cancellano dati", function()
    local lib = new_library("works-unlink")
    local mw = add_series(lib, "mangaworld", "1/berserk", "it",
        { chapters = chapters("mw", 1, 5), library = true, anilist_id = 30002 })
    local wc = add_series(lib, "weebcentral", "W1", "en", { chapters = chapters("wc", 1, 5), anilist_id = 30002 })
    lib:link(mw, wc)
    lib:get(mw).tracking = { media = 30002 }
    lib:set_progress(wc, "wc2", 4, 10)
    T.ok(lib:make_primary(wc))
    T.eq(lib:primary_key(mw), wc)
    T.eq(lib:list("all")[1].key, wc, "la Libreria mostra la nuova principale")
    T.eq(lib:get(wc).tracking.media, 30002, "il tracciamento passa alla principale")
    T.eq(lib:get(mw).tracking, nil)
    -- unlink the main source: the other one takes its place
    T.ok(lib:unlink(wc))
    T.eq(lib:work(mw), nil, "rimasta una fonte: niente più opera")
    T.eq(lib:get(mw).in_library, true)
    T.eq(lib:get(mw).tracking.media, 30002)
    T.eq(lib:get(wc).in_library, false, "la fonte scollegata esce dalla Libreria")
    T.eq(lib:progress(wc, "wc2").page, 4, "i progressi restano")
    T.ok(lib:is_read(wc, "wc1") == false)
    -- no automatic merge again for a source unlinked by hand
    lib:add(wc)
    T.eq(lib:work(wc), nil, "scollegata a mano: non si riunisce da sola")
    -- an explicit link works again
    T.ok(lib:link(mw, wc))
    T.ok(lib:work(wc))
end)

T.test("Opere: Continua mostra l'opera una volta, con la fonte letta per ultima", function()
    local lib, clock = new_library("works-continue")
    local mw = add_series(lib, "mangaworld", "1/berserk", "it", { chapters = chapters("mw", 1, 5), library = true })
    local wc = add_series(lib, "weebcentral", "W1", "en", { chapters = chapters("wc", 1, 5) })
    lib:link(mw, wc)
    lib:set_progress(mw, "mw1", 2, 10)
    clock.t = 3000
    lib:set_progress(wc, "wc2", 2, 10)
    local cont = lib:continue_reading(10)
    T.eq(#cont, 1)
    T.eq(cont[1].key, wc)
end)

T.test("Opere: salvate, riaperte e nel backup", function()
    local dir = T.tmpdir("works-save")
    local lib = Library.open(dir)
    local mw = add_series(lib, "mangaworld", "1/berserk", "it", { chapters = chapters("mw", 1, 3), library = true })
    local wc = add_series(lib, "weebcentral", "W1", "en", { chapters = chapters("wc", 1, 3) })
    lib:link(mw, wc)
    lib:set_read(mw, "mw1", true)
    T.ok(lib:save())
    local again = Library.open(dir)
    T.eq(again:primary_key(wc), mw)
    T.ok(again:is_read(wc, "wc1"))
    local path = dir .. "/backup.lua"
    T.ok(again:backup_to(path))
    T.ok(again:restore_from(path))
    T.eq(again:primary_key(wc), mw, "l'opera torna con il ripristino")
    T.ok(fs.is_file(path))
end)

T.test("Opere: AniList in avanti segna letti fino al numero su tutte le fonti", function()
    local lib = new_library("works-upto")
    local mw = add_series(lib, "mangaworld", "1/berserk", "it", { chapters = chapters("mw", 1, 6), library = true })
    local wc = add_series(lib, "weebcentral", "W1", "en", { chapters = chapters("wc", 1, 8) })
    lib:link(mw, wc)
    local events = {}
    lib:on_event(function(kind, key) events[#events + 1] = kind .. ":" .. key end)
    T.ok(lib:mark_read_upto_number(mw, 7))
    T.ok(lib:is_read(mw, "mw6"))
    T.ok(lib:is_read(wc, "wc7"))
    T.eq(lib:is_read(wc, "wc8"), false)
    T.eq(lib:work_progress(mw), 7)
    lib:set_read(mw, "mw1", false)
    T.contains(table.concat(events, " "), "read:" .. mw)
end)

T.test("Fonti: id AniList dalla scheda di MangaWorld e di WeebCentral", function()
    local MangaWorld = require("tascabile/sources/mangaworld")
    local s = MangaWorld.parse_series(T.fixture("mangaworld/detail-berserk-2026-11.html"), "2278/berserk")
    T.eq(s.anilist_id, 30002)
    local WeebCentral = require("tascabile/sources/weebcentral")
    local w = WeebCentral.parse_series(T.fixture("weebcentral/detail-berserk-2026-11.html"), "01J76XY7E9FNDZ1DBBM6PBJPFK")
    T.eq(w.anilist_id, 30002)
end)

T.test("Unione automatica: una serie di una fonte tolta (MangaDot) non torna principale", function()
    -- (was in test_source_move, removed in 0.39.0 with the move: the merge rule stays)
    local lib, clock = new_library("works-gone-primary")
    local md = lib:upsert({ source = "mangadot", id = "501", title = "Lanterna del Porto", lang = "en", kind = "manga",
        anilist_id = 424242 }).key
    lib:set_chapters(md, model.normalize_chapters({ { id = "u1", number = 1 }, { id = "u2", number = 2 } }, "asc", "manga"))
    lib:add(md)
    clock.t = 5000
    lib:set_progress(md, "u2", 1, 10) -- MangaDot read more recently
    clock.t = 6000
    local at = lib:upsert({ source = "atsu", id = "aB3dE", title = "Lanterna del Porto", lang = "en", kind = "manga",
        anilist_id = 424242 }).key
    lib:add(at)
    T.eq(lib:primary_key(md), at, "la fonte esistente vince su quella tolta")
end)

-- 0.39.2 (revisione della 0.39.0, P1, P3, P5): a series of a source that is gone
local function mangadot_reading(lib, clock)
    local md = lib:upsert({ source = "mangadot", id = "501", title = "Lanterna del Porto", lang = "en", kind = "manga",
        anilist_id = 424242 }).key
    lib:set_chapters(md, model.normalize_chapters({ { id = "u1", number = 1 }, { id = "u2", number = 2 },
        { id = "u3", number = 3 } }, "asc", "manga"))
    lib:add(md)
    lib:set_status(md, "reading")
    lib:set_favorite(md, true)
    lib:get(md).tracking = { service = "anilist", id = 424242 }
    lib:set_read(md, "u1", true)
    clock.t = 5000
    lib:set_progress(md, "u2", 7, 20) -- chapter 2 in progress, page 7 of 20
    return md
end

local function atsu_series(lib)
    local at = lib:upsert({ source = "atsu", id = "aB3dE", title = "Lanterna del Porto", lang = "en", kind = "manga",
        anilist_id = 424242 }).key
    lib:set_chapters(at, model.normalize_chapters({ { id = "a1", number = 1 }, { id = "a2", number = 2 },
        { id = "a3", number = 3 }, { id = "a4", number = 4 } }, "asc", "manga"))
    return at
end

T.test("Collegare una fonte a una serie MangaDot: la nuova diventa principale e riprende dal capitolo giusto", function()
    local lib, clock = new_library("works-gone-link")
    local md = mangadot_reading(lib, clock)
    clock.t = 6000
    local at = atsu_series(lib)
    assert(lib:link(md, at)) -- as «Gestisci fonti» does: no primary chosen
    T.eq(lib:primary_key(md), at, "la fonte che c'è diventa principale")
    local e = lib:get(at)
    T.eq(e.in_library, true, "in Libreria")
    T.eq(e.reading_status, "reading", "con lo stato di MangaDot")
    T.eq(e.favorite, true)
    T.eq(e.tracking and e.tracking.id, 424242, "il tracciamento passa alla nuova")
    T.eq(lib:get(md).tracking, nil)
    T.eq(e.last_chapter and e.last_chapter.id, "a2", "capitolo in corso per numero")
    T.eq(e.last_chapter.page, 7)
    local p = lib:progress(at, "a2")
    T.eq(p and p.page, 7, "pagina del capitolo in corso")
    T.ok(lib:is_read(at, "a1"), "letture per numero")
    -- «Continua a leggere» shows the new entry, and resumes chapter 2 on Atsumaru
    local list = lib:continue_reading(10)
    T.eq(#list, 1)
    T.eq(list[1].key, at, "Continua a leggere riprende dalla voce Atsumaru")
    local r = lib:resume(list[1].key)
    T.eq(r.action, "resume")
    T.eq(r.chapter.id, "a2", "al capitolo giusto")
    -- MangaDot keeps its data as a secondary source
    T.eq(lib:get(md).anilist_id, 424242)
    T.ok(lib:is_read(md, "u1"))
end)

T.test("Unione automatica in un'opera con MangaDot principale: MangaDot non resta principale (P5)", function()
    local lib, clock = new_library("works-gone-work")
    local md = mangadot_reading(lib, clock)
    local mw = lib:upsert({ source = "mangaworld", id = "1/lanterna", title = "Lanterna del Porto", lang = "it",
        kind = "manga" }).key
    lib:set_chapters(mw, model.normalize_chapters({ { id = "m1", number = 1 } }, "asc", "manga"))
    -- a work linked before 12/12/2026, with MangaDot as primary
    local works = lib:_works()
    works.w9 = { primary = md, members = { md, mw } }
    lib:get(md).work, lib:get(mw).work = "w9", "w9"
    clock.t = 6000
    local at = atsu_series(lib)
    lib:add(at) -- same AniList id: joins the work by itself
    local primary = lib:primary_key(md)
    T.ok(primary ~= md, "MangaDot non è più principale: " .. tostring(primary))
    T.eq(lib:get(primary).reading_status, "reading", "lo stato passa alla nuova principale")
    T.eq(#lib:members(md), 3)
end)

T.test("Continua a leggere: le voci spostate (moved_to) e quelle di fonti tolte in un'opera (P3)", function()
    local lib, clock = new_library("works-moved-to")
    -- a library moved by 0.31–0.38: the old MangaDot entry points to the new one
    local old = lib:upsert({ source = "mangadot", id = "7", title = "Vecchia", lang = "en", kind = "manga" }).key
    lib:set_chapters(old, model.normalize_chapters({ { id = "o1", number = 1 } }, "asc", "manga"))
    local new = lib:upsert({ source = "atsu", id = "N7", title = "Vecchia", lang = "en", kind = "manga" }).key
    lib:set_chapters(new, model.normalize_chapters({ { id = "n1", number = 1 } }, "asc", "manga"))
    clock.t = 3000
    lib:set_progress(old, "o1", 2, 10)
    clock.t = 3500
    lib:set_progress(new, "n1", 3, 10)
    lib:get(old).moved_to = new
    local keys = {}
    for _, e in ipairs(lib:continue_reading(10)) do keys[#keys + 1] = e.key end
    T.same(keys, { new }, "la voce spostata non compare")
    -- moved_to pointing to a series that is not there any more: the old entry is back
    lib:get(old).moved_to = "atsu:sparita"
    keys = {}
    for _, e in ipairs(lib:continue_reading(10)) do keys[#keys + 1] = e.key end
    table.sort(keys)
    T.same(keys, { new, old }, "con moved_to verso una serie sparita torna")
end)

T.test("Collegare di nuovo una fonte già nell'opera di una MangaDot principale: diventa principale", function()
    local lib, clock = new_library("works-gone-same")
    local md = mangadot_reading(lib, clock)
    local at = atsu_series(lib)
    -- an old work, linked before 12/12/2026, with MangaDot as primary and Atsumaru in it
    local works = lib:_works()
    works.w5 = { primary = md, members = { md, at } }
    lib:get(md).work, lib:get(at).work = "w5", "w5"
    assert(lib:link(md, at))
    T.eq(lib:primary_key(md), at, "la fonte che c'è diventa principale")
    T.eq(lib:get(at).last_chapter and lib:get(at).last_chapter.id, "a2")
end)

-- 0.39.3 (revisione della 0.39.2)
T.test("Collegamento a MangaDot: la lettura propria della nuova fonte non torna mai indietro (Q1)", function()
    -- Atsumaru read later, further on: stays at a4 page 3
    local lib, clock = new_library("works-q1-later")
    local md = mangadot_reading(lib, clock)
    local at = atsu_series(lib)
    clock.t = 8000
    lib:set_progress(at, "a4", 3, 20)
    assert(lib:link(md, at))
    T.eq(lib:primary_key(md), at)
    T.eq(lib:get(at).last_chapter.id, "a4", "resta al capitolo 4")
    T.eq(lib:get(at).last_chapter.page, 3, "alla sua pagina")
    -- Atsumaru read later at a lower chapter (a re-read): its own reading wins
    lib, clock = new_library("works-q1-reread")
    md = mangadot_reading(lib, clock)
    at = atsu_series(lib)
    clock.t = 8000
    lib:set_progress(at, "a1", 5, 20)
    assert(lib:link(md, at))
    T.eq(lib:get(at).last_chapter.id, "a1", "la lettura più recente di Atsumaru resta")
    -- Atsumaru further on but read earlier: never backwards by number
    lib, clock = new_library("works-q1-further")
    at = atsu_series(lib)
    clock.t = 3000
    lib:set_progress(at, "a3", 2, 20)
    md = mangadot_reading(lib, clock)
    assert(lib:link(md, at))
    T.eq(lib:get(at).last_chapter.id, "a3", "più avanti per numero: resta")
end)

T.test("Collegamento a MangaDot: il capitolo in corso manca nella nuova fonte, si prende il più vicino sotto (Q2)", function()
    local lib, clock = new_library("works-q2-missing")
    local md = add_series(lib, "mangadot", "77", "en", { anilist_id = 99, library = true, chapters = chapters("u", 1, 12) })
    lib:set_status(md, "reading")
    for n = 1, 11 do lib:set_read(md, "u" .. n, true) end
    clock.t = 5000
    lib:set_progress(md, "u12", 4, 20)
    local at = add_series(lib, "atsu", "Q2", "en", { anilist_id = 99, chapters = chapters("a", 1, 10) })
    assert(lib:link(md, at))
    T.eq(lib:get(at).last_chapter.id, "a10", "il più vicino sotto il 12")
    T.eq(lib:get(at).last_chapter.page, nil, "senza la pagina di un altro capitolo")
    local list = lib:continue_reading(5)
    T.eq(list[1] and list[1].key, at, "Continua a leggere: Atsumaru")
    T.eq(lib:resume(at).action, "caught_up", "Atsumaru non ha ancora il 12")
end)

T.test("Unione automatica senza opera: Atsumaru principale prende il capitolo in corso di MangaDot (Q2)", function()
    local lib, clock = new_library("works-q2-auto")
    local md = mangadot_reading(lib, clock)
    clock.t = 6000
    local at = atsu_series(lib)
    lib:add(at) -- same AniList id, no work yet
    T.eq(lib:primary_key(md), at)
    T.eq(lib:get(at).last_chapter and lib:get(at).last_chapter.id, "a2")
    local list = lib:continue_reading(5)
    T.eq(list[1] and list[1].key, at)
end)

T.test("Opere collegate nella 0.39.0–0.39.1: si sistemano all'apertura, e Continua a leggere non mostra MangaDot (Q2)", function()
    -- «Rendi principale» in 0.39.1: Atsumaru primary without the chapter in progress
    local lib, clock = new_library("works-q2-old")
    local md = mangadot_reading(lib, clock)
    local at = atsu_series(lib)
    lib:_works().w3 = { primary = at, members = { md, at } }
    lib:get(md).work, lib:get(at).work = "w3", "w3"
    local list = lib:continue_reading(5)
    T.eq(list[1] and list[1].key, at, "già prima di sistemare: la principale al posto di MangaDot")
    lib:settle_gone_works()
    T.eq(lib:get(at).last_chapter and lib:get(at).last_chapter.id, "a2", "all'apertura: capitolo in corso")
    T.eq(lib:get(at).last_chapter.page, 7)
    -- linked in 0.39.0: MangaDot still primary
    lib, clock = new_library("works-q2-old-md")
    md = mangadot_reading(lib, clock)
    at = atsu_series(lib)
    lib:_works().w4 = { primary = md, members = { md, at } }
    lib:get(md).work, lib:get(at).work = "w4", "w4"
    lib:settle_gone_works()
    T.eq(lib:primary_key(md), at, "MangaDot lascia il posto ad Atsumaru")
    T.eq(lib:get(at).reading_status, "reading")
    T.eq(lib:get(at).last_chapter and lib:get(at).last_chapter.id, "a2")
    -- nothing to do in a work without sources that are gone
    local before = lib:primary_key(at)
    lib:settle_gone_works()
    T.eq(lib:primary_key(at), before)
end)

T.test("Una fonte che non si carica per un errore non è «tolta»: la principale non si sposta (Q3)", function()
    local Registry = require("tascabile/sources/registry")
    T.eq(Registry.retired("mangadot"), true)
    T.eq(Registry.retired("weebcentral"), false, "una fonte che c'è")
    T.eq(Registry.retired("fonte-futura"), false, "una fonte sconosciuta non è tolta")
    local lib = new_library("works-q3")
    local fut = add_series(lib, "fonte-futura", "1", "en", { anilist_id = 5, library = true, chapters = chapters("f", 1, 2) })
    local at = add_series(lib, "atsu", "F", "en", { anilist_id = 6, chapters = chapters("a", 1, 2) })
    assert(lib:link(fut, at))
    T.eq(lib:primary_key(fut), fut, "una fonte sconosciuta resta principale")
end)

T.test("Registro: una fonte rotta si salta, le altre restano e la principale non cambia (0.39.4)", function()
    local Registry = require("tascabile/sources/registry")
    local name = Registry.MODULES[3]
    local real = package.loaded[name]
    local saved = {
        registry = package.loaded["tascabile/sources/registry"],
        context = package.loaded["tascabile/core/context"],
    }
    -- a fresh registry and Context; the module fails at every require, as a broken file
    -- does in LuaJIT (the failed require is remembered)
    package.loaded["tascabile/sources/registry"] = nil
    package.loaded["tascabile/core/context"] = nil
    package.loaded[name] = nil
    package.preload[name] = function() error("file rotto") end
    local saved_logger, warned = package.loaded.logger, 0
    package.loaded.logger = { warn = function() warned = warned + 1 end, info = function() end,
        dbg = function() end, err = function() end }
    local root = T.tmpdir("works-broken-source")
    local ok, err = pcall(function()
        local R = require("tascabile/sources/registry")
        T.eq(#R.definitions(), #Registry.MODULES - 1, "le altre fonti ci sono")
        T.eq(#R.definitions(), #Registry.MODULES - 1, "anche alla seconda chiamata")
        T.ok(R.definition("atsu"), "Atsumaru si usa")
        T.eq(R.gone("atsu"), nil)
        T.eq(R.retired(real.id), false, "la fonte rotta non è «tolta»")
        T.eq(warned, 1, "scritta nel log una volta")
        -- 0.40.0 (P2): said as «not loaded», with its name, and no invitation to unlink
        T.eq(R.unloaded(real.id), true)
        T.eq(R.unloaded("atsu"), false)
        local g = R.gone(real.id)
        T.eq(g and g.name, "WeebCentral", "il nome della fonte, non l'id")
        T.eq(g.status, "non caricata")
        local said = R.gone_message(real.id)
        T.ok(said:find("non si è caricata", 1, true) and said:find("riavvia", 1, true), said)
        T.ok(not said:find("Gestisci fonti", 1, true) and not said:find("toglila", 1, true), "niente invito a scollegare")
        T.eq(R.gone("mangadot").status, "non più disponibile")
        -- Tascabile opens, and a work whose primary is the broken source keeps it
        local lib = Library.open(root .. "/tascabile/library")
        local wc = add_series(lib, real.id, "rotta", "en", { library = true, chapters = chapters("w", 1, 2) })
        local at = add_series(lib, "atsu", "R", "en", { chapters = chapters("a", 1, 2) })
        assert(lib:link(wc, at))
        lib:save()
        local Context = require("tascabile/core/context")
        local opts = { data_dir = root .. "/tascabile", download_dir = root .. "/Tascabile", transport = T.fake_transport({}) }
        local ctx = Context.new(opts)
        T.eq(ctx.library:primary_key(at), wc, "la principale resta la fonte rotta")
        local ctx2 = Context.new(opts)
        T.ok(ctx2.library, "si apre anche una seconda volta")
        -- 0.40.0 (P1): a download of the broken source fails as «missing», a MangaDot one as gone
        local md = ctx2.library:upsert({ source = "mangadot", id = "q", title = "Q", kind = "manga", lang = "en" }).key
        ctx2.library:set_chapters(md, chapters("u", 1, 1))
        ctx2.library:save()
        ctx2.queue:enqueue(wc, { "w1" })
        ctx2.queue:enqueue(md, { "u1" })
        local job, mjob = ctx2.queue:find(wc, "w1"), ctx2.queue:find(md, "u1")
        T.eq(job.state, "failed")
        T.eq(job.error_kind, "source_missing")
        T.ok(job.error:find("non si è caricata", 1, true), job.error)
        T.eq(mjob.state, "failed")
        T.eq(mjob.error_kind, nil, "MangaDot: tolta davvero")
        ctx2.queue:start()
        T.eq(ctx2.queue:find(wc, "w1").state, "failed", "nella stessa sessione resta fermo")
        ctx2.queue:save()
        -- «Continua a leggere»: a MangaDot entry of that work does not take the place of the
        -- primary just because the primary did not load
        local lib2 = ctx2.library
        local mdw = lib2:upsert({ source = "mangadot", id = "w", title = "W", kind = "manga", lang = "en" }).key
        lib2:set_chapters(mdw, chapters("x", 1, 2))
        lib2:set_progress(mdw, "x1", 2, 10)
        local wid = lib2:get(wc).work
        table.insert(lib2:_works()[wid].members, mdw)
        lib2:get(mdw).work = wid
        local cont = lib2:continue_reading(5)
        T.eq(cont[1] and cont[1].key, wc, "la principale, non la voce MangaDot")
    end)
    package.loaded.logger = saved_logger
    package.preload[name] = nil
    package.loaded[name] = real
    package.loaded["tascabile/sources/registry"] = saved.registry
    package.loaded["tascabile/core/context"] = saved.context
    assert(ok, err)
    -- a restart with the file repaired: the download goes back in the queue by itself
    local fixed = require("tascabile/core/context").new({ data_dir = root .. "/tascabile",
        download_dir = root .. "/Tascabile", transport = T.fake_transport({}) })
    local wc_key
    for _, job in ipairs(fixed.queue:jobs()) do
        if job.key:find("^" .. real.id .. ":") then wc_key = job.key end
    end
    -- at the queue's start (paused, so nothing is downloaded here)
    fixed.queue:pause()
    fixed.queue:start()
    T.eq(fixed.queue:find(wc_key, "w1").state, "queued", "di nuovo in coda, senza «Riprova»")
    T.eq(fixed.queue:find(wc_key, "w1").error, nil)
    local md_job
    for _, job in ipairs(fixed.queue:jobs()) do if job.key:find("^mangadot:") then md_job = job end end
    T.eq(md_job.state, "failed", "il download MangaDot resta fallito")
end)

T.test("Opere con MangaDot già sistemate: alla riapertura niente da salvare, nessun file dei capitoli aperto (0.39.4)", function()
    local dir = T.tmpdir("works-settle-twice")
    local clock = { t = 1000 }
    local lib = Library.open(dir, { clock = function() return clock.t end })
    -- the chapter in progress (12) is not on Atsumaru: the nearest below, every time
    local md = add_series(lib, "mangadot", "s2", "en", { library = true, chapters = chapters("u", 1, 12) })
    clock.t = 5000
    lib:set_progress(md, "u12", 4, 20)
    local at = add_series(lib, "atsu", "S2", "en", { chapters = chapters("a", 1, 10) })
    lib:_works().w2 = { primary = md, members = { md, at } }
    lib:get(md).work, lib:get(at).work = "w2", "w2"
    lib:settle_gone_works()
    T.eq(lib:get(at).last_chapter.id, "a10")
    lib:save()
    lib:settle_gone_works()
    T.eq(lib.store.dirty, false, "seconda volta: l'indice non cambia")
    for key, store in pairs(lib.chapter_stores) do T.ok(not store.dirty, "capitoli di " .. key .. " non da salvare") end
    -- a new opening: nothing opened for writing, nothing to save
    local again = Library.open(dir, { clock = function() return clock.t end })
    again:settle_gone_works()
    T.eq(again.store.dirty, false, "riapertura: l'indice non cambia")
    T.eq(next(again.chapter_stores), nil, "nessun file dei capitoli tenuto aperto")
end)

T.test("Libreria scritta da una versione più recente: le opere con MangaDot non si toccano (0.39.4)", function()
    local root = T.tmpdir("works-settle-readonly")
    local lib = Library.open(root .. "/tascabile/library")
    local md = add_series(lib, "mangadot", "ro", "en", { library = true, chapters = chapters("u", 1, 3) })
    lib:set_progress(md, "u2", 7, 20)
    local at = add_series(lib, "atsu", "RO", "en", { chapters = chapters("a", 1, 3) })
    lib:_works().w1 = { primary = md, members = { md, at } }
    lib:get(md).work, lib:get(at).work = "w1", "w1"
    lib.store:mark_dirty()
    lib:save()
    local path = root .. "/tascabile/library/library.lua"
    local f = assert(io.open(path, "rb"))
    local text = f:read("*a")
    f:close()
    local newer, n = text:gsub("_schema%s*=%s*%d+", "_schema=999", 1)
    assert(n == 1, "campo _schema")
    f = assert(io.open(path, "wb"))
    f:write(newer)
    f:close()
    local Context = require("tascabile/core/context")
    local ctx = Context.new({ data_dir = root .. "/tascabile", download_dir = root .. "/Tascabile",
        transport = T.fake_transport({}) })
    T.eq(ctx.library.store.read_only, true)
    T.eq(ctx.library:primary_key(at), md, "nessuno spostamento in memoria")
    T.eq(ctx.library:get(at).last_chapter, nil, "niente capitolo copiato")
end)

T.test("Scollegare la principale: passa a una fonte attiva, non a MangaDot (Q6); «Scollega da AniList» passa con lei (Q5)", function()
    local lib, clock = new_library("works-q6")
    local md = mangadot_reading(lib, clock)
    lib:get(md).tracking = nil
    lib:get(md).tracking_off = true -- «Scollega da AniList» on MangaDot
    local at = atsu_series(lib)
    assert(lib:link(md, at))
    T.eq(lib:get(at).tracking_off, true, "la scelta passa alla nuova principale")
    T.eq(lib:get(md).tracking_off, nil)
    local mw = add_series(lib, "mangaworld", "q6", "it", { chapters = chapters("m", 1, 3) })
    assert(lib:link(at, mw))
    -- members: MangaDot first, then Atsumaru (primary), then MangaWorld
    lib:unlink(at)
    T.eq(lib:primary_key(md), mw, "MangaWorld, non MangaDot")
end)

T.test("Numeri di capitolo ripetuti: si prende quello nella stessa posizione (Q7)", function()
    local lib, clock = new_library("works-q7")
    local md = add_series(lib, "mangadot", "q7", "en", { anilist_id = 77, library = true })
    lib:set_chapters(md, model.normalize_chapters({ { id = "u1", number = 1 }, { id = "u2", number = 2 },
        { id = "v1", number = 1 }, { id = "v2", number = 2 } }, "asc", "manga"))
    clock.t = 5000
    lib:set_progress(md, "v2", 6, 20) -- the second «2»
    local at = add_series(lib, "atsu", "Q7", "en", { anilist_id = 77 })
    lib:set_chapters(at, model.normalize_chapters({ { id = "a1", number = 1 }, { id = "a2", number = 2 },
        { id = "b1", number = 1 }, { id = "b2", number = 2 } }, "asc", "manga"))
    assert(lib:link(md, at))
    T.eq(lib:get(at).last_chapter.id, "b2", "il secondo «2», non il primo")
end)

T.test("Collegare dalla pagina di Atsumaru una MangaDot già in un'opera: niente ripresa all'indietro; «Rendi principale» e «Scollega da AniList» (0.39.3)", function()
    -- MangaDot primary of a work with MangaWorld; Atsumaru re-read later at a1
    local lib, clock = new_library("works-other-side")
    local md = mangadot_reading(lib, clock)
    local mw = add_series(lib, "mangaworld", "os", "it", { chapters = chapters("m", 1, 3) })
    lib:_works().w7 = { primary = md, members = { md, mw } }
    lib:get(md).work, lib:get(mw).work = "w7", "w7"
    local at = atsu_series(lib)
    clock.t = 8000
    lib:set_progress(at, "a1", 5, 20)
    assert(lib:link(at, md)) -- from the Atsumaru side
    T.eq(lib:primary_key(md), at)
    T.eq(lib:get(at).last_chapter.id, "a1", "la lettura più recente di Atsumaru resta")
    -- «Rendi principale» of a source that is there, in a work whose primary is MangaDot
    lib, clock = new_library("works-make-primary")
    md = mangadot_reading(lib, clock)
    at = atsu_series(lib)
    lib:_works().w8 = { primary = md, members = { md, at } }
    lib:get(md).work, lib:get(at).work = "w8", "w8"
    lib:make_primary(at)
    T.eq(lib:get(at).last_chapter and lib:get(at).last_chapter.id, "a2", "prende il capitolo in corso")
    lib:make_primary(md)
    T.eq(lib:primary_key(md), at, "MangaDot non torna principale")
    -- «Scollega da AniList» on a secondary MangaDot entering a work
    lib, clock = new_library("works-off-merge")
    md = mangadot_reading(lib, clock)
    lib:get(md).tracking, lib:get(md).tracking_off = nil, true
    at = atsu_series(lib)
    assert(lib:link(at, md))
    T.eq(lib:get(at).tracking_off, true, "la scelta passa all'opera")
    T.eq(lib:get(md).tracking_off, nil)
end)

-- 0.40.0 (revisione della 0.39.4)
T.test("Sistemazione opera per opera: un errore rimette com'era solo quell'opera, le altre si sistemano (P3)", function()
    local lib = new_library("works-settle-atomic")
    local function pair(n)
        local md = add_series(lib, "mangadot", n, "en", { library = true, chapters = chapters("u" .. n .. "-", 1, 2) })
        lib:set_status(md, "reading")
        lib:get(md).tracking = { media = 70 + tonumber(n) }
        local at = add_series(lib, "atsu", "A" .. n, "en", { chapters = chapters("a" .. n .. "-", 1, 2) })
        lib:_works()["w" .. n] = { primary = md, members = { md, at } }
        lib:get(md).work, lib:get(at).work = "w" .. n, "w" .. n
        return md, at
    end
    local md1, at1 = pair("1")
    local md2, at2 = pair("2")
    local md3, at3 = pair("3")
    lib:get(md3).last_read_at = "ieri" -- a strange value in the index
    local bad = lib:_works().w1
    local real = lib._settle_gone
    lib._settle_gone = function(l, work, ...)
        if work == bad then
            -- half done, then an error
            l:get(at1).tracking, l:get(md1).tracking = l:get(md1).tracking, nil
            bad.primary = at1
            error("dato strano")
        end
        return real(l, work, ...)
    end
    local failed = lib:settle_gone_works()
    lib._settle_gone = nil
    T.eq(failed, 1)
    T.eq(lib:primary_key(md1), md1, "l'opera con l'errore torna com'era")
    T.eq(lib:_works().w1.primary, md1, "opera: principale ripristinata")
    T.same(lib:_works().w1.members, { md1, at1 }, "opera: membri ripristinati")
    T.eq(lib:get(md1).tracking and lib:get(md1).tracking.media, 71, "tracciamento al suo posto")
    T.eq(lib:get(at1).tracking, nil)
    T.eq(lib:primary_key(md2), at2, "le altre opere si sistemano")
    T.eq(lib:primary_key(md3), at3, "anche quella con una data strana")
end)

T.test("File dei capitoli danneggiato: riparato una volta, senza avviso a ogni apertura (P4)", function()
    local dir = T.tmpdir("works-peek-damaged")
    local lib = Library.open(dir)
    local key = add_series(lib, "atsu", "D", "en", { chapters = chapters("a", 1, 3) })
    lib:save()
    local path = lib:_chapter_path(key)
    os.remove(path .. ".bak")
    local f = assert(io.open(path, "wb"))
    f:write("return {{{ rotto")
    f:close()
    local again = Library.open(dir)
    again:peek_chapter_data(key)
    T.eq(again:chapter_problems()[key], "reset")
    T.ok(again.chapter_stores[key], "aperto davvero, per ripararlo")
    T.ok(fs.is_file(path .. ".corrupt"), "il file guasto è messo da parte, come dice l'avviso")
    again:save()
    local third = Library.open(dir)
    third:peek_chapter_data(key)
    T.eq(third:chapter_problems()[key], nil, "alla riapertura niente avviso")
end)

T.test("Context.new: un errore nella sistemazione delle opere non impedisce di aprire Tascabile (P5)", function()
    local root = T.tmpdir("works-settle-error")
    local saved_logger, warned = package.loaded.logger, {}
    package.loaded.logger = { warn = function(...) warned[#warned + 1] = table.concat({ ... }, " ") end,
        info = function() end, dbg = function() end, err = function() end }
    local real = Library.settle_gone_works
    Library.settle_gone_works = function() error("rotto") end
    local ok, ctx = pcall(require("tascabile/core/context").new, { data_dir = root .. "/tascabile",
        download_dir = root .. "/Tascabile", transport = T.fake_transport({}) })
    Library.settle_gone_works = real
    package.loaded.logger = saved_logger
    T.ok(ok, tostring(ctx))
    T.ok(ctx.library, "Tascabile si apre")
    local logged = false
    for _, line in ipairs(warned) do if line:find("non sistemate", 1, true) then logged = true end end
    T.ok(logged, "scritto nel log")
end)

T.test("Continua a leggere: una fonte non caricata resta quella mostrata, non la sostituisce un'altra dell'opera (0.40.1, Z7)", function()
    local lib, clock = new_library("works-continue-unloaded")
    local Registry = require("tascabile/sources/registry")
    local at = add_series(lib, "atsu", "C1", "en", { library = true, chapters = chapters("a", 1, 10) })
    local wc = add_series(lib, "weebcentral", "C1", "en", { chapters = chapters("w", 1, 10) })
    clock.t = 1000
    lib:set_progress(at, "a2", 3, 20)
    assert(lib:link(at, wc))
    T.eq(lib:primary_key(wc), at, "Atsumaru principale")
    clock.t = 2000
    lib:set_progress(wc, "w5", 4, 20)
    lib:get(at).last_read_at = 1500 -- read last on WeebCentral
    -- WeebCentral's file did not load: no definition, marked unloaded
    local real, real_def = Registry.unloaded, Registry.definition
    Registry.unloaded = function(id) return id == "weebcentral" end
    Registry.definition = function(id) if id ~= "weebcentral" then return real_def(id) end end
    local ok, err = pcall(function()
        T.ok(Registry.gone("weebcentral"), "WeebCentral non caricata")
        T.ok(not Registry.retired("weebcentral"), "ma non tolta")
        local list = lib:continue_reading(5)
        T.eq(#list, 1, "un'opera, una voce")
        T.eq(list[1].key, wc, "resta WeebCentral, letta per ultima")
    end)
    Registry.unloaded, Registry.definition = real, real_def
    assert(ok, err)
    -- a source taken out (MangaDot) is still replaced by the primary
    local md = add_series(lib, "mangadot", "C2", "en", { chapters = chapters("m", 1, 10) })
    local at2 = add_series(lib, "atsu", "C2", "en", { library = true, chapters = chapters("b", 1, 10) })
    clock.t = 3000
    lib:set_progress(at2, "b2", 3, 20)
    assert(lib:link(at2, md))
    clock.t = 4000
    lib:set_progress(md, "m5", 4, 20)
    lib:get(at2).last_read_at = 3000
    local keys = {}
    for _, e in ipairs(lib:continue_reading(5)) do keys[#keys + 1] = e.key end
    T.ok(table.concat(keys, ","):find(at2, 1, true), "MangaDot: al suo posto la principale")
    T.ok(not table.concat(keys, ","):find(md, 1, true))
end)
