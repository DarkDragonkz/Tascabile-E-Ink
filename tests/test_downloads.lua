local T = require("t")
local Http = require("tascabile/network/http")
local MangaWorld = require("tascabile/sources/mangaworld")
local Worker = require("tascabile/downloads/worker")
local fs = require("tascabile/util/fs")
local zip = require("tascabile/downloads/zip")

local SERIES = { key = "mangaworld:2278/berserk", id = "2278/berserk", title = "Berserk", kind = "manga", lang = "it", author = "MIURA Kentaro" }
local CHAPTER = { id = "6a652c7ecb52c7154d4fad15", label = "Capitolo 386", number = 386, title = "" }
local READER = "https://www.mangaworld.me/manga/2278/berserk/read/6a652c7ecb52c7154d4fad15?style=list"

local function routes_with_images(image_body)
    local reader = T.fixture("mangaworld/reader-berserk-list-2026-11.html")
    local routes = { [READER] = reader }
    for _, page in ipairs(MangaWorld.parse_pages(reader)) do
        routes[page] = type(image_body) == "function" and function() return image_body(page) end or image_body
    end
    return routes
end

local function job_for(routes, extra)
    local transport, log = T.fake_transport(routes)
    local http = Http.new({ transport = transport, sleep = function() end, retries = 0 })
    local root = T.tmpdir("dl-root")
    local job = {
        root = root, work_root = root .. "/.lavoro",
        series = SERIES, chapter = CHAPTER, source = MangaWorld:new(http),
        settings = { max_chapter_mb = 250, max_image_mb = 30, min_free_mb = 200 },
        free_space = function() return 10 * 1024 * 1024 * 1024 end,
        progress_path = root .. "/progress.lua",
        rtl = true,
    }
    for k, v in pairs(extra or {}) do job[k] = v end
    return job, log
end

T.test("zip: scrittura, elenco e verifica CRC", function()
    local dir = T.tmpdir("zip")
    local path = dir .. "/t.cbz"
    T.ok(zip.write(path, { { name = "001.jpg", data = T.JPEG }, { name = "002.png", data = T.PNG }, { name = "ComicInfo.xml", data = "<x/>" } }))
    local entries = zip.list(path)
    T.eq(#entries, 3)
    T.eq(entries[1].name, "001.jpg")
    T.eq(entries[2].size, #T.PNG)
    T.eq(zip.verify(path), 3)
    -- corrupt one byte inside the first entry's data
    local data = fs.read(path)
    local pos = data:find("JFIF", 1, true)
    local f = io.open(path, "wb")
    f:write(data:sub(1, pos - 1) .. "X" .. data:sub(pos + 1))
    f:close()
    local ok, err = zip.verify(path)
    T.eq(ok, nil)
    T.contains(err, "danneggiati")
end)

T.test("zip: rifiuta nomi pericolosi e file troncati", function()
    local dir = T.tmpdir("zip-bad")
    local ok, err = zip.write(dir .. "/a.cbz", { { name = "../evil.jpg", data = "x" } })
    T.eq(ok, nil)
    T.contains(err, "non valido")
    ok = zip.write(dir .. "/dup.cbz", { { name = "a", data = "x" }, { name = "a", data = "y" } })
    T.eq(ok, nil)
    fs.write_atomic(dir .. "/trunc.cbz", "PK\3\4 troncato")
    T.eq(zip.verify(dir .. "/trunc.cbz"), nil)
end)

T.test("worker: capitolo completo in CBZ verificato", function()
    local job, log = job_for(routes_with_images(T.JPEG))
    local info, err = Worker.download(job)
    T.ok(info, err and err.message)
    T.eq(info.pages, 24)
    T.eq(info.path, job.root .. "/Manga/Berserk/Capitolo 386.cbz")
    local entries = zip.list(info.path)
    T.eq(#entries, 25)
    T.eq(entries[1].name, "001.jpg")
    T.eq(entries[24].name, "024.jpg")
    T.eq(entries[25].name, "ComicInfo.xml")
    T.eq(zip.verify(info.path), 25)
    T.eq(fs.is_dir(job.work_root .. "/" .. require("tascabile/util/hash").key(SERIES.key .. "/" .. CHAPTER.id)), false, "cartella di lavoro rimossa")
    T.eq(fs.is_file(info.path .. ".part"), false)
    -- every image request carried the MangaWorld referer
    local images = 0
    for _, req in ipairs(log) do
        if req.sink_path then
            images = images + 1
            T.eq(req.headers.Referer, "https://www.mangaworld.me/")
        end
    end
    T.eq(images, 24)
    local info_xml = Worker.comic_info(SERIES, CHAPTER, 24, true)
    T.contains(info_xml, "<Manga>YesAndRightToLeft</Manga>")
    T.contains(info_xml, "<Number>386</Number>")
end)

T.test("worker: ripresa dopo un'interruzione senza riscaricare le pagine", function()
    local fail_after, served = 10, 0
    local job, log = job_for(routes_with_images(function()
        served = served + 1
        if served > fail_after then return { error = "connection reset" } end
        return T.JPEG
    end))
    local info, err = Worker.download(job)
    T.eq(info, nil)
    T.eq(err.kind, "network")
    local first_run = #log
    fail_after = 1000
    info = Worker.download(job)
    T.ok(info)
    local second = #log - first_run
    T.eq(second, 1 + 14, "pagina del lettore + 14 immagini mancanti")
end)

T.test("worker: immagini non valide, troppo grandi o spazio insufficiente", function()
    local job = job_for(routes_with_images("<html>blocked</html>"))
    local info, err = Worker.download(job)
    T.eq(info, nil)
    T.contains(err.detail, "non è un'immagine")

    job = job_for(routes_with_images(T.JPEG .. string.rep("z", 2 * 1024 * 1024)), { settings = { max_image_mb = 1 } })
    info, err = Worker.download(job)
    T.eq(err.kind, "too_large")

    job = job_for(routes_with_images(T.JPEG .. string.rep("z", 600 * 1024)), { settings = { max_chapter_mb = 5, max_image_mb = 30 } })
    info, err = Worker.download(job)
    T.eq(err.kind, "too_large")
    T.contains(err.message, "5 MB")

    job = job_for(routes_with_images(T.JPEG), { free_space = function() return 50 * 1024 * 1024 end })
    info, err = Worker.download(job)
    T.eq(err.kind, "space")
    T.contains(err.message, "Spazio insufficiente")
end)

T.test("worker: host delle immagini non consentito", function()
    local reader = '<img class="reader-page" src="https://evil.example.com/chapters/x/1.jpg" data-reader-image>'
    local job = job_for({ [READER] = reader, ["https://evil.example.com/chapters/x/1.jpg"] = T.JPEG })
    local info, err = Worker.download(job)
    T.eq(info, nil)
    T.eq(err.kind, "blocked_url")
end)

T.test("worker: percorsi sicuri anche con titoli ostili", function()
    local root = "/mnt/us/Tascabile"
    local p = Worker.chapter_path(root, { title = "../../../etc", kind = "manga" }, { number = 1 })
    T.ok(require("tascabile/util/text").is_inside(root, p), p)
    T.eq(p, "/mnt/us/Tascabile/Manga/_.._.._etc/Capitolo 001.cbz")
    local c = Worker.chapter_path(root, { title = "Batman (2016-)", kind = "comic" }, { number = 4, title = "" })
    T.eq(c, "/mnt/us/Tascabile/Comics/Batman (2016-)/Issue 004.cbz")
end)
