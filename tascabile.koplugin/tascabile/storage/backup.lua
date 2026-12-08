-- Validazione e installazione dei backup completi della libreria.
local fs = require("tascabile/util/fs")
local serialize = require("tascabile/util/serialize")
local model = require("tascabile/core/model")

local Backup = {}

local function finite(value)
    return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function nonempty(value)
    return type(value) == "string" and value ~= ""
end

local function fields(value, spec)
    if type(value) ~= "table" then return false end
    for name, kind in pairs(spec) do
        if value[name] ~= nil then
            if type(value[name]) ~= kind or (kind == "number" and not finite(value[name])) then
                return false
            end
        end
    end
    return true
end

local function array(value, check)
    if type(value) ~= "table" then return false end
    local count = 0
    for index, item in pairs(value) do
        if type(index) ~= "number" or index < 1 or index > #value or index % 1 ~= 0 or not check(item) then
            return false
        end
        count = count + 1
    end
    return count == #value
end

local function map(value, check)
    if type(value) ~= "table" then return false end
    for key, item in pairs(value) do
        if not nonempty(key) or not check(item, key) then return false end
    end
    return true
end

local entry_fields = {
    lang = "string", kind = "string", cover_url = "string", url = "string", description = "string",
    author = "string", artist = "string", status = "string", adult = "boolean", in_library = "boolean",
    favorite = "boolean", reading_status = "string", chapter_count = "number", created_at = "number",
    updated_at = "number", added_at = "number", last_read_at = "number", new_chapters = "number",
    unread_count = "number", downloaded_count = "number", completed_count = "number", imported_count = "number",
    cached_count = "number", missing_count = "number", offline_count = "number",
    work = "string", anilist_id = "number", unlinked = "boolean", tracking = "table", tracking_off = "boolean",
}
local chapter_fields = {
    label = "string", title = "string", path = "string", url = "string",
    number = "number", date = "number", volume = "number",
}
local progress_fields = { page = "number", pages = "number", percent = "number", at = "number", label = "string", order = "number", number = "number" }
local download_fields = { pages = "number", size = "number", at = "number", local_file = "boolean", temporary = "boolean" }

local function valid_schema(data)
    return type(data) == "table" and data._schema == 1
        and (data._backup_day == nil or type(data._backup_day) == "string")
end

local function valid_series(entry, key, collections)
    if not fields(entry, entry_fields) or not nonempty(entry.source) or not nonempty(entry.id)
        or type(entry.title) ~= "string" or entry.key ~= key or model.series_key(entry.source, entry.id) ~= key then
        return false
    end
    if entry.last_chapter ~= nil and (not fields(entry.last_chapter, progress_fields)
        or not nonempty(entry.last_chapter.id) or not finite(entry.last_chapter.page)
        or not finite(entry.last_chapter.percent)) then return false end
    return map(entry.collections, function(value, name) return value == true and collections[name] end)
        and (entry.alt_titles == nil or array(entry.alt_titles, nonempty))
        and (entry.genres == nil or array(entry.genres, nonempty))
end

-- Capitoli: schema 1 (fino alla v0.9.x) o 2 (novità per capitolo, v0.10.0).
local function valid_chapter_schema(data)
    return type(data) == "table" and (data._schema == 1 or data._schema == 2)
        and (data._backup_day == nil or type(data._backup_day) == "string")
end

local function valid_chapters(data, key)
    if not valid_chapter_schema(data) or data.key ~= key or (data.fetched_at ~= nil and not finite(data.fetched_at)) then
        return false
    end
    local function flag(value) return value == true end
    if (data.known ~= nil and not map(data.known, flag)) or (data.new ~= nil and not map(data.new, flag)) then
        return false
    end
    local ids = {}
    local function chapter(item)
        if not fields(item, chapter_fields) or not nonempty(item.id) or ids[item.id]
            or not finite(item.order) or type(item.label) ~= "string" then return false end
        ids[item.id] = true
        return true
    end
    local function progress(item)
        return fields(item, progress_fields) and finite(item.page) and finite(item.percent) and finite(item.at)
    end
    -- Progressi e download possono appartenere a capitoli rimossi dal catalogo.
    return array(data.chapters, chapter) and map(data.progress, progress)
        and map(data.read, function(value) return value == true end)
        and map(data.downloads, function(info)
            -- never through «..» (SEC-002). Relative paths are legitimate: on the Kindle
            -- KOReader's data folder is ".", so online copies live in ./settings/…
            return fields(info, download_fields) and nonempty(info.path)
                and not ("/" .. info.path .. "/"):find("/%.%./")
        end)
