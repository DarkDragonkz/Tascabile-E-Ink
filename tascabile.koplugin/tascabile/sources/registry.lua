--[[--
Elenco delle fonti supportate. Aggiungere una fonte = aggiungere un modulo
che rispetta il contratto di `tascabile/sources/base` e registrarlo qui.
]]

local Http = require("tascabile/network/http")

local Registry = {}

Registry.MODULES = {
    "tascabile/sources/mangaworld",
    "tascabile/sources/atsu",
    "tascabile/sources/weebcentral",
    "tascabile/sources/readcomicsonline",
    "tascabile/sources/batcave",
}

--- Nomi delle fonti tolte, solo per mostrarli (12/12/2026: MangaDot). Le loro serie restano
-- in Libreria con letture, progressi, download e id AniList; la scheda le mostra «non più
-- disponibili». Dalla 0.39.0 non si spostano più da sole: si collegano a un'altra fonte da
-- «Gestisci fonti» o si tolgono dalla Libreria.
local FORMER_NAMES = { mangadot = "MangaDot" }

local definitions

local function log_warn(...)
    local ok, logger = pcall(require, "logger")
    if ok and logger and logger.warn then logger.warn(...) end
end

--- Fonti caricate. Un modulo che non si carica (file rotto) si salta, scritto nel log una
-- volta: le altre fonti restano usabili e Tascabile si apre (0.39.4). Non è una fonte
-- «tolta»: le regole delle opere guardano solo `FORMER_NAMES` (`Registry.retired`).
function Registry.definitions()
    if not definitions then
        local list = {}
        for _, name in ipairs(Registry.MODULES) do
            local ok, def = pcall(require, name)
            if ok and type(def) == "table" then
                list[#list + 1] = def
            else
                log_warn("Tascabile: fonte non caricata:", name, tostring(def))
            end
        end
        definitions = list
    end
    return definitions
end

function Registry.definition(id)
    for _, def in ipairs(Registry.definitions()) do
        if def.id == id then return def end
    end
    return nil
end

--- Fonte tolta (o sconosciuta, per esempio da un backup di una versione più nuova):
-- { name } oppure nil per una fonte esistente e per le serie locali.
function Registry.gone(id)
    if id == nil or id == "local" or Registry.definition(id) then return nil end
    return { name = FORMER_NAMES[id] or tostring(id) }
end

--- Fonte tolta davvero da Tascabile (in `FORMER_NAMES`): solo per queste la principale di
-- un'opera passa da sola a un'altra fonte. Una fonte che manca per un errore o perché è di
-- una versione più nuova non conta (0.39.3).
function Registry.retired(id)
    return id ~= nil and FORMER_NAMES[id] ~= nil and not Registry.definition(id)
end

--- Messaggio per una serie di una fonte tolta.
function Registry.gone_message(id)
    local gone = Registry.gone(id)
    if not gone then return nil end
    return gone.name .. " non è più disponibile: collega la serie a un'altra fonte da «Gestisci fonti»"
        .. " (diventa la principale e riprende dal capitolo in corso), oppure toglila dalla Libreria."
        .. " Letture e capitoli scaricati restano."
end

--- Client HTTP condiviso con gli intervalli minimi dichiarati dalle fonti.
function Registry.http_client(opts)
    opts = opts or {}
    local min_interval = {}
    for _, def in ipairs(Registry.definitions()) do
        for _, host in ipairs(def.hosts) do
            min_interval[host] = def.min_interval
        end
    end
    opts.min_interval = min_interval
    if not opts.transport then
        opts.transport = require("tascabile/network/transport_koreader")
        -- on the device: names that resolve to the local network are refused too
        opts.resolve = opts.resolve or Http.system_resolve
    end
    return Http.new(opts)
end

--- Istanza di una fonte pronta all'uso (con il proprio client HTTP).
--- @param gateway client del Network Gateway (facoltativo): usato solo dalle fonti
-- che dichiarano `gateway_id`.
function Registry.instance(id, http, gateway)
    local def = Registry.definition(id)
    if not def then return nil end
    local source = def:new(http or Registry.http_client())
    if gateway and def.gateway_id then source.gateway = gateway end
    return source
end

return Registry
