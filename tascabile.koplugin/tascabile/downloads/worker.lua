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
   appena la pagina è arrivata: con «leggere mentre scarica» (T-7, `downloads/early`)
   le prime pagine servono prima della fine;
5. creazione del CBZ (`.part`), verifica CRC completa, rinomina finale;
6. pulizia della cartella di lavoro.
]]

local Http = require("tascabile/network/http")
local ImageSize = require("tascabile/util/imagesize")
local Spread = require("tascabile/downloads/spread")
local fs = require("tascabile/util/fs")
local model = require("tascabile/core/model")
local serialize = require("tascabile/util/serialize")
local sha256 = require("tascabile/util/sha256")
local text = require("tascabile/util/text")
local zip = require("tascabile/downloads/zip")

local Worker = {}

local MB = 1024 * 1024

--- I nomi restano leggibili, con un identificatore distinto per serie e capitolo.
function Worker.chapter_path(root, series, chapter)
    if not series.key or not chapter.id then return nil end
    local folder = series.kind == model.KIND_COMIC and "Comics" or "Manga"
    local title = text.safe_filename(series.title or series.id, 80) .. " [" .. sha256.hex(series.key):sub(1, 16) .. "]"
    local filename = model.chapter_filename(chapter, series.kind):sub(1, -5)
        .. " [" .. sha256.hex(chapter.id):sub(1, 16) .. "].cbz"
    local path = fs.join(root, folder, title, filename)
    if not text.is_inside(root, path) then return nil end
    return path
end

--- Evita di adottare o sostituire file già presenti, inclusi quelli non indicizzati.
function Worker.available_path(path, reserved)
    if not path then return nil end
    for i = 1, 100 do
        local candidate = i == 1 and path or path:sub(1, -5) .. " (" .. i .. ").cbz"
        if not fs.exists(candidate) and not (reserved and reserved(candidate)) then return candidate end
    end
    return nil
end

