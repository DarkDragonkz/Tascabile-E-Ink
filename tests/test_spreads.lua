local T = require("t")
local Http = require("tascabile/network/http")
local ImageSize = require("tascabile/util/imagesize")
local MangaWorld = require("tascabile/sources/mangaworld")
local Spread = require("tascabile/downloads/spread")
local Worker = require("tascabile/downloads/worker")
local fs = require("tascabile/util/fs")
local zip = require("tascabile/downloads/zip")

local function be16(n) return string.char(math.floor(n / 256) % 256, n % 256) end
local function le16(n) return string.char(n % 256, math.floor(n / 256) % 256) end
local function le24(n) return string.char(n % 256, math.floor(n / 256) % 256, math.floor(n / 65536) % 256) end
local function be32(n)
    return string.char(math.floor(n / 16777216) % 256, math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256)
end

--- Minimal JPEG with an APP0, a long APP1 (like EXIF) and a SOF0 with the given size.
local function jpeg(w, h, exif_len)
    local app1 = exif_len and ("\255\225" .. be16(exif_len + 2) .. string.rep("e", exif_len)) or ""
    return "\255\216\255\224\0\16JFIF\0\1\1\0\0\1\0\1\0\0" .. app1
        .. "\255\192\0\17\8" .. be16(h) .. be16(w) .. "\3\1\34\0\2\17\1\3\17\1"
        .. string.rep("x", 200) .. "\255\217"
end

local function png(w, h) return "\137PNG\r\n\26\n\0\0\0\13IHDR" .. be32(w) .. be32(h) .. "\8\2\0\0\0" .. string.rep("p", 20) end
local function gif(w, h) return "GIF89a" .. le16(w) .. le16(h) .. string.rep("g", 20) end
local function webp_vp8x(w, h) return "RIFF\0\0\0\0WEBPVP8X\10\0\0\0\0\0\0\0" .. le24(w - 1) .. le24(h - 1) .. string.rep("w", 10) end
local function webp_vp8(w, h)
    return "RIFF\0\0\0\0WEBPVP8 \0\0\0\0" .. "\0\0\0" .. "\157\1\42" .. le16(w) .. le16(h) .. string.rep("w", 10)
end

T.test("imagesize: JPEG (anche con EXIF lungo), PNG, GIF, WebP", function()
    T.same({ ImageSize.from_bytes(jpeg(1800, 1300)) }, { 1800, 1300 })
    T.same({ ImageSize.from_bytes(jpeg(900, 1300, 5000)) }, { 900, 1300 })
    T.same({ ImageSize.from_bytes(png(2000, 1400)) }, { 2000, 1400 })
    T.same({ ImageSize.from_bytes(gif(640, 480)) }, { 640, 480 })
    T.same({ ImageSize.from_bytes(webp_vp8x(1600, 1200)) }, { 1600, 1200 })
    T.same({ ImageSize.from_bytes(webp_vp8(800, 1200)) }, { 800, 1200 })
    T.eq(ImageSize.from_bytes(T.JPEG), nil, "JPEG senza SOF")
    T.eq(ImageSize.from_bytes("<html>"), nil)
    -- from_file reads more than the first block when the EXIF is long
    local dir = T.tmpdir("imgsize")
    fs.write_atomic(dir .. "/big-exif.jpg", jpeg(1500, 1000, 65000) .. string.rep("z", 300000))
    T.same({ ImageSize.from_file(dir .. "/big-exif.jpg") }, { 1500, 1000 })
end)

T.test("spread: riconoscimento e metà in ordine di lettura", function()
    T.eq(Spread.is_spread(1800, 1300), true)
    T.eq(Spread.is_spread(900, 1300), false)
    T.eq(Spread.is_spread(1050, 1000), false, "quasi quadrata: non si divide")
    T.eq(Spread.is_spread(nil, 1000), false)
    local rtl = Spread.halves(1801, 1300, true)
    T.same(rtl[1], { x = 900, y = 0, w = 901, h = 1300 }, "manga: prima la metà destra")
    T.same(rtl[2], { x = 0, y = 0, w = 900, h = 1300 })
    local ltr = Spread.halves(1800, 1300, false)
    T.eq(ltr[1].x, 0, "comics: prima la metà sinistra")
end)