end

function Backup.validate(bundle)
    if type(bundle) ~= "table" or bundle.kind ~= "tascabile-backup" then return nil, "file di backup non valido" end
    if bundle.version ~= 1 then return nil, "versione del backup non supportata" end
    local library, chapters = bundle.library, bundle.chapters
    if not valid_schema(library) or type(chapters) ~= "table"
        or (bundle.created_at ~= nil and not finite(bundle.created_at)) then
        return nil, "schema del backup non supportato o incompleto"
    end
    local collections = {}
    local function collection(name)
        if not nonempty(name) or collections[name] then return false end
        collections[name] = true
        return true
    end
    if not array(library.collections, collection) or not map(library.series, function(entry, key)
        return valid_series(entry, key, collections) and valid_chapters(chapters[key], key)
    end) or not map(chapters, function(_, key) return library.series[key] ~= nil end) then
        return nil, "serie, raccolte o capitoli del backup non validi"
    end
    if not array(library.history, function(entry)
        return type(entry) == "table" and nonempty(entry.key) and library.series[entry.key] ~= nil
            and nonempty(entry.chapter) and finite(entry.at)
    end) then return nil, "cronologia del backup non valida" end

    local function path_ref(ref, path)
        if type(ref) ~= "table" or not nonempty(ref.key) or not nonempty(ref.chapter) then return false end
        local cdata = chapters[ref.key]
        local info = cdata and cdata.downloads[ref.chapter]
        return info and info.path == path
    end
    if not map(library.paths, path_ref) then return nil, "indice dei download del backup non valido" end
    for key, cdata in pairs(chapters) do
        for chapter, info in pairs(cdata.downloads) do
            local ref = library.paths[info.path]
            if not ref or ref.key ~= key or ref.chapter ~= chapter then
                return nil, "riferimenti ai download del backup incoerenti"
            end
        end
    end
    return true
end

--- Prepara tutti i file e copie dei precedenti prima di sostituire i file attivi.
-- Le copie precedenti restano disponibili se anche il rollback fallisce.
function Backup.install(files)
    local prepared, paths = {}, {}
    local function clean()
        for _, file in ipairs(prepared) do
            os.remove(file.stage)
            if not file.keep_previous then os.remove(file.previous) end
        end
    end

    for _, file in ipairs(files) do
        file.stage, file.previous = file.path .. ".restore-new", file.path .. ".restore-old"
        if paths[file.path] or fs.exists(file.stage) or fs.exists(file.previous) then
            clean()
            return nil, "percorso duplicato o copie di un ripristino precedente presenti: " .. file.path
        end
        paths[file.path] = true
        prepared[#prepared + 1] = file
        file.existed = fs.exists(file.path)
        local ok, err
        if file.existed then
            if not fs.is_file(file.path) then
                clean()
                return nil, "destinazione del ripristino non valida: " .. file.path
            end
            ok, err = fs.copy(file.path, file.previous)
            if not ok then
                clean()
                return nil, err
            end
        end
        local encoded, contents = pcall(serialize.encode, file.data, file.pretty)
        if not encoded then
            clean()
            return nil, contents
        end
        ok, err = fs.write_atomic(file.stage, contents)
        if not ok then
            clean()
            return nil, err
        end
    end

    for i, file in ipairs(prepared) do
        local ok, err = fs.replace(file.stage, file.path)
        if not ok then
            local failures = {}
            for j = i - 1, 1, -1 do
                local previous = prepared[j]
                local undone
                if j == 1 and #failures > 0 then
                    -- Lascia disponibile anche lo snapshot precedente in
                    -- before-restore.lua per il recupero dei dati su disco.
                    previous.keep_previous = true
                    break
                elseif previous.existed then
                    undone = fs.replace(previous.previous, previous.path)
                else
                    undone = os.remove(previous.path)
                end
                if not undone then
                    previous.keep_previous = true
                    failures[#failures + 1] = previous.path
                end
            end
            clean()
            if #failures > 0 then
                return nil, tostring(err) .. ". Rollback incompleto: " .. table.concat(failures, ", ")
            end
            return nil, err
        end
    end
    clean()
    return true
end

return Backup
