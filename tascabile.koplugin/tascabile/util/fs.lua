--[[--
Accesso al filesystem con scrittura atomica.

Sul dispositivo usa `libs/libkoreader-lfs` (LuaFileSystem incluso in KOReader).
Nei test, senza lfs, ripiega su `io`/`os` con le stesse firme.
]]

local M = {}

local ok_lfs, lfs = pcall(require, "libs/libkoreader-lfs")
if not ok_lfs then ok_lfs, lfs = pcall(require, "lfs") end
if not ok_lfs then lfs = nil end
M.lfs = lfs

local is_windows = package.config:sub(1, 1) == "\\"

function M.exists(path)
    if lfs then return lfs.attributes(path, "mode") ~= nil end
    local f = io.open(path, "rb")
    if f then f:close() return true end
    return M.is_dir(path)
end

function M.is_dir(path)
    if lfs then return lfs.attributes(path, "mode") == "directory" end
    local f = io.open(path .. (is_windows and "\\NUL" or "/."), "rb")
    if f then f:close() return true end
    if is_windows then
        local ok = os.rename(path, path)
        return ok and not io.open(path, "rb") or false
    end
    return false
end

function M.is_file(path)
    if lfs then return lfs.attributes(path, "mode") == "file" end
    local f = io.open(path, "rb")
    if not f then return false end
    local ok = f:read(0) ~= nil or f:seek("end") ~= nil
    f:close()
    return ok and not M.is_dir(path)
end

function M.size(path)
    if lfs then return lfs.attributes(path, "size") end
    local f = io.open(path, "rb")
    if not f then return nil end
    local size = f:seek("end")
    f:close()
    return size
end

function M.mtime(path)
    if lfs then return lfs.attributes(path, "modification") end
    return nil
end

local function nofollow_mode(path)
    if lfs and lfs.symlinkattributes then return lfs.symlinkattributes(path, "mode") end
    return M.is_dir(path) and "directory" or nil
end

--- Crea la cartella e tutte quelle intermedie.
function M.mkdirp(path)
    if M.is_dir(path) then return true end
    if lfs then
        local acc = path:sub(1, 1) == "/" and "/" or ""
        for part in path:gmatch("[^/]+") do
            acc = (acc == "" or acc:sub(-1) == "/") and (acc .. part) or (acc .. "/" .. part)
            local mode = lfs.attributes(acc, "mode")
            if mode and mode ~= "directory" then return nil, "non è una cartella: " .. acc end
            if not mode then
                local ok, err = lfs.mkdir(acc)
                if not ok and lfs.attributes(acc, "mode") ~= "directory" then return nil, err end
            end
        end
        return true
    end
    local cmd = is_windows and ('mkdir "' .. path:gsub("/", "\\") .. '" 2>NUL')
        or ("mkdir -p '" .. path:gsub("'", "'\\''") .. "'")
    os.execute(cmd)
    return M.is_dir(path) or nil, "impossibile creare " .. path
end

function M.read(path)
    local f, err = io.open(path, "rb")
    if not f then return nil, err end
    local data, read_err = f:read("*a")
    local closed, close_err = f:close()
    if not data then return nil, read_err end
    if not closed then return nil, close_err end
    return data
end

--- Sostituisce un file senza cancellare preventivamente la destinazione.
function M.replace(src, dst)
    if not is_windows then return os.rename(src, dst) end
    -- Il runtime C di Windows non sostituisce un file esistente con rename.
    local ffi = require("ffi")
    ffi.cdef[[int __stdcall MoveFileExA(const char *, const char *, unsigned long);]]
    if ffi.C.MoveFileExA(src, dst, 1) ~= 0 then return true end -- MOVEFILE_REPLACE_EXISTING
    return nil, "impossibile rinominare " .. src .. " in " .. dst
end

local function write_chunk(file, data)
    local ok, err = file:write(data)
    if not ok then return nil, err or "scrittura non riuscita" end
    if type(ok) == "number" and ok ~= #data then return nil, "scrittura incompleta" end
    return true
end

-- T-05: on the Kindle the data live on vfat, where a rename can reach the disk
-- before the content: after a hard power-off the new file could be empty. As
-- KOReader's util.writeToFile: fsync the file before the rename, the folder after.
-- `ffi/util` exists only inside KOReader; tests replace `M.sync`.
M.sync = {}
do
    local ok, ffiutil = pcall(require, "ffi/util")
    if ok and type(ffiutil) == "table" and type(ffiutil.fsyncOpenedFile) == "function"
        and type(ffiutil.fsyncDirectory) == "function" then
        M.sync.file = function(f) return ffiutil.fsyncOpenedFile(f) end
        M.sync.dir = function(path) return ffiutil.fsyncDirectory(path) end
    end
end

-- A failed fsync does not undo the write (the data are in the system buffers):
-- it goes to the log, as KOReader does not even check it.
local function do_sync(kind, arg, path)
    local fn = M.sync[kind]
    if not fn then return end
    local ok, done, err = pcall(fn, arg)
    if not ok or done == false then
        require("tascabile/util/log").warn("fsync non riuscito (" .. kind .. "):", path, tostring(err or done))
    end
end

