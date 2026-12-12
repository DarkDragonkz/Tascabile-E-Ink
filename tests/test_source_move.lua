-- Spostamento delle serie di una fonte tolta (MangaDot) sulla fonte che la sostituisce
-- (Atsumaru): letture per numero, capitolo in corso, campi della Libreria, download
-- lasciati sotto la vecchia chiave, nessuna perdita di dati.
local T = require("t")
local Library = require("tascabile/storage/library")
local Move = require("tascabile/core/source_move")
local model = require("tascabile/core/model")

local function new_library(name)
    local clock = { t = 1000 }
    local lib = Library.open(T.tmpdir(name), { clock = function() return clock.t end })
    return lib, clock
end

local function chapters(ids)
    local list = {}
    for _, c in ipairs(ids) do list[#list + 1] = { id = c[1], number = c[2] } end
    return model.normalize_chapters(list, "asc", "manga")
end

local function mangadot(lib, id, title, opts)
    opts = opts or {}
    local key = lib:upsert({ source = "mangadot", id = id, title = title, lang = "en", kind = "manga",
        anilist_id = opts.anilist_id }).key
    lib:set_chapters(key, chapters(opts.chapters or { { "u1", 1 }, { "u2", 2 }, { "u25", 2.5 }, { "u3", 3 }, { "u4", 4 } }))
    if opts.library ~= false then lib:add(key) end
    return key
end

local function atsu_series(id, anilist_id)
    return {
        source = "atsu", id = id, key = "atsu:" .. id, title = "Lanterna del Porto", lang = "en", kind = "manga",
        anilist_id = anilist_id,
        chapters = chapters({ { "1", 1 }, { "2", 2 }, { "2.5", 2.5 }, { "3", 3 }, { "4", 4 }, { "5", 5 } }),
    }
end

T.test("Spostamento: le serie da spostare sono quelle MangaDot in Libreria o in un'opera", function()
    local lib = new_library("move-candidates")
    local a = mangadot(lib, "1", "Zeta", { anilist_id = 1 })
    local b = mangadot(lib, "2", "Alfa", { anilist_id = 2 })
    mangadot(lib, "3", "Solo vista", { library = false })
    local mw = lib:upsert({ source = "mangaworld", id = "9/x", title = "Gamma", lang = "it", kind = "manga" }).key
    lib:add(mw)
    local c = mangadot(lib, "4", "Gamma", { library = false })
    T.ok(lib:link(mw, c))
    local list = Move.candidates(lib, "mangadot")
    local keys = {}
    for _, e in ipairs(list) do keys[#keys + 1] = e.key end
    T.eq(table.concat(keys, ","), table.concat({ b, c, a }, ","), "in ordine di titolo; la serie solo vista no")
end)

T.test("Spostamento: MangaDot → Atsumaru con letture, capitolo in corso e Libreria", function()
    local lib, clock = new_library("move-main")
    local md = mangadot(lib, "501", "Lanterna del Porto", { anilist_id = 424242 })
    lib:set_status(md, "reading")
    lib:set_favorite(md, true)
    lib:create_collection("Mare")
    lib:set_in_collection(md, "Mare", true)
    lib:set_read(md, "u1", true)
    lib:set_read(md, "u2", true)
    lib:set_read(md, "u25", true)
    clock.t = 2000
    lib:set_progress(md, "u3", 4, 10)
    local cbz = T.tmpdir("move-cbz") .. "/1.cbz"
    local f = assert(io.open(cbz, "wb"))
    f:write("PK")
    f:close()
    T.ok(lib:set_download(md, "u1", { path = cbz, pages = 10, size = 2 }))
    local before = lib:get(md).added_at

    local new_key = assert(Move.move(lib, md, atsu_series("aB3dE", 424242)))
    T.eq(new_key, "atsu:aB3dE")
    local new, old = lib:get(new_key), lib:get(md)
    T.eq(new.in_library, true)
    T.eq(new.reading_status, "reading")
    T.eq(new.favorite, true)
    T.ok(new.collections.Mare, "le raccolte passano")
    T.eq(new.added_at, before, "la data di aggiunta resta")
    T.eq(new.anilist_id, 424242)
    for _, id in ipairs({ "1", "2", "2.5" }) do T.ok(lib:is_read(new_key, id), "letto per numero: " .. id) end
    T.eq(lib:is_read(new_key, "3"), false)
    T.eq(lib:progress(new_key, "3").page, 4, "il capitolo in corso passa con la sua pagina")
    local resume = lib:resume(new_key)
    T.eq(resume.action, "resume")
    T.eq(resume.chapter.id, "3")
    T.eq(new.last_read_at, 2000)

    -- the old entry keeps everything, outside the Library and outside any work
    T.eq(old.in_library, false)
    T.eq(old.unlinked, true)
    T.eq(lib:work(new_key), nil, "una sola fonte rimasta: nessuna opera")
    T.ok(lib:is_read(md, "u1"), "le letture della vecchia fonte restano")
    T.ok(lib:download(md, "u1"), "il CBZ resta sotto la vecchia chiave")
    local listed = {}
    for _, e in ipairs(lib:list("all", "title")) do listed[e.key] = true end
    T.ok(listed[new_key])
    T.ok(not listed[md], "MangaDot esce dalla Libreria")
    T.eq(old.moved_to, new_key, "la vecchia voce sa dove è andata")
    local cont = lib:continue_reading()
    T.eq(#cont, 1, "«Continua a leggere»: una sola voce, non la vecchia accanto alla nuova")
    T.eq(cont[1].key, new_key)

    -- saved: reopened from disk, the same state
    T.ok(lib:save())
    local again = Library.open(lib.dir, { clock = function() return clock.t end })
    T.ok(again:is_read(new_key, "2.5"))
    T.eq(again:get(new_key).in_library, true)
    T.ok(again:download(md, "u1"))
end)

T.test("Spostamento: MangaDot secondaria in un'opera lascia la principale com'è", function()
    local lib = new_library("move-secondary")
    local mw = lib:upsert({ source = "mangaworld", id = "9/l", title = "Lanterna", lang = "it", kind = "manga" }).key
    lib:set_chapters(mw, chapters({ { "m1", 1 }, { "m2", 2 } }))
    lib:add(mw)
    local md = mangadot(lib, "501", "Lanterna del Porto", { anilist_id = 424242, library = false })
    T.ok(lib:link(mw, md))
    lib:set_read(md, "u4", true)
    local new_key = assert(Move.move(lib, md, atsu_series("aB3dE", 424242)))
    T.eq(lib:primary_key(new_key), mw, "MangaWorld resta la principale")
    T.ok(lib:is_read(new_key, "4"), "letto il 4 su MangaDot → letto su Atsumaru")
    local members = lib:members(mw)
    T.eq(#members, 2)
    T.eq(lib:get(md).unlinked, true)
end)

T.test("Spostamento: unione automatica, una fonte tolta non torna principale", function()
    local lib, clock = new_library("move-auto")
    local md = mangadot(lib, "501", "Lanterna del Porto", { anilist_id = 424242 })
    clock.t = 5000
    lib:set_progress(md, "u2", 1, 10) -- MangaDot read more recently
    clock.t = 6000
    local at = lib:upsert({ source = "atsu", id = "aB3dE", title = "Lanterna del Porto", lang = "en", kind = "manga",
        anilist_id = 424242 }).key
    lib:add(at)
    T.eq(lib:primary_key(md), at, "better_primary: la fonte esistente vince su quella tolta")
end)

T.test("Spostamento: rifiuta una serie di un'altra fonte o una chiave sconosciuta", function()
    local lib = new_library("move-guard")
    local _, err = Move.move(lib, "mangadot:nessuna", atsu_series("aB3dE", 1))
    T.ok(err)
    local md = mangadot(lib, "501", "Lanterna del Porto", { anilist_id = 424242 })
    _, err = Move.move(lib, md, { source = "mangadot", id = "502", key = "mangadot:502", title = "X", kind = "manga" })
    T.ok(err, "la destinazione non può essere la fonte tolta")
    T.eq(lib:get(md).in_library, true, "nessun cambiamento dopo un rifiuto")
end)
