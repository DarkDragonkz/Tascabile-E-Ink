--[[--
Importazione di file locali (CBZ, CBR, PDF) nella libreria.

Ogni sottocartella diventa una serie della fonte "local" e ogni file un
capitolo; i file sciolti nella cartella scelta diventano serie da un solo
capitolo. I file non vengono spostati né modificati: la libreria registra
solo il percorso, e KOReader li apre con il proprio lettore.
]]

local fs = require("tascabile/util/fs")
local model = require("tascabile/core/model")
local text = require("tascabile/util/text")

local Importer = {}

Importer.EXTENSIONS = { cbz = true, cbr = true, pdf = true, cb7 = true, zip = true }

local function is_supported(name)
    local ext = name:match("%.([%w]+)$")
    return ext and Importer.EXTENSIONS[ext:lower()] or false
end

-- The readable files of a folder; the hidden ones (macOS leaves a «._Cap 1.cbz» next to
-- each file) are not chapters.
local function chapter_files(dir)
    local files = {}
    for _, child in ipairs(fs.list(dir)) do
        if child:sub(1, 1) ~= "." and is_supported(child) and fs.is_file(dir .. "/" .. child) then files[#files + 1] = child end
    end
    return files
end

local function chapters_from(dir, files)
    local list = {}
    for _, name in ipairs(files) do
        local label = name:gsub("%.[%w]+$", "")
        list[#list + 1] = {
            id = name,
            label = label,
            number = text.chapter_number(label),
            path = dir .. "/" .. name,
        }
    end
    return list
end

local function add_series(library, id, title, dir, files, kind)
    local key = model.series_key("local", id)
    library:upsert({ key = key, source = "local", id = id, title = title, kind = kind, lang = "" })
    library:add(key)
    local chapters = model.normalize_chapters(chapters_from(dir, files), "asc", kind)
    library:set_chapters(key, chapters)
    library:batch(function()
        for _, ch in ipairs(chapters) do
            library:set_download(key, ch.id, { path = ch.path, size = fs.size(ch.path), local_file = true })
        end
        -- a file renamed or taken away: its old name is no longer a chapter, nor an error
        local gone = {}
        for name, info in pairs(library:chapter_data(key).downloads) do
            if not library:find_chapter(key, name) and not (info.path and fs.is_file(info.path)) then gone[#gone + 1] = name end
        end
        for _, name in ipairs(gone) do library:set_download(key, name, nil) end
    end)
    return key
end

--- Ricontrolla la cartella di una serie importata (N-06): i file aggiunti, tolti o
-- rinominati fuori da Tascabile tornano allineati, un file «dimenticato» torna
-- collegato. Nessun file viene toccato; letture e progressi restano (per nome del
-- file). Restituisce il numero di file trovati, oppure nil e il motivo.
function Importer.rescan(library, key)
    local entry = library:get(key)
    if not (entry and entry.source == "local" and entry.id) then return nil, "Non è una serie importata." end
    local id = entry.id
    if fs.is_dir(id) then
        local files = chapter_files(id)
        if #files == 0 then return nil, "La cartella non contiene più file leggibili." end
        add_series(library, id, entry.title, id, files, entry.kind)
        library:save()
        return #files
    elseif fs.is_file(id) then
        local root, name = id:match("^(.*)/([^/]+)$")
        add_series(library, id, entry.title, root, { name }, entry.kind)
        library:save()
        return 1
    end
    return nil, "La cartella o il file importato non c'è più:\n" .. id
end

--- Importa una cartella. Restituisce il numero di serie e di file importati.
function Importer.import_folder(library, root, opts)
    opts = opts or {}
    local series, files_count = 0, 0
    local loose = {}
    for _, name in ipairs(fs.list(root)) do
        local path = root .. "/" .. name
        if name:sub(1, 1) ~= "." then
            if fs.is_dir(path) then
                local files = chapter_files(path)
                if #files > 0 then
                    local kind = (opts.kind or (root:lower():find("comic") and model.KIND_COMIC) or model.KIND_MANGA)
                    add_series(library, path, name, path, files, kind)
                    series = series + 1
                    files_count = files_count + #files
                end
            elseif is_supported(name) then
                loose[#loose + 1] = name
            end
        end
    end
    for _, name in ipairs(loose) do
        local kind = opts.kind or model.KIND_MANGA
        add_series(library, root .. "/" .. name, (name:gsub("%.[%w]+$", "")), root, { name }, kind)
        series = series + 1
        files_count = files_count + 1
    end
    library:save()
    return series, files_count
end

return Importer
