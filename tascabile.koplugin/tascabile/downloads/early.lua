--[[--
Anteprima di un capitolo che si sta ancora scaricando (T-7, «leggere mentre scarica»).

È un CBZ con le pagine già arrivate e, per le altre, un segnaposto «Pagina in arrivo».
Si apre con il lettore di KOReader come ogni capitolo (ADR-003) e cresce in coda: quando
il lettore arriva a un segnaposto si aggiungono le pagine nuove e il documento si ricarica
lì. Le pagine si scaricano in ordine, quindi quelle pronte hanno già il numero definitivo
anche con le doppie pagine divise; cambiano solo i numeri dei segnaposto.

Lo scrive solo il processo principale, dai file della cartella di lavoro, e lo sostituisce
con il CBZ definitivo del worker (Queue:_place). Il lettore riapre allora il documento: sul
Kindle un file sostituito mentre è aperto non si legge più (0.50.2). Non è mai
registrata nella Libreria: per Tascabile il capitolo non è scaricato finché non è completo.
]]

local Spread = require("tascabile/downloads/spread")
local Worker = require("tascabile/downloads/worker")
local fs = require("tascabile/util/fs")
local serialize = require("tascabile/util/serialize")
local zip = require("tascabile/downloads/zip")

local Early = {}
Early.__index = Early

--- Pagine pronte che bastano per aprire un capitolo.
Early.FIRST = 3

local placeholder_data
local function placeholder()
    if not placeholder_data then
        local dir = debug.getinfo(1, "S").source:match("^@(.*)tascabile/downloads/[^/]+$") or ""
        placeholder_data = fs.read(dir .. "icons/pagina-in-arrivo.png")
    end
    return placeholder_data
end

local function placeholder_name(i) return string.format("%04d-0.png", i) end

--- I file della pagina `i`: { { name, path, crc } } (due per una doppia pagina divisa).
local function page_parts(self, present, i)
    local page = present[i]
    if not page then return nil end
    if self.split then
        local a, b = Worker.split_paths(self.work, i)
        if fs.is_file(a) and fs.is_file(b) and Spread.is_spread(
            require("tascabile/util/imagesize").from_file(fs.join(self.work, page.name))) then
            local crc = Worker.halves_crc(self.work, i)
            return { { name = a:match("[^/]+$"), path = a, crc = crc[1] },
                { name = b:match("[^/]+$"), path = b, crc = crc[2] } }
        end
    end
    local raw = fs.read(fs.join(self.work, string.format("page-%04d.lua", i)))
    local meta = raw and serialize.decode(raw)
    return { { name = page.name, path = fs.join(self.work, page.name), crc = type(meta) == "table" and meta.crc or nil } }
end

--- Una data diversa per ogni versione dell'anteprima. KOReader ricorda le pagine già
-- disegnate per file, data e numero, e la memoria del Kindle può segnare le date di due in
-- due secondi: senza, dopo una ricarica resterebbe a schermo il segnaposto. Date di ieri,
-- così non coincidono con quella del capitolo finito.
local last_date = 0
local function stamp(path)
    last_date = math.max(last_date + 2, os.time() - 86400)
    if fs.lfs and fs.lfs.touch then fs.lfs.touch(path, last_date, last_date) end
end

