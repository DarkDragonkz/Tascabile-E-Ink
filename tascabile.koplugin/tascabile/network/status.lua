--[[--
Il dispositivo è offline? (N-14) La stessa prova di KOReader (`isOnline`), fatta al
massimo una volta ogni `ttl` secondi: le schermate la chiedono a ogni disegno e
la prova non deve rallentarle né fare richieste di rete. Gli eventi di rete di
KOReader (connesso, disconnesso, ripresa dalla sospensione) azzerano il ricordo.
]]

local Status = { ttl = 20 }

local cached, at, forced

--- true senza connessione. Senza il gestore di rete di KOReader (test): false.
function Status.offline(now)
    if forced ~= nil then return forced end
    now = now or os.time()
    if at and now - at < Status.ttl and now >= at then return cached end
    local offline = false
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if ok and type(NetworkMgr) == "table" then
        local probe = NetworkMgr.isOnline or NetworkMgr.isConnected
        if type(probe) == "function" then
            local ok_p, online = pcall(probe, NetworkMgr)
            offline = ok_p and not online
        end
    end
    cached, at = offline, now
    return offline
end

--- Dimentica l'ultima prova (la rete è cambiata).
function Status.reset()
    cached, at = nil, nil
end


--- Solo per i test: fissa lo stato (nil: torna alla prova vera).
function Status.set(offline)
    forced = offline
end

return Status
