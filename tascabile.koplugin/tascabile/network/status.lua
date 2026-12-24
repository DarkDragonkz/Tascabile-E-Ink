--[[--
Il dispositivo è offline? (N-14) La stessa prova di KOReader (`isOnline`), fatta al
massimo una volta ogni `ttl` secondi: le schermate la chiedono a ogni disegno. Con il
Wi-Fi collegato KOReader risolve un nome DNS, e con una rete muta la prova può durare
secondi: allora la risposta vale `slow_ttl`. Gli eventi di rete di KOReader (connesso,
disconnesso, ripresa dalla sospensione) azzerano il ricordo.
]]

local Status = { ttl = 20, slow_ttl = 300, clock = os.time }

local cached, at, forced, keep

--- true senza connessione. Senza il gestore di rete di KOReader (test): false.
function Status.offline(now)
    if forced ~= nil then return forced end
    now = now or os.time()
    if at and now - at < (keep or Status.ttl) and now >= at then return cached end
    local started = Status.clock()
    local offline = false
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if ok and type(NetworkMgr) == "table" then
        local probe = NetworkMgr.isOnline or NetworkMgr.isConnected
        if type(probe) == "function" then
            local ok_p, online = pcall(probe, NetworkMgr)
            offline = ok_p and not online
        end
    end
    local took = Status.clock() - started
    cached, at, keep = offline, now, took >= 2 and Status.slow_ttl or nil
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
