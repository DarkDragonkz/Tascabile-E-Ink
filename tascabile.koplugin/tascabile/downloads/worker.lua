--[[--
Scaricamento di un capitolo in un CBZ.

Questo modulo usa solo rete e filesystem: sul dispositivo viene eseguito in
un sottoprocesso (vedi `tascabile/network/async`), quindi NON modifica la
libreria. Restituisce le informazioni del file creato e il processo
principale le registra.

Passaggi:
1. controllo dello spazio libero;
2. elenco delle pagine dalla fonte;
3. download di ogni pagina in una cartella di lavoro (`.part` → rinomina),
   saltando quelle già presenti e valide: un download interrotto riprende;
4. controllo del tipo di ogni file (JPEG/PNG/WebP/GIF) e dei limiti di dimensione;
4b. divisione delle doppie pagine (`tascabile/downloads/spread`), se attiva;
5. creazione del CBZ (`.part`), verifica CRC completa, rinomina finale;
6. pulizia della cartella di lavoro.
]]

local Http = require("tascabile/network/http")
local ImageSize = require("tascabile/util/imagesize")
local Spread = require("tascabile/downloads/spread")
local fs = require("tascabile/util/fs")
local hash = require("tascabile/util/hash")
local model = require("tascabile/core/model")
local serialize = require("tascabile/util/serialize")
local text = require("tascabile/util/text")
local zip = require("tascabile/downloads/zip")

local Worker = {}

local MB = 1024 * 1024

--- Percorso finale del CBZ: <radice>/Manga|Comics/<Titolo>/<Capitolo 001>.cbz
function Worker.chapter_path(root, series, chapter)
    local folder = series.kind == model.KIND_COMIC and "Comics" or "Manga"
    local title = text.safe_filename(series.title or series.id, 80)
    local path = fs.join(root, folder, title, model.chapter_filename(chapter, series.kind))
    if not text.is_inside(root, path) then return nil end
    return path
end

