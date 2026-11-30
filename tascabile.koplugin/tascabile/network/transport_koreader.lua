--[[--
Trasporto HTTP basato sulle librerie incluse in KOReader.

- `ssl.https` di KOReader verifica certificato e hostname per impostazione
  predefinita (patch `default_verify` e `check_hostname` di koreader-base,
  bundle CA incluso): qui NON si imposta mai `verify = "none"`.
- I redirect non vengono seguiti automaticamente: li gestisce
  `tascabile/network/http`, che valida ogni salto.
- Il sink conta i byte e interrompe il trasferimento oltre `max_bytes`.
- I timeout usano `socketutil` (blocco e totale).
]]

local http = require("socket.http")
local https = require("ssl.https")
local socketutil = require("socketutil")

local BLOCK_TIMEOUT = 15
local TOTAL_TIMEOUT = 90

return function(req)
    local chunks, size = {}, 0
    local fh
    if req.sink_path then
        local err
        fh, err = io.open(req.sink_path, "wb")
        if not fh then return { error = "file: " .. tostring(err) } end
    end
    local base_sink = fh and socketutil.file_sink(fh) or socketutil.table_sink(chunks)
    local too_large = false
    local function limited_sink(chunk, err)
        if chunk then
            size = size + #chunk
            if req.max_bytes and size > req.max_bytes then
                too_large = true
                return nil, "too_large"
            end
        end
        return base_sink(chunk, err)
    end

    -- the Network Gateway may take up to 75 s to renew its cookies: longer timeouts on request
    socketutil:set_timeout(req.block_timeout or BLOCK_TIMEOUT, req.total_timeout or TOTAL_TIMEOUT)
    local client = req.url:match("^https://") and https or http
    local ok, res, code, headers = pcall(function()
        local r, c, h = client.request({
            url = req.url,
            method = req.method or "GET",
            headers = req.headers,
            source = req.body and require("ltn12").source.string(req.body) or nil,
            sink = limited_sink,
            redirect = false,
        })
        return r, c, h
    end)
    socketutil:reset_timeout()
    if fh then pcall(fh.close, fh) end

    if too_large then
        if req.sink_path then os.remove(req.sink_path) end
        return { error = "too_large" }
    end
    if not ok then
        if req.sink_path then os.remove(req.sink_path) end
        return { error = tostring(res) }
    end
    if res == nil then
        if req.sink_path then os.remove(req.sink_path) end
        local msg = tostring(code)
        if msg:find("timeout") or msg == socketutil.SINK_TIMEOUT_CODE then
            return { error = "timeout" }
        end
        return { error = msg }
    end
    return {
        status = tonumber(code) or 0,
        headers = headers or {},
        body = (not fh) and table.concat(chunks) or nil,
        bytes = size,
    }
end
