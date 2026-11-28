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
    for _, ch in ipairs(chapters) do
        library:set_download(key, ch.id, { path = ch.path, size = fs.size(ch.path), local_file = true })
    end
    return key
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
                local files = {}
                for _, child in ipairs(fs.list(path)) do
                    if is_supported(child) and fs.is_file(path .. "/" .. child) then files[#files + 1] = child end
                end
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
