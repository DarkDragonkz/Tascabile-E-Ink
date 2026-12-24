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

T.test("zip: un errore al close invalida il CBZ temporaneo", function()
    local path = T.tmpdir("zip-close") .. "/chapter.cbz.part"
    local open = io.open
    io.open = function(name, mode)
        local f, err = open(name, mode)
        if not f or name ~= path or mode ~= "wb" then return f, err end
        return {
            write = function(_, data) return f:write(data) end,
            flush = function() return f:flush() end,
            close = function() f:close() return nil, "disco pieno" end,
        }
    end
    local called, ok, err = pcall(zip.write, path, { { name = "001.jpg", data = T.JPEG } })
    io.open = open
    T.ok(called, ok)
    T.eq(ok, nil)
    T.contains(err, "disco pieno")
    T.eq(fs.exists(path), false)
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

T.test("worker: le pagine passano dalla stessa tabella di connessioni, lasciata alla fine", function()
    for _, body in ipairs({ T.JPEG, "non è un'immagine" }) do
        local job = job_for(routes_with_images(body))
        local http, pools, last = job.source.http, 0, nil
        local transport = http.transport
        http.transport = function(req)
            if req.connections ~= last then pools, last = pools + 1, req.connections end
            T.eq(type(req.connections), "table")
            return transport(req)
        end
        Worker.download(job)
        T.eq(pools, 1)
        T.eq(http.connections, nil, "anche dopo un errore")
    end
end)

T.test("worker: capitolo completo in CBZ verificato", function()
    local job, log = job_for(routes_with_images(T.JPEG))
    local info, err = Worker.download(job)
    T.ok(info, err and err.message)
    T.eq(info.pages, 24)
    T.eq(info.path, Worker.chapter_path(job.root, SERIES, CHAPTER))
    T.contains(info.path, "/Manga/Berserk [")
    T.contains(info.path, "/Capitolo 386 [")
    local entries = zip.list(info.path)
    T.eq(#entries, 25)
    T.eq(entries[1].name, "001.jpg")
    T.eq(entries[24].name, "024.jpg")
    T.eq(entries[25].name, "ComicInfo.xml")
    T.eq(zip.verify(info.path), 25)
    T.eq(fs.is_dir(Worker.work_path(job.work_root, SERIES.key, CHAPTER.id)), false, "cartella di lavoro rimossa")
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
    local reader = '<img class="reader-page" src="https://evil.example.com/chapters/x/1.jpg" data-reader-image></html>'
    local job = job_for({ [READER] = reader, ["https://evil.example.com/chapters/x/1.jpg"] = T.JPEG })
    local info, err = Worker.download(job)
    T.eq(info, nil)
    T.eq(err.kind, "blocked_url")
end)

T.test("worker: percorsi sicuri anche con titoli ostili", function()
    local root = "/mnt/us/Tascabile"
    local p = Worker.chapter_path(root, { key = "test:1", title = "../../../etc", kind = "manga" }, { id = "1", number = 1 })
    T.ok(require("tascabile/util/text").is_inside(root, p), p)
    T.contains(p, "/mnt/us/Tascabile/Manga/_.._.._etc [")
    T.contains(p, "/Capitolo 001 [")
    local c = Worker.chapter_path(root, { key = "test:2", title = "Batman (2016-)", kind = "comic" }, { id = "4", number = 4 })
    T.contains(c, "/mnt/us/Tascabile/Comics/Batman (2016-) [")
    T.contains(c, "/Issue 004 [")
end)

local function test_source()
    local source = {
        calls = {}, urls = { "page-a", "page-b" },
        images = { ["page-a"] = T.JPEG .. "A", ["page-b"] = T.JPEG .. "B" },
    }
    function source:pages() return self.urls end
    function source:image_headers() return {} end
    function source:download_image(url, part)
        self.calls[#self.calls + 1] = url
        if not self.images[url] then return nil, { kind = "network", message = "interrotto" } end
        T.ok(fs.write_atomic(part, self.images[url]))
        return Http.image_kind(self.images[url])
    end
    return source
end

T.test("worker: la fonte riceve il capitolo salvato (versione di Atsumaru senza altre richieste)", function()
    local source = test_source()
    local got
    function source:pages(series_id, chapter_id, chapter)
        got = { series_id, chapter_id, chapter }
        return self.urls
    end
    local job = job_for({}, { source = source })
    job.chapter.version = "c386A"
    T.ok(Worker.download(job))
    T.eq(got[1], job.series.id)
    T.eq(got[2], job.chapter.id)
    T.eq(got[3].version, "c386A")
end)

T.test("worker: i CBZ omonimi conservano contenuti e identità distinti", function()
    local source = test_source()
    local job = job_for({}, { source = source })
    local foreign = job.root .. "/Manga/Berserk/Capitolo 386.cbz"
    T.ok(fs.mkdirp(foreign:match("^(.+)/")))
    T.ok(fs.write_atomic(foreign, "CBZ preesistente"))
    local first = T.ok(Worker.download(job))
    local first_bytes = T.ok(fs.read(first.path))
    local other_series = { key = "weebcentral:2", id = "2", title = "Berserk", kind = "manga" }
    local other_chapter = { id = "another", title = "", number = 386, label = "Capitolo 386" }
    source.images["page-a"] = T.JPEG .. "A seconda fonte"
    job.series = other_series
    local second = T.ok(Worker.download(job))
    T.ok(second.path ~= first.path)
    T.eq(fs.read(first.path), first_bytes)
    T.eq(fs.read(foreign), "CBZ preesistente")
    job.series, job.chapter = SERIES, other_chapter
    local third = T.ok(Worker.download(job))
    T.ok(third.path ~= first.path and third.path ~= second.path)
    for _, titles in ipairs({ { "A/B", "A_B" }, { ("A"):rep(80) .. "B", ("A"):rep(80) .. "C" } }) do
        T.ok(Worker.chapter_path(job.root, { key = "mangaworld:1", title = titles[1] }, CHAPTER)
            ~= Worker.chapter_path(job.root, { key = "mangaworld:2", title = titles[2] }, CHAPTER))
    end
end)

T.test("worker: una destinazione generata già occupata resta intatta", function()
    local job = job_for({}, { source = test_source() })
    local occupied = Worker.chapter_path(job.root, job.series, job.chapter)
    T.ok(fs.mkdirp(occupied:match("^(.+)/")))
    T.ok(fs.write_atomic(occupied, "non gestito dal plugin"))
    local info = T.ok(Worker.download(job))
    T.ok(info.path ~= occupied)
    T.eq(fs.read(occupied), "non gestito dal plugin")
    T.eq(zip.verify(info.path), 3)
end)

T.test("worker: il CBZ precedente resta intatto se fallisce la rinomina", function()
    local job = job_for({}, { source = test_source() })
    job.dest = job.root .. "/precedente.cbz"
    T.ok(fs.write_atomic(job.dest, "CBZ precedente"))
    local rename = os.rename
    os.rename = function(from, to)
        if to == job.dest then return nil, "errore simulato" end
        return rename(from, to)
    end
    local success, info, err = pcall(Worker.download, job)
    os.rename = rename
    T.ok(success, info)
    T.eq(info, nil)
    T.eq(err.kind, "fs")
    T.eq(fs.read(job.dest), "CBZ precedente")
end)

T.test("worker: riutilizza solo pagine della ripresa con URL e contenuto invariati", function()
    local source = test_source()
    local job = job_for({}, { source = source })
    source.urls = { "page-a", "page-b", "page-c" }
    local _, err = Worker.download(job)
    T.eq(err.kind, "network")
    local work = Worker.work_path(job.work_root, SERIES.key, CHAPTER.id)
    -- the formula of 0.37.5 and before, written here: a new one would restart a half download
    T.eq(work, job.work_root .. "/" .. require("tascabile/util/hash").key(SERIES.key .. "\0" .. CHAPTER.id))
    T.ok(fs.write_atomic(work .. "/0001.jpg", T.JPEG .. "X")) -- still has a JPEG signature
    source.urls = { "page-a", "page-d", "page-c" }
    source.images["page-c"], source.images["page-d"] = T.JPEG .. "C", T.JPEG .. "D"
    source.calls = {}
    local info = T.ok(Worker.download(job))
    T.same(source.calls, { "page-a", "page-d", "page-c" })
    local cbz = T.ok(fs.read(info.path))
    T.contains(cbz, T.JPEG .. "A")
    T.contains(cbz, T.JPEG .. "D")
    T.ok(not cbz:find(T.JPEG .. "B", 1, true))
    T.ok(not cbz:find(T.JPEG .. "X", 1, true))
end)

local function queue_context()
    local Context = require("tascabile/core/context")
    local ctx = Context.new({
        data_dir = T.tmpdir("queue-data"), download_dir = T.tmpdir("queue-books"),
        transport = function() error("rete inattesa") end,
    })
    local source = test_source()
    function ctx:source() return source end
    ctx.library:upsert({
        key = SERIES.key, id = SERIES.id, source = "mangaworld", title = SERIES.title, kind = SERIES.kind,
    })
    ctx.library:set_chapters(SERIES.key, { CHAPTER })
    return ctx
end

T.test("coda: il capitolo in apertura supera il limite e si libera dopo la lettura", function()
    local ctx = queue_context()
    T.ok(ctx.settings:set("online_cache_mb", 100))
    local original_download = Worker.download
    Worker.download = function(job)
        local info, err = original_download(job)
        if info then info.size = 101 * 1024 * 1024 end
        return info, err
    end
    local path, exists_on_done, exists_after_clear
    local success, err = pcall(ctx.queue.enqueue, ctx.queue, SERIES.key, { CHAPTER.id }, {
        temporary = true,
        on_done = function(info)
            path = info and info.path
            exists_on_done = path and fs.is_file(path)
            if exists_on_done and ctx.queue.pin_file then
                ctx.queue:pin_file(path)
                ctx.queue:evict_online(0)
                exists_after_clear = fs.is_file(path)
            end
        end,
    })
    Worker.download = original_download
    T.ok(success, err)
    T.eq(exists_on_done, true)
    T.eq(exists_after_clear, true)
    T.eq(fs.is_file(path), true)
    ctx.queue:unpin_file(path)
    T.eq(fs.is_file(path), false)
    T.eq(ctx.library:download(SERIES.key, CHAPTER.id), nil)
end)

T.test("coda: promozione richiesta durante download raggiunge la cartella permanente", function()
    local ctx = queue_context()
    local Async = require("tascabile/network/async")
    local run = Async.run
    local task, on_done
    Async.run = function(work, callback)
        task, on_done = work, callback
        return { cancel = function() end }
    end
    local success, err = pcall(function()
        ctx.queue:enqueue(SERIES.key, { CHAPTER.id }, { temporary = true })
        ctx.queue:enqueue(SERIES.key, { CHAPTER.id })
    end)
    Async.run = run
    T.ok(success, err)
    local result = T.ok(task())
    local cache_path = result.path
    on_done(result)
    local info = T.ok(ctx.library:download(SERIES.key, CHAPTER.id))
    T.eq(info.temporary, nil)
    T.ok(require("tascabile/util/text").is_inside(ctx:download_dir(), info.path))
    T.eq(fs.is_file(cache_path), false)
    T.eq(zip.verify(info.path), 3)
end)

T.test("coda: un capitolo letto online lascia nome del file → serie e capitolo nella mappa persistente", function()
    -- 0.37.3: when the online cache deletes the file, LibriMela's History still asks who it is
    local ctx = queue_context()
    ctx.queue:enqueue(SERIES.key, { CHAPTER.id }, { temporary = true })
    local info = T.ok(ctx.library:download(SERIES.key, CHAPTER.id))
    T.eq(info.temporary, true)
    local name = info.path:match("([^/]+)$")
    local OnlineNames = require("tascabile/storage/online_names")
    T.eq(name, OnlineNames.file_name(SERIES.key, CHAPTER.id), "un nome solo per coda e describe")
    local key, chapter, label = ctx:online_names():find(name)
    T.eq(key, SERIES.key)
    T.eq(chapter, CHAPTER.id)
    T.ok(type(label) == "string" and label ~= "", "anche il nome del capitolo, per non caricare l'archivio")
    -- written in the main process, to its own file: a new reader of the file finds it
    local again = OnlineNames.open(ctx.data_dir .. "/online_names.lua")
    T.eq((again:find(name)), SERIES.key)
end)

T.test("coda: copia promossa e CBZ aperto convivono fino all'ultimo rilascio", function()
    local ctx = queue_context()
    ctx.queue:enqueue(SERIES.key, { CHAPTER.id }, { temporary = true })
    local info = T.ok(ctx.library:download(SERIES.key, CHAPTER.id))
    local bytes = T.ok(fs.read(info.path))
    info.strip = true
    ctx.queue:pin_file(info.path)
    ctx.queue:pin_file(info.path)
    local _, err = ctx.queue:enqueue(SERIES.key, { CHAPTER.id })
    T.eq(err, nil)
    local promoted = T.ok(ctx.library:download(SERIES.key, CHAPTER.id))
    T.eq(promoted.temporary, nil)
    T.eq(promoted.strip, true)
    T.eq(fs.read(promoted.path), bytes)
    T.eq(fs.read(info.path), bytes)
    ctx.queue:unpin_file(info.path)
    T.eq(fs.is_file(info.path), true)
    ctx.queue:unpin_file(info.path)
    T.eq(fs.is_file(info.path), false)
    T.eq(fs.read(promoted.path), bytes)
end)

T.test("coda: Svuota ora rimanda anche i capitoli piccoli fino alla chiusura", function()
    local ctx = queue_context()
    ctx.queue:enqueue(SERIES.key, { CHAPTER.id }, { temporary = true })
    local info = T.ok(ctx.library:download(SERIES.key, CHAPTER.id))
    ctx.queue:pin_file(info.path)
    T.eq(ctx.queue:evict_online(0), 0)
    T.eq(fs.is_file(info.path), true)
    ctx.queue:unpin_file(info.path)
    T.eq(fs.is_file(info.path), false)
end)

T.test("coda: dopo un errore di salvataggio riprova usando il CBZ esistente", function()
    local ctx = queue_context()
    local save = ctx.library.save
    ctx.library.save = function() return nil, "errore su disco" end
    ctx.queue:enqueue(SERIES.key, { CHAPTER.id })
    T.eq(ctx.queue:state(SERIES.key, CHAPTER.id), "failed")
    local info = T.ok(ctx.library:download(SERIES.key, CHAPTER.id))
    local bytes = T.ok(fs.read(info.path))
    local calls = #ctx:source().calls
    ctx.library.save = save
    ctx.queue:retry_failed()
    T.eq(ctx.queue:state(SERIES.key, CHAPTER.id), nil)
    T.eq(#ctx:source().calls, calls)
    local saved = T.ok(ctx.library:download(SERIES.key, CHAPTER.id))
    T.eq(saved.path, info.path)
    T.eq(fs.read(saved.path), bytes)
end)

T.test("coda: il salvataggio del contesto recupera un errore di scrittura", function()
    local ctx = queue_context()
    local write = fs.write_atomic
    fs.write_atomic = function(path, data)
        if path == ctx.queue.store.path then return nil, "disco pieno" end
        return write(path, data)
    end
    local called, ok, err = pcall(function()
        ctx.queue:pause()
        return ctx:save()
    end)
    fs.write_atomic = write
    T.ok(called, ok)
    T.eq(ok, nil)
    T.contains(err, "disco pieno")
    T.ok(ctx:save())
    local Queue = require("tascabile/downloads/queue")
    T.eq(Queue.new(ctx).paused, true)
end)

T.test("coda: annullamento scarta la callback e ignora l'esito di un worker obsoleto", function()
    local ctx = queue_context()
    local Async = require("tascabile/network/async")
    local run = Async.run
    local callbacks = {}
    Async.run = function(_, callback)
        callbacks[#callbacks + 1] = callback
        return { cancel = function() end }
    end
    local called = 0
    local ok, err = pcall(function()
        ctx.queue:enqueue(SERIES.key, { CHAPTER.id }, { on_done = function() called = called + 1 end })
        ctx.queue:cancel(SERIES.key, CHAPTER.id)
        ctx.queue:enqueue(SERIES.key, { CHAPTER.id })
    end)
    Async.run = run
    T.ok(ok, err)
    T.eq(#callbacks, 2)
    callbacks[1](nil, { kind = "not_found", message = "vecchio tentativo" })
    T.eq(ctx.queue:state(SERIES.key, CHAPTER.id), "running")
    callbacks[2](nil, { kind = "not_found", message = "nuovo tentativo" })
    T.eq(ctx.queue:state(SERIES.key, CHAPTER.id), "failed")
    T.eq(ctx.queue:jobs()[1].error, "nuovo tentativo")
    T.eq(called, 0)
end)

T.test("coda: rispetta cartelle cambiate, file importati e metadati KOReader", function()
    local ctx = queue_context()
    ctx.queue:enqueue(SERIES.key, { CHAPTER.id })
    local info = T.ok(ctx.library:download(SERIES.key, CHAPTER.id))
    local original_dir = ctx:download_dir()
    local sidecar = info.path:gsub("%.cbz$", ".sdr")
    T.ok(fs.mkdirp(sidecar))
    T.ok(fs.write_atomic(sidecar .. "/metadata.cbz.lua", "annotazioni"))
    ctx.download_override = T.tmpdir("queue-changed-dir")
    local removed, err = ctx.queue:delete_downloads(SERIES.key)
    T.eq(removed, 0)
    T.contains(err, "fuori dalla cartella")
    T.eq(fs.is_file(info.path), true)
    T.eq(ctx.library:download(SERIES.key, CHAPTER.id).path, info.path)
    ctx.download_override = original_dir
    T.ok(ctx.queue:delete_download(SERIES.key, CHAPTER.id))
    T.eq(fs.is_file(info.path), false)
    T.eq(fs.read(sidecar .. "/metadata.cbz.lua"), "annotazioni")
    local imported = original_dir .. "/importato.cbz"
    T.ok(fs.write_atomic(imported, "file dell'utente"))
    ctx.library:upsert({ key = "local:importato", id = "importato", source = "local", title = "Importato", kind = "manga" })
    ctx.library:set_chapters("local:importato", { CHAPTER })
    T.ok(ctx.library:set_download("local:importato", CHAPTER.id, { path = imported, local_file = true }))
    T.eq(ctx.queue:count_downloads(nil), 0)
    T.eq(ctx.queue:delete_downloads(nil), 0)
    T.eq(fs.read(imported), "file dell'utente")
end)

local function wide_page_job()
    local source = test_source()
    source.urls = { "page-a" }
    local png = "\137PNG\r\n\26\n\0\0\0\13IHDR\0\0\7\8\0\0\5\20" .. ("p"):rep(32)
    source.images["page-a"], source.images["page-b"] = png .. "A", png .. "B"
    local crops = { count = 0, size = 600 * 1024 }
    local backend = {
        load = function(path) return T.ok(fs.read(path)) end,
        size = function() return 1800, 1300 end,
        write_rect = function(image, _, dst)
            crops.count = crops.count + 1
            local jpeg = T.JPEG:sub(1, -3) .. image:sub(-1):rep(crops.size) .. "\255\217"
            return fs.write_atomic(dst, jpeg)
        end,
        free = function() end,
    }
    local job = job_for({}, {
        source = source,
        spreads = "split",
        image_backend = backend,
        settings = { max_chapter_mb = 1 },
    })
    return job, source, crops
end

T.test("worker: limite applicato dopo il ritaglio e metà rigenerate quando cambia la pagina", function()
    local job, source, crops = wide_page_job()
    local info, err = Worker.download(job)
    T.eq(info, nil)
    T.eq(err.kind, "too_large")
    T.eq(crops.count, 2)
    T.eq(fs.is_file(Worker.chapter_path(job.root, job.series, job.chapter)), false)
    source.urls = { "page-b" }
    crops.size = 200
    info = T.ok(Worker.download(job))
    T.eq(crops.count, 4)
    T.eq(info.pages, 2)
    local contents = T.ok(fs.read(info.path))
    T.contains(contents, ("B"):rep(200))
    T.ok(not contents:find(("A"):rep(200), 1, true))
end)

T.test("worker: conserva la pagina intera se un ritaglio non può essere installato", function()
    local job, _, crops = wide_page_job()
    crops.size = 200
    local rename = os.rename
    os.rename = function(from, to)
        if to:match("/0001%-2%.jpg$") then return nil, "errore simulato" end
        return rename(from, to)
    end
    local ok, info = pcall(Worker.download, job)
    os.rename = rename
    T.ok(ok, info)
    T.ok(info)
    T.eq(info.pages, 1)
    T.eq(info.split, nil)
    T.eq(zip.verify(info.path), 2)
end)

T.test("coda N-07: una coda in pausa resta in pausa mentre si legge un capitolo online", function()
    local ctx = queue_context()
    local queue = ctx.queue
    local chapters = {}
    for i = 1, 4 do
        chapters[i] = { id = "cap-" .. i, label = "Capitolo " .. i, number = i, title = "" }
    end
    ctx.library:set_chapters(SERIES.key, chapters)
    local Async = require("tascabile/network/async")
    local run = Async.run
    local started = {}
    Async.run = function(work, callback)
        started[#started + 1] = { chapter = queue.current and queue.current.job.chapter, work = work, callback = callback }
        return { cancel = function() end }
    end
    -- chapters run one after the other without timers in the test
    queue.schedule = function(fn) fn() end
    local function finish(i)
        local s = started[i]
        s.callback(s.work())
    end
    local ok, err = pcall(function()
        -- background downloads: 2, 3, 4; the first starts, then the user pauses
        queue:enqueue(SERIES.key, { "cap-2", "cap-3", "cap-4" })
        T.eq(#started, 1)
        T.eq(started[1].chapter, "cap-2")
        queue:pause()
        T.eq(queue.paused, true)
        T.eq(queue.current, nil, "il capitolo di sottofondo si ferma")
        -- reading chapter 1 online (as Bridge.read does): it downloads, alone
        local opened
        queue:enqueue(SERIES.key, { "cap-1" }, { temporary = true, front = true, interactive = true,
            on_done = function(info) opened = info end })
        T.eq(#started, 2, "la lettura parte con la coda in pausa")
        T.eq(started[2].chapter, "cap-1")
        finish(2)
        T.ok(opened, "capitolo pronto per il lettore")
        T.eq(#started, 2, "nessun altro capitolo parte dopo la lettura")
        T.eq(queue.paused, true, "la coda resta in pausa")
        T.eq(queue:state(SERIES.key, "cap-2"), "queued")
        T.eq(queue:state(SERIES.key, "cap-3"), "queued")
        -- adding chapters to a paused queue does not start them
        queue:enqueue(SERIES.key, { "cap-1" })
        T.eq(#started, 2, "nuovi capitoli in coda restano fermi")
        -- reading a chapter that is already waiting in the paused queue: only that one
        queue:enqueue(SERIES.key, { "cap-3" }, { temporary = true, front = true, interactive = true })
        T.eq(#started, 3)
        T.eq(started[3].chapter, "cap-3")
        -- pausing again while it is being prepared does not cancel the reading
        queue:pause()
        T.ok(queue.current, "la lettura in preparazione continua")
        finish(3)
        T.eq(#started, 3, "dopo la lettura la coda in pausa non riparte")
        T.eq(queue:state(SERIES.key, "cap-4"), "queued")
        -- a reading cancelled before it starts leaves a normal (paused) download
        queue:enqueue(SERIES.key, { "cap-4" }, { interactive = true })
        T.eq(#started, 4)
        queue:pause() -- no effect on the reading
        queue:drop_interactive(SERIES.key, "cap-4")
        -- after a restart nothing reads "interactive" and the pause is kept
        local Queue = require("tascabile/downloads/queue")
        queue:save()
        local again = Queue.new(ctx)
        T.eq(again.paused, true, "la pausa sopravvive al riavvio")
        for _, job in ipairs(again:jobs()) do T.eq(job.interactive, nil, "niente letture dopo il riavvio") end
        T.eq(again:_next_job(), nil, "in pausa nessun capitolo parte dopo il riavvio")
        -- only «Riprendi» starts the queue again
        queue.current = nil
        queue:resume()
        T.eq(queue.paused, false)
        T.eq(#started, 5, "Riprendi fa partire la coda")
    end)
    Async.run = run
    T.ok(ok, err)
end)

T.test("coda §27: la pausa ricorda le pagine già scaricate, senza inventarle", function()
    local ctx = queue_context()
    local queue = ctx.queue
    local chapters = {}
    for i = 1, 3 do chapters[i] = { id = "cap-" .. i, label = "Capitolo " .. i, number = i, title = "" } end
    ctx.library:set_chapters(SERIES.key, chapters)
    local Async = require("tascabile/network/async")
    local fs = require("tascabile/util/fs")
    local serialize = require("tascabile/util/serialize")
    local run = Async.run
    local started = {}
    Async.run = function(work, callback)
        started[#started + 1] = { work = work, callback = callback }
        return { cancel = function() end }
    end
    queue.schedule = function(fn) fn() end
    local ok, err = pcall(function()
        queue:enqueue(SERIES.key, { "cap-1", "cap-2" })
        T.eq(#started, 1)
        -- the progress file keeps the name of 0.37.5 and before (formula written here)
        T.eq(queue.current.progress_path, ctx.data_dir .. "/cache/progress-"
            .. require("tascabile/util/hash").key(SERIES.key .. "\0" .. "cap-1") .. ".lua")
        -- nothing counted yet: no pages to show
        local job, p = queue:focus()
        T.eq(job.chapter, "cap-1")
        T.eq(p, nil, "senza file di avanzamento nessun numero")
        -- the worker has counted 102 of 115 pages
        fs.mkdirp(queue.current.progress_path:match("^(.*)/[^/]+$"))
        fs.write_atomic(queue.current.progress_path, serialize.encode({ done = 102, total = 115 }))
        job, p = queue:focus()
        T.eq(p.done, 102)
        T.eq(p.total, 115)
        queue:pause()
        T.eq(queue.current, nil)
        local paused = queue:find(SERIES.key, "cap-1")
        T.eq(paused.state, "queued")
        T.same(paused.partial, { done = 102, total = 115 }, "pagine ricordate alla pausa")
        T.eq(queue:find(SERIES.key, "cap-2").partial, nil, "il capitolo mai avviato non ha pagine")
        job, p = queue:focus()
        T.eq(job, paused, "in cima il capitolo interrotto")
        T.eq(p.done, 102)
        -- kept across a restart
        queue:save()
        local again = require("tascabile/downloads/queue").new(ctx)
        T.same(again:find(SERIES.key, "cap-1").partial, { done = 102, total = 115 })
        -- a failure keeps the pages counted until then
        queue:resume()
        T.eq(#started, 2)
        fs.write_atomic(queue.current.progress_path, serialize.encode({ done = 110, total = 115 }))
        started[2].callback(nil, { kind = "network", message = "Rete assente" })
        T.same(queue:find(SERIES.key, "cap-1").partial, { done = 110, total = 115 })
    end)
    Async.run = run
    T.ok(ok, err)
end)

T.test("coda N-08: svuotare la coda toglie attesa e non riusciti, i download restano", function()
    local ctx = queue_context()
    ctx.queue:enqueue(SERIES.key, { CHAPTER.id })
    local info = T.ok(ctx.library:download(SERIES.key, CHAPTER.id))
    local CH2 = { id = "c-2", label = "Capitolo 2", number = 2, order = 2, url = CHAPTER.url }
    local CH3 = { id = "c-3", label = "Capitolo 3", number = 3, order = 3, url = CHAPTER.url }
    ctx.library:set_chapters(SERIES.key, { CHAPTER, CH2, CH3 })
    ctx.queue:pause()
    ctx.queue:enqueue(SERIES.key, { CH2.id, CH3.id })
    ctx.queue:jobs()[2].state = "failed"
    T.eq(ctx.queue:failed_count(), 1)
    T.eq(ctx.queue:clear(), 2)
    T.eq(#ctx.queue:jobs(), 0)
    T.eq(fs.is_file(info.path), true, "il capitolo già scaricato resta")
    T.eq(ctx.queue.paused, true, "svuotare non riprende né cambia la pausa")
end)

T.test("coda N-08: numero e spazio di download e cache per le conferme", function()
    local ctx = queue_context()
    ctx.queue:enqueue(SERIES.key, { CHAPTER.id })
    local info = T.ok(ctx.library:download(SERIES.key, CHAPTER.id))
    local n, bytes = ctx.queue:downloads_size(SERIES.key)
    T.eq(n, 1)
    T.eq(bytes, fs.size(info.path))
    T.eq(ctx.queue:cache_size(), 0)
    T.ok(ctx.queue:delete_download(SERIES.key, CHAPTER.id))
    ctx.queue:enqueue(SERIES.key, { CHAPTER.id }, { temporary = true })
    local cn, cbytes = ctx.queue:cache_size()
    T.eq(cn, 1)
    T.ok(cbytes > 0)
    T.eq(ctx.queue:downloads_size(SERIES.key), 0, "la cache non è un download")
end)

T.test("coda N-05: un file importato si elimina solo con delete_imported, mai con i download", function()
    local ctx = queue_context()
    local imported = ctx:download_dir() .. "/importato.cbz"
    T.ok(fs.write_atomic(imported, "file dell'utente"))
    ctx.library:upsert({ key = "local:imp", id = "imp", source = "local", title = "Importato", kind = "manga" })
    ctx.library:set_chapters("local:imp", { CHAPTER })
    T.ok(ctx.library:set_download("local:imp", CHAPTER.id, { path = imported, local_file = true }))
    ctx.library:set_progress("local:imp", CHAPTER.id, 3, 9)
    T.eq(select(2, ctx.queue:delete_download("local:imp", CHAPTER.id)), "Il file fa parte di una cartella importata.")
    T.eq(ctx.queue:delete_downloads(nil), 0)
    T.eq(select(2, ctx.queue:delete_imported(SERIES.key, CHAPTER.id)), "File non disponibile.")
    T.ok(ctx.queue:delete_imported("local:imp", CHAPTER.id))
    T.eq(fs.is_file(imported), false)
    T.eq(ctx.library:file_state("local:imp", CHAPTER.id), "missing", "resta nella serie come file mancante")
    T.eq(ctx.library:progress("local:imp", CHAPTER.id).page, 3, "progressi conservati")
end)

T.test("coda: senza rete o senza gateway i capitoli non diventano «non riusciti», la coda aspetta e riparte", function()
    local ctx = queue_context()
    local queue = ctx.queue
    local chapters = {}
    for i = 1, 4 do chapters[i] = { id = "cap-" .. i, label = "Capitolo " .. i, number = i, title = "" } end
    ctx.library:set_chapters(SERIES.key, chapters)
    local Async = require("tascabile/network/async")
    local run = Async.run
    local started = {}
    Async.run = function(work, callback)
        started[#started + 1] = { chapter = queue.current and queue.current.job.chapter, callback = callback }
        return { cancel = function() end }
    end
    queue.schedule = function(fn) fn() end
    queue.offline = function() return false end
    -- a fixed clock: WSL's can step back a second, and the waits are compared exactly
    queue.clock = function() return 1000 end
    local ok, err = pcall(function()
        queue:enqueue(SERIES.key, { "cap-1", "cap-2", "cap-3" })
        T.eq(#started, 1)
        -- sleep: the network goes away in the middle of chapter 1
        started[1].callback(nil, { kind = "network", message = "Connessione non riuscita." })
        T.eq(queue:state(SERIES.key, "cap-1"), "queued", "il capitolo torna in coda")
        T.eq(queue:failed_count(), 0, "nessun capitolo «non riuscito»")
        T.eq(#started, 1, "la coda non consuma gli altri capitoli")
        T.ok(queue.waiting and not queue.waiting.gateway, "in attesa")
        T.eq(queue.waiting.scope, "source:mangaworld", "in rete: si ferma la fonte, non tutto")
        T.eq(queue.waiting.attempts, 1)
        -- a chapter asked for reading still tries right away
        T.eq(queue:_next_job(), nil)
        -- wake up: the network is back, the same chapter starts again
        T.eq(queue:network_back(), true)
        T.eq(#started, 2)
        T.eq(started[2].chapter, "cap-1")
        -- the gateway cannot reach the source (503): the same source waits, longer
        started[2].callback(nil, { kind = "gateway", code = "UPSTREAM_UNAVAILABLE", status = 503, message = "Fonte non raggiungibile." })
        T.ok(queue.waiting and not queue.waiting.gateway, "il gateway risponde: è la fonte")
        T.eq(queue.waiting.scope, "source:mangaworld")
        T.eq(queue.waiting.attempts, 2)
        T.eq(queue.waiting.retry_at, 1000 + queue.WAIT_RETRY[2], "attesa più lunga")
        T.eq(queue:failed_count(), 0)
        -- a source error is still a failure of that chapter
        queue:network_back()
        started[3].callback(nil, { kind = "not_found", message = "Capitolo non trovato." })
        T.eq(queue:state(SERIES.key, "cap-1"), "failed")
        T.eq(queue.waiting, nil)
        T.eq(#started, 4, "si passa al capitolo seguente")
        -- pausing clears the wait; nothing to do when not waiting
        started[4].callback(nil, { kind = "timeout", message = "Tempo scaduto." })
        T.ok(queue.waiting)
        T.eq(queue.waiting.attempts, 1, "la fonte ha risposto nel frattempo: si riparte da uno")
        queue:pause()
        T.eq(queue.waiting, nil)
        T.eq(queue:network_back(), false)
        T.eq(#started, 4)
    end)
    Async.run = run
    queue.schedule = nil
    if not ok then error(err, 0) end
end)

T.test("coda: con il dispositivo in rete una fonte irraggiungibile non blocca la coda per sempre", function()
    local ctx = queue_context()
    local queue = ctx.queue
    local chapters = {}
    for i = 1, 3 do chapters[i] = { id = "cap-" .. i, label = "Capitolo " .. i, number = i, title = "" } end
    ctx.library:set_chapters(SERIES.key, chapters)
    local Async = require("tascabile/network/async")
    local run = Async.run
    local started = {}
    Async.run = function(work, callback)
        started[#started + 1] = { chapter = queue.current and queue.current.job.chapter, callback = callback }
        return { cancel = function() end }
    end
    queue.schedule = function(fn) fn() end
    local offline = false
    queue.offline = function() return offline end
    queue.clock = function() return 1000 end
    local down = { kind = "network", message = "Connessione non riuscita." }
    local ok, err = pcall(function()
        queue:enqueue(SERIES.key, { "cap-1", "cap-2" })
        -- device online, source unreachable: the queue waits WAIT_LIMIT_ONLINE times...
        for i = 1, queue.WAIT_LIMIT_ONLINE do
            started[#started].callback(nil, down)
            T.ok(queue.waiting, "attesa " .. i)
            T.eq(queue:failed_count(), 0)
            queue:network_back()
        end
        -- ...then the chapter fails; the source stays stopped until the next probe,
        -- so the following chapter does not hit it right away
        local before = #started
        started[#started].callback(nil, down)
        T.eq(queue:state(SERIES.key, "cap-1"), "failed")
        T.eq(#started, before, "nessun tentativo immediato sulla stessa fonte")
        T.ok(queue.waiting, "in attesa della fonte")
        T.eq(queue.waiting.retry_at, 1000 + queue.PROBE_INTERVAL, "un tentativo ogni PROBE_INTERVAL")
        queue:network_back()
        T.eq(started[#started].chapter, "cap-2", "la coda prosegue")
        -- device offline (Wi-Fi off, asleep): the queue waits as long as it takes
        offline = true
        for _ = 1, queue.WAIT_LIMIT_ONLINE + 3 do
            started[#started].callback(nil, down)
            T.ok(queue.waiting)
            queue:network_back()
        end
        T.eq(queue:state(SERIES.key, "cap-2"), "running")
        T.eq(queue:failed_count(), 1)
    end)
    Async.run = run
    queue.schedule = nil
    if not ok then error(err, 0) end
end)

-- §8: interruttori per fonte e per gateway, contatore di attese per capitolo.
local function breaker_context()
    local ctx = queue_context()
    local plain, via_gateway = test_source(), test_source()
    plain.name, via_gateway.name = "MangaWorld", "BatCave"
    via_gateway.gateway, via_gateway.gateway_id = {}, "batcave"
    function ctx:source(id) return id == "batcave" and via_gateway or plain end
    local function chapters(prefix)
        local list = {}
        for i = 1, 3 do list[i] = { id = prefix .. i, label = "Capitolo " .. i, number = i, title = "" } end
        return list
    end
    ctx.library:set_chapters(SERIES.key, chapters("m"))
    ctx.library:upsert({ key = "batcave:x", id = "x", source = "batcave", title = "X", kind = "comic" })
    ctx.library:set_chapters("batcave:x", chapters("b"))
    ctx.library:upsert({ key = "batcave:y", id = "y", source = "batcave", title = "Y", kind = "comic" })
    ctx.library:set_chapters("batcave:y", chapters("y"))
    return ctx
end

local function with_fake_runs(queue, fn)
    local Async = require("tascabile/network/async")
    local run = Async.run
    local started = {}
    Async.run = function(_, callback)
        started[#started + 1] = { key = queue.current and queue.current.job.key,
            chapter = queue.current and queue.current.job.chapter, callback = callback }
        return { cancel = function() end }
    end
    queue.schedule = function(f) f() end
    queue.offline = function() return false end
    local ok, err = pcall(fn, started)
    Async.run = run
    queue.schedule = nil
    if not ok then error(err, 0) end
end

T.test("coda §8: una fonte irraggiungibile ferma solo i suoi capitoli, le altre proseguono", function()
    local ctx = breaker_context()
    local queue = ctx.queue
    with_fake_runs(queue, function(started)
        queue:enqueue(SERIES.key, { "m1", "m2" })
        queue:enqueue("batcave:x", { "b1" })
        T.eq(started[1].chapter, "m1")
        started[1].callback(nil, { kind = "network", message = "Connessione non riuscita." })
        T.eq(queue:state(SERIES.key, "m1"), "queued", "torna in coda")
        T.eq(started[2] and started[2].chapter, "b1", "l'altra fonte prosegue subito")
        T.eq(queue.waiting, nil, "un capitolo è in corso: nessuna attesa della coda")
        local blocked = queue:blocked()
        T.eq(#blocked, 1)
        T.eq(blocked[1].name, "MangaWorld", "nome della fonte per la schermata Download")
        -- the other source answers with an error of its own: MangaWorld stays stopped,
        -- and the wait counter of m1 is not touched by it
        started[2].callback(nil, { kind = "not_found", message = "Capitolo non trovato." })
        T.eq(queue:state("batcave:x", "b1"), "failed")
        T.eq(queue:find(SERIES.key, "m1").waits, 1, "contatore del capitolo, non della coda")
        T.eq(#started, 2, "MangaWorld non riprova prima del tempo")
        T.ok(queue.waiting and queue.waiting.scope == "source:mangaworld" and queue.waiting.name == "MangaWorld")
        -- the source answers again: its scope closes and the counter restarts
        queue:network_back()
        T.eq(started[3].chapter, "m1")
        started[3].callback(nil, { kind = "parse", message = "Pagina non riconosciuta." })
        T.eq(queue:find(SERIES.key, "m1").waits, nil)
        T.eq(#queue:blocked(), 0, "interruttore chiuso")
        T.eq(started[4].chapter, "m2", "subito il capitolo seguente")
    end)
end)

T.test("coda §8: un Network Gateway che non risponde ferma le fonti che lo usano, non le altre", function()
    local ctx = breaker_context()
    local queue = ctx.queue
    with_fake_runs(queue, function(started)
        queue:enqueue("batcave:x", { "b1" })
        queue:enqueue("batcave:y", { "y1" })
        queue:enqueue(SERIES.key, { "m1" })
        T.eq(started[1].chapter, "b1")
        started[1].callback(nil, { kind = "gateway", code = "NETWORK", message = "Gateway non raggiungibile." })
        T.eq(started[2].chapter, "m1", "la fonte diretta non aspetta il gateway")
        T.eq(queue:blocked()[1].scope, "gateway")
        -- y1 is another series of a gateway source: stopped as well
        started[2].callback(nil, { kind = "not_found", message = "no" })
        T.eq(#started, 2, "y1 aspetta il gateway")
        T.ok(queue.waiting and queue.waiting.gateway, "In attesa del Network Gateway")
        -- a gateway answer without the source (UPSTREAM_UNAVAILABLE) stops only that source
        queue:network_back()
        T.eq(started[3].chapter, "b1")
        started[3].callback(nil, { kind = "gateway", code = "UPSTREAM_UNAVAILABLE", status = 503, message = "Fonte giù." })
        T.eq(queue.waiting.scope, "source:batcave")
    end)
end)

T.test("coda §8: centinaia di capitoli di una fonte giù: tentativi distanziati, mai a raffica", function()
    local ctx = breaker_context()
    local queue = ctx.queue
    local list = {}
    for i = 1, 300 do list[i] = { id = "m" .. i, label = "Capitolo " .. i, number = i, title = "" } end
    ctx.library:set_chapters(SERIES.key, list)
    local ids = {}
    for i = 1, 300 do ids[i] = "m" .. i end
    local now = 1000000
    queue.clock = function() return now end
    with_fake_runs(queue, function(started)
        queue:enqueue(SERIES.key, ids)
        local down = { kind = "timeout", message = "Tempo scaduto." }
        local gaps = {}
        -- every time the timer fires, one probe; nothing else in between
        for _ = 1, 12 do
            local n = #started
            started[n].callback(nil, down)
            T.eq(#started, n, "nessun altro tentativo prima dell'ora")
            T.ok(queue.waiting)
            gaps[#gaps + 1] = queue.waiting.retry_at - now
            now = queue.waiting.retry_at
            queue:start() -- the timer of _idle
            T.eq(#started, n + 1, "un tentativo alla volta")
        end
        T.eq(gaps[1], 60); T.eq(gaps[4], 600); T.eq(gaps[5], queue.PROBE_INTERVAL); T.eq(gaps[12], queue.PROBE_INTERVAL)
        T.eq(queue:failed_count(), 2, "un capitolo fallisce solo dopo le sue attese")
        T.eq(queue:pending_count(), 298, "gli altri restano in coda, non falliscono in massa")
    end)
end)

T.test("coda §8: la lettura subito ignora le attese; pausa e ripresa ripartono da zero", function()
    local ctx = breaker_context()
    local queue = ctx.queue
    with_fake_runs(queue, function(started)
        queue:enqueue(SERIES.key, { "m1", "m2" })
        started[1].callback(nil, { kind = "network", message = "giù" })
        T.ok(queue.waiting)
        -- reading m3 right away: tried even if MangaWorld is stopped
        local got
        queue:enqueue(SERIES.key, { "m3" }, { temporary = true, interactive = true, front = true, on_done = function(_, e) got = e end })
        T.eq(started[2].chapter, "m3")
        started[2].callback(nil, { kind = "network", message = "giù" })
        T.ok(got, "la lettura riceve l'errore subito")
        T.eq(queue:state(SERIES.key, "m3"), "failed", "nessuna attesa per la lettura")
        T.eq(queue:find(SERIES.key, "m1").waits, 1, "la lettura non tocca il contatore di m1")
        -- pause: no timer, no wait; resume: a controlled restart from zero
        queue:pause()
        T.eq(queue.waiting, nil)
        T.eq(#queue:blocked(), 0)
        T.eq(queue:find(SERIES.key, "m1").waits, nil)
        local n = #started
        queue:resume()
        T.eq(#started, n + 1, "un solo capitolo riparte")
        T.eq(started[#started].chapter, "m1")
    end)
end)

T.test("coda §9: lo stato del gateway letto con la configurazione vecchia non sovrascrive quella nuova", function()
    local ctx = breaker_context()
    local queue = ctx.queue
    local remembered = {}
    ctx.remember_gateway_status = function(_, status) remembered[#remembered + 1] = status end
    ctx.gateway = { origin = "https://vecchio.test" }
    with_fake_runs(queue, function(started)
        queue:enqueue("batcave:x", { "b1", "b2" })
        ctx.gateway = { origin = "https://nuovo.test" } -- the user changed the address meanwhile
        started[1].callback(nil, { kind = "not_found", message = "no", gateway_status = { sources = {} } })
        T.eq(#remembered, 0, "risultato del worker vecchio scartato")
        started[2].callback(nil, { kind = "not_found", message = "no", gateway_status = { sources = {} } })
        T.eq(#remembered, 1, "il worker partito con la configurazione nuova conta")
    end)
end)

T.test("coda: la promozione non cancella un CBZ fuori dalla cache online (SEC-002)", function()
    local ctx = queue_context()
    local outside = T.tmpdir("promote-outside") .. "/estraneo.cbz"
    T.ok(zip.write(outside, { { name = "001.jpg", data = T.JPEG } }))
    T.ok(ctx.library:set_download(SERIES.key, CHAPTER.id, { path = outside, pages = 1, temporary = true }))
    local _, err = ctx.queue:enqueue(SERIES.key, { CHAPTER.id })
    T.eq(err, nil)
    local promoted = T.ok(ctx.library:download(SERIES.key, CHAPTER.id))
    T.eq(promoted.temporary, nil)
    T.ok(promoted.path ~= outside, "copiato nella cartella dei download")
    T.eq(fs.is_file(outside), true, "il file esterno resta dov'era")
end)

T.test("zip: una directory centrale oltre il limite viene rifiutata (SEC-003)", function()
    local path = T.tmpdir("zip-cd") .. "/t.cbz"
    T.ok(zip.write(path, { { name = "001.jpg", data = T.JPEG }, { name = "002.png", data = T.PNG } }))
    local limit = zip.MAX_CENTRAL_DIRECTORY
    zip.MAX_CENTRAL_DIRECTORY = 16
    local entries, err = zip.list(path)
    zip.MAX_CENTRAL_DIRECTORY = limit
    T.eq(entries, nil)
    T.contains(err, "troppo grande")
    T.eq(#zip.list(path), 2)
end)

T.test("worker: nel ComicInfo «Issue 6» diventa «Numero 6», un titolo vero resta com'è", function()
    local function title(ch) return Worker.comic_info(SERIES, ch, 3, false):match("<Title>(.-)</Title>") end
    T.eq(title({ id = "6", label = "Issue 6", title = "" }), "Numero 6")
    T.eq(title({ id = "12", label = "Chapter 12" }), "Capitolo 12")
    T.eq(title({ id = "7", label = "Issue 7", title = "The Long Issue" }), "The Long Issue")
    T.eq(title({ id = "8", label = "Capitolo 8" }), "Capitolo 8")
end)

T.test("coda: un errore della fonte dietro il gateway ferma solo quella fonte; nuovo gateway, nuova prova", function()
    local ctx = queue_context()
    local queue = ctx.queue
    local job = { key = SERIES.key, chapter = CHAPTER.id }
    queue.offline = function() return false end
    for _, code in ipairs({ "UPSTREAM_TIMEOUT", "UPSTREAM_RATE_LIMITED", "UPSTREAM_UNAVAILABLE" }) do
        T.eq(queue:_error_scope(job, { kind = "gateway", code = code, status = 504 }), "source:mangaworld", code)
    end
    T.eq(queue:_error_scope(job, { kind = "gateway", code = "NETWORK" }), "gateway")
    T.eq(queue.waits_for_network({ kind = "gateway", code = "UPSTREAM_TOO_LARGE", status = 502 }), false, "permanente")
    T.eq(queue.waits_for_network({ kind = "gateway", code = "TLS_INVALID" }), false)
    T.eq(queue.waits_for_network({ kind = "gateway", code = "UPSTREAM_TIMEOUT", status = 504 }), true)
    -- the gateway breaker is cleared when address or token change
    queue.breakers.gateway = { scope = "gateway", failures = 3, retry_at = os.time() + 600, name = "Il Network Gateway" }
    T.eq(queue:gateway_changed(), true)
    T.eq(queue.breakers.gateway, nil)
    T.eq(queue:gateway_changed(), false)
    ctx:reload_gateway()
end)

T.test("coda: avanzamento complessivo dei capitoli, azzerato quando la coda si svuota", function()
    local ctx = breaker_context()
    local queue = ctx.queue
    local function progress() local o = queue:overall() return o.done .. "/" .. o.total end
    with_fake_runs(queue, function(started)
        T.eq(progress(), "0/0")
        queue:enqueue(SERIES.key, { "m1", "m2", "m3" })
        T.eq(progress(), "0/3")
        local function finish(i, chapter)
            local path = ctx:download_dir() .. "/" .. chapter .. ".cbz"
            T.ok(fs.write_atomic(path, "cbz"))
            started[i].callback({ path = path, pages = 1, size = 3 })
        end
        finish(1, "m1")
        T.eq(progress(), "1/3")
        started[2].callback(nil, { kind = "http", message = "404" })
        T.eq(progress(), "1/2", "i non riusciti non contano")
        finish(3, "m3")
        T.eq(progress(), "0/0", "coda finita: si riparte da zero")
        queue:enqueue("batcave:x", { "b1" })
        T.eq(progress(), "0/1")
    end)
end)

-- T-12: a running chapter whose worker never answers (Async.run replaced)
local function hold_worker(ctx, fn)
    local Async = require("tascabile/network/async")
    local run = Async.run
    local started = {}
    Async.run = function(_, callback)
        started[#started + 1] = callback
        return { cancel = function() end }
    end
    ctx.queue.schedule = function() end
    local ok, err = pcall(fn, started)
    Async.run = run
    assert(ok, err)
end

T.test("T-12: annulla e svuota tolgono il .cbz.part e il CBZ non registrato", function()
    for _, action in ipairs({ "cancel", "clear" }) do
        local ctx = queue_context()
        hold_worker(ctx, function()
            ctx.queue:enqueue(SERIES.key, { CHAPTER.id })
            local dest = T.ok(ctx.queue.current and ctx.queue.current.dest, action .. ": destinazione nota")
            fs.mkdirp(dest:match("^(.*)/[^/]+$"))
            -- (a) the zip being written
            T.ok(fs.write_atomic(dest .. ".part", "zip a metà"))
            -- (b) the final rename already done, result not read yet
            T.ok(fs.write_atomic(dest, "CBZ finito, non registrato"))
            if action == "cancel" then ctx.queue:cancel(SERIES.key, CHAPTER.id)
            elseif action == "clear" then ctx.queue:clear()
            else ctx.queue:pause() end
            T.ok(not fs.exists(dest .. ".part"), action .. ": .part tolto")
            T.ok(not fs.exists(dest), action .. ": CBZ non registrato tolto")
        end)
    end
end)

T.test("T-12: la pausa toglie il CBZ a metà ma tiene quello finito: si registra, poi la coda si ferma", function()
    -- the zip being written: removed, the pages stay for the resume
    local ctx = queue_context()
    hold_worker(ctx, function()
        ctx.queue:enqueue(SERIES.key, { CHAPTER.id })
        local dest = ctx.queue.current.dest
        fs.mkdirp(dest:match("^(.*)/[^/]+$"))
        T.ok(fs.write_atomic(dest .. ".part", "zip a metà"))
        ctx.queue:pause()
        T.ok(not fs.exists(dest .. ".part"), ".part tolto")
        T.eq(ctx.queue.current, nil, "capitolo fermato")
    end)
    -- the final rename already done (complete and verified by the worker): kept
    ctx = queue_context()
    hold_worker(ctx, function(started)
        local cancelled = false
        local Async = require("tascabile/network/async")
        local run = Async.run
        Async.run = function(fn, callback)
            local h = run(fn, callback)
            h.cancel = function() cancelled = true end
            return h
        end
        ctx.queue:enqueue(SERIES.key, { CHAPTER.id })
        Async.run = run
        local dest = ctx.queue.current.dest
        fs.mkdirp(dest:match("^(.*)/[^/]+$"))
        T.ok(fs.write_atomic(dest, "CBZ finito, non ancora registrato"))
        ctx.queue:pause()
        T.ok(not cancelled, "il worker finisce")
        T.ok(fs.is_file(dest), "CBZ tenuto")
        T.ok(ctx.queue.paused, "coda in pausa")
        started[#started]({ path = dest, size = fs.size(dest), pages = 1 })
        local info = ctx.library:download(SERIES.key, CHAPTER.id)
        T.eq(info and info.path, dest, "capitolo registrato")
        T.eq(ctx.queue.current, nil)
        T.ok(ctx.queue.paused, "la coda resta in pausa, nessun capitolo dopo")
    end)
end)

T.test("T-12: un CBZ già registrato non si tocca all'annullamento", function()
    local ctx = queue_context()
    ctx.queue:enqueue(SERIES.key, { CHAPTER.id })
    local info = T.ok(ctx.library:download(SERIES.key, CHAPTER.id))
    hold_worker(ctx, function()
        local CH2 = { id = "c-2", label = "Capitolo 2", number = 2, order = 2, url = CHAPTER.url }
        ctx.library:set_chapters(SERIES.key, { CHAPTER, CH2 })
        ctx.queue:enqueue(SERIES.key, { CH2.id })
        ctx.queue.current.dest = info.path -- worst case: same name
        ctx.queue:cancel(SERIES.key, CH2.id)
        T.ok(fs.is_file(info.path), "capitolo scaricato intatto")
    end)
end)

T.test("T-12: CBZ finito ma non registrato (errore della Libreria) tolto dal disco", function()
    local ctx = queue_context()
    hold_worker(ctx, function(started)
        ctx.queue:enqueue(SERIES.key, { CHAPTER.id })
        local dest = ctx.queue.current.dest
        fs.mkdirp(dest:match("^(.*)/[^/]+$"))
        T.ok(fs.write_atomic(dest, "CBZ finito"))
        local set_download = ctx.library.set_download
        ctx.library.set_download = function() return nil, "errore della libreria" end
        started[1]({ path = dest, pages = 1 })
        ctx.library.set_download = set_download
        T.eq(ctx.queue:state(SERIES.key, CHAPTER.id), "failed")
        T.ok(not fs.exists(dest), "CBZ orfano tolto")
    end)
end)

T.test("T-12: promozione con salvataggio non riuscito non lascia la copia", function()
    local ctx = queue_context()
    local tmp = ctx:online_dir() .. "/promuovi.cbz"
    fs.mkdirp(ctx:online_dir())
    T.ok(fs.write_atomic(tmp, "CBZ della lettura online"))
    T.ok(ctx.library:set_download(SERIES.key, CHAPTER.id, { path = tmp, temporary = true, pages = 1 }))
    local save = ctx.library.save
    ctx.library.save = function() return nil, "disco pieno" end
    local promoted, err = ctx.queue:_promote(SERIES.key, CHAPTER.id, ctx.library:download(SERIES.key, CHAPTER.id))
    ctx.library.save = save
    T.eq(promoted, nil)
    T.contains(err, "disco pieno")
    local left = {}
    local function walk(d)
        for _, name in ipairs(fs.list(d)) do
            local p = d .. "/" .. name
            if fs.is_dir(p) then walk(p) elseif name:find("%.cbz$") then left[#left + 1] = p end
        end
    end
    walk(ctx:download_dir())
    T.eq(#left, 0, "nessuna copia nella cartella dei download: " .. table.concat(left, ", "))
    T.ok(fs.is_file(tmp), "la copia online resta")
    T.eq(ctx.library:download(SERIES.key, CHAPTER.id).path, tmp, "registrazione com'era")
end)

T.test("T-13: «Togli i non riusciti» cancella anche le pagine già scaricate", function()
    local ctx = queue_context()
    local Worker = require("tascabile/downloads/worker")
    local CH2 = { id = "c-2", label = "Capitolo 2", number = 2, order = 2, url = CHAPTER.url }
    ctx.library:set_chapters(SERIES.key, { CHAPTER, CH2 })
    ctx.queue:pause()
    ctx.queue:enqueue(SERIES.key, { CHAPTER.id, CH2.id })
    ctx.queue:jobs()[1].state = "failed"
    local failed_work = Worker.work_path(ctx:work_dir(), SERIES.key, CHAPTER.id)
    local queued_work = Worker.work_path(ctx:work_dir(), SERIES.key, CH2.id)
    for _, w in ipairs({ failed_work, queued_work }) do
        fs.mkdirp(w)
        T.ok(fs.write_atomic(w .. "/0001.jpg", T.JPEG))
    end
    T.eq(ctx.queue:clear_finished(), 1, "quanti capitoli avevano pagine parziali (l'avviso lo dice)")
    T.eq(#ctx.queue:jobs(), 1)
    T.ok(not fs.exists(failed_work), "pagine del capitolo non riuscito cancellate")
    T.ok(fs.is_file(queued_work .. "/0001.jpg"), "il capitolo ancora in coda tiene le sue pagine")
end)

T.test("T-14: prima di scrivere il CBZ servono il margine più il capitolo; spazio illeggibile nel registro", function()
    local Log = require("tascabile/util/log")
    local MB = 1024 * 1024
    local page = T.JPEG .. string.rep("z", 300 * 1024)
    -- enough at the start, then the pages took the room: margin + chapter no longer fit
    local calls = 0
    local npages = #MangaWorld.parse_pages(T.fixture("mangaworld/reader-berserk-list-2026-11.html"))
    local job = job_for(routes_with_images(page), { free_space = function()
        calls = calls + 1
        if calls <= 1 + npages then return 500 * MB end -- the start and every page
        return 200 * MB + 100 * 1024 -- the margin, and less than one chapter more
    end })
    local info, err = Worker.download(job)
    T.eq(info, nil)
    T.eq(err and err.kind, "space", "spazio insufficiente prima dello zip")
    T.contains(err and err.message or "", "Spazio insufficiente")
    T.ok(calls >= 2, "controllato di nuovo prima dello zip")
    local dest = Worker.chapter_path(job.root, SERIES, CHAPTER)
    T.ok(not fs.exists(dest .. ".part") and not fs.exists(dest), "nessun CBZ a metà")
    -- the pages stay for a later resume
    local work = Worker.work_path(job.work_root, SERIES.key, CHAPTER.id)
    T.ok(#fs.list(work) > 0, "pagine tenute per la ripresa")
    -- free space unknown: the download goes on, with a line in the log
    Log.recent = {}
    job = job_for(routes_with_images(T.JPEG), { free_space = function() return nil end })
    T.ok(Worker.download(job))
    T.ok(Log.has("spazio libero"), "spazio illeggibile nel registro")
end)

T.test("T-14: il margine si controlla prima di ogni pagina, non solo all'inizio e prima dello zip", function()
    local MB = 1024 * 1024
    local page = T.JPEG .. string.rep("z", 300 * 1024)
    local calls = 0
    -- room at the start and for two pages, then the disk fills (another program, big pages)
    local job, log = job_for(routes_with_images(page), { free_space = function()
        calls = calls + 1
        if calls <= 3 then return 500 * MB end
        return 200 * MB + 10 * MB -- margin + less than one page at most (30 MB)
    end })
    local info, err = Worker.download(job)
    T.eq(info, nil)
    T.eq(err and err.kind, "space", "fermo prima della pagina che non ci starebbe")
    local images = 0
    for _, req in ipairs(log) do if req.url ~= READER then images = images + 1 end end
    T.eq(images, 2, "scaricate solo le pagine con spazio")
    local work = Worker.work_path(job.work_root, SERIES.key, CHAPTER.id)
    local kept = 0
    for _, name in ipairs(fs.list(work)) do if name:match("^%d+%.%a+$") then kept = kept + 1 end end
    T.eq(kept, 2, "le due pagine restano per la ripresa")
end)

T.test("T-11: un download rimasto da prima del riavvio si ferma prima di ripartire", function()
    local Queue = require("tascabile/downloads/queue")
    local proc, killed = Queue.proc, {}
    -- /proc/<pid>/stat: pid (comm) state ppid pgrp … field 22 = start time
    local function stat_line(pid, pgrp, start)
        -- a name with spaces and parentheses: the fields count after the last ")"
        local f = { tostring(pid), "(lua jit) (x))", "S", "1", tostring(pgrp) }
        for _ = 6, 21 do f[#f + 1] = "0" end
        f[#f + 1] = tostring(start)
        return table.concat(f, " ")
    end
    local alive, boot = {}, { id = "boot-1" }
    Queue.proc = {
        stat = function(pid) return alive[pid] end,
        kill_group = function(pid) killed[#killed + 1] = pid end,
        boot_id = function() return boot.id end,
        self_ids = function() return 100, 100 end,
    }
    local ok, err = pcall(function()
        local ctx = queue_context()
        local Async = require("tascabile/network/async")
        local run = Async.run
        Async.run = function() return { cancel = function() end, pid = 4242 } end
        ctx.queue.schedule = function() end
        alive[4242] = stat_line(4242, 4242, 777)
        ctx.queue:enqueue(SERIES.key, { CHAPTER.id })
        Async.run = run
        local file = ctx.data_dir .. "/cache/download-worker.lua"
        T.ok(fs.is_file(file), "il pid del download è annotato")
        -- KOReader restarts while the download runs: the new queue stops the old one
        local again = Queue.new(ctx, { schedule = function() end })
        T.eq(killed[1], 4242, "processo rimasto fermato")
        T.ok(not fs.is_file(file))
        T.eq(again.store.data.jobs[1].state, "queued", "il capitolo riparte dalla coda")
        -- same pid, another process (start time differs): never touched
        killed = {}
        T.ok(fs.write_atomic(file, 'return { pid = 4242, start = "111", boot = "boot-1" }'))
        Queue.new(ctx, { schedule = function() end })
        T.eq(#killed, 0, "un processo estraneo con lo stesso pid non si tocca")
        T.ok(not fs.is_file(file))
        -- a process that is not the group leader: not ours either
        alive[4243] = stat_line(4243, 1, 777)
        T.ok(fs.write_atomic(file, 'return { pid = 4243, start = "777", boot = "boot-1" }'))
        Queue.new(ctx, { schedule = function() end })
        T.eq(#killed, 0)
        -- the Kindle restarted: the start times count from the new boot, never trusted
        alive[4245] = stat_line(4245, 4245, 777)
        T.ok(fs.write_atomic(file, 'return { pid = 4245, start = "777", boot = "boot-0" }'))
        Queue.new(ctx, { schedule = function() end })
        T.eq(#killed, 0, "dopo un riavvio del Kindle nessun kill")
        T.ok(fs.write_atomic(file, 'return { pid = 4245, start = "777" }'))
        Queue.new(ctx, { schedule = function() end })
        T.eq(#killed, 0, "nota senza avvio (versione precedente): nessun kill")
        -- never KOReader itself or its group
        alive[100] = stat_line(100, 100, 777)
        T.ok(fs.write_atomic(file, 'return { pid = 100, start = "777", boot = "boot-1" }'))
        Queue.new(ctx, { schedule = function() end })
        T.eq(#killed, 0, "mai il processo o il gruppo di KOReader")
        -- finished or stopped normally: the note goes away
        local q = Queue.new(ctx, { schedule = function() end })
        ctx.queue = q
        Async.run = function() return { cancel = function() end, pid = 4244 } end
        alive[4244] = stat_line(4244, 4244, 900)
        q:enqueue(SERIES.key, { CHAPTER.id })
        Async.run = run
        T.ok(q.current, "il capitolo è partito")
        T.ok(fs.is_file(file))
        q:pause()
        T.ok(not fs.is_file(file), "tolto alla pausa")
        -- and at the end of the download
        local done
        Async.run = function(_, callback) done = callback return { cancel = function() end, pid = 4246 } end
        alive[4246] = stat_line(4246, 4246, 901)
        q:resume()
        Async.run = run
        T.ok(done and fs.is_file(file), "annotato")
        done(nil, { kind = "integrity", message = "pagina guasta" })
        T.ok(not fs.is_file(file), "tolto alla fine del download")
        -- revisione della 0.36.0: without boot_id nothing is stopped, but the log says so
        local Log = require("tascabile/util/log")
        Log.recent = {}
        boot.id = nil
        Async.run = function(_, callback) done = callback return { cancel = function() end, pid = 4247 } end
        alive[4247] = stat_line(4247, 4247, 902)
        q:enqueue(SERIES.key, { CHAPTER.id }, { force = true })
        if not q.current then q:resume() end
        Async.run = run
        T.ok(not fs.is_file(file), "senza boot_id nessuna nota")
        T.ok(Log.has("boot_id"), "e una riga nel registro")
        T.ok(fs.write_atomic(file, 'return { pid = 4247, start = "902", boot = "boot-1" }'))
        Log.recent = {}
        Queue.new(ctx, { schedule = function() end })
        T.eq(#killed, 0, "senza boot_id nessun kill")
        T.ok(Log.has("boot_id"), "detto nel registro anche all'avvio")
    end)
    Queue.proc = proc
    assert(ok, err)
end)

T.test("C4: per la cache si guardano solo le serie che ne hanno, senza tenerle in memoria", function()
    local ctx = queue_context()
    ctx.queue:enqueue(SERIES.key, { CHAPTER.id }, { temporary = true })
    local lib = ctx.library
    local other = lib:upsert({ source = "mangaworld", id = "77/altra", title = "Altra" }).key
    lib:set_chapters(other, { { id = "k1", label = "1", order = 1 } })
    local file = T.tmpdir("c4-q") .. "/k1.cbz"
    fs.write_atomic(file, "PK")
    lib:set_download(other, "k1", { path = file })
    T.same(ctx.queue:_cache_keys(), { SERIES.key })
    T.ok(lib:save())
    lib.chapter_stores = {}
    local n, bytes = ctx.queue:cache_size()
    T.eq(n, 1)
    T.ok(bytes > 0)
    T.eq(next(lib.chapter_stores), nil)
    T.eq(ctx.queue:evict_online(0), 1, "Svuota ora la toglie davvero")
    T.eq(ctx.queue:cache_size(), 0)
    T.eq(fs.is_file(file), true, "lo scaricato resta")
end)

T.test("coda: la copia già passata nei download si toglie anche se KOReader si chiude prima del libro", function()
    local Queue = require("tascabile/downloads/queue")
    local ctx = queue_context()
    ctx.queue:enqueue(SERIES.key, { CHAPTER.id }, { temporary = true })
    local info = T.ok(ctx.library:download(SERIES.key, CHAPTER.id))
    ctx.queue:pin_file(info.path)
    ctx.queue:enqueue(SERIES.key, { CHAPTER.id })
    local promoted = T.ok(ctx.library:download(SERIES.key, CHAPTER.id))
    T.eq(fs.is_file(info.path), true, "ancora aperta")
    -- killed here: a new session, KOReader opening that very file
    ctx.opening_file = info.path
    local again = Queue.new(ctx, { schedule = function() end })
    T.eq(fs.is_file(info.path), true, "KOReader la sta riaprendo")
    ctx.opening_file = nil
    again = Queue.new(ctx, { schedule = function() end })
    T.eq(fs.is_file(info.path), false)
    T.eq(next(again.promoted_cache), nil)
    T.eq(fs.is_file(promoted.path), true)
    -- never a path outside the cache, never a registered file
    local outside = T.tmpdir("promoted-out") .. "/x.cbz"
    fs.write_atomic(outside, "PK")
    again.store.data.promoted = { [outside] = true, [promoted.path] = true }
    again.store:mark_dirty()
    T.ok(again:save())
    Queue.new(ctx, { schedule = function() end })
    T.eq(fs.is_file(outside), true)
    T.eq(fs.is_file(promoted.path), true)
end)
