--[[--
Contratto comune degli adattatori delle fonti.

Ogni fonte è una tabella creata con `Base.extend{ … }` che dichiara:

    id, name, lang, kind ("manga" | "comic"), base_url, hosts (consentiti),
    image_hosts (consentiti per le immagini), reading_direction ("rtl" | "ltr"),
    chapter_order ("desc" se la fonte elenca dal più recente),
    min_interval (secondi tra due richieste HTML),
    listings = { { id = "latest", title = "…" }, … },
    filters  = definizione dei filtri supportati (vedi `filters()`),
    notice   = eventuale avviso mostrato nella UI (limitazioni note)

e implementa, restituendo dati o `nil, errore`:

    source:catalog(listing_id, page, filters) -> { items = {summary…}, has_more }
    source:search(query, page, filters)       -> { items = {summary…}, has_more }
    source:series(series_id)                  -> serie con metadati completi
    source:chapters(series_id)                -> capitoli normalizzati (crescenti)
    source:pages(series_id, chapter_id)       -> { url… } nell'ordine di lettura
    source:image_headers(image_url)           -> header per il download immagini

I parser sono funzioni pure `Source.parse_*` esposte per i test sulle fixture.
Nessun codice proveniente dai siti viene mai eseguito: si leggono solo HTML
e attributi.
]]

local model = require("tascabile/core/model")

local Base = {}
Base.__index = Base

function Base.extend(def)
    def.__index = def
    return setmetatable(def, Base)
end

--- Istanza della fonte collegata a un client HTTP.
function Base:new(http)
    return setmetatable({ http = http }, self)
end

function Base:allowed_hosts()
    return self.hosts
end

--- Scarica una pagina HTML della fonte.
function Base:fetch(target, opts)
    opts = opts or {}
    opts.allowed_hosts = opts.allowed_hosts or self.hosts
    opts.headers = opts.headers or {}
    opts.headers["Accept-Language"] = opts.headers["Accept-Language"]
        or (self.lang == "it" and "it-IT,it;q=0.9,en;q=0.6" or "en-US,en;q=0.9")
    opts.headers.Referer = opts.headers.Referer or (self.base_url .. "/")
    return self.http:get_text(target, opts)
end

function Base:image_headers()
    return { Referer = self.base_url .. "/" }
end

function Base:summary(t)
    t.source = self.id
    t.kind = t.kind or self.kind
    t.lang = t.lang or self.lang
    return model.summary(t)
end

--- Rimuove i risultati duplicati (stessa chiave) mantenendo il primo.
function Base.unique(items)
    local seen, out = {}, {}
    for _, item in ipairs(items) do
        if not seen[item.key] then
            seen[item.key] = true
            out[#out + 1] = item
        end
    end
    return out
end

function Base:not_supported(what)
    return nil, { kind = "unsupported", message = self.name .. " non supporta " .. what .. "." }
end

return Base
