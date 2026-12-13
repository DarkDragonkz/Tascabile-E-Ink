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
