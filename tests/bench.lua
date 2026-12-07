-- Misure del modello (senza interfaccia né disegno): libreria, capitoli, coda,
-- salvataggio. Non è un test: stampa una tabella di tempi da riportare in
-- docs/development/PERFORMANCE_REPORT.md.
--   luajit tests/bench.lua [radice-progetto] [cartella-temporanea]
-- I tempi dell'interfaccia (scheda di 3000 capitoli con gli stub) sono nel test §31
-- di test_ui_smoke; quelli sul Kindle si misurano soltanto sul dispositivo.

local root = arg and arg[1] or "."
local tmp = (arg and arg[2] or "/tmp/tascabile-bench") .. "/" .. os.time()
package.path = root .. "/tascabile.koplugin/?.lua;" .. root .. "/tests/?.lua;" .. root .. "/tests/lib/?.lua;" .. package.path

local fs = require("tascabile/util/fs")
local model = require("tascabile/core/model")
local Context = require("tascabile/core/context")
fs.mkdirp(tmp)

local rows = {}
local function measure(label, n, fn)
    collectgarbage("collect")
    local t0 = os.clock()
    for _ = 1, n do fn() end
    local ms = (os.clock() - t0) * 1000 / n
    rows[#rows + 1] = string.format("| %s | %.2f ms |", label, ms)
end

local function chapters(n, prefix)
    local list = {}
    for i = 1, n do list[i] = { id = (prefix or "c") .. i, label = "Capitolo " .. i, number = i, date = i } end
    return model.normalize_chapters(list, "asc", "manga")
end

local ctx = Context.new({
    data_dir = tmp .. "/data", download_dir = tmp .. "/books",
    transport = function() error("rete non prevista") end,
})
local lib = ctx.library

-- one series of N chapters
for _, n in ipairs({ 100, 1000, 3000 }) do
    local key = "mangaworld:bench/" .. n
    lib:upsert({ key = key, source = "mangaworld", id = "bench/" .. n, title = "Serie " .. n, kind = "manga" })
    lib:add(key)
    local list = chapters(n)
    measure("set_chapters " .. n .. " capitoli", 5, function() lib:set_chapters(key, list) end)
    lib:set_read_upto(key, math.floor(n / 2), true)
    measure("resume (Riprendi) " .. n .. " capitoli", 50, function() lib:resume(key) end)
    measure("find_chapter (ultimo) " .. n .. " capitoli", 200, function() lib:find_chapter(key, "c" .. n) end)
    measure("adjacent_chapter " .. n .. " capitoli", 200, function() lib:adjacent_chapter(key, "c" .. math.floor(n / 2), 1) end)
    measure("set_progress " .. n .. " capitoli", 50, function() lib:set_progress(key, "c" .. (math.floor(n / 2) + 1), 3, 20) end)
end

-- a library of 300 series and 40 collections
for i = 1, 300 do
    local key = "mangaworld:lib/" .. i
    lib:upsert({ key = key, source = i % 2 == 0 and "mangaworld" or "weebcentral", id = "lib/" .. i,
        title = "Titolo " .. string.format("%03d", 301 - i), kind = i % 3 == 0 and "comic" or "manga" })
    lib:add(key)
    lib:set_chapters(key, chapters(20))
end
for c = 1, 40 do
    local name = "Raccolta " .. c
    lib:create_collection(name)
    for i = c, 300, 40 do lib:set_in_collection("mangaworld:lib/" .. i, name, true) end
end
for _, sort in ipairs({ "last_read", "title", "unread" }) do
    measure("Library:list all/" .. sort .. " (303 serie)", 20, function() lib:list("all", sort) end)
end
measure("Library:list raccolta (303 serie, 40 raccolte)", 20, function() lib:list("collection:Raccolta 7", "title") end)
measure("Library:with_downloads (303 serie)", 20, function() lib:with_downloads("title") end)
measure("Library:save (303 serie + 3 da 100–3000 capitoli)", 3, function() lib.store:mark_dirty(); lib:save() end)
measure("serialize.encode della libreria (solo codifica)", 3, function() require("tascabile/util/serialize").encode(lib.data, false) end)
measure("serialize.decode della libreria", 3, function() require("tascabile/util/serialize").decode(fs.read(tmp .. "/data/library/library.lua")) end)
local size = fs.size(tmp .. "/data/library/library.lua") or 0
rows[#rows + 1] = string.format("| library.lua su disco | %d kB |", math.floor(size / 1024))
measure("Library.open (rilettura dal disco)", 3, function()
    require("tascabile/storage/library").open(tmp .. "/data/library")
end)

-- a queue of 500 chapters, one source stopped by a breaker
local queue = ctx.queue
local qkey = "mangaworld:bench/3000"
local ids = {}
for i = 1, 500 do ids[i] = "c" .. i end
queue.start = function() end -- only the bookkeeping, no worker
measure("Queue:enqueue 500 capitoli", 1, function() queue:enqueue(qkey, ids) end)
measure("Queue:_next_job (500 in coda)", 200, function() queue:_next_job() end)
queue.breakers["source:mangaworld"] = { scope = "source:mangaworld", failures = 3, retry_at = os.time() + 600 }
measure("Queue:_next_job (500 in coda, fonte ferma)", 20, function() queue:_next_job() end)
measure("Queue:pending_count (500)", 200, function() queue:pending_count() end)

print("| Operazione | Tempo medio |")
print("|---|---|")
for _, r in ipairs(rows) do print(r) end
print(string.format("\nMemoria Lua dopo le misure: %d kB", math.floor(collectgarbage("count"))))
fs.remove_tree(tmp, tmp:match("^(.*)/[^/]+$"))
