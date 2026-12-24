--[[--
Trasporto HTTP basato sulle librerie incluse in KOReader.

- HTTPS sempre con verifica del certificato: `verify = "peer"` con il bundle di
  KOReader (`data/ca-bundle.crt`, incluso nei pacchetti di KOReader) o, se manca,
  i certificati di sistema (`ssl.get_system_ca`). Le build fino alla v2026.07 non
  lo chiedono da sole (SEC-T1). Senza nessun bundle nessuna richiesta HTTPS parte
  (errore `tls_ca_missing`, dalla 0.27.0): mai una richiesta non verificata. Il
  controllo del nome host dipende dal LuaSec della build (quello delle build
  recenti lo fa).
- Mai `verify = "none"`.
- I redirect non vengono seguiti automaticamente: li gestisce
  `tascabile/network/http`, che valida ogni salto.
- Il sink conta i byte e interrompe il trasferimento oltre `max_bytes`.
- I timeout usano `socketutil` (blocco e totale).
- Con `connections` (una tabella) la connessione HTTPS resta aperta per la richiesta
  dopo: vedi `tascabile/network/keepalive`.
]]

local http = require("socket.http")
local https = require("ssl.https")
local socketutil = require("socketutil")
local Keepalive = require("tascabile/network/keepalive")

local BLOCK_TIMEOUT = 15
local TOTAL_TIMEOUT = 90

-- certificates to check HTTPS peers against: KOReader's own bundle (what its ssl.https
-- uses, and what the test gateway hooks), else the system one; false when none
local ca_file
local function find_ca()
    if ca_file ~= nil then return ca_file end
    local f = io.open("data/ca-bundle.crt", "rb")
    if f then
        f:close()
        ca_file = "data/ca-bundle.crt"
        return ca_file
    end
    local okssl, ssl = pcall(require, "ssl")
    if okssl and type(ssl) == "table" and type(ssl.get_system_ca) == "function" then
        local ok, ca = pcall(ssl.get_system_ca)
        if ok and type(ca) == "string" and ca ~= "" then ca_file = ca return ca_file end
    end
    ca_file = false
    return ca_file
end

return function(req)
    local secure = req.url:match("^https://") ~= nil
    local cafile = secure and find_ca()
    -- no certificates to check against: no HTTPS request at all, never an unverified one
    if secure and not cafile then return { error = "tls_ca_missing" } end
    local chunks, size = {}, 0
    local total_timeout = req.total_timeout or TOTAL_TIMEOUT
    local started = os.time()
    local fh
    if req.sink_path then
        local err
        fh, err = io.open(req.sink_path, "wb")
        if not fh then return { error = "file: " .. tostring(err) } end
        if fh.setvbuf then fh:setvbuf("full", 65536) end -- the network gives 2 KB at a time
    end
    local table_sink -- created after set_timeout: KOReader reads the limit when it is made (T-07)
    local too_large = false
    local function limited_sink(chunk, err)
        if chunk then
            size = size + #chunk
            if req.max_bytes and size > req.max_bytes then
                too_large = true
                return nil, "too_large"
            end
        end
        -- T-07: the total limit for pages kept in memory too, not only for files
        if chunk and total_timeout >= 0 and os.time() - started > total_timeout then
            return nil, socketutil.SINK_TIMEOUT_CODE
        end
        if not fh then return table_sink(chunk, err) end
        -- Keep the file open until the request returns, so a failed flush/close is observable.
        if not chunk then return 1 end
        return fh:write(chunk)
    end

    -- the Network Gateway may take up to 75 s to renew its cookies: longer timeouts on request
    socketutil:set_timeout(req.block_timeout or BLOCK_TIMEOUT, total_timeout)
    if not fh then table_sink = socketutil.table_sink(chunks) end
    local client = req.url:match("^https://") and https or http
    -- the pages of a chapter: one connection for many images (only a GET can be sent again)
    local reuse = secure and req.connections and not req.body and (req.method or "GET") == "GET"
        and Keepalive.available(http, https)
    local ok, res, code, headers = pcall(function()
        if reuse then
            return Keepalive.request(http, https, req.connections, {
                url = req.url, headers = req.headers, sink = limited_sink, verify = "peer", cafile = cafile,
            }, req.block_timeout or BLOCK_TIMEOUT)
        end
        local r, c, h = client.request({
            url = req.url,
            method = req.method or "GET",
            headers = req.headers,
            source = req.body and require("ltn12").source.string(req.body) or nil,
            sink = limited_sink,
            redirect = false,
            verify = cafile and "peer" or nil,
            cafile = cafile or nil,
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
        -- no declared length: a connection lost halfway looks like the end of the answer
        unbounded = not (headers and (tonumber(headers["content-length"])
            or (headers["transfer-encoding"] or "identity") ~= "identity")) or nil,
    }
end