--- Fake image backend: "decodes" by reading the header and writes small JPEGs
-- whose SOF carries the rectangle size, recording each crop.
local function fake_backend(opts)
    opts = opts or {}
    local log = { loads = 0, crops = {} }
    local backend = {
        load = function(path)
            log.loads = log.loads + 1
            if opts.fail_load then return nil, "decodifica non riuscita" end
            local w, h = ImageSize.from_file(path)
            return { w = w, h = h, path = path }
        end,
        size = function(img) return img.w, img.h end,
        write_rect = function(img, r, out)
            log.crops[#log.crops + 1] = { src = img.path:match("[^/]+$"), x = r.x, w = r.w }
            if opts.write_garbage then fs.write_atomic(out, "no") return true end
            fs.write_atomic(out, jpeg(r.w, r.h))
            return true
        end,
        free = function(img) img.freed = true end,
    }
    return backend, log
end

T.test("spread: divisione, ripresa e fallimenti", function()
    local dir = T.tmpdir("spread")
    local src = dir .. "/0002.jpg"
    fs.write_atomic(src, jpeg(1800, 1300))
    local backend, log = fake_backend()
    T.ok(Spread.split(src, dir .. "/0002-1.jpg", dir .. "/0002-2.jpg", true, backend))
    T.same({ ImageSize.from_file(dir .. "/0002-1.jpg") }, { 900, 1300 })
    T.eq(log.crops[1].x, 900, "prima la destra")
    T.eq(fs.is_file(src), true, "l'originale resta")
    -- already split: no new decode
    T.ok(Spread.split(src, dir .. "/0002-1.jpg", dir .. "/0002-2.jpg", true, backend))
    T.eq(log.loads, 1)
    -- decode failure or broken output: nothing left behind
    local bad = fake_backend({ fail_load = true })
    T.eq(Spread.split(src, dir .. "/a.jpg", dir .. "/b.jpg", true, bad), nil)
    local garbage = fake_backend({ write_garbage = true })
    local ok, err = Spread.split(src, dir .. "/c.jpg", dir .. "/d.jpg", true, garbage)
    T.eq(ok, nil)
    T.contains(err, "JPEG")
    T.eq(fs.is_file(dir .. "/c.jpg"), false)
    T.eq(fs.is_file(dir .. "/c.jpg.part"), false)
end)

local SERIES = { key = "mangaworld:13/one-piece", id = "13/one-piece", title = "One Piece", kind = "manga", lang = "it" }
local CHAPTER = { id = "6a652c7ecb52c7154d4fad15", label = "Capitolo 180", number = 180, title = "" }
local READER = "https://www.mangaworld.me/manga/13/one-piece/read/6a652c7ecb52c7154d4fad15?style=list"

local function spread_job(extra)
    -- reuse the real reader page: its 24 image URLs, served as portrait pages except 2 and 5
    local reader = T.fixture("mangaworld/reader-berserk-list-2026-11.html")
    local routes = { [READER] = reader }
    local wide = { [2] = true, [5] = true }
    for i, page in ipairs(MangaWorld.parse_pages(reader)) do
        routes[page] = wide[i] and jpeg(1800, 1300) or jpeg(900, 1300)
    end
    local transport = T.fake_transport(routes)
    local http = Http.new({ transport = transport, sleep = function() end, retries = 0 })
    local root = T.tmpdir("spread-root")
    local job = {
        root = root, work_root = root .. "/.lavoro",
        series = SERIES, chapter = CHAPTER, source = MangaWorld:new(http),
        settings = { max_chapter_mb = 250, max_image_mb = 30, min_free_mb = 200 },
        free_space = function() return 10 * 1024 * 1024 * 1024 end,
        rtl = true, spread_rtl = true, spreads = "split",
    }
    for k, v in pairs(extra or {}) do job[k] = v end
    return job
end

T.test("worker: le doppie pagine diventano due pagine nel CBZ", function()
    local backend, log = fake_backend()
    local job = spread_job({ image_backend = backend })
    local info, err = Worker.download(job)
    T.ok(info, err and err.message)
    T.eq(info.pages, 26, "24 immagini, 2 doppie pagine divise")
    T.eq(info.split, 2)
    local entries = zip.list(info.path)
    T.eq(#entries, 27)
    T.eq(entries[26].name, "026.jpg")
    T.eq(zip.verify(info.path), 27)
    T.eq(#log.crops, 4)
    T.eq(log.crops[1].src, "0002.jpg")
    T.eq(log.crops[1].x, 900, "metà destra come pagina 2")
    T.eq(log.crops[2].x, 0, "metà sinistra come pagina 3")
    T.contains(Worker.comic_info(SERIES, CHAPTER, 26, true), "<PageCount>26</PageCount>")
end)

T.test("worker: riconosce le strisce verticali (webtoon) per lo scorrimento continuo", function()
    local dir = T.tmpdir("strip")
    local files = {}
    for i = 1, 3 do
        files[i] = dir .. "/" .. i .. ".jpg"
        fs.write_atomic(files[i], jpeg(800, 4000))
    end
    T.eq(Worker.is_strip(files), true)
    fs.write_atomic(files[2], jpeg(900, 1300))
    fs.write_atomic(files[3], jpeg(900, 1300))
    T.eq(Worker.is_strip(files), false, "pagine normali")
    local info = Worker.download(spread_job({ spreads = "keep" }))
    T.eq(info.strip, nil, "manga: nessuno scorrimento continuo")
end)

T.test("worker: doppie pagine lasciate intere se disattivato o senza backend", function()
    local backend, log = fake_backend()
    local info = Worker.download(spread_job({ image_backend = backend, spreads = "keep" }))
    T.eq(info.pages, 24)
    T.eq(info.split, nil)
    T.eq(#log.crops, 0)
    -- decoding fails: the chapter is still created with the whole images
    local bad = fake_backend({ fail_load = true })
    info = Worker.download(spread_job({ image_backend = bad }))
    T.eq(info.pages, 24)
end)

T.test("T-24: niente codice morto (Base:allowed_hosts, Spread.is_jpeg) e il commento sopra Base.unique", function()
    local Base = require("tascabile/sources/base")
    T.eq(Base.allowed_hosts, nil)
    T.eq(Spread.is_jpeg, nil)
    local f = io.open(T.root .. "/tascabile.koplugin/tascabile/sources/base.lua", "rb")
    local src = f:read("*a")
    f:close()
    T.ok(src:find("--- Rimuove i risultati duplicati[^\n]*\nfunction Base%.unique"), "commento sopra Base.unique")
end)

T.test("A4: il CBZ usa i CRC già calcolati, anche delle metà; quello finito si verifica sempre", function()
    local backend = fake_backend()
    local real, sums = zip.crc32, 0
    local job = spread_job({ image_backend = backend })
    local write, seen = zip.write, nil
    zip.write = function(dest, entries, mtime)
        seen = entries
        local before = sums
        zip.crc32 = function(...) sums = sums + 1 return real(...) end
        local a, b = write(dest, entries, mtime)
        zip.crc32 = real
        T.eq(sums - before, 1, "si calcola solo quello di ComicInfo.xml")
        return a, b
    end
    local ok, info = pcall(Worker.download, job)
    zip.write, zip.crc32 = write, real
    T.ok(ok, info)
    T.eq(#seen, 27)
    T.eq(zip.verify(info.path), 27)
    -- a page changed on the disk after its CRC: the final check refuses the archive
    local dir = T.tmpdir("crc-wrong")
    fs.write_atomic(dir .. "/p.jpg", "altro")
    T.ok(zip.write(dir .. "/x.cbz", { { name = "001.jpg", path = dir .. "/p.jpg", crc = real("prima") } }))
    local n, err = zip.verify(dir .. "/x.cbz")
    T.eq(n, nil)
    T.contains(err, "danneggiati")
end)

T.test("A4: il CRC di una metà vale solo se il file è ancora quello", function()
    local work = T.tmpdir("halves")
    local a, b = Worker.split_paths(work, 3)
    fs.write_atomic(a, "prima metà")
    fs.write_atomic(b, "seconda")
    T.same(Worker.halves_crc(work, 3), {}, "nessuna nota: si calcola")
    fs.write_atomic(work .. "/halves-0003.lua", require("tascabile/util/serialize").encode({
        { size = #"prima metà", crc = zip.crc32("prima metà") }, { size = 99, crc = 1 } }))
    T.eq(Worker.halves_crc(work, 3)[1], zip.crc32("prima metà"))
    T.eq(Worker.halves_crc(work, 3)[2], nil)
end)

T.test("MangaWorld: «Pagina 1» e «Pagina 1 di 3» sono la stessa pagina; «2-3» è una sola", function()
    local function page(titles, images)
        local out = {}
        for _, t in ipairs(titles) do out[#out + 1] = '<button title="' .. t .. '">x</button>' end
        for i = 1, images do
            out[#out + 1] = '<img class="reader-page" src="https://cdn.mangaworld.me/chapters/a/' .. i .. '.jpg">'
        end
        return table.concat(out) .. "</html>"
    end
    local function missing(...) return select(2, MangaWorld.parse_pages(page(...))) end
    T.eq(missing({ "Pagina 1", "Pagina 2", "Pagina 3", "Pagina 1 di 3", "Pagina 2 di 3", "Pagina 3 di 3" }, 3), 0)
    T.eq(missing({ "Pagina 1", "Pagina 2-3", "Pagina 2 - 3 di 4", "Pagina 4" }, 3), 0)
    T.eq(missing({ "Pagina 1", "Pagina 2", "Pagina 12", "Pagina 3" }, 3), 1)
end)
