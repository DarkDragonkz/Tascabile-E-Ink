local T = require("t")
local Async = require("tascabile/network/async")

T.test("Async: errore di fork senza eseguire il lavoro nella UI", function()
    local original_api, original_ui = package.loaded["ffi/util"], package.loaded["ui/uimanager"]
    package.loaded["ffi/util"] = {
        runInSubProcess = function() return false, "fork failed" end,
        isSubProcessDone = function() end,
    }
    package.loaded["ui/uimanager"] = {}
    local ran, result, failure
    local ok, handle = pcall(Async.run, function()
        ran = true
        return "risultato"
    end, function(data, err)
        result, failure = data, err
    end)
    package.loaded["ffi/util"], package.loaded["ui/uimanager"] = original_api, original_ui
    T.ok(ok, handle)
    T.eq(ran, nil)
    T.eq(result, nil)
    T.eq(failure.kind, "crash")
    T.eq(handle.done, true)
    handle:cancel()
end)

T.test("T-02: un errore nella callback non risale fino a KOReader", function()
    local before, raise = Async.force_sync, Async.raise_callback_errors
    Async.force_sync, Async.raise_callback_errors = true, false
    local ok, handle = pcall(Async.run, function() return "risultato" end, function()
        error("callback rotta")
    end)
    Async.force_sync, Async.raise_callback_errors = before, raise
    T.ok(ok, "Async.run non propaga l'errore della callback: " .. tostring(handle))
    T.eq(handle.done, true)
    T.contains(handle.error, "callback rotta", "l'errore resta sull'handle (e nel log)")
end)
