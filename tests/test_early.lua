-- T-7 (leggere mentre scarica) e T-8 (il capitolo successivo da solo): rete lenta finta.
-- Il worker gira in una coroutine che si ferma a ogni immagine; il lettore finto ricarica
-- il documento come ReaderUI:reloadDocument.
local T = require("t")
local S = require("stubs/koreader")
local Async = require("tascabile/network/async")
local Bridge = require("tascabile/reader/bridge")
local Context = require("tascabile/core/context")
local Early = require("tascabile/downloads/early")
local ImageSize = require("tascabile/util/imagesize")
local MangaWorld = require("tascabile/sources/mangaworld")
local Worker = require("tascabile/downloads/worker")
local fs = require("tascabile/util/fs")
local model = require("tascabile/core/model")
local zip = require("tascabile/downloads/zip")
local ReaderUI = require("apps/reader/readerui")

local function be16(n) return string.char(math.floor(n / 256) % 256, n % 256) end
local function jpeg(w, h)
    return "\255\216\255\224\0\16JFIF\0\1\1\0\0\1\0\1\0\0\255\192\0\17\8" .. be16(h) .. be16(w)
        .. "\3\1\34\0\2\17\1\3\17\1" .. string.rep("x", 200) .. "\255\217"
end

local READER = T.fixture("mangaworld/reader-berserk-list-2026-11.html")
local PAGES = {}
for i, u in ipairs(MangaWorld.parse_pages(READER)) do PAGES[u] = i end
local KEY = "mangaworld:2278/berserk"

