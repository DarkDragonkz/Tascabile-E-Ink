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
    source:pages(series_id, chapter_id, chapter) -> { url… } nell'ordine di lettura
                                                (chapter: il capitolo salvato, facoltativo)
    source:image_headers(image_url)           -> header per il download immagini

Facoltativo: `source:series_info(series_id)`, la scheda senza capitoli (una richiesta
piccola), usata dall'importazione da AniList per scartare i candidati con un altro id.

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
    -- pages of a source protected by Cloudflare go through the user's Network Gateway
    -- when it is configured (images too only with `gateway_images`: see download_image)
    if self.gateway and self.gateway_id then
        return self.gateway:get_text(self.gateway_id, target, opts, self.hosts)
    end
    return self.http:get_text(target, opts)
end

--- Le immagini di questa fonte passano dal Network Gateway? Decide il gateway
-- (`images` in /v1/status, ricordato); se non lo si sa, il valore della fonte
-- (`gateway_images`: BatCave sì, le altre no).
function Base:images_via_gateway()
    if not (self.gateway and self.gateway_id) then return false end
    local known = self.gateway.images_for and self.gateway:images_for(self.gateway_id)
    if known ~= nil then return known end
    return self.gateway_images == true
end

--- Rilegge dal gateway lo stato delle immagini se è vecchio (prima di un capitolo).
-- Restituisce lo stato nuovo di /v1/status, oppure nil (non serviva o non riuscito).
function Base:refresh_gateway_images(now)
    local gw = self.gateway
    if not (gw and self.gateway_id and gw.images_stale and gw:images_stale(now)) then return nil end
    return (gw:refresh_images(now))
end

--- Scarica un'immagine della fonte (pagina o copertina) nel file `path`.
-- opts: { max_bytes, headers, retries }. Restituisce il tipo oppure nil, errore.
-- Tramite il gateway: una sola richiesta, nessun nuovo tentativo.
function Base:download_image(target, path, opts)
    opts = opts or {}
    if self:images_via_gateway() then
        return self.gateway:image(self.gateway_id, target, path, { hosts = self.image_hosts, max_bytes = opts.max_bytes })
    end
    return self.http:download_image(target, path, {
        allowed_hosts = self.image_hosts,
        headers = opts.headers or self:image_headers(target),
        max_bytes = opts.max_bytes,
        retries = opts.retries,
    })
end

--- Avviso da mostrare sotto il nome della fonte, e se l'accesso è limitato.
function Base:notice_text()
    if self:images_via_gateway() then
        return "Pagine e immagini tramite il tuo Network Gateway.", false
    end
    if self.gateway and self.gateway_id then
        if self.gateway.images_for and self.gateway:images_for(self.gateway_id) == nil then
            -- not known yet: read from /v1/status before the first cover or chapter
            return "Pagine e immagini tramite il tuo Network Gateway, se lo permette.", false
        end
        return "Pagine tramite il tuo Network Gateway; immagini scaricate direttamente.", false
    end
    return self.notice, self.notice ~= nil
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
--- Id AniList della serie dal collegamento nella sua pagina (MangaWorld e WeebCentral
-- lo mettono tra i riferimenti): serve a riconoscere la stessa serie su fonti diverse.
function Base.anilist_id(page)
    local id = type(page) == "string" and page:match("anilist%.co/manga/(%d+)")
    return id and tonumber(id) or nil
end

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

--- Errore «la pagina della fonte è cambiata»: un elenco vuoto senza la struttura che la
-- fonte mostra sempre (contenitore dei risultati o messaggio «nessun risultato»). Così
-- un cambio del sito non diventa un falso «nessun risultato».
function Base:changed(what)
    return { kind = "parse", message = self.name .. ": " .. what .. " non riconosciuta. "
        .. "La pagina della fonte è cambiata: serve un aggiornamento di Tascabile." }
end

--- Risultato di un elenco: con zero voci e `structure_ok` falso, l'errore `parse`.
function Base:list_result(items, has_more, structure_ok, what)
    if #items == 0 and not structure_ok then return nil, self:changed(what or "pagina dell'elenco") end
    return { items = Base.unique(items), has_more = has_more }
end

return Base