local function xml_escape(s)
    return (tostring(s or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"))
end

--- ComicInfo.xml: metadati letti da molti lettori di fumetti (in KOReader con il plugin ComicMeta).
function Worker.comic_info(series, chapter, page_count, rtl)
    local lines = {
        '<?xml version="1.0" encoding="utf-8"?>',
        '<ComicInfo xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns:xsd="http://www.w3.org/2001/XMLSchema">',
        "  <Series>" .. xml_escape(series.title) .. "</Series>",
        "  <Title>" .. xml_escape(chapter.title ~= "" and chapter.title or chapter.label) .. "</Title>",
    }
    if chapter.number then lines[#lines + 1] = "  <Number>" .. text.number_label(chapter.number) .. "</Number>" end
    if chapter.volume then lines[#lines + 1] = "  <Volume>" .. text.number_label(chapter.volume) .. "</Volume>" end
    if series.author and series.author ~= "" then lines[#lines + 1] = "  <Writer>" .. xml_escape(series.author) .. "</Writer>" end
    lines[#lines + 1] = "  <PageCount>" .. page_count .. "</PageCount>"
    lines[#lines + 1] = "  <LanguageISO>" .. xml_escape(series.lang or "") .. "</LanguageISO>"
    lines[#lines + 1] = "  <Manga>" .. (rtl and "YesAndRightToLeft" or "No") .. "</Manga>"
    if series.url then lines[#lines + 1] = "  <Web>" .. xml_escape(series.url) .. "</Web>" end
    lines[#lines + 1] = "  <Notes>Tascabile E-Ink: " .. xml_escape(series.key or "") .. " / " .. xml_escape(chapter.id) .. "</Notes>"
    lines[#lines + 1] = "</ComicInfo>"
    return table.concat(lines, "\n") .. "\n"
end

local function write_progress(path, done, total)
    if not path then return end
    fs.write_atomic(path, serialize.encode({ done = done, total = total }))
end

local function page_files(dir)
    local present = {}
    for _, name in ipairs(fs.list(dir)) do
        local index, ext = name:match("^(%d+)%.(%a+)$")
        if index then present[tonumber(index)] = { name = name, ext = ext } end
    end
    return present
end

--- Scarica un capitolo.
-- @param job { root, work_root, series = {key,id,title,kind,lang,author,url}, chapter = {...},
--              dest (opzionale), source (istanza), settings = {max_chapter_mb,max_image_mb,min_free_mb},
--              progress_path, free_space = function(path) }
-- @return info { path, size, pages } oppure nil, errore
function Worker.download(job)
    local source = job.source
    local series, chapter = job.series, job.chapter
    local settings = job.settings or {}
    local dest = job.dest or Worker.chapter_path(job.root, series, chapter)
    if not dest then return nil, { kind = "path", message = "Percorso di destinazione non valido." } end

    local free_space = job.free_space or fs.free_space
    local free = free_space(job.root)
    local min_free = (settings.min_free_mb or 200) * MB
    if free and free < min_free then
        return nil, { kind = "space", message = string.format(
            "Spazio insufficiente: liberi %d MB, ne servono almeno %d.", math.floor(free / MB), math.floor(min_free / MB)) }
    end

    local pages, err = source:pages(series.id, chapter.id)
    if not pages then return nil, err end
    if #pages > 2000 then return nil, { kind = "limit", message = "Troppe pagine nel capitolo." } end

    local work = fs.join(job.work_root, hash.key(series.key .. "/" .. chapter.id))
    if not text.is_inside(job.work_root, work) then return nil, { kind = "path", message = "Cartella di lavoro non valida." } end
    fs.mkdirp(work)

    local max_image = (settings.max_image_mb or 30) * MB
    local max_total = (settings.max_chapter_mb or 250) * MB
    local headers = source:image_headers()
    local present = page_files(work)
    local total_bytes = 0
    for i, page_url in ipairs(pages) do
        local existing = present[i]
        if existing then
            local f = io.open(fs.join(work, existing.name), "rb")
            local head = f and f:read(16)
            if f then f:close() end
            if not Http.image_kind(head) then
                os.remove(fs.join(work, existing.name))
                existing = nil
            end
        end
        if not existing then
            local part = fs.join(work, string.format("%04d.part", i))
            local kind, derr = source:download_image(page_url, part, {
                headers = headers,
                max_bytes = max_image,
            })
            if not kind then
                if derr and derr.kind == "cloudflare" and source.gateway and not source:images_via_gateway() then
                    -- pages came through the gateway; this source's images are fetched
                    -- directly and the image host answered with its anti-bot check
                    derr.message = "Il Network Gateway ha fornito le pagine del capitolo, ma il server delle immagini ("
                        .. (page_url:match("^https://([^/]+)") or "?") .. ") risponde al Kindle con una verifica anti-bot. "
                        .. "Per questa fonte il gateway non scarica le immagini."
                end
                return nil, derr
            end
            local final = fs.join(work, string.format("%04d.%s", i, kind == "jpg" and "jpg" or kind))
            os.rename(part, final)
            existing = { name = final:match("[^/]+$") }
            present[i] = existing
        end
        total_bytes = total_bytes + (fs.size(fs.join(work, existing.name)) or 0)
        if total_bytes > max_total then
            return nil, { kind = "too_large", message = "Il capitolo supera il limite di " .. (settings.max_chapter_mb or 250) .. " MB." }
        end
        write_progress(job.progress_path, i, #pages)
    end

    local files, split_count = Worker.page_files_in_order(work, pages, present, job)
    local entries = {}
    for i, path in ipairs(files) do
        entries[#entries + 1] = { name = string.format("%03d.%s", i, path:match("%.(%a+)$")), path = path }
    end
    entries[#entries + 1] = { name = "ComicInfo.xml", data = Worker.comic_info(series, chapter, #files, job.rtl) }

    local dir = dest:match("^(.*)/[^/]+$")
    local ok, merr = fs.mkdirp(dir)
    if not ok then return nil, { kind = "fs", message = "Impossibile creare la cartella: " .. tostring(merr) } end
    local part = dest .. ".part"
    local wok, werr = zip.write(part, entries)
    if not wok then
        os.remove(part)
        return nil, { kind = "fs", message = "Scrittura del CBZ non riuscita: " .. tostring(werr) }
    end
    local count, verr = zip.verify(part)
    if not count or count ~= #entries then
        os.remove(part)
        return nil, { kind = "integrity", message = "Verifica del CBZ non riuscita: " .. tostring(verr) }
    end
    os.remove(dest)
    local rok, rerr = os.rename(part, dest)
    if not rok then return nil, { kind = "fs", message = tostring(rerr) } end
    local strip = Worker.is_strip(files)
    fs.remove_tree(work, job.work_root)
    return { path = dest, size = fs.size(dest), pages = #files, split = split_count > 0 and split_count or nil,
             strip = strip or nil }
end

--- true se la maggior parte delle pagine è una striscia verticale (webtoon:
-- altezza > 2 × larghezza). Serve a scegliere lo scorrimento continuo nel lettore.
function Worker.is_strip(files)
    local tall, known = 0, 0
    for _, path in ipairs(files) do
        local w, h = ImageSize.from_file(path, 262144)
        if w and h then
            known = known + 1
            if h > w * 2 then tall = tall + 1 end
        end
    end
    return known > 0 and tall * 2 > known
end

local function image_backend(job)
    if job.image_backend then return job.image_backend end
    local ok, backend = pcall(require, "tascabile/downloads/image_koreader")
    if ok and backend.available() then return backend end
    return nil
end

--- Elenco ordinato dei file da mettere nel CBZ. Con `job.spreads == "split"` ogni
-- doppia pagina diventa due file JPEG (`0007-1.jpg`, `0007-2.jpg`) in ordine di
-- lettura; se la divisione non riesce si tiene l'immagine intera.
-- @return files, numero di doppie pagine divise
function Worker.page_files_in_order(work, pages, present, job)
    local backend = job.spreads == "split" and image_backend(job) or nil
    local files, split_count = {}, 0
    for i = 1, #pages do
        local path = fs.join(work, present[i].name)
        local done = false
        if backend then
            local w, h = ImageSize.from_file(path)
            if Spread.is_spread(w, h) and w * h <= Spread.MAX_PIXELS then
                local a = fs.join(work, string.format("%04d-1.jpg", i))
                local b = fs.join(work, string.format("%04d-2.jpg", i))
                if Spread.split(path, a, b, job.spread_rtl, backend) then
                    files[#files + 1] = a
                    files[#files + 1] = b
                    split_count = split_count + 1
                    done = true
                end
            end
        end
        if not done then files[#files + 1] = path end
    end
    return files, split_count
end

return Worker