T.test("zip che cresce: le voci si aggiungono in coda, i dati già scritti non si muovono", function()
    local path = T.tmpdir("grow") .. "/a.cbz"
    local z = assert(zip.grow(path))
    T.ok(z:add("0002-0.png", T.PNG))
    T.ok(z:add("0001.jpg", T.JPEG))
    T.ok(z:finish())
    T.eq(zip.verify(path), 2)
    local before = fs.read(path)
    T.ok(z:add("0002.jpg", T.JPEG .. "2"))
    z:remove("0002-0.png")
    T.ok(z:finish())
    T.eq(fs.read(path):sub(1, #before), before, "chi ha già aperto l'archivio legge ancora gli stessi dati")
    local list = zip.list(path)
    T.eq(#list, 2)
    T.eq(list[1].name, "0001.jpg")
    T.eq(list[2].name, "0002.jpg")
    T.eq(zip.verify(path), 2)
    -- the final file takes the path: what is added later never lands in it
    fs.write_atomic(path .. ".new", "definitivo")
    T.ok(fs.replace(path .. ".new", path))
    T.ok(z:add("0003.jpg", T.JPEG))
    T.ok(z:finish())
    z:close()
    T.eq(fs.read(path), "definitivo")
end)

--- Un dispositivo finto: contesto, rete a comando, lettore. `wide`: doppie pagine.
local function device(name, opts)
    opts = opts or {}
    local d = { net = true, wide = opts.wide or {}, tasks = {}, now = 1000, root = opts.root or T.tmpdir(name) }
    S.shown, S.scheduled, S.docsettings = {}, {}, opts.root and S.docsettings or {}
    local function transport(req)
        if PAGES[req.url] and coroutine.running() then coroutine.yield() end
        if not d.net then return { error = "timeout" } end
        local body
        if req.url:find("/manga/2278/berserk/read/", 1, true) then body = READER
        elseif PAGES[req.url] then body = d.wide[PAGES[req.url]] and jpeg(1800, 1300) or jpeg(900, 1300) end
        if not body then return { status = 404, headers = {}, body = "" } end
        if req.sink_path then fs.write_atomic(req.sink_path, body) body = nil end
        return { status = 200, headers = {}, body = body }
    end
    d.run = Async.run
    Async.run = function(fn, cb)
        local task = { cb = cb, co = coroutine.create(fn) }
        d.tasks[#d.tasks + 1] = task
        return { cancel = function() task.dead = true end }
    end
    d.ctx = Context.new({
        data_dir = d.root .. "/tascabile", download_dir = d.root .. "/Tascabile", transport = transport,
        clock = function() return d.now end, sleep = function(seconds) d.now = d.now + seconds end,
        opening_file = opts.opening_file,
    })
    local ctx = d.ctx
    ctx.queue.offline = function() return not d.net end
    ctx.queue.image_backend = {
        load = function(path) local w, h = ImageSize.from_file(path) return { w = w, h = h } end,
        size = function(img) return img.w, img.h end,
        write_rect = function(_, r, out) return fs.write_atomic(out, jpeg(r.w, r.h)) end,
        free = function() end,
    }
    if not opts.root then
        ctx.library:upsert({ source = "mangaworld", id = "2278/berserk", title = "Berserk", kind = "manga" })
        local list = {}
        for i = 1, 4 do
            list[i] = { id = "6a652c7ecb52c7154d4fad" .. (10 + i), label = "Capitolo " .. i, number = i }
        end
        ctx.library:set_chapters(KEY, model.normalize_chapters(list, "asc", "manga"))
        ctx.library:save()
    end
    d.ch = {}
    for i, ch in ipairs(ctx.library:chapter_data(KEY).chapters) do d.ch[i] = ch.id end

    -- one step of the network: a request answered (or refused), then the page is there
    function d.step(n)
        for _ = 1, n or 1 do
            local task
            for _, t in ipairs(d.tasks) do if not t.dead then task = t break end end
            if not task then return false end
            local r = { coroutine.resume(task.co) }
            if not r[1] then error(r[2], 0) end
            if coroutine.status(task.co) == "dead" then
                task.dead = true
                task.cb(r[2], r[3])
            end
        end
        return true
    end
    --- Fa arrivare le pagine fino alla `n`; poi il ciclo di UIManager gira un po'.
    function d.arrive(n)
        S.flush(2) -- the wait window starts the download on the next tick
        for _ = 1, 60 do
            local p = ctx.queue:progress()
            if p and p.done >= n or not d.step() then break end
        end
        S.flush(3)
    end
    function d.finish()
        S.flush(2)
        for _ = 1, 400 do if not d.step() then S.flush(3) if not d.step() then break end end end
        S.flush(6)
    end

    -- the reader: the page count is the one of the archive when it was opened
    local Plugin = dofile(T.root .. "/tascabile.koplugin/main.lua")
    Plugin._shared.ctx = ctx
    local function open(path)
        d.opens = (d.opens or 0) + 1
        d.path = path
        local images = 0
        d.names = {}
        for _, e in ipairs(zip.list(path)) do
            if not e.name:find("%.xml$") then images = images + 1 d.names[images] = e.name end
        end
        table.sort(d.names)
        local ds = require("docsettings"):open(path)
        local ui = { document = { file = path, getPageCount = function() return images end },
            menu = { registerToMainMenu = function() end }, view = { page_scroll = opts.scroll },
            status = { onEndOfBook = function() d.native_end = (d.native_end or 0) + 1 end } }
        d.page = math.min(ds:readSetting("last_page") or 1, images)
        ui.getCurrentPage = function() return d.page end
        ui.handleEvent = function(_, ev) if ev.name == "GotoPage" then d.go(ev.args[1]) end end
        local plugin = Plugin:new({ ui = ui })
        d.ui, d.plugin, ReaderUI.instance = ui, plugin, ui
        local function close()
            plugin:onCloseDocument()
            ds:saveSetting("last_page", d.page)
            ui.document = nil
        end
        function d.close() close() d.ui, ReaderUI.instance = nil, nil S.flush(4) end
        ui.switchDocument = function(_, p) close() open(p) end
        ui.reloadDocument = function(_, after_close)
            d.reloads = (d.reloads or 0) + 1
            close()
            after_close(path)
            open(path)
        end
        plugin:onReaderReady()
    end
    function d.go(page) d.page = page d.plugin:onPageUpdate(page) end
    d.show = ReaderUI.showReader
    ReaderUI.showReader = function(_, path) open(path) end
    function d.text()
        local out = {}
        for _, w in ipairs(S.shown) do
            local ok, txt = pcall(S.render, w)
            out[#out + 1] = (ok and txt or "") .. " " .. tostring(w.title or "") .. " " .. tostring(w.text or "")
        end
        return table.concat(out, "\n")
    end
    function d.off()
        Async.run, ReaderUI.showReader, ReaderUI.instance = d.run, d.show, nil
        Bridge.take_opening(d.path)
        Bridge.state.switching, Bridge.state.reopen, Bridge.state.reading = false, false, nil
        S.shown, S.scheduled = {}, {}
    end
    return d
end

--- Esegue la prova e rimette a posto i moduli comuni anche se fallisce.
local function with(name, opts, fn)
    T.test(name, function()
        local d = device("early", opts)
        local ok, err = xpcall(function() fn(d, d.ctx) end, debug.traceback)
        d.off()
        if not ok then error(err, 0) end
    end)
end

with("T-7: si apre con le prime pagine, cresce dove serve e finisce con il capitolo intero", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    T.ok(Bridge.read(ctx, KEY, d.ch[1]))
    d.arrive(2)
    T.eq(d.opens, nil, "due pagine: non ancora")
    d.arrive(3)
    T.eq(d.opens, 1, "tre pagine: si legge")
    T.eq(#d.names, 24, "il conto delle pagine è già quello giusto")
    T.eq(d.names[3], "0003.jpg")
    T.eq(d.names[4], "0004-0.png", "poi i segnaposto")
    T.eq(ctx.library:download(KEY, d.ch[1]), nil, "non risulta scaricato")
    T.eq(ctx.library:file_state(KEY, d.ch[1]), "online")
    T.eq(require("docsettings"):open(d.path):readSetting("inverse_reading_order"), true, "da destra a sinistra")
    T.eq(d.plugin:current_chapter().chapter_id, d.ch[1], "il lettore sa che capitolo è")
    d.arrive(9)
    d.go(2) d.go(3)
    S.flush(3)
    T.eq(d.reloads, nil, "sulle pagine pronte nessuna ricarica")
    d.go(4)
    S.flush(3)
    T.eq(d.reloads, 1, "una ricarica porta tutte le pagine arrivate")
    T.eq(d.page, 4)
    T.eq(d.names[9], "0009.jpg")
    T.eq(d.names[10], "0010-0.png")
    T.eq(zip.verify(d.path), 24)
    -- the end arrives while reading: the pages of the replaced file are no longer readable on
    -- the Kindle, so the finished chapter opens at once, on the same page
    d.finish()
    T.ok(ctx.library:download(KEY, d.ch[1]), "adesso è scaricato")
    T.eq(d.reloads, 2)
    T.eq(d.page, 4)
    d.go(10)
    S.flush(3)
    T.eq(d.reloads, 2, "poi più nessuna ricarica")
    T.eq(d.page, 10)
    T.eq(d.names[24], "024.jpg", "il CBZ definitivo")
    T.eq(zip.verify(d.path), 25)
    T.eq(d.plugin._early, nil)
    T.eq(next(ctx.queue.early_files), nil)
    d.close()
    T.eq(ctx.library:progress(KEY, d.ch[1]).page, 10)
    T.eq(#ctx.queue:jobs(), 0)
end)

with("T-7: su una pagina che manca si aspetta; la fine non è mai «letto»", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    local sent = 0
    local set = ctx.library.set_progress
    ctx.library.set_progress = function(lib, key, ch, page, pages, ...)
        if pages and page >= pages then sent = sent + 1 end
        return set(lib, key, ch, page, pages, ...)
    end
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(3)
    d.go(24) -- straight to the last page
    S.flush(3)
    T.contains(d.text(), "Pagina in arrivo")
    d.plugin:onSuspend()
    T.eq(ctx.library:progress(KEY, d.ch[1]).page, 3, "la posizione è l'ultima pagina arrivata davvero")
    d.ui.status:onEndOfBook()
    S.flush(2)
    T.eq(d.native_end, nil, "la fine delle pagine arrivate non è la fine del capitolo")
    T.eq(d.plugin._chapter_end_open, nil, "nemmeno la scelta del capitolo successivo")
    T.eq(ctx.library:is_read(KEY, d.ch[1]), false)
    d.arrive(20)
    T.eq(d.reloads, nil, "la 24 non c'è ancora")
    d.finish()
    T.eq(d.reloads, 1)
    T.eq(d.page, 24)
    T.ok(not d.text():find("Pagina in arrivo", 1, true), "l'avviso si chiude da solo")
    T.eq(sent, 0, "nessuna pagina finale segnata prima della fine vera")
    d.ui.status:onEndOfBook()
    T.eq(ctx.library:is_read(KEY, d.ch[1]), true, "con il capitolo intero la fine vale")
end)

with("T-7: doppie pagine divise, la pagina resta quella giusta", { wide = { [2] = true, [5] = true } }, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(3)
    T.eq(#d.names, 25, "4 pagine pronte (la 2 divisa) e 21 segnaposto")
    T.eq(d.names[2], "0002-1.jpg")
    T.eq(d.names[3], "0002-2.jpg")
    T.eq(d.names[5], "0004-0.png")
    d.arrive(7)
    d.go(7) -- the placeholder of page 6: now page 5, a spread, comes before it
    S.flush(3)
    T.eq(d.names[d.page], "0006.jpg")
    T.eq(d.page, 8)
    -- the placeholder of page 10, reloaded on the finished chapter
    d.go(d.plugin._early.ready + 3)
    d.finish()
    T.eq(#d.names, 26)
    T.eq(d.names[d.page], "012.jpg", "la 10 della fonte: due divisioni prima")
    T.eq(ctx.library:download(KEY, d.ch[1]).split_at, nil, "niente dati in più nella Libreria")
end)

with("T-7: si riapre appena c'è la pagina dove si era rimasti (le metà contano)", { wide = { [2] = true } }, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    ctx.library:set_progress(KEY, d.ch[1], 7, 25)
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(5)
    T.eq(d.opens, nil)
    T.contains(d.text(), "dove eri rimasto")
    d.arrive(6)
    T.eq(d.opens, 1)
    T.eq(d.page, 7)
    T.eq(d.names[7], "0006.jpg")
end)

with("T-7: rete persa a metà: aspetta, poi riprende dalle pagine già arrivate", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(5)
    d.net = false
    d.step(5)
    S.flush(1)
    local job = ctx.queue:jobs()[1]
    T.eq(job.state, "queued", "non è un errore: aspetta la rete")
    T.ok(ctx.queue.waiting and ctx.queue.waiting.network)
    d.go(6)
    S.flush(2)
    T.contains(d.text(), "In attesa della rete")
    d.net = true
    ctx.queue:network_back()
    d.finish()
    T.eq(d.page, 6)
    T.eq(#d.names, 24)
    T.ok(ctx.library:download(KEY, d.ch[1]))
    T.eq(#fs.list(ctx:online_dir()), 1, "un file solo nella cache")
end)

with("T-7: uscita a metà: il download finisce, la posizione resta", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(6)
    d.go(3)
    d.close()
    T.eq(ctx.library:progress(KEY, d.ch[1]).page, 3)
    T.eq(ctx.library:is_read(KEY, d.ch[1]), false)
    T.eq(#ctx.queue:jobs(), 1, "il download va avanti")
    -- opened again before the end: the same early copy, with what has arrived
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(8)
    T.eq(d.opens, 2)
    T.ok(d.plugin._early.ready >= 6)
    d.close()
    d.finish()
    T.ok(ctx.library:download(KEY, d.ch[1]))
    T.eq(fs.is_file(d.path .. ".anteprima"), false)
end)

with("T-7: annullato dalla coda mentre si legge: lo dice, con «Riprova»", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(4)
    ctx.queue:cancel(KEY, d.ch[1])
    T.eq(fs.is_file(d.path), true, "aperta nel lettore: le pagine arrivate si leggono ancora")
    d.go(5)
    S.flush(3)
    T.contains(d.text(), "Le altre pagine non sono arrivate")
    T.eq(ctx.library:download(KEY, d.ch[1]), nil)
    d.close()
    T.eq(fs.is_file(d.path), false, "chiuso il libro, l'anteprima va via")
    T.eq(next(ctx.queue.promoted_cache), nil)
end)

with("0.50.2: annullato mentre si legge, poi chiesto di nuovo: si riapre e finisce", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(4)
    local path = d.path
    ctx.queue:cancel(KEY, d.ch[1])
    Bridge.read(ctx, KEY, d.ch[1], { reader_ui = d.ui })
    d.arrive(6)
    T.eq(d.opens, 2)
    T.eq(d.path, path, "lo stesso nome")
    d.finish()
    T.eq(ctx.library:file_state(KEY, d.ch[1]), "cached")
    T.eq(zip.verify(path), 25)
    d.close()
    T.eq(fs.is_file(path), true, "il capitolo finito resta")
    T.eq(#fs.list(ctx:online_dir()), 1)
end)

with("0.50.2: annullato, poi «Riprova» senza che arrivi niente: il file aperto resta", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(4)
    ctx.queue:cancel(KEY, d.ch[1])
    ctx.queue:_remove_work({ key = KEY, chapter = d.ch[1] })
    d.net = false
    Bridge.read(ctx, KEY, d.ch[1], { reader_ui = d.ui })
    S.flush(3)
    d.step(5)
    T.eq(fs.is_file(d.path), true)
    ctx.queue:cancel(KEY, d.ch[1])
    T.eq(fs.is_file(d.path), true, "annullato di nuovo: ancora leggibile")
    d.close()
    T.eq(#fs.list(ctx:online_dir()), 0, "chiuso il libro non resta niente")
end)

with("0.50.2: pausa a capitolo finito ma non ancora registrato: non si butta via", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(6)
    d.close()
    local task
    for _, t in ipairs(d.tasks) do if not t.dead then task = t end end
    local answer
    while coroutine.status(task.co) ~= "dead" do answer = { coroutine.resume(task.co) } end
    T.eq(answer[1], true)
    T.ok(answer[2].part and fs.is_file(answer[2].part))
    ctx.queue.current.job.interactive = nil
    ctx.queue:pause()
    T.eq(task.dead, nil, "il worker non si ferma")
    task.dead = true
    task.cb(answer[2], answer[3])
    T.eq(ctx.library:file_state(KEY, d.ch[1]), "cached")
    T.eq(ctx.queue.paused, true)
end)

with("0.50.2: scorrimento, il punto esatto si ritrova solo se si vedono pagine vere", { scroll = true }, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(6)
    local ready, seen = d.plugin._early.ready, nil
    local take = Bridge.take_opening
    Bridge.take_opening = function(...)
        local request = take(...)
        seen = request and request.location
        return request
    end
    local ok, err = xpcall(function()
        d.ui.paging = { getBookLocation = function() return { { page = ready }, { page = ready + 1 } } end }
        Bridge.reload_early(ctx, d.ui, d.path, nil, ready)
        T.eq(seen, nil, "un segnaposto in vista: basta la pagina")
        d.ui.paging = { getBookLocation = function() return { { page = 1 }, { page = 2 } } end }
        Bridge.reload_early(ctx, d.ui, d.path, nil, ready)
        T.eq(seen and seen[2].page, 2)
    end, debug.traceback)
    Bridge.take_opening = take
    if not ok then error(err, 0) end
end)

with("0.50.2: il capitolo finito non prende il posto del file aperto senza riaprirlo", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(6)
    d.go(3)
    local size, replaced = fs.size(d.path), nil
    local place = ctx.queue._place
    ctx.queue._place = function(q, info)
        T.eq(fs.size(d.path), size, "il worker non ha toccato il file aperto")
        T.ok(info.part and fs.is_file(info.part), "il capitolo finito è accanto")
        replaced = true
        return place(q, info)
    end
    -- a window over the reader: the document is reopened when it goes
    local top = { title = "menu" }
    S.shown[#S.shown + 1] = top
    d.finish()
    T.ok(replaced)
    T.eq(d.reloads, nil, "con un menu aperto si aspetta")
    T.eq(fs.is_file(d.path .. ".part"), false)
    for i, w in ipairs(S.shown) do if w == top then table.remove(S.shown, i) break end end
    S.flush(3)
    T.eq(d.reloads, 1)
    T.eq(d.page, 3)
    T.eq(zip.verify(d.path), 25)
end)

with("0.50.2: girando pagina a capitolo finito si riapre subito, anche con un avviso sopra", {}, function(d)
    d.ctx.settings:set("prepare_next", false)
    Bridge.read(d.ctx, KEY, d.ch[1])
    d.arrive(6)
    S.shown[#S.shown + 1] = { text = "avviso" }
    d.finish()
    T.eq(d.reloads, nil)
    d.go(2)
    S.flush(1)
    T.eq(d.reloads, 1)
    T.eq(d.page, 2)
end)

T.test("T-7: KOReader chiuso a metà: l'anteprima non resta e il capitolo si richiede", function()
    local d = device("early-kill", {})
    d.ctx.settings:set("prepare_next", false)
    d.ctx:save()
    Bridge.read(d.ctx, KEY, d.ch[1])
    d.arrive(5)
    local path, root = d.path, d.root
    local ok, saved = pcall(function() d.ctx.queue:save() d.ctx.library:save() end)
    d.off()
    T.ok(ok, saved)
    T.eq(fs.is_file(path), true)
    d = device("early-kill", { root = root })
    local passed, err = xpcall(function()
        T.eq(fs.is_file(path), false, "tolta alla ripartenza")
        T.eq(d.ctx.queue.left_early[path].chapter, d.ch[1])
        T.eq(d.ctx.library:download(KEY, d.ch[1]), nil)
        Bridge.read(d.ctx, KEY, d.ch[1])
        d.arrive(6)
        T.eq(d.opens, 1, "si riapre dalle pagine già scaricate")
    end, debug.traceback)
    d.off()
    if not passed then error(err, 0) end
end)

with("T-7: poco spazio: si aspetta il capitolo intero, come prima", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    local free = fs.free_space
    -- room for the next image (30 MB), not for the early copy too
    fs.free_space = function() return 230 * 1024 * 1024 + 5000 end
    local ok, err = pcall(function()
        Bridge.read(ctx, KEY, d.ch[1])
        S.flush(2)
        d.arrive(8)
        T.eq(d.opens, nil)
        T.ok(ctx.queue.current, ctx.queue:jobs()[1] and ctx.queue:jobs()[1].error)
        T.eq(ctx.queue.current.early_refused, true)
    end)
    fs.free_space = free
    T.ok(ok, err)
    d.finish()
    T.eq(d.opens, 1)
    T.eq(d.plugin._early, nil)
end)

with("T-7: scorrimento continuo: si ricarica già sull'ultima pagina pronta", { scroll = true }, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(3)
    d.arrive(7)
    d.go(3)
    S.flush(3)
    T.eq(d.reloads, 1)
    T.eq(d.page, 3, "senza cambiare pagina")
end)

with("0.49.2: ferma sull'ultima pagina, a «23 di 24»: aspetta, senza ricariche a vuoto", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(23)
    d.go(24)
    S.flush(12)
    T.eq(d.reloads or 0, 0, "la pagina non c'è: niente da ricaricare")
    T.contains(d.text(), "Pagina in arrivo")
    d.net = false
    d.step(5)
    S.flush(8)
    T.eq(d.reloads or 0, 0, "nemmeno senza rete")
    d.net = true
    ctx.queue:network_back()
    d.finish()
    T.eq(d.reloads, 1)
    T.eq(d.page, 24)
    T.eq(d.names[24], "024.jpg")
end)

with("T-7: la ricarica non è un'uscita dal libro: la scheda della serie non si apre", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    ctx.settings:set("return_after_reading", true)
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(3)
    d.arrive(6)
    d.go(4)
    S.flush(3)
    T.eq(d.reloads, 1)
    T.ok(not Bridge.state.reopen, "il libro è ancora aperto")
    T.ok(not Bridge.state.switching, "e l'uscita vera vale ancora")
    d.close()
    T.eq(Bridge.state.reopen, true)
end)

with("T-7: libro chiuso mentre si aspetta una pagina: l'attesa finisce, niente si riapre", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(3)
    d.go(4)
    S.flush(2)
    T.contains(d.text(), "Pagina in arrivo")
    d.close()
    d.finish()
    T.ok(ctx.library:download(KEY, d.ch[1]))
    T.eq(d.opens, 1)
    T.eq(d.reloads, nil)
    T.ok(not d.text():find("Pagina in arrivo", 1, true))
end)

with("T-7: cartella di lavoro persa mentre manca la rete: si ricomincia nello stesso file", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(5)
    d.net = false
    d.step(5)
    S.flush(1)
    ctx.queue:_remove_work(ctx.queue:jobs()[1])
    d.net = true
    ctx.queue:network_back()
    d.finish()
    local info = ctx.library:download(KEY, d.ch[1])
    T.ok(info, "il capitolo finito prende il posto dell'anteprima")
    T.eq(info.path, d.path)
    T.eq(#fs.list(ctx:online_dir()), 1)
end)

with("0.49.2: un altro capitolo aperto passa davanti a quello lasciato a metà", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    local q = ctx.queue
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(5)
    d.close()
    Bridge.read(ctx, KEY, d.ch[3])
    S.flush(2)
    T.eq(q.current.job.chapter, d.ch[3], "subito quello toccato adesso")
    local left = q:find(KEY, d.ch[1])
    T.eq(left.state, "queued")
    T.eq(left.partial.done, 5, "le pagine del primo restano")
    d.arrive(3)
    T.eq(d.opens, 2)
    T.eq(d.plugin:tracking().chapter, d.ch[3])
    -- open now: the first one waits for its turn and does not take the place back
    local running = q.current
    q:start()
    T.eq(q.current, running)
    d.finish()
    T.ok(ctx.library:download(KEY, d.ch[3]))
    T.ok(ctx.library:download(KEY, d.ch[1]), "poi finisce anche il primo")
    T.eq(#q:jobs(), 0)
end)

with("0.49.2: «Capitolo successivo» a metà lettura e «Annulla»: riprende quello aperto", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    local q = ctx.queue
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(5)
    d.plugin:adjacent(1)
    S.flush(2)
    T.eq(q.current.job.chapter, d.ch[2])
    q:cancel(KEY, d.ch[2])
    S.flush(3)
    T.eq(q.current.job.chapter, d.ch[1])
    d.go(9)
    d.arrive(12)
    T.eq(d.page, 9)
    T.eq(d.names[9], "0009.jpg")
end)

with("0.49.2: chiuso su una pagina in arrivo, KOReader ricorda l'ultima arrivata", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(3)
    d.go(10)
    local saved = { last_page = 10 }
    d.ui.doc_settings = { saveSetting = function(_, k, v) saved[k] = v end }
    d.plugin:onSaveSettings()
    T.eq(saved.last_page, 3)
    d.go(2)
    saved.last_page = 2
    d.plugin:onSaveSettings()
    T.eq(saved.last_page, 2, "su una pagina arrivata non cambia niente")
end)

with("0.49.2: un'aggiunta non riuscita lascia un archivio leggibile", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(3)
    d.arrive(8)
    local early = d.plugin._early.file
    T.eq(early.done, 3)
    local read, n = fs.read, 0
    fs.read = function(path, ...)
        if path:find("%.jpg$") then n = n + 1 if n == 3 then return nil, "disco" end
            return read(path, ...) .. string.rep("x", 70000) -- longer than where the index is looked for
        end
        return read(path, ...)
    end
    local ok, done = pcall(early.extend, early, 8)
    fs.read = read
    T.ok(ok, done)
    T.eq(done, nil)
    T.eq(zip.verify(d.path), 24, "chi lo riapre lo trova intero")
    T.eq(early.done, 3)
    T.ok(early:extend(8))
    T.eq(zip.verify(d.path), 24)
    T.eq(zip.list(d.path)[8].name, "0008.jpg")
end)

with("0.49.2: l'anteprima non copre mai il capitolo finito", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    Bridge.read(ctx, KEY, d.ch[1])
    -- the download ends while the early copy is being written
    local create = Early.create
    local refused
    Early.create = function(opts)
        local first = opts.still
        opts.still = function() T.eq(first(), true) return false end
        local early, err = create(opts)
        refused = err
        return early, err
    end
    local ok, err = pcall(d.arrive, 4)
    Early.create = create
    T.ok(ok, err)
    T.eq(d.opens, nil)
    T.contains(refused, "pronto")
    -- and an archive that is not the worker's is not a downloaded chapter
    d.arrive(6)
    T.eq(d.opens, 1)
    local size = fs.size
    fs.size = function(path) return path == d.path and not coroutine.running() and 7 or size(path) end
    ok, err = pcall(d.finish)
    fs.size = size
    T.ok(ok, err)
    T.eq(ctx.library:download(KEY, d.ch[1]), nil)
    T.eq(ctx.queue:find(KEY, d.ch[1]).state, "failed")
    T.eq(ctx.queue.paused, false)
end)

with("0.49.2: ogni versione dell'anteprima ha una data sua (KOReader ricorda le pagine disegnate)", {}, function(d, ctx)
    if not fs.lfs then return end
    ctx.settings:set("prepare_next", false)
    local function date() return fs.lfs.attributes(d.path, "modification") end
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(3)
    local a = date()
    d.arrive(5) d.go(4) S.flush(3)
    local b = date()
    T.ok(b - a >= 2, "anche dove le date vanno di due in due secondi")
    T.ok(b < os.time() - 3600, "e mai quella del capitolo finito")
end)

with("T-8: con il capitolo completo si prepara il successivo, in silenzio", {}, function(d, ctx)
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(3)
    S.flush(6)
    T.eq(ctx.queue:find(KEY, d.ch[2]), nil, "finché il capitolo aperto non è completo, niente")
    for _ = 1, 60 do if ctx.library:download(KEY, d.ch[1]) then break end d.step() end
    S.flush(6)
    local job = ctx.queue:find(KEY, d.ch[2])
    T.ok(job and job.prefetch, "adesso sì")
    T.eq(#ctx.queue:jobs(), 0, "non è tra i download dell'utente")
    T.eq(ctx.queue:pending_count(), 0)
    T.eq(ctx.queue:state(KEY, d.ch[2]), nil)
    T.eq(ctx.queue:focus(), nil)
    d.finish()
    local info = ctx.library:download(KEY, d.ch[2])
    T.ok(info and info.temporary, "nella cache, non tra i download")
    T.eq(ctx.queue:find(KEY, d.ch[3]), nil, "uno solo in anticipo")
    T.eq(ctx.library:is_read(KEY, d.ch[2]), false)
    -- the next opens at once, and the one after it is prepared
    d.plugin:adjacent(1)
    S.flush(6)
    T.eq(d.plugin:tracking().chapter, d.ch[2])
    T.ok(ctx.queue:find(KEY, d.ch[3]).prefetch)
end)

--- Un capitolo completo aperto, con il successivo in preparazione.
local function reading(d, ctx, i)
    ctx.settings:set("prepare_next", false)
    Bridge.read(ctx, KEY, d.ch[i])
    d.finish()
    ctx.settings:set("prepare_next", true)
    d.close()
    Bridge.read(ctx, KEY, d.ch[i])
    S.flush(1)
end

with("T-8: ultimo capitolo, già scaricato, coda in pausa, senza rete, spento, cache piccola: niente", {}, function(d, ctx)
    reading(d, ctx, 4)
    S.flush(6)
    T.eq(#ctx.queue.store.data.jobs, 0, "dopo l'ultimo non c'è niente")
    d.close()
    local q = ctx.queue
    T.eq(q:prefetch(KEY, d.ch[4]), false, "già scaricato")
    q:pause()
    T.eq(q:prefetch(KEY, d.ch[2]), false, "coda in pausa")
    q:resume()
    d.net = false
    T.eq(q:prefetch(KEY, d.ch[2]), false, "senza rete non la accende")
    d.net = true
    ctx.settings:set("prepare_next", false)
    T.eq(q:prefetch(KEY, d.ch[2]), false, "interruttore spento")
    ctx.settings:set("prepare_next", true)
    T.eq(q:prefetch(KEY, d.ch[2], 200 * 1024 * 1024), false, "due capitoli così non stanno nella cache")
    T.eq(#q.store.data.jobs, 0)
end)

with("T-8: rete persa: sparisce senza avvisi, senza fermare la coda", {}, function(d, ctx)
    reading(d, ctx, 1)
    S.flush(6)
    T.ok(ctx.queue:find(KEY, d.ch[2]).prefetch)
    d.step(4)
    d.net = false
    S.shown = {}
    d.finish()
    T.eq(ctx.queue:find(KEY, d.ch[2]), nil)
    T.eq(#S.shown, 0, "nessun avviso")
    T.eq(ctx.queue:failed_count(), 0)
    T.eq(ctx.queue.paused, false)
    T.eq(ctx.queue.waiting, nil)
    T.eq(next(ctx.queue.breakers), nil)
    T.eq(fs.is_dir(Worker.work_path(ctx:work_dir(), KEY, d.ch[2])), false)
end)

with("T-8: un capitolo chiesto passa davanti; il successivo toccato si apre con le pagine già arrivate", {}, function(d, ctx)
    reading(d, ctx, 1)
    S.flush(6)
    d.arrive(8)
    local q = ctx.queue
    T.eq(q.current.job.chapter, d.ch[2])
    -- a download asked now takes the place
    q:enqueue(KEY, { d.ch[4] })
    T.eq(q.current.job.chapter, d.ch[4])
    T.eq(q:find(KEY, d.ch[2]).state, "queued")
    q:cancel(KEY, d.ch[4])
    S.flush(3)
    T.eq(q.current.job.chapter, d.ch[2], "poi riprende")
    -- moving to it while it is still being prepared
    d.plugin:adjacent(1)
    S.flush(2)
    T.eq(q:find(KEY, d.ch[2]).prefetch, nil, "ora è una lettura chiesta")
    d.arrive(9)
    T.eq(d.plugin:tracking().chapter, d.ch[2])
    T.ok(d.plugin._early and d.plugin._early.ready >= 8, "si apre subito, con quelle pagine")
    d.finish()
    T.ok(ctx.library:download(KEY, d.ch[2]))
end)

with("0.49.2: spento l'interruttore, il capitolo in preparazione si ferma", {}, function(d, ctx)
    reading(d, ctx, 1)
    S.flush(6)
    d.arrive(4)
    T.eq(ctx.queue.current.job.chapter, d.ch[2])
    ctx.queue:set_prepare_next(false)
    T.eq(ctx.settings:get("prepare_next"), false)
    T.eq(ctx.queue.current, nil)
    T.eq(ctx.queue:find(KEY, d.ch[2]), nil)
    T.eq(fs.is_dir(Worker.work_path(ctx:work_dir(), KEY, d.ch[2])), false)
end)

with("0.49.2: in fila dietro a un download, se intanto manca la rete non ci prova", {}, function(d, ctx)
    reading(d, ctx, 1)
    ctx.queue:enqueue(KEY, { d.ch[4] })
    S.flush(6)
    T.eq(ctx.queue:find(KEY, d.ch[2]).state, "queued", "prima il download chiesto")
    ctx.queue.offline = function() return true end
    d.finish()
    T.ok(ctx.library:download(KEY, d.ch[4]))
    T.eq(ctx.queue:find(KEY, d.ch[2]), nil)
    T.eq(ctx.library:download(KEY, d.ch[2]), nil)
end)

with("T-8: con un download fermo in attesa della rete non si prepara niente", {}, function(d, ctx)
    reading(d, ctx, 1)
    S.flush(6)
    local q = ctx.queue
    q:enqueue(KEY, { d.ch[4] })
    d.net = false
    d.step(3)
    S.flush(1)
    T.eq(q:find(KEY, d.ch[4]).state, "queued")
    T.ok(q.waiting)
    -- only the source of the download is down
    q._blocked = function(_, job) return job.chapter == d.ch[4] and {} or nil end
    T.eq(q:_next_job(), nil, "non passa davanti a chi aspetta")
    q._blocked = nil
end)

with("T-8: libro chiuso prima dei cinque secondi: niente da preparare", {}, function(d, ctx)
    reading(d, ctx, 1)
    d.close()
    S.flush(6)
    T.eq(ctx.queue:find(KEY, d.ch[2]), nil)
end)

with("0.49.2: «Annulla» sul capitolo che si stava preparando non lo lascia tra i download", {}, function(d, ctx)
    reading(d, ctx, 1)
    S.flush(6)
    d.step(2)
    local wait
    local Sheet = require("tascabile/ui/sheet")
    local original = Sheet.wait
    Sheet.wait = function(title, line, opts) wait = opts return original(title, line, opts) end
    d.plugin:adjacent(1)
    S.flush(1)
    Sheet.wait = original
    T.ok(wait, "la finestra di attesa")
    T.ok(ctx.queue:find(KEY, d.ch[2]))
    wait.on_cancel()
    T.eq(ctx.queue:find(KEY, d.ch[2]), nil)
    T.eq(#ctx.queue:jobs(), 0)
end)

T.test("T-8: dopo un riavvio il capitolo preparato a metà non resta in coda", function()
    local d = device("ahead-restart", {})
    local root = d.root
    local passed, err = xpcall(function()
        reading(d, d.ctx, 1)
        S.flush(6)
        d.arrive(4)
        T.ok(d.ctx.queue:find(KEY, d.ch[2]).prefetch)
        d.ctx.queue:save()
        d.ctx.library:save()
    end, debug.traceback)
    d.off()
    if not passed then error(err, 0) end
    d = device("ahead-restart", { root = root })
    local jobs = #d.ctx.queue.store.data.jobs
    local left = fs.is_dir(Worker.work_path(d.ctx:work_dir(), KEY, d.ch[2]))
    d.off()
    T.eq(jobs, 0)
    T.eq(left, false)
end)

T.test("T-7: la pagina segnaposto è nel plugin ed è un PNG intero", function()
    local data = fs.read(T.root .. "/tascabile.koplugin/icons/pagina-in-arrivo.png")
    T.eq(data and data:sub(1, 8), "\137PNG\r\n\26\n")
    T.eq(data:sub(-8, -5), "IEND")
    T.same({ ImageSize.from_bytes(data) }, { 1080, 1440 })
    T.eq(Early.FIRST, 3)
end)

T.test("attesa del capitolo: si controlla ogni quarto di secondo, il testo si rilegge ogni secondo", function()
    local Sheet = require("tascabile/ui/sheet")
    local UIManager = require("ui/uimanager")
    local schedule, delays, tick = UIManager.scheduleIn, {}, nil
    UIManager.scheduleIn = function(_, seconds, fn) delays[#delays + 1], tick = seconds, fn end
    local checks, texts = 0, 0
    local ok, err = xpcall(function()
        Sheet.wait("Preparazione", function() texts = texts + 1 return "pagina " .. texts end,
            { every = 1, check = 0.25, on_tick = function() checks = checks + 1 end })
        S.flush(3)
        T.ok(tick, "primo giro in programma")
        texts = 0
        for _ = 1, 8 do tick() end
        T.eq(checks, 8)
        T.eq(texts, 2)
        for _, seconds in ipairs(delays) do T.eq(seconds, 0.25) end
    end, debug.traceback)
    UIManager.scheduleIn = schedule
    assert(ok, err)
end)

with("il capitolo toccato passa davanti a un download normale, che poi riprende", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    local q = ctx.queue
    q:enqueue(KEY, { d.ch[1], d.ch[2] })
    d.arrive(5)
    T.eq(q.current.job.chapter, d.ch[1])
    -- another normal download does not take the place
    q:enqueue(KEY, { d.ch[4] })
    T.eq(q.current.job.chapter, d.ch[1])
    Bridge.read(ctx, KEY, d.ch[3])
    S.flush(2)
    T.eq(q.current.job.chapter, d.ch[3], "subito quello toccato")
    local left = q:find(KEY, d.ch[1])
    T.eq(left.state, "queued")
    T.eq(left.partial.done, 5, "le pagine restano")
    d.arrive(3)
    T.eq(d.opens, 1)
    T.eq(d.plugin:tracking().chapter, d.ch[3])
    T.eq(q.current.job.chapter, d.ch[3], "non si scambiano di nuovo")
    d.finish()
    for i = 1, 4 do T.ok(ctx.library:download(KEY, d.ch[i]), "capitolo " .. i) end
    T.eq(#q:jobs(), 0)
end)

with("un download normale con tutte le pagine arrivate finisce, anche se se ne tocca un altro", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    local q = ctx.queue
    q:enqueue(KEY, { d.ch[1] })
    d.arrive(5)
    q._partial = function() return { done = 24, total = 24 } end
    Bridge.read(ctx, KEY, d.ch[3])
    S.flush(2)
    T.eq(q.current.job.chapter, d.ch[1])
    q._partial = nil
end)

with("chiuso sull'ultima pagina ancora in arrivo, KOReader non segna 100%", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(6)
    local pages = d.ui.document:getPageCount()
    local ready = d.plugin._early.ready
    d.go(pages)
    local saved = { last_page = pages, percent_finished = 1 }
    d.ui.doc_settings = { saveSetting = function(_, k, v) saved[k] = v end }
    local document = d.ui.document
    d.ui.document = nil -- KOReader closes the document first, then saves
    d.plugin:onSaveSettings()
    d.ui.document = document
    T.eq(saved.last_page, ready)
    T.eq(saved.percent_finished, ready / pages)
    T.ok(saved.percent_finished < 1)
end)

with("il capitolo che l'utente aspetta non resta fermo per una rete caduta prima", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    local q = ctx.queue
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(5)
    local job = q:find(KEY, d.ch[1])
    T.ok(job.early)
    d.close()
    q:_stop_current()
    job.state = "queued"
    q.breakers.network = { scope = "network", failures = 1, retry_at = q.clock() + 60 }
    T.eq(q:_next_job(), nil, "da solo aspetta la rete")
    local awaited = q._awaited
    q._awaited = function(_, other) return other == job end
    T.eq(q:_next_job(), job, "toccato di nuovo: parte")
    q._awaited = awaited
end)

T.test("riavvio dentro un capitolo a metà: il file resta fino a libro aperto; «Annulla» lo toglie dalla coda", function()
    local d = device("early-left", {})
    d.ctx.settings:set("prepare_next", false)
    d.ctx:save()
    Bridge.read(d.ctx, KEY, d.ch[1])
    d.arrive(5)
    local path, root = d.path, d.root
    d.ctx.queue:save()
    d.ctx.library:save()
    d.off()
    d = device("early-left", { root = root, opening_file = path })
    local wait
    local Sheet = require("tascabile/ui/sheet")
    local original = Sheet.wait
    Sheet.wait = function(title, line, opts) wait = opts return original(title, line, opts) end
    local passed, err = xpcall(function()
        T.eq(fs.is_file(path), true, "KOReader lo sta aprendo")
        T.eq(d.ctx.queue.left_job.early, path, "se si chiude ancora, la volta dopo si toglie")
        ReaderUI.showReader(nil, path)
        T.eq(fs.is_file(path), true, "cronologia e statistiche lo leggono qui")
        S.flush(1)
        T.eq(fs.is_file(path), true, "è aperto: le sue pagine si leggono ancora")
        T.eq(d.ctx.queue.left_job, nil)
        S.flush(2)
        T.ok(wait, "il capitolo si richiede da solo")
        T.ok(d.ctx.queue:find(KEY, d.ch[1]))
        wait.on_cancel()
        T.eq(#d.ctx.queue:jobs(), 0, "«Annulla» non lo lascia tra i download")
        T.eq(fs.is_file(path), true, "annullato: il libro aperto resta leggibile")
        d.close()
        T.eq(fs.is_file(path), false, "chiuso, va via")
    end, debug.traceback)
    Sheet.wait = original
    d.off()
    if not passed then error(err, 0) end
end)

with("«Scarica» durante la lettura a metà: la copia della cache se ne va quando si chiude il libro", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(6)
    ctx.queue:enqueue(KEY, { d.ch[1] })
    d.go(3)
    d.finish()
    local info = ctx.library:download(KEY, d.ch[1])
    T.ok(info and not info.temporary, "capitolo nei download")
    T.eq(#fs.list(ctx:online_dir()), 1, "la copia aperta resta")
    d.close()
    ctx.queue:evict_online()
    T.eq(#fs.list(ctx:online_dir()), 0, "chiuso il libro, niente file orfani")
    T.eq(next(ctx.queue.promoted_cache), nil)
    T.ok(fs.is_file(info.path), "il capitolo scaricato resta")
end)

T.test("riavvio su una copia già passata nei download: resta finché il libro è aperto, poi si toglie", function()
    local d = device("early-promoted", {})
    d.ctx.settings:set("prepare_next", false)
    d.ctx:save()
    Bridge.read(d.ctx, KEY, d.ch[1])
    d.arrive(6)
    d.ctx.queue:enqueue(KEY, { d.ch[1] })
    d.go(3)
    d.finish()
    local path, root = d.path, d.root
    T.ok(d.ctx.queue.promoted_cache[path], "copia aperta, capitolo già nei download")
    d.ctx.queue:save()
    d.ctx.library:save()
    d.off()
    d = device("early-promoted", { root = root, opening_file = path })
    local passed, err = xpcall(function()
        ReaderUI.showReader(nil, path)
        S.flush(2)
        d.ctx.queue:evict_online()
        T.eq(fs.is_file(path), true, "il libro è aperto")
        d.close()
        T.eq(fs.is_file(path), false, "chiuso: si toglie")
    end, debug.traceback)
    d.off()
    if not passed then error(err, 0) end
end)

with("la fonte aggiunge pagine a metà download: altri segnaposto, poi il capitolo intero", {}, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(3)
    local early = ctx.queue:early(d.path)
    local arrived, total = ctx.queue._arrived, early.total
    ctx.queue._arrived = function(...)
        local p = arrived(...)
        return p and { done = p.done, total = p.total + 2 }
    end
    d.arrive(5)
    d.go(4)
    S.flush(3)
    T.eq(d.reloads, 1)
    T.eq(early.total, total + 2)
    T.eq(#d.names, total + 2, "le pagine nuove hanno il loro segnaposto")
    T.eq(zip.verify(d.path), total + 2)
    ctx.queue._arrived = arrived
    d.finish()
    d.go(6)
    S.flush(6)
    T.eq(ctx.library:file_state(KEY, d.ch[1]), "cached")
end)

with("scorrimento continuo: una ricarica non riuscita non blocca le successive", { scroll = true }, function(d, ctx)
    ctx.settings:set("prepare_next", false)
    Bridge.read(ctx, KEY, d.ch[1])
    d.arrive(3)
    d.arrive(7)
    local reload = Bridge.reload_early
    Bridge.reload_early = function() return nil end
    d.go(3)
    S.flush(3)
    Bridge.reload_early = reload
    T.eq(d.reloads or 0, 0)
    T.eq(d.plugin._early.busy, nil)
    d.go(2)
    d.go(3)
    S.flush(3)
    T.eq(d.reloads, 1)
end)
