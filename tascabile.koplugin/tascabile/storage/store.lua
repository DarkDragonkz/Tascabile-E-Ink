--[[--
Documento persistente con versione dello schema, migrazioni, backup e
protezione dalla corruzione.

Ogni documento è un file Lua di soli dati (`return { … }`) scritto in modo
atomico. Prima di ogni sovrascrittura della giornata si conserva una copia
`.bak`; se il file principale risulta illeggibile si ripristina il backup e
il file danneggiato viene rinominato `.corrupt` per l'analisi.

Le scritture sono esplicite (`save`): i moduli chiamano `mark_dirty` e la UI
salva nei momenti giusti (chiusura di una schermata, fine lettura), per non
consumare la memoria flash con scritture continue.
]]

local fs = require("tascabile/util/fs")
local serialize = require("tascabile/util/serialize")

local Store = {}
Store.__index = Store

--- @param opts table { path, schema (numero), migrations = { [n] = function(data) }, defaults = function() }
function Store.open(opts)
    local self = setmetatable({
        path = opts.path,
        schema = opts.schema or 1,
        migrations = opts.migrations or {},
        defaults = opts.defaults or function() return {} end,
        dirty = false,
        clock = opts.clock or os.time,
        recovered = false,
        load_error = nil,
    }, Store)
    self:load()
    return self
end

function Store:_read(path)
    if not fs.is_file(path) then return nil, "assente" end
    local text, err = fs.read(path)
    if not text then return nil, err end
    local data, derr = serialize.decode(text)
    if type(data) ~= "table" then return nil, derr or "contenuto non valido" end
    return data
end

function Store:load()
    local data, err = self:_read(self.path)
    if not data and err ~= "assente" then
        -- main file unreadable: keep it aside and fall back to the backup
        self.load_error = err
        os.rename(self.path, self.path .. ".corrupt")
        data = self:_read(self.path .. ".bak")
        self.recovered = data ~= nil
    elseif not data then
        data = self:_read(self.path .. ".bak")
        self.recovered = data ~= nil
    end
    if not data then
        data = self.defaults()
        -- defaults may ask for migrations to run (by declaring _schema = 0)
        data._schema = data._schema or self.schema
        self.dirty = true
    end
    self.data = data
    self:_migrate()
    return self.data
end

function Store:_migrate()
    local version = tonumber(self.data._schema) or 0
    if version > self.schema then
        -- written by a newer Tascabile: never downgrade silently
        self.read_only = true
        return
    end
    while version < self.schema do
        local step = self.migrations[version + 1]
        if step then step(self.data) end
        version = version + 1
        self.data._schema = version
        self.dirty = true
    end
end

function Store:mark_dirty()
    self.dirty = true
end

--- Salva se ci sono modifiche (o sempre con `force`).
function Store:save(force)
    if self.read_only then return nil, "file creato da una versione più recente di Tascabile" end
    if not self.dirty and not force then return true end
    local dir = self.path:match("^(.*)/[^/]+$")
    if dir then fs.mkdirp(dir) end
    local text = serialize.encode(self.data, false)
    -- one backup per day: cheap insurance without doubling every write
    local today = os.date("%Y%m%d", self.clock())
    if fs.is_file(self.path) and self.data._backup_day ~= today then
        fs.copy(self.path, self.path .. ".bak")
        self.data._backup_day = today
        text = serialize.encode(self.data, false)
    end
    local ok, err = fs.write_atomic(self.path, text)
    if ok then self.dirty = false end
    return ok, err
end

--- Esporta una copia leggibile (Lua indentato) in `dest`.
function Store:export_to(dest)
    return fs.write_atomic(dest, serialize.encode(self.data, true))
end

--- Sostituisce i dati con quelli di un backup esportato (dopo verifica).
function Store:restore_from(src)
    local data, err = self:_read(src)
    if not data then return nil, err end
    if (tonumber(data._schema) or 0) > self.schema then
        return nil, "backup creato da una versione più recente di Tascabile"
    end
    -- keep the current state aside before replacing it
    if fs.is_file(self.path) then fs.copy(self.path, self.path .. ".before-restore") end
    self.data = data
    self:_migrate()
    self.dirty = true
    return self:save(true)
end

return Store