function Worker.work_path(root, key, chapter_id)
    return fs.join(root, require("tascabile/storage/online_names").chapter_code(key, chapter_id))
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
        -- a real title stays as it is; a bare «Issue 6» / «Chapter 12» label is shown in Italian
        -- by the readers that use it as the document title (LibriMela, KOReader's history)
        "  <Title>" .. xml_escape((chapter.title and chapter.title ~= "") and chapter.title
            or text.chapter_label(chapter.label)) .. "</Title>",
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
    -- only a counter for the screen: no fsync (T-05)
    fs.write_atomic(path, serialize.encode({ done = done, total = total }), { sync = false })
end

local function page_files(dir)
    local present = {}
    for _, name in ipairs(fs.list(dir)) do
        local index, ext = name:match("^(%d+)%.(%a+)$")
        if index then present[tonumber(index)] = { name = name, ext = ext } end
    end
    return present
end

local function page_fingerprint(path, max_bytes)
    local size = fs.size(path)
    if not size or size > max_bytes then return nil end
    local file = io.open(path, "rb")
    if not file then return nil end
    local chunk = file:read(64 * 1024)
    local kind = chunk and Http.image_kind(chunk:sub(1, 16))
    local bytes, crc, read_err = 0, nil, nil
    if kind then
        while chunk do
            bytes = bytes + #chunk
            if bytes > size then break end
            crc = zip.crc32(chunk, crc)
            chunk, read_err = file:read(64 * 1024)
        end
    end
    if not file:close() or read_err or not kind or bytes ~= size then return nil end
    return { size = size, crc = crc, kind = kind }
end

Worker.present_pages = page_files

--- Il processo principale ha aperto un'anteprima al posto del CBZ (T-7): il file già
-- presente a destinazione è suo e si sostituisce.
function Worker.early_mark(work) return fs.join(work, "anteprima") end

local function split_paths(work, index)
    return fs.join(work, string.format("%04d-1.jpg", index)),
        fs.join(work, string.format("%04d-2.jpg", index))
end
Worker.split_paths = split_paths

--- I CRC delle due metà, calcolati qui e non mentre si legge: { { size, crc }, { size, crc } }.
local function halves_note(work, index) return fs.join(work, string.format("halves-%04d.lua", index)) end

local function note_halves(work, index, a, b)
    local note = {}
    for i, path in ipairs({ a, b }) do
        local data = fs.read(path)
        if not data then return {} end
        note[i] = { size = #data, crc = zip.crc32(data) }
    end
    -- lost or not written: whoever needs it computes it
    fs.write_atomic(halves_note(work, index), serialize.encode(note), { sync = false })
    return note
end

--- CRC delle due metà della pagina, se il file è ancora quello.
function Worker.halves_crc(work, index)
    local raw = fs.read(halves_note(work, index))
    local note = raw and serialize.decode(raw)
    local out = {}
    for i, path in ipairs({ split_paths(work, index) }) do
        local one = type(note) == "table" and note[i]
        out[i] = type(one) == "table" and one.size == fs.size(path) and one.crc or nil
    end
    return out
end

local function image_backend(job)
    if job.image_backend then return job.image_backend end
    local ok, backend = pcall(require, "tascabile/downloads/image_koreader")
    if ok and backend.available() then return backend end
    return nil
end

--- Divide la pagina `i` se è una doppia pagina e l'impostazione lo chiede; rifarlo su
-- una pagina già divisa non costa niente. Restituisce i due file, o nil.
local function split_page(work, i, path, job, backend)
    if not backend then return nil end
    local w, h = ImageSize.from_file(path)
    if not (Spread.is_spread(w, h) and w * h <= Spread.MAX_PIXELS) then return nil end
    local a, b = split_paths(work, i)
    if Spread.split(path, a, b, job.spread_rtl, backend) then return a, b end
    return nil
end

local function download(job)
    local source = job.source
    local series, chapter = job.series, job.chapter
    local settings = job.settings or {}
    local protected = not job.dest or job.protect_dest
    local dest = job.dest or Worker.available_path(Worker.chapter_path(job.root, series, chapter))
    if not dest then return nil, { kind = "path", message = "Percorso di destinazione non valido." } end

    local free_space = job.free_space or fs.free_space
    local min_free = (settings.min_free_mb or 200) * MB
    -- T-14: `needed` more bytes must fit and still leave the margin
    local function check_space(needed)
        local free = free_space(job.root)
        if not free then
            require("tascabile/util/log").warn("spazio libero non leggibile in", job.root, "· controllo saltato")
            return true
        end
        if free - (needed or 0) < min_free then
            return nil, { kind = "space", message = string.format(
                "Spazio insufficiente: liberi %d MB, ne servono almeno %d.", math.floor(free / MB),
                math.ceil((min_free + (needed or 0)) / MB)) }
        end
        return true
    end
    do
        local ok_space, space_err = check_space(0)
        if not ok_space then return nil, space_err end
    end

    -- the gateway's image route can change on the server: read /v1/status again
    -- when the remembered state is old (the result goes back to the main process)
    local gateway_status = source.refresh_gateway_images and source:refresh_gateway_images()
    local rechecked = false
    local function failed(e)
        if gateway_status and type(e) == "table" then e.gateway_status = gateway_status end
        return nil, e
    end

    -- the chapter saved in the Library goes along: a source can keep there what it
    -- needs to download (Atsumaru: the version chosen), with no new request here
    local pages, err = source:pages(series.id, chapter.id, chapter)
    if not pages then return failed(err) end
    if #pages == 0 then return nil, { kind = "integrity", message = "Il capitolo non contiene pagine." } end
    if #pages > 2000 then return nil, { kind = "limit", message = "Troppe pagine nel capitolo." } end

    local work = Worker.work_path(job.work_root, series.key, chapter.id)
    if not text.is_inside(job.work_root, work) then return nil, { kind = "path", message = "Cartella di lavoro non valida." } end
    local created, work_err = fs.mkdirp(work)
    if not created then return nil, { kind = "fs", message = tostring(work_err) } end

    local max_image = (settings.max_image_mb or 30) * MB
    local max_total = (settings.max_chapter_mb or 250) * MB
    local headers = source:image_headers()
    local present = page_files(work)
    local total_bytes = 0
    local crcs = {} -- file -> CRC of the whole pages, not computed again for the CBZ
    local backend = job.spreads == "split" and image_backend(job) or nil
    for i, page_url in ipairs(pages) do
        local existing = present[i]
        local url_hash = sha256.hex(page_url)
        local metadata_path = fs.join(work, string.format("page-%04d.lua", i))
        local fingerprint
        if existing then
            local raw = fs.read(metadata_path)
            local cached = raw and serialize.decode(raw)
            local path = fs.join(work, existing.name)
            if type(cached) == "table" and cached.url == url_hash then
                fingerprint = page_fingerprint(path, max_image)
            end
            if not fingerprint or fingerprint.size ~= cached.size or fingerprint.crc ~= cached.crc
                    or fingerprint.kind ~= existing.ext then
                os.remove(path)
                os.remove(metadata_path)
                existing = nil
            end
        end
        if not existing then
            -- I ritagli della pagina precedente non sono riutilizzabili.
            local left, right = split_paths(work, i)
            for _, path in ipairs({ left, right, halves_note(work, i) }) do
                if fs.exists(path) then
                    local removed, remove_err = os.remove(path)
                    if not removed then return nil, { kind = "fs", message = tostring(remove_err) } end
                end
            end
            -- revisione della 0.34.0: the margin is protected page by page too; a
            -- chapter bigger than the margin would fill the disk before the zip check
            local ok_space, space_err = check_space(max_image)
            if not ok_space then return failed(space_err) end
            local part = fs.join(work, string.format("%04d.part", i))
            local kind, derr = source:download_image(page_url, part, {
                headers = headers,
                max_bytes = max_image,
            })
            if not kind and derr and derr.kind == "cloudflare" and not gateway_status and not rechecked
                and source.gateway and source.gateway_id and source.gateway.refresh_images
                and not source:images_via_gateway() then
                -- the remembered state says "images directly", but the server may have
                -- been updated since: read /v1/status once and, if the gateway now
                -- fetches the images, try this page again through it
                rechecked = true
                local status = source.gateway:refresh_images()
                if status then
                    gateway_status = status
                    if source:images_via_gateway() then
                        kind, derr = source:download_image(page_url, part, { headers = headers, max_bytes = max_image })
                    end
                end
            end
            if not kind then
                if derr and derr.kind == "cloudflare" and source.gateway and not source:images_via_gateway() then
                    -- pages came through the gateway; this source's images are fetched
                    -- directly and the image host answered with its anti-bot check
                    local said_no = source.gateway.images_for and source.gateway:images_for(source.gateway_id) == false
                    derr.message = "Il Network Gateway ha fornito le pagine del capitolo, ma il server delle immagini ("
                        .. (page_url:match("^https://([^/]+)") or "?") .. ") risponde al Kindle con una verifica anti-bot. "
                        .. (said_no and "Per questa fonte il gateway non scarica le immagini: aggiornalo sul server."
                            or "Non è stato possibile sapere dal gateway se scarica le immagini: prova Verifica il Network Gateway.")
                end
                return failed(derr)
            end
            fingerprint = page_fingerprint(part, max_image)
            if not fingerprint or fingerprint.kind ~= kind then
                os.remove(part)
                return nil, { kind = "integrity", message = "Pagina scaricata non valida." }
            end
            local final = fs.join(work, string.format("%04d.%s", i, kind))
            local renamed, rename_err = fs.replace(part, final)
            if not renamed then
                os.remove(part)
                return nil, { kind = "fs", message = tostring(rename_err) }
            end
            fingerprint.url = url_hash
            -- page notes of a chapter still in progress: lost, the page is downloaded again
            local saved, save_err = fs.write_atomic(metadata_path, serialize.encode(fingerprint), { sync = false })
            if not saved then
                os.remove(final)
                return nil, { kind = "fs", message = tostring(save_err) }
            end
            existing = { name = final:match("[^/]+$") }
            present[i] = existing
        end
        total_bytes = total_bytes + fingerprint.size
        if total_bytes > max_total then
            return nil, { kind = "too_large", message = "Il capitolo supera il limite di " .. (settings.max_chapter_mb or 250) .. " MB." }
        end
        -- T-7: split now, so the pages already here can be read before the end
        crcs[fs.join(work, existing.name)] = fingerprint.crc
        local a, b = split_page(work, i, fs.join(work, existing.name), job, backend)
        if a then
            local note = note_halves(work, i, a, b)
            crcs[a], crcs[b] = note[1] and note[1].crc, note[2] and note[2].crc
        end
        write_progress(job.progress_path, i, #pages)
    end

    local files, split_at = Worker.page_files_in_order(work, pages, present, job, backend)
    local split_count = #split_at
    local entries, final_bytes = {}, 0
    for i, path in ipairs(files) do
        local size = fs.size(path)
        if not size then return nil, { kind = "fs", message = "Pagina mancante." } end
        final_bytes = final_bytes + size
        if size > max_image or final_bytes > max_total then
            return nil, { kind = "too_large", message = "Le pagine preparate superano i limiti di download." }
        end
        entries[#entries + 1] = { name = string.format("%03d.%s", i, path:match("%.(%a+)$")), path = path,
            crc = crcs[path] }
    end
    entries[#entries + 1] = { name = "ComicInfo.xml", data = Worker.comic_info(series, chapter, #files, job.rtl) }

    -- T-14: pages and CBZ live together until the zip is written: the chapter must
    -- fit once more above the margin (the pages stay for a later resume)
    do
        local ok_space, space_err = check_space(final_bytes + 64 * 1024)
        if not ok_space then return nil, space_err end
    end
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
    if protected and fs.exists(dest) and not fs.exists(Worker.early_mark(work)) then
        os.remove(part)
        return nil, { kind = "path", message = "La destinazione del CBZ è già occupata." }
    end
    -- T-05: the finished CBZ on disk before its name, the name before «scaricato»
    fs.sync_file(part)
    -- with an early copy at the destination the queue does it (Queue:_place): on the Kindle a
    -- file open in the reader is no longer readable once another takes its name
    local early = fs.exists(Worker.early_mark(work))
    if not early then
        local rok, rerr = fs.replace(part, dest)
        if not rok then
            os.remove(part)
            return nil, { kind = "fs", message = tostring(rerr) }
        end
        fs.sync_dir(dest)
    end
    local strip = Worker.is_strip(files)
    fs.remove_tree(work, job.work_root)
    return { path = dest, part = early and part or nil, size = fs.size(early and part or dest), pages = #files, split = split_count > 0 and split_count or nil,
             split_at = split_count > 0 and split_at or nil, strip = strip or nil, gateway_status = gateway_status or nil }
end

--- Scarica un capitolo.
-- @param job { root, work_root, series = {key,id,title,kind,lang,author,url}, chapter = {...},
--              dest (opzionale), source (istanza), settings = {max_chapter_mb,max_image_mb,min_free_mb},
--              progress_path, free_space = function(path) }
-- @return info { path, size, pages } oppure nil, errore
function Worker.download(job)
    -- the pages come from one or two hosts: keep their connections open until the end
    local http = job.source and job.source.http
    local keep = http and http.keep_connections and not http.connections
    if keep then http:keep_connections() end
    local info, err = download(job)
    if keep then http:drop_connections() end
    return info, err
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

--- Elenco ordinato dei file da mettere nel CBZ. Con `job.spreads == "split"` ogni
-- doppia pagina diventa due file JPEG (`0007-1.jpg`, `0007-2.jpg`) in ordine di
-- lettura; se la divisione non riesce si tiene l'immagine intera.
-- @return files, numeri delle pagine divise
function Worker.page_files_in_order(work, pages, present, job, backend)
    if backend == nil then backend = job.spreads == "split" and image_backend(job) or nil end
    local files, split_at = {}, {}
    for i = 1, #pages do
        local path = fs.join(work, present[i].name)
        local a, b = split_page(work, i, path, job, backend)
        if a then
            files[#files + 1] = a
            files[#files + 1] = b
            split_at[#split_at + 1] = i
        else
            files[#files + 1] = path
        end
    end
    return files, split_at
end

return Worker
