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
