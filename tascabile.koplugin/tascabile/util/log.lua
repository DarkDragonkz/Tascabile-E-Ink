--[[--
Righe nel registro di KOReader (`logger`), anche dai moduli che girano nei test
senza KOReader. Le ultime righe restano in `Log.recent` per i test.
]]

local Log = { recent = {}, MAX_RECENT = 50 }

local function emit(level, ...)
    local parts = { "Tascabile:" }
    for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
    local line = table.concat(parts, " ")
    Log.recent[#Log.recent + 1] = level .. " " .. line
    if #Log.recent > Log.MAX_RECENT then table.remove(Log.recent, 1) end
    local ok, logger = pcall(require, "logger")
    if ok and type(logger) == "table" and type(logger[level]) == "function" then
        pcall(logger[level], line)
    end
    return line
end

function Log.warn(...) return emit("warn", ...) end
function Log.info(...) return emit("info", ...) end

--- Vero se una riga recente contiene `text` (per i test).
function Log.has(text)
    for _, line in ipairs(Log.recent) do
        if line:find(text, 1, true) then return true end
    end
    return false
end

return Log
