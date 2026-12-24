-- Esegue tutti i test offline.
--   luajit tests/run.lua [radice-progetto] [cartella-temporanea]
-- (in locale su Windows: python scripts/lua.py tests/run.lua)

local root = arg and arg[1] or "."
local tmp = arg and arg[2] or (os.getenv("TMPDIR") or "/tmp") .. "/tascabile-tests"

package.path = root .. "/tascabile.koplugin/?.lua;" .. root .. "/tests/?.lua;" .. root .. "/tests/lib/?.lua;" .. package.path

local T = require("t")
-- a failed check inside a network callback must fail its test, not end up in the log (T-02)
require("tascabile/network/async").raise_callback_errors = true
T.root = root
T.tmp = tmp
math.randomseed(os.time())
require("tascabile/util/fs").mkdirp(tmp)

local files = {
    "test_util",
    "test_http",
    "test_async",
    "test_storage",
    "test_works",
    "test_tracker",
    "test_anilist",
    "test_resume",
    "test_sources",
    "test_downloads",
    "test_logic",
    "test_spreads",
    "test_gateway",
    "test_batcave",
    "test_atsu",
    "test_gateway_images",
    "test_update",
    "test_ui_smoke",
    "test_early",
    "test_thumbs",
    "test_librimela_library",
}

local only = os.getenv("TASCABILE_TEST")
-- one file alone (docs/TEST.md): the KOReader stubs that test_ui_smoke installs in the full
-- run must be there for the files after it (they are idempotent: test_ui_smoke installs them again)
if only then require("stubs/koreader").install(tmp .. "/solo-koreader") end
for _, name in ipairs(files) do
    if not only or only == name then
        T.current_file = name
        io.write("\n== ", name, "\n")
        local ok, err = xpcall(function() require(name) end, debug.traceback)
        if not ok then
            T.results.failed = T.results.failed + 1
            T.results.failures[#T.results.failures + 1] = name .. " (caricamento)\n" .. tostring(err)
            io.write("  FAIL caricamento del file\n")
        end
    end
end

io.write(string.format("\n%d test superati, %d falliti\n", T.results.passed, T.results.failed))
for _, f in ipairs(T.results.failures) do
    io.write("\n--- ", f, "\n")
end
os.exit(T.results.failed == 0 and 0 or 1)
