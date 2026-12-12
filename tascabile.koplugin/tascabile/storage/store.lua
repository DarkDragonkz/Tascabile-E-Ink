--[[--
Documento persistente con versione dello schema, migrazioni, backup e
protezione dalla corruzione.

Ogni documento è un file Lua di soli dati (`return { … }`) scritto in modo
atomico. Prima della prima sovrascrittura della giornata si conserva una copia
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
        preserve_files = opts.preserve_files,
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

-- A damaged file set aside: `.corrupt`, or with the time when one is already there
-- (a second damage must not overwrite the first).
function Store:_set_aside()
    local target = self.path .. ".corrupt"
    if fs.exists(target) then
        target = target .. "-" .. os.date("%Y%m%d-%H%M%S", self.clock())
        local n = 1
        while fs.exists(target .. (n > 1 and ("-" .. n) or "")) do n = n + 1 end
        if n > 1 then target = target .. "-" .. n end
    end
    os.rename(self.path, target)
    return target
end

function Store:load()
    local Log = require("tascabile/util/log")
    local data, err = self:_read(self.path)
    self.load_state = nil
    if not data and err ~= "assente" then
        -- main file unreadable: keep it aside and fall back to the backup
        self.load_error = err
        local aside = not self.preserve_files and self:_set_aside() or nil
        data = self:_read(self.path .. ".bak")
        self.recovered = data ~= nil
        -- T-06: never silent; the recovered data are written back at the next save,
        -- otherwise the .bak stays the only copy and the notice comes back at every start
        if data and not self.preserve_files then self.dirty = true end
        self.load_state = data and "recovered" or "reset"
        Log.warn(data and "file illeggibile, ripreso dal backup:" or "file illeggibile e senza backup, ripartito vuoto:",
            self.path, tostring(err), aside and ("· conservato in " .. aside) or "")
    elseif not data then
        data = self:_read(self.path .. ".bak")
        self.recovered = data ~= nil
        if data then
            self.load_state = "recovered"
            if not self.preserve_files then self.dirty = true end
            Log.warn("file mancante, ripreso dal backup:", self.path)
        end
    end
    if not data then
        data = self.defaults()
        -- defaults may ask for migrations to run (by declaring _schema = 0)
        data._schema = data._schema or self.schema
        self.dirty = true
    end
    self.data = data
    self:_migrate()
    if self.read_only then
        self.load_state = "read_only"
        Log.warn("file di una versione più recente, in sola lettura:", self.path)
    end
    return self.data
end

--- Cosa è successo all'apertura: nil (tutto a posto o primo avvio), "recovered"
-- (ripreso dal backup), "reset" (illeggibile e senza backup), "read_only".
function Store:problem()
    return self.load_state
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

--- Restituisce true, [avviso sul backup] oppure nil, errore di salvataggio.
-- opts.dirs: vedi `fs.write_atomic` (Library:save rende durevoli le cartelle alla fine).
function Store:save(force, opts)
    if self.read_only then return nil, "file creato da una versione più recente di Tascabile" end
    if not self.dirty and not force and not self.backup_pending then return true end
    local dir = self.path:match("^(.*)/[^/]+$")
    if dir then
        local ok, err = fs.mkdirp(dir)
        if not ok then return nil, err end
    end
    -- one backup per day: cheap insurance without doubling every write
    local today = os.date("%Y%m%d", self.clock())
    local warning
    local backup_path = self.path .. ".bak"
    if fs.is_file(self.path) and (self.data._backup_day ~= today or not fs.is_file(backup_path)) then
        -- revisione della 0.34.0: the daily copy without fsync, it is only insurance
        local backed_up, err = fs.copy(self.path, backup_path, { sync = false })
        self.backup_pending = not backed_up
        if backed_up then
            self.data._backup_day = today
            self.dirty = true
        else
            warning = "Backup giornaliero non riuscito: " .. tostring(err)
        end
    end
    if self.dirty or force then
        -- Un errore del backup lascia riuscire il salvataggio principale. Un
        -- tentativo successivo può proteggere il file presente in quel momento.
        self.dirty = true
        -- T-09: a value that cannot be saved is an error to show, not an exception
        local encoded_ok, encoded = pcall(serialize.encode, self.data, false)
        if not encoded_ok then
            local err = "dati non salvabili: " .. tostring(encoded)
            require("tascabile/util/log").warn("salvataggio non riuscito:", self.path, err)
            return nil, err
        end
        local ok, err = fs.write_atomic(self.path, encoded, opts and opts.dirs and { dirs = opts.dirs })
        if not ok then
            require("tascabile/util/log").warn("salvataggio non riuscito:", self.path, tostring(err))
            return nil, err
        end
        self.dirty = false
    end
    return true, warning
end

--- Sostituisce i dati con quelli di un backup esportato (dopo verifica).
function Store:restore_from(src)
    if self.read_only then return nil, "file creato da una versione più recente di Tascabile" end
    local data, err = self:_read(src)
    if not data then return nil, err end
    if (tonumber(data._schema) or 0) > self.schema then
        return nil, "backup creato da una versione più recente di Tascabile"
    end
    -- keep the current state aside before replacing it
    if fs.is_file(self.path) then
        local ok, copy_err = fs.copy(self.path, self.path .. ".before-restore")
        if not ok then return nil, copy_err end
    end
    local candidate = setmetatable({ data = data, schema = self.schema, migrations = self.migrations }, Store)
    candidate:_migrate()
    data._backup_day = nil
    local encoded_ok, encoded = pcall(serialize.encode, data, false)
    if not encoded_ok then return nil, "dati non salvabili: " .. tostring(encoded) end
    local ok, save_err = fs.write_atomic(self.path, encoded)
    if not ok then return nil, save_err end
    self.data = data
    self.dirty = false
    self.backup_pending = false
    return true
end

return Store
