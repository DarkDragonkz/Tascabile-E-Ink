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
    local total_timeout = req.total_timeout or TOTAL_TIMEOUT
    local started = os.time()
    local fh
    if req.sink_path then
        local err
        fh, err = io.open(req.sink_path, "wb")
        if not fh then return { error = "file: " .. tostring(err) } end
    end
    local table_sink = not fh and socketutil.table_sink(chunks)
    local too_large = false
    local function limited_sink(chunk, err)
        if chunk then
            size = size + #chunk
            if req.max_bytes and size > req.max_bytes then
                too_large = true
                return nil, "too_large"
            end
        end
        if not fh then return table_sink(chunk, err) end
        -- Keep the file open until the request returns, so a failed flush/close is observable.
        if not chunk then return 1 end
        if total_timeout >= 0 and os.time() - started > total_timeout then
            return nil, socketutil.SINK_TIMEOUT_CODE
        end
        return fh:write(chunk)
    end

    -- the Network Gateway may take up to 75 s to renew its cookies: longer timeouts on request
    socketutil:set_timeout(req.block_timeout or BLOCK_TIMEOUT, total_timeout)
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
    local output_err
    if fh then
        local flushed, flush_err = fh:flush()
        local closed, close_err = fh:close()
        if not flushed or not closed then output_err = flush_err or close_err or "chiusura non riuscita" end
    end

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
    if output_err then
        os.remove(req.sink_path)
        return { error = "file: " .. output_err }
    end
    return {
        status = tonumber(code) or 0,
        headers = headers or {},
        body = (not fh) and table.concat(chunks) or nil,
        bytes = size,
    }
end
