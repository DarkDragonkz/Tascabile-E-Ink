-- Compila con LuaJIT ogni file .lua del plugin, dei test e degli script
-- (rileva errori di sintassi senza eseguire il codice).
--   luajit scripts/check_syntax.lua [radice]
local root = arg and arg[1] or "."
local is_windows = package.config:sub(1, 1) == "\\"
local cmd
if is_windows then
    cmd = 'dir /s /b "' .. root:gsub("/", "\\") .. '\\*.lua"'
else
    cmd = "find '" .. root .. "' -name '*.lua' -not -path '*/.git/*'"
end
local files = {}
for line in io.popen(cmd):lines() do files[#files + 1] = line end
local failed = 0
for _, f in ipairs(files) do
    local chunk, err = loadfile(f)
    if not chunk then
        failed = failed + 1
        print("ERRORE " .. tostring(err))
    end
end
print(string.format("%d file Lua compilati, %d con errori", #files, failed))
os.exit(failed == 0 and 0 or 1)
