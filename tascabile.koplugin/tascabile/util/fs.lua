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

--- Crea la cartella e tutte quelle intermedie.
function M.mkdirp(path)
    if M.is_dir(path) then return true end
    if lfs then
        local acc = path:sub(1, 1) == "/" and "/" or ""
        for part in path:gmatch("[^/]+") do
            acc = (acc == "" or acc:sub(-1) == "/") and (acc .. part) or (acc .. "/" .. part)
            if lfs.attributes(acc, "mode") == nil then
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
    local data = f:read("*a")
    f:close()
    return data
end

--- Scrittura atomica: file temporaneo nella stessa cartella, poi rinomina.
-- In caso di errore il file originale resta intatto.
function M.write_atomic(path, data)
    local tmp = path .. ".tmp"
    local f, err = io.open(tmp, "wb")
    if not f then return nil, err end
    local ok, werr = f:write(data)
    if not ok then
        f:close()
        os.remove(tmp)
        return nil, werr
    end
    f:flush()
    f:close()
    -- rename() replaces the target atomically on POSIX; Windows (tests only)
    -- refuses to overwrite, so remove the old file first there.
    if is_windows then os.remove(path) end
    local rok, rerr = os.rename(tmp, path)
    if not rok then
        os.remove(tmp)
        return nil, rerr
    end
    return true
end

function M.copy(src, dst)
    local data, err = M.read(src)
    if not data then return nil, err end
    return M.write_atomic(dst, data)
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
    if not guard_root or not text.is_inside(guard_root, path) or path == guard_root then
        return nil, "percorso non consentito"
    end
    for _, name in ipairs(M.list(path)) do
        local child = path .. "/" .. name
        if M.is_dir(child) then
            M.remove_tree(child, guard_root)
        else
            os.remove(child)
        end
    end
    if lfs then return lfs.rmdir(path) end
    return os.remove(path)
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
