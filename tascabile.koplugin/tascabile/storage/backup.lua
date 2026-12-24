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
    -- page and percent may be missing: a chapter set back to unread, or the one a work
    -- moved to from another source (their type is checked by `fields`)
    if entry.last_chapter ~= nil and (not fields(entry.last_chapter, progress_fields)
        or not nonempty(entry.last_chapter.id)) then return false end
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

-- T-08: the journal of an installation, next to the Library. KOReader closed
-- halfway left `.restore-new` / `.restore-old` that blocked every later restore and a
-- Library half old, half restored. With the journal the next start knows which files
-- belong to the interrupted restore and puts the Library back as it was before it.
local function write_journal(path, state, files)
    if not path then return true end
    local list = {}
    for _, file in ipairs(files) do list[#list + 1] = { path = file.path, existed = file.existed and true or false } end
    return fs.write_atomic(path, serialize.encode({ state = state, files = list }, false))
end

--- Annulla un'installazione rimasta a metà (giornale presente). Restituisce nil se
-- non c'era nulla da fare, "rolled_back" se i file sono tornati com'erano prima del
-- ripristino, "completed" se era finita e mancava solo la pulizia, oppure
-- "failed", messaggio se qualche file non è tornato al suo posto.
-- Un annullamento si tenta una volta sola (revisione della 0.34.0): se non riesce, il
-- giornale va da parte con la data e all'avvio dopo non si riprova. Riprovare più tardi
-- rimetterebbe la Libreria di prima del ripristino sopra il lavoro fatto nel frattempo.
local function set_journal_aside(journal_path)
    local target = journal_path .. ".failed-" .. os.date("%Y%m%d-%H%M%S")
    local n, final = 1, target
    while fs.exists(final) do n = n + 1 final = target .. "-" .. n end
    if not fs.replace(journal_path, final) then os.remove(journal_path) end
    return final
end

function Backup.recover(journal_path)
    if not fs.is_file(journal_path) then return nil end
    local Log = require("tascabile/util/log")
    local text = fs.read(journal_path)
    local journal = text and serialize.decode(text)
    if type(journal) ~= "table" or type(journal.files) ~= "table" then
        local aside = set_journal_aside(journal_path)
        Log.warn("giornale del ripristino illeggibile, messo da parte:", aside)
        return "failed", "giornale del ripristino illeggibile, conservato in " .. aside
    end
    local failures = {}
    for i = #journal.files, 1, -1 do
        local file = journal.files[i]
        local path = type(file) == "table" and file.path
        if type(path) == "string" then
            local stage, previous = path .. ".restore-new", path .. ".restore-old"
            if journal.state == "installing" then
                if fs.exists(previous) then
                    if not fs.replace(previous, path) then failures[#failures + 1] = path end
                elseif not file.existed then
                    os.remove(path)
                end
            elseif fs.exists(previous) then
                os.remove(previous) -- staging: the active file was never touched
            end
            os.remove(stage)
        end
    end
    if #failures > 0 then
        local copies = {}
        for _, path in ipairs(failures) do copies[#copies + 1] = path .. ".restore-old" end
        local aside = set_journal_aside(journal_path)
        Log.warn("ripristino interrotto, annullamento incompleto; copie di prima in", table.concat(copies, ", "),
            "; giornale in", aside)
        return "failed", "le copie di prima del ripristino sono in " .. table.concat(copies, ", ")
    end
    os.remove(journal_path)
    if journal.state == "done" then return "completed" end
    Log.warn("ripristino interrotto annullato: dati com'erano prima del ripristino")
    return "rolled_back"
end

-- Resti di un ripristino di una versione senza giornale: `.restore-new` non era mai
-- stato installato e si toglie; `.restore-old` può essere l'unica copia di dati di
-- prima e resta, con la data nel nome.
local function set_aside_leftovers(file)
    local Log = require("tascabile/util/log")
    if fs.exists(file.stage) then
        os.remove(file.stage)
        Log.warn("tolto il resto di un ripristino precedente:", file.stage)
    end
    if fs.exists(file.previous) then
        local target = file.previous .. "-" .. os.date("%Y%m%d-%H%M%S")
        local n = 1
        while fs.exists(target .. (n > 1 and ("-" .. n) or "")) do n = n + 1 end
        if n > 1 then target = target .. "-" .. n end
        local ok = fs.replace(file.previous, target)
        if not ok then return false end
        Log.warn("copia di un ripristino precedente conservata in", target)
    end
    return true
end

--- Prepara tutti i file e copie dei precedenti prima di sostituire i file attivi.
-- Le copie precedenti restano disponibili se anche il rollback fallisce.
-- opts.journal: percorso del giornale (T-08), per annullare all'avvio
-- un'installazione interrotta.
function Backup.install(files, opts)
    local journal = opts and opts.journal
    if journal and fs.is_file(journal) then
        local state, why = Backup.recover(journal)
        if state == "failed" then return nil, why end
    end
    local prepared, paths = {}, {}
    local function clean()
        for _, file in ipairs(prepared) do
            os.remove(file.stage)
            if not file.keep_previous then os.remove(file.previous) end
        end
        if journal then os.remove(journal) end
    end

    for _, file in ipairs(files) do
        file.stage, file.previous = file.path .. ".restore-new", file.path .. ".restore-old"
        if paths[file.path] then
            clean()
            return nil, "percorso duplicato nel ripristino: " .. file.path
        end
        if (fs.exists(file.stage) or fs.exists(file.previous)) and not set_aside_leftovers(file) then
            clean()
            return nil, "copie di un ripristino precedente presenti e non spostabili: " .. file.path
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
        if #prepared == 1 then
            local ok_journal, journal_err = write_journal(journal, "staging", files)
            if not ok_journal then
                clean()
                return nil, journal_err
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

    do
        local ok_journal, journal_err = write_journal(journal, "installing", prepared)
        if not ok_journal then
            clean()
            return nil, journal_err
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
    -- all in place: a crash from here on only leaves copies to clean up
    write_journal(journal, "done", prepared)
    clean()
    return true
end

return Backup
