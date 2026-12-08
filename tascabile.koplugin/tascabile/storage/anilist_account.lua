--[[--
Account AniList: token e utente, in un file a parte (`anilist.lua` nella cartella
dei dati di Tascabile), fuori dalla libreria e quindi fuori da backup ed
esportazioni. Il token non va mai nei log, nei messaggi o in altri file.

Importazione da `anilist.txt` (stessa cartella, preparato sul PC come
`gateway.txt`): il file si legge, si elimina e poi si salva il token. Formati:
- il solo token su una riga;
- righe `token=…` (e facoltativa `client_id=…`, per l'accesso con il codice QR).
]]

local fs = require("tascabile/util/fs")
local serialize = require("tascabile/util/serialize")
local text = require("tascabile/util/text")

local Account = {}
Account.__index = Account

function Account.open(dir)
    local self = setmetatable({ path = dir .. "/anilist.lua", data = {} }, Account)
    local body = fs.read(self.path)
    if body then
        local data = serialize.decode(body)
        if type(data) == "table" then self.data = data end
    end
    return self
end

function Account:_write()
    local ok, encoded = pcall(serialize.encode, self.data, true)
    if not ok then return nil, encoded end
    return fs.write_atomic(self.path, encoded)
end

--- Token salvato (stringa) oppure nil. Solo per creare il client AniList.
function Account:token()
    local t = self.data.token
    return type(t) == "string" and t ~= "" and t or nil
end

function Account:logged_in()
    return self:token() ~= nil and not self.data.expired
end

--- Utente AniList: { id, name } oppure nil se non ancora letto.
function Account:user()
    if not tonumber(self.data.user_id) then return nil end
    return { id = tonumber(self.data.user_id), name = self.data.user_name }
end

function Account:client_id()
    return tonumber(self.data.client_id)
end

function Account:set_token(token, user, now)
    self.data.token = token
    self.data.expired = nil
    self.data.saved_at = now or os.time()
    self.data.user_id = user and user.id or nil
    self.data.user_name = user and user.name or nil
    return self:_write()
end

function Account:set_user(user)
    self.data.user_id = user and user.id or nil
    self.data.user_name = user and user.name or nil
    return self:_write()
end

function Account:set_client_id(id)
    self.data.client_id = tonumber(id)
    return self:_write()
end

--- AniList ha rifiutato il token (scaduto o revocato): resta salvato finché non se
-- ne imposta un altro, ma non si usa più.
function Account:mark_expired()
    self.data.expired = true
    return self:_write()
end

--- Esce dall'account: il token si cancella dal file.
function Account:clear()
    local client = self.data.client_id
    self.data = { client_id = client }
    return self:_write()
end

--- Contenuto di anilist.txt: token ed eventuale client_id.
function Account.parse_file(body)
    local token, client_id
    for line in (body or ""):gmatch("[^\r\n]+") do
        line = text.trim(line)
        local k, v = line:match("^([%w_]+)%s*[=:]%s*(.+)$")
        k = k and k:lower()
        if k == "token" or k == "access_token" then
            token = text.trim(v)
        elseif k == "client_id" or k == "client" then
            client_id = tonumber(text.trim(v))
        elseif line ~= "" and not line:match("^#") and not token then
            token = line
        end
    end
    -- copied from the PIN page or the address bar: «…#access_token=XYZ&token_type=…»
    if token and token:find("access_token=", 1, true) then
        token = token:match("access_token=([^&%s]+)") or token
    end
    return token, client_id
end

--- Importa anilist.txt se c'è: legge, elimina, poi salva. Restituisce un messaggio
-- per l'utente (mai con il token) oppure nil se il file non c'era.
-- Names accepted for the file: Windows hides the extension, so "anilist.txt" typed in
-- Explorer often becomes "anilist.txt.txt".
Account.FILE_NAMES = { "anilist.txt", "anilist.txt.txt", "AniList.txt", "Anilist.txt", "ANILIST.TXT", "anilist" }

function Account:import_file(dir, valid_token)
    local path
    for _, name in ipairs(Account.FILE_NAMES) do
        if fs.exists(dir .. "/" .. name) then path = dir .. "/" .. name break end
    end
    if not path then return nil end
    local body = fs.read(path)
    os.remove(path)
    if fs.exists(path) then
        return "Impossibile eliminare anilist.txt: contiene il token in chiaro. Eliminalo dal PC; non è stato importato."
    end
    if not body then return "Impossibile leggere anilist.txt. Il file è stato eliminato." end
    local token, client_id = Account.parse_file(body)
    if client_id then self.data.client_id = client_id end
    if not token or not valid_token(token) then
        if client_id then self:_write() end
        return client_id and "anilist.txt: id del client AniList salvato; nessun token valido (il file è stato eliminato)."
            or "anilist.txt non conteneva un token AniList valido: non è stato importato ed è stato eliminato."
    end
    local ok, err = self:set_token(token, nil)
    if not ok then return "AniList: token non salvato (" .. tostring(err) .. "). Il file è stato eliminato." end
    return "Account AniList importato da anilist.txt (il file è stato eliminato)."
end

return Account