--- Crea l'anteprima. opts = { path, work, done, total, split = divide le doppie pagine,
-- still = false quando le pagine sono arrivate tutte (il capitolo definitivo sta per
-- prendere il suo posto) }.
-- `path` non deve esistere: se c'è già, il capitolo definitivo è arrivato prima.
-- @return anteprima, oppure nil, errore
function Early.create(opts)
    local image = placeholder()
    if not image then return nil, "segnaposto mancante" end
    local self = setmetatable({
        path = opts.path, work = opts.work, total = opts.total, split = opts.split,
        done = 0, ready = 0, starts = {}, files = {},
    }, Early)
    local tmp = opts.path .. ".anteprima"
    local made, err = fs.mkdirp(opts.path:match("^(.*)/[^/]+$"))
    if not made then return nil, err end
    self.zip, err = zip.grow(tmp)
    if not self.zip then return nil, err end
    local function fail(message)
        self:close()
        os.remove(tmp)
        return nil, message
    end
    local crc = zip.crc32(image)
    for i = opts.done + 1, opts.total do
        local ok, werr = self.zip:add(placeholder_name(i), image, crc)
        if not ok then return fail(werr) end
    end
    local ok, xerr = self:extend(opts.done)
    if not ok then return fail(xerr) end
    -- the mark first: from here on the worker knows whose the file at the destination is
    ok, xerr = fs.write_atomic(Worker.early_mark(self.work), "1", { sync = false })
    if not ok then return fail(xerr) end
    if fs.exists(opts.path) or opts.still and not opts.still() then return fail("il capitolo è già pronto") end
    ok, xerr = os.rename(tmp, opts.path)
    if not ok then return fail(xerr) end
    stamp(opts.path)
    self.placed = true
    return self
end

--- La fonte ha aggiunto pagine a metà download: altri segnaposto in fondo.
function Early:grow(total)
    local image = placeholder()
    if not self.zip or not image then return nil, "anteprima chiusa" end
    local crc, added, err = zip.crc32(image), {}, nil
    for i = self.total + 1, total do
        local ok
        ok, err = self.zip:add(placeholder_name(i), image, crc)
        if not ok then break end
        added[#added + 1] = placeholder_name(i)
    end
    local whole = #added == total - self.total
    if not whole then for _, name in ipairs(added) do self.zip:remove(name) end end
    if self.placed then
        local ok, ferr = self.zip:finish()
        if not ok then return nil, ferr end
    end
    if not whole then return nil, err end
    self.total = total
    return true
end

--- Aggiunge le pagine fino a `done`. Se qualcosa non riesce l'archivio resta com'era.
function Early:extend(done)
    if done <= self.done then return true end
    if not self.zip then return nil, "anteprima chiusa" end
    local present = Worker.present_pages(self.work)
    local pages = {}
    for i = self.done + 1, done do
        pages[i] = page_parts(self, present, i)
        if not pages[i] then return nil, "pagina non disponibile" end
    end
    local ready, starts, files, added = self.ready, {}, {}, {}
    local function undo(err)
        for _, name in ipairs(added) do self.zip:remove(name) end
        -- the index goes back after what was written: who opens the file again finds it whole
        if self.placed then self.zip:finish() end
        return nil, err
    end
    for i = self.done + 1, done do
        starts[i] = ready + 1
        for _, part in ipairs(pages[i]) do
            local data, err = fs.read(part.path)
            if data then
                local ok
                ok, err = self.zip:add(part.name, data, part.crc)
                if not ok then data = nil end
            end
            if not data then return undo(err) end
            added[#added + 1] = part.name
            ready = ready + 1
            files[#files + 1] = part.path
        end
    end
    local waiting = {}
    for name, entry in pairs(self.zip.entries) do waiting[name] = entry end
    for i = self.done + 1, done do self.zip:remove(placeholder_name(i)) end
    local ok, err = self.zip:finish()
    if not ok then
        self.zip.entries = waiting
        return undo(err)
    end
    for i, page in pairs(starts) do self.starts[i] = page end
    if self.done == 0 then self.strip = Worker.is_strip(files) end
    self.done, self.ready = done, ready
    if self.placed then stamp(self.path) end
    return true
end

--- Pagine del documento: quelle pronte più i segnaposto.
function Early:count() return self.ready + self.total - self.done end

--- Pagina del documento in cui comincia la pagina `i` della fonte.
function Early:page_of(i)
    if self.complete then
        local page = i
        for _, at in ipairs(self.split_at or {}) do if at < i then page = page + 1 end end
        return math.min(page, self.pages or page)
    end
    return self.starts[i] or self.ready + i - self.done
end

--- Il CBZ definitivo ha preso il posto dell'anteprima.
function Early:finish(pages, split_at)
    self.complete, self.pages, self.split_at = true, pages, split_at
    self:close()
end

function Early:close()
    if self.zip then self.zip:close() end
    self.zip = nil
end

return Early