local function write_then_replace(path, write, opts)
    local durable = not (opts and opts.sync == false)
    local tmp = path .. ".tmp"
    if nofollow_mode(tmp) == "link" then return nil, "file temporaneo non valido: " .. tmp end
    local f, err = io.open(tmp, "wb")
    if not f then return nil, err end
    local ok, write_err = write(f)
    if ok then ok, write_err = f:flush() end
    if ok and durable then do_sync("file", f, path) end
    local closed, close_err = f:close()
    if ok and not closed then ok, write_err = nil, close_err end
    if ok then ok, write_err = M.replace(tmp, path) end
    if not ok then
        os.remove(tmp)
        return nil, write_err or "salvataggio del file non riuscito"
    end
    if durable then
        local dirs = opts and opts.dirs
        if dirs then
            -- one fsync per folder at the end of a batch (Library:save), not one per file
            dirs[path:match("^(.*)/[^/]+$") or "."] = path
        else
            do_sync("dir", path, path)
        end
    end
    return true
end

--- Scrive un nuovo file nella stessa cartella e lo installa solo a scrittura completata.
-- opts.sync = false: niente fsync (file che si possono perdere: avanzamento, orari).
-- opts.dirs: tabella in cui annotare la cartella; il chiamante la rende durevole
-- una volta sola con `M.sync_dirs` alla fine del gruppo di salvataggi.
function M.write_atomic(path, data, opts)
    return write_then_replace(path, function(f) return write_chunk(f, data) end, opts)
end

--- Rende durevole un file già scritto e chiuso (CBZ finito) prima di rinominarlo.
function M.sync_file(path)
    if not M.sync.file then return end
    local f = io.open(path, "rb")
    if not f then return end
    do_sync("file", f, path)
    f:close()
end

--- Rende durevole una rinomina (la cartella che contiene `path`).
function M.sync_dir(path)
    do_sync("dir", path, path)
end

--- Rende durevoli le cartelle annotate da `write_atomic(..., { dirs = dirs })`.
function M.sync_dirs(dirs)
    for _, path in pairs(dirs) do do_sync("dir", path, path) end
end

--- opts come `write_atomic` (sync = false per una copia che si può perdere).
function M.copy(src, dst, opts)
    return write_then_replace(dst, function(out)
        local input, err = io.open(src, "rb")
        if not input then return nil, err end
        local ok = true
        while ok do
            local data, read_err = input:read(64 * 1024)
            if not data then
                if read_err then ok, err = nil, read_err end
                break
            end
            ok, err = write_chunk(out, data)
        end
        local closed, close_err = input:close()
        if not ok then return nil, err end
        return closed, close_err
    end, opts)
end

function M.remove(path)
    return os.remove(path)
end

--- Elenco dei nomi contenuti in una cartella (senza `.` e `..`).
function M.list(path)
    local names = {}
    if lfs then
        local ok, iter, dir_obj = pcall(lfs.dir, path)
        if not ok then return names end
        for name in iter, dir_obj do
            if name ~= "." and name ~= ".." then names[#names + 1] = name end
        end
    else
        local cmd = is_windows and ('dir /b "' .. path:gsub("/", "\\") .. '" 2>NUL')
            or ("ls -1 '" .. path:gsub("'", "'\\''") .. "' 2>/dev/null")
        local p = io.popen(cmd)
        if p then
            for line in p:lines() do
                if line ~= "" then names[#names + 1] = line end
            end
            p:close()
        end
    end
    table.sort(names)
    return names
end

--- Rimuove ricorsivamente una cartella contenuta in `guard_root`.
-- Il controllo impedisce cancellazioni fuori dalle cartelle di Tascabile.
function M.remove_tree(path, guard_root)
    local text = require("tascabile/util/text")
    local root = guard_root and guard_root:gsub("/+$", "")
    local allowed = root and path:sub(1, #root + 1) == root .. "/" and text.is_inside(guard_root, path)
    if not allowed then
        return nil, "percorso non consentito"
    end

    local parent = root
    for part in path:sub(#root + 2):gmatch("[^/]+") do
        if part == "." or part == ".." or part:find("\\", 1, true)
            or (parent ~= root and nofollow_mode(parent) == "link") then
            return nil, "percorso non consentito"
        end
        parent = M.join(parent, part)
    end
    if parent == root then return nil, "percorso non consentito" end

    local function remove_entry(entry)
        if nofollow_mode(entry) == "directory" then
            for _, name in ipairs(M.list(entry)) do
                local ok, err = remove_entry(M.join(entry, name))
                if not ok then return nil, err end
            end
            if lfs then return lfs.rmdir(entry) end
        end
        return os.remove(entry)
    end
    return remove_entry(parent)
end

--- Spazio libero in byte (nil se non determinabile).
function M.free_space(path)
    local ok, util = pcall(require, "util")
    if ok and util and util.diskUsage then
        local usage = util.diskUsage(path)
        return usage and usage.available
    end
    return nil
end

function M.join(...)
    local parts = { ... }
    local out = parts[1] or ""
    for i = 2, #parts do
        local p = parts[i]
        if p and p ~= "" then
            out = out:gsub("/+$", "") .. "/" .. p:gsub("^/+", "")
        end
    end
    return out
end

return M
