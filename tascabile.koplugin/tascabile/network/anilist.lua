--[[--
Client AniList (API GraphQL v2, https://graphql.anilist.co).

- Il token (OAuth2, valido un anno, nessun refresh) sta in una closure, mai in un
  campo: le tabelle possono finire serializzate o nei log. Non compare in URL né
  nei messaggi d'errore.
- Le funzioni fanno solo rete e restituiscono dati semplici: si usano dentro i
  lavori di network/async.lua (sottoprocesso), le modifiche alla libreria le fa
  chi riceve il risultato.
- AniList limita le richieste (circa 90 al minuto; 429 con «Retry-After»): Tascabile
  ne fa poche (una lettura all'apertura, due a fine capitolo).
]]

local json = require("tascabile/util/json")

local AniList = {}
AniList.__index = AniList

AniList.ENDPOINT = "https://graphql.anilist.co"
AniList.HOST = "graphql.anilist.co"
AniList.AUTHORIZE = "https://anilist.co/api/v2/oauth/authorize"
AniList.PIN_REDIRECT = "https://anilist.co/api/v2/oauth/pin"

--- Stati di AniList ↔ stati della Libreria.
AniList.TO_LOCAL = {
    CURRENT = "reading", REPEATING = "reading", PLANNING = "plan",
    PAUSED = "paused", COMPLETED = "completed", DROPPED = "dropped",
}
AniList.FROM_LOCAL = {
    reading = "CURRENT", plan = "PLANNING", paused = "PAUSED", completed = "COMPLETED", dropped = "DROPPED",
}
AniList.LABELS = {
    CURRENT = "In lettura", REPEATING = "In rilettura", PLANNING = "Da leggere",
    PAUSED = "In pausa", COMPLETED = "Completato", DROPPED = "Abbandonato",
}
--- «Indietro» per gli stati: da leggere < in lettura (anche in pausa, abbandonato,
-- in rilettura) < completato. Scendere chiede conferma; il resto passa da solo.
AniList.RANK = { PLANNING = 0, CURRENT = 1, REPEATING = 1, PAUSED = 1, DROPPED = 1, COMPLETED = 2 }

function AniList.rank(status)
    if status == nil then return -1 end
    return AniList.RANK[status] or 1
end

--- Token plausibile: un JWT (tre parti base64url separate da punti), senza spazi.
function AniList.valid_token(token)
    return type(token) == "string" and #token >= 40 and #token <= 4096
        and token:match("^[%w%-_]+%.[%w%-_]+%.[%w%-_]+$") ~= nil
end

function AniList.new(opts)
    local token = opts.token
    local self = setmetatable({ http = opts.http }, AniList)
    self.auth = function() return token and ("Bearer " .. token) or nil end
    self.has_token = function() return token ~= nil end
    return self
end

local function api_error(kind, message, extra)
    local err = { kind = kind, message = message }
    for k, v in pairs(extra or {}) do err[k] = v end
    return err
end

AniList.MESSAGES = {
    unauthorized = "AniList non accetta più l'accesso (token scaduto o revocato): accedi di nuovo.",
    rate_limited = "AniList chiede di rallentare: riprovo più tardi.",
    invalid = "Risposta non valida da AniList.",
}

--- Una richiesta GraphQL. Restituisce `data` oppure nil, errore.
function AniList:query(query, variables)
    local headers = { ["Content-Type"] = "application/json", ["Accept"] = "application/json" }
    local auth = self.auth()
    if auth then headers["Authorization"] = auth end
    -- no "variables" without variables: an empty table would be encoded as []
    local body = json.encode({ query = query, variables = variables })
    local resp, err = self.http:request(AniList.ENDPOINT, {
        method = "POST", headers = headers, body = body, allowed_hosts = { AniList.HOST },
        retries = 1, accept_status = { [400] = true, [401] = true, [403] = true, [404] = true },
    })
    if not resp then
        -- the request error describes the address, never the headers (no token)
        if type(err) == "table" and err.kind == "rate_limited" then
            return nil, api_error("rate_limited", AniList.MESSAGES.rate_limited)
        end
        return nil, err
    end
    if resp.status == 401 or resp.status == 403 then
        return nil, api_error("unauthorized", AniList.MESSAGES.unauthorized, { status = resp.status })
    end
    local data = json.decode(resp.body or "")
    if type(data) ~= "table" then return nil, api_error("invalid", AniList.MESSAGES.invalid) end
    if type(data.errors) == "table" and data.errors[1] then
        local first = data.errors[1]
        local status = tonumber(first.status) or resp.status
        if status == 404 then return nil, api_error("not_found", "Non trovato su AniList.", { status = 404 }) end
        if status == 401 or status == 403 then
            return nil, api_error("unauthorized", AniList.MESSAGES.unauthorized, { status = status })
        end
        return nil, api_error("api", "AniList: " .. tostring(first.message or "errore"), { status = status })
    end
    if type(data.data) ~= "table" then return nil, api_error("invalid", AniList.MESSAGES.invalid) end
    return data.data
end

local MEDIA_FIELDS = [[id format status chapters countryOfOrigin startDate { year }
    title { romaji english native userPreferred } synonyms coverImage { medium }]]

--- Riduce un Media di AniList ai campi usati da Tascabile.
function AniList.media(m)
    if type(m) ~= "table" or not tonumber(m.id) then return nil end
    local title = type(m.title) == "table" and m.title or {}
    local titles = {}
    for _, t in ipairs({ title.userPreferred, title.romaji, title.english, title.native }) do
        if type(t) == "string" and t ~= "" then titles[#titles + 1] = t end
    end
    for _, t in ipairs(type(m.synonyms) == "table" and m.synonyms or {}) do
        if type(t) == "string" and t ~= "" then titles[#titles + 1] = t end
    end
    return {
        id = tonumber(m.id),
        title = titles[1] or ("AniList " .. m.id),
        titles = titles,
        romaji = type(title.romaji) == "string" and title.romaji or nil,
        english = type(title.english) == "string" and title.english or nil,
        format = type(m.format) == "string" and m.format or nil,
        status = type(m.status) == "string" and m.status or nil,
        chapters = tonumber(m.chapters),
        year = type(m.startDate) == "table" and tonumber(m.startDate.year) or nil,
        country = type(m.countryOfOrigin) == "string" and m.countryOfOrigin or nil,
        cover_url = type(m.coverImage) == "table" and m.coverImage.medium or nil,
    }
end

local function entry_of(e)
    if type(e) ~= "table" then return nil end
    return {
        id = tonumber(e.id),
        media = tonumber(e.mediaId) or (type(e.media) == "table" and tonumber(e.media.id)) or nil,
        status = type(e.status) == "string" and e.status or nil,
        progress = tonumber(e.progress) or 0,
        updated_at = tonumber(e.updatedAt),
        info = AniList.media(e.media),
    }
end

--- Utente del token: { id, name }.
function AniList:viewer()
    local data, err = self:query("query { Viewer { id name } }")
    if not data then return nil, err end
    local v = data.Viewer
    if type(v) ~= "table" or not tonumber(v.id) then return nil, api_error("invalid", AniList.MESSAGES.invalid) end
    return { id = tonumber(v.id), name = type(v.name) == "string" and v.name or nil }
end

--- Voce della lista dell'utente per un manga, oppure false se non è nella lista.
function AniList:list_entry(user_id, media_id)
    local data, err = self:query([[query ($userId: Int, $mediaId: Int) {
        MediaList(userId: $userId, mediaId: $mediaId, type: MANGA) { id mediaId status progress updatedAt }
    }]], { userId = user_id, mediaId = media_id })
    if not data then
        if type(err) == "table" and err.kind == "not_found" then return false end
        return nil, err
    end
    if data.MediaList == nil or data.MediaList == json.null then return false end
    return entry_of(data.MediaList)
end

--- Tutta la lista manga dell'utente: { [media] = voce }.
function AniList:collection(user_id)
    local data, err = self:query([[query ($userId: Int) {
        MediaListCollection(userId: $userId, type: MANGA) {
            lists { entries { id mediaId status progress updatedAt media { ]] .. MEDIA_FIELDS .. [[ } } }
        }
    }]], { userId = user_id })
    if not data then return nil, err end
    local coll = data.MediaListCollection
    if type(coll) ~= "table" then return nil, api_error("invalid", AniList.MESSAGES.invalid) end
    local out = {}
    for _, list in ipairs(type(coll.lists) == "table" and coll.lists or {}) do
        for _, e in ipairs(type(list.entries) == "table" and list.entries or {}) do
            local item = entry_of(e)
            if item and item.media then out[item.media] = item end
        end
    end
    return out
end

--- Salva avanzamento e/o stato. `fields` = { progress, status }.
function AniList:save(media_id, fields)
    local vars = { mediaId = media_id }
    local args, decl = { "mediaId: $mediaId" }, { "$mediaId: Int" }
    if fields.progress ~= nil then
        vars.progress = math.max(0, math.floor(fields.progress))
        args[#args + 1] = "progress: $progress"
        decl[#decl + 1] = "$progress: Int"
    end
    if fields.status ~= nil then
        vars.status = fields.status
        args[#args + 1] = "status: $status"
        decl[#decl + 1] = "$status: MediaListStatus"
    end
    local q = "mutation (" .. table.concat(decl, ", ") .. ") { SaveMediaListEntry(" .. table.concat(args, ", ")
        .. ") { id mediaId status progress updatedAt } }"
    local data, err = self:query(q, vars)
    if not data then return nil, err end
    local saved = entry_of(data.SaveMediaListEntry)
    if not saved then return nil, api_error("invalid", AniList.MESSAGES.invalid) end
    return saved
end

--- Cerca manga per titolo (per scegliere la voce giusta).
function AniList:search(title, per_page)
    local data, err = self:query([[query ($search: String, $perPage: Int) {
        Page(perPage: $perPage) { media(search: $search, type: MANGA) { ]] .. MEDIA_FIELDS .. [[ } }
    }]], { search = title, perPage = per_page or 8 })
    if not data then return nil, err end
    local out = {}
    local page = type(data.Page) == "table" and data.Page or {}
    for _, m in ipairs(type(page.media) == "table" and page.media or {}) do
        local item = AniList.media(m)
        if item then out[#out + 1] = item end
    end
    return out
end

--- Un manga per id.
function AniList:media_by_id(id)
    local data, err = self:query("query ($id: Int) { Media(id: $id, type: MANGA) { " .. MEDIA_FIELDS .. " } }", { id = id })
    if not data then return nil, err end
    local item = AniList.media(data.Media)
    if not item then return nil, api_error("not_found", "Non trovato su AniList.") end
    return item
end

--- Indirizzo di autorizzazione (flusso «implicit»: il token torna nella pagina PIN
-- di AniList). Serve l'id di un client API registrato su AniList.
function AniList.authorize_url(client_id)
    return AniList.AUTHORIZE .. "?client_id=" .. tostring(client_id) .. "&response_type=token"
end

return AniList
