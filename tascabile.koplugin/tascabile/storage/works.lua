--[[--
Opere: la stessa serie letta su più fonti, come le «fonti» di Paperback.

Un'opera raggruppa le voci della libreria di una serie su fonti diverse (MangaWorld
in italiano, WeebCentral in inglese…). Nell'indice:
- `data.works[id] = { primary = <chiave>, members = { <chiave>, … } }`;
- `entry.work = id` in ogni voce collegata.

Regole:
- la Libreria mostra solo la fonte principale; stato, preferito, raccolte e presenza
  in Libreria sono dell'opera (copiati in ogni fonte collegata);
- i capitoli letti valgono per numero su tutte le fonti: letto il 150 su MangaWorld,
  è letto anche il 150 su WeebCentral (anche quando WeebCentral elenca i capitoli
  più tardi);
- due voci in Libreria con lo stesso id AniList si uniscono da sole;
- collegare e scollegare non cancella nulla: ogni fonte tiene capitoli, progressi e
  download. Una fonte scollegata esce dalla Libreria come «Rimuovi», con i dati salvati,
  e non si riunisce più da sola;
- solo manga online: i comics e le cartelle importate restano a fonte singola.

Si aggiunge a Library (storage/library.lua) con `install`.
]]

local M = {}

--- Campi della Libreria che appartengono all'opera, non alla singola fonte.
M.LIBRARY_FIELDS = { "in_library", "reading_status", "favorite", "added_at" }

local function contains(list, value)
    for _, v in ipairs(list) do if v == value then return true end end
    return false
end

local function copy_set(set)
    local out = {}
    for k, v in pairs(set or {}) do out[k] = v end
    return out
end

--- Si può collegare? Manga di una fonte online.
function M.linkable(entry)
    return entry ~= nil and entry.kind ~= "comic" and entry.source ~= nil and entry.source ~= "local"
end

local Methods = {}

function Methods:_works()
    local works = self.data.works
    if type(works) ~= "table" then
        works = {}
        self.data.works = works
    end
    return works
end

--- Opera della serie (tabella e id), oppure nil se la serie è a fonte singola.
function Methods:work(key)
    local entry = self.data.series[key]
    local id = entry and entry.work
    local work = id and self:_works()[id]
    if work and type(work.members) == "table" and contains(work.members, key)
        and self.data.series[work.primary] then return work, id end
    return nil
end

--- Fonti dell'opera, la principale per prima (una sola se la serie non è collegata).
function Methods:members(key)
    local work = self:work(key)
    if not work then return { key } end
    local out = { work.primary }
    for _, k in ipairs(work.members) do
        if k ~= work.primary and self.data.series[k] then out[#out + 1] = k end
    end
    return out
end

function Methods:primary_key(key)
    local work = self:work(key)
    return work and work.primary or key
end

--- Voce secondaria di un'opera: la Libreria non la mostra (c'è la principale).
function Methods:is_secondary(key)
    local work = self:work(key)
    return work ~= nil and work.primary ~= key
end

--- Copia i campi della Libreria dalla principale alle altre fonti.
function Methods:_mirror(key)
    local work = self:work(key)
    if not work then return end
    local primary = self.data.series[work.primary]
    if not primary then return end
    for _, k in ipairs(work.members) do
        local entry = self.data.series[k]
        if entry and k ~= work.primary then
            for _, f in ipairs(M.LIBRARY_FIELDS) do entry[f] = primary[f] end
            entry.collections = copy_set(primary.collections)
        end
    end
    self.store:mark_dirty()
end

--- Nella principale: presenza in Libreria, stato, preferito e raccolte delle fonti
-- che entrano nell'opera (lo stato della principale vince, se c'è).
function Methods:_merge_library(work, keys)
    local primary = self.data.series[work.primary]
    for _, k in ipairs(keys) do
        local entry = self.data.series[k]
        if entry and k ~= work.primary then
            if entry.in_library then
                if not primary.in_library then
                    primary.in_library = true
                    primary.added_at = entry.added_at or primary.added_at
                end
                if not primary.reading_status then primary.reading_status = entry.reading_status end
            end
            if entry.favorite then primary.favorite = true end
            primary.collections = primary.collections or {}
            for name, v in pairs(entry.collections or {}) do
                if v then primary.collections[name] = true end
            end
            if not primary.anilist_id then primary.anilist_id = entry.anilist_id end
            if not primary.tracking and entry.tracking then
                primary.tracking, entry.tracking = entry.tracking, nil
            end
            if (entry.last_read_at or 0) > (primary.last_read_at or 0) then primary.last_read_at = entry.last_read_at end
        end
    end
end

local function is_gone(entry)
    return entry ~= nil and require("tascabile/sources/registry").gone(entry.source) ~= nil
end

--- Capitolo in corso di `old_key` → lo stesso numero in `new_key` (pagina e percentuale),
-- se la nuova voce non ha una lettura più recente. Era dello spostamento da MangaDot
-- (0.31–0.38); dalla 0.39.2 lo usa il collegamento a una serie di una fonte tolta.
function Methods:carry_progress(old_key, new_key)
    local old, new = self.data.series[old_key], self.data.series[new_key]
    local last = old and old.last_chapter
    if not (new and last and tonumber(last.number)) then return false end
    if new.last_chapter and (new.last_read_at or 0) > (old.last_read_at or 0) then return false end
    local data, store = self:chapter_data(new_key)
    for _, ch in ipairs(data.chapters) do
        if tonumber(ch.number) == tonumber(last.number) then
            local p = self:progress(old_key, last.id)
            if p and not data.read[ch.id] then
                data.progress[ch.id] = { page = p.page, pages = p.pages, percent = p.percent, at = p.at }
                store:mark_dirty()
            end
            new.last_chapter = { id = ch.id, label = ch.label, order = ch.order, number = ch.number,
                page = last.page, pages = last.pages, percent = last.percent }
            new.last_read_at = math.max(new.last_read_at or 0, old.last_read_at or 0)
            self.store:mark_dirty()
            return true
        end
    end
    return false
end

--- Una principale di una fonte tolta (MangaDot) lascia il posto a una fonte che c'è:
-- `prefer` se è attiva, altrimenti la migliore delle altre. Stato, Libreria e tracciamento
-- passano con `make_primary`, il capitolo in corso per numero.
function Methods:_replace_gone_primary(work, prefer)
    local old_key = work.primary
    if not is_gone(self.data.series[old_key]) then return end
    local best
    if prefer and prefer ~= old_key and self.data.series[prefer] and not is_gone(self.data.series[prefer]) then
        best = prefer
    else
        for _, k in ipairs(work.members) do
            local e = self.data.series[k]
            if e and k ~= old_key and not is_gone(e) and (not best or M.better_primary(e, self.data.series[best])) then
                best = k
            end
        end
    end
    if not best then return end
    self:make_primary(best)
    self:carry_progress(old_key, best)
end

--- Collega `other` all'opera di `key` (la crea se serve). Le opere di entrambi si
-- uniscono. `opts.primary`: la fonte principale (altrimenti resta quella di `key`).
-- Una principale di una fonte tolta passa comunque a una fonte che c'è (0.39.2).
function Methods:link(key, other, opts)
    opts = opts or {}
    if key == other then return nil, "è la stessa serie" end
    local a, b = self.data.series[key], self.data.series[other]
    if not a or not b then return nil, "serie sconosciuta" end
    if not M.linkable(a) or not M.linkable(b) then return nil, "si collegano solo manga di fonti online" end
    local works = self:_works()
    local wa, ida = self:work(key)
    local wb, idb = self:work(other)
    if wa and wa == wb then
        if opts.primary then self:make_primary(opts.primary) end
        self:_replace_gone_primary(wa, other)
        return wa
    end
    local work, id = wa, ida
    if not work then
        id = wb and idb or nil
        work = wb
    end
    if not work then
        self.data.work_seq = (tonumber(self.data.work_seq) or 0) + 1
        id = "w" .. self.data.work_seq
        while works[id] do
            self.data.work_seq = self.data.work_seq + 1
            id = "w" .. self.data.work_seq
        end
        work = { primary = key, members = { key } }
        works[id] = work
        a.work = id
    end
    -- everything not yet in the chosen work comes in (both sides, with their works)
    local incoming = {}
    for _, k in ipairs(self:members(key)) do incoming[#incoming + 1] = k end
    for _, k in ipairs(self:members(other)) do incoming[#incoming + 1] = k end
    local dropped = {}
    for _, k in ipairs(incoming) do
        local entry = self.data.series[k]
        if entry.work and entry.work ~= id then dropped[entry.work] = true end
        if not contains(work.members, k) then work.members[#work.members + 1] = k end
        entry.work = id
        entry.unlinked = nil
    end
    for wid in pairs(dropped) do works[wid] = nil end
    if opts.primary and contains(work.members, opts.primary) and opts.primary ~= work.primary then
        work.primary = opts.primary
    end
    self:_merge_library(work, work.members)
    self:_mirror(work.primary)
    self:_sync_reads(work)
    self:_replace_gone_primary(work, other)
    self.store:mark_dirty()
    self:_emit("linked", work.primary)
    return work
end

--- La fonte diventa la principale: la Libreria mostra lei, e il tracciamento passa a lei.
function Methods:make_primary(key)
    local work = self:work(key)
    if not work then return nil, "la serie non ha altre fonti" end
    if work.primary == key then return work end
    local old, new = self.data.series[work.primary], self.data.series[key]
    for _, f in ipairs(M.LIBRARY_FIELDS) do new[f] = old[f] end
    new.collections = copy_set(old.collections)
    if old.tracking then new.tracking, old.tracking = old.tracking, nil end
    new.anilist_id = new.anilist_id or old.anilist_id
    if (old.last_read_at or 0) > (new.last_read_at or 0) then new.last_read_at = old.last_read_at end
    work.primary = key
    self:_mirror(key)
    self.store:mark_dirty()
    return work
end

--- Toglie la fonte dall'opera. Capitoli, progressi e download restano; la fonte
-- esce dalla Libreria (come «Rimuovi») e non si riunisce più da sola.
function Methods:unlink(key)
    local work, id = self:work(key)
    if not work then return nil, "la serie non ha altre fonti" end
    if work.primary == key then
        local next_key
        for _, k in ipairs(work.members) do
            if k ~= key and self.data.series[k] then next_key = k break end
        end
        if next_key then self:make_primary(next_key) end
    end
    for i, k in ipairs(work.members) do
        if k == key then table.remove(work.members, i) break end
    end
    local entry = self.data.series[key]
    entry.work = nil
    entry.unlinked = true
    entry.in_library = false
    entry.favorite = false
    if #work.members <= 1 then
        for _, k in ipairs(work.members) do
            if self.data.series[k] then self.data.series[k].work = nil end
        end
        self:_works()[id] = nil
    end
    self.store:mark_dirty()
    return true
end

--- Numeri dei capitoli letti di una fonte (solo i capitoli numerati).
function Methods:_read_numbers(key, into)
    -- only reads: a series not opened yet is not kept in memory (T-19, pull)
    local data = self:peek_chapter_data(key)
    into = into or {}
    for _, ch in ipairs(data.chapters) do
        if ch.number and data.read[ch.id] then into[ch.number] = true end
    end
    return into
end

--- Segna letti, in `key`, i capitoli con i numeri indicati (`numbers`: insieme).
-- `value = false` li segna non letti. Restituisce true se è cambiato qualcosa.
function Methods:_apply_numbers(key, numbers, value)
    local data, store = self:chapter_data(key)
    local changed, unread = {}, {}
    for _, ch in ipairs(data.chapters) do
        if ch.number and numbers[ch.number] and (data.read[ch.id] == true) ~= (value and true or false) then
            data.read[ch.id] = value and true or nil
            if value then
                changed[#changed + 1] = ch.id
            else
                data.progress[ch.id] = nil
                unread[ch.id] = true
                changed[#changed + 1] = ch.id
            end
        end
    end
    if #changed == 0 then return false end
    if value then self:_clear_new(key, data, changed) else self:_unread_last(key, data, unread, true) end
    store:mark_dirty()
    self:_refresh_counts(key)
    return true
end

--- Le letture di tutte le fonti diventano di tutte (per numero).
function Methods:_sync_reads(work)
    local numbers = {}
    for _, k in ipairs(work.members) do self:_read_numbers(k, numbers) end
    if next(numbers) == nil then return end
    for _, k in ipairs(work.members) do self:_apply_numbers(k, numbers, true) end
end

--- Dopo un cambio di letture in `key` (capitoli `ids`): stesso numero, stesso stato
-- nelle altre fonti dell'opera.
function Methods:_propagate(key, ids, value)
    local work = self:work(key)
    if not work or #ids == 0 then return end
    local data = self:chapter_data(key)
    local by_id = {}
    for _, ch in ipairs(data.chapters) do by_id[ch.id] = ch end
    local numbers = {}
    for _, id in ipairs(ids) do
        local ch = by_id[id]
        if ch and ch.number then numbers[ch.number] = true end
    end
    if next(numbers) == nil then return end
    for _, k in ipairs(work.members) do
        if k ~= key and self.data.series[k] then self:_apply_numbers(k, numbers, value) end
    end
end

--- Capitoli appena elencati in `key`: prendono le letture delle altre fonti.
function Methods:_absorb_reads(key)
    local work = self:work(key)
    if not work then return end
    local numbers = {}
    for _, k in ipairs(work.members) do
        if k ~= key and self.data.series[k] then self:_read_numbers(k, numbers) end
    end
    if next(numbers) ~= nil then self:_apply_numbers(key, numbers, true) end
end

--- Capitolo più avanti letto su tutte le fonti dell'opera (numero intero, 0 se
-- nessuno): è il «capitolo» di AniList. Rileggere un capitolo vecchio non lo cambia.
function Methods:work_progress(key)
    local best = 0
    for _, k in ipairs(self:members(key)) do
        for n in pairs(self:_read_numbers(k)) do
            if n > best then best = n end
        end
    end
    return math.floor(best)
end

--- Segna letti tutti i capitoli fino al numero `n` incluso, su tutte le fonti
-- (un avanzamento arrivato da AniList). Mai non letti: solo in avanti.
function Methods:mark_read_upto_number(key, n)
    n = tonumber(n)
    if not n or n <= 0 then return false end
    local any = false
    for _, k in ipairs(self:members(key)) do
        local data = self:chapter_data(k)
        local numbers = {}
        for _, ch in ipairs(data.chapters) do
            if ch.number and ch.number <= n then numbers[ch.number] = true end
        end
        if self:_apply_numbers(k, numbers, true) then any = true end
    end
    return any
end

--- Segna non letti i capitoli oltre il numero `n`, su tutte le fonti: solo dopo una
-- conferma esplicita («Ricomincia da N» quando AniList è tornato indietro).
function Methods:mark_unread_above_number(key, n)
    n = tonumber(n) or 0
    local any = false
    for _, k in ipairs(self:members(key)) do
        local data = self:chapter_data(k)
        local numbers = {}
        for _, ch in ipairs(data.chapters) do
            if ch.number and ch.number > n then numbers[ch.number] = true end
        end
        if self:_apply_numbers(k, numbers, false) then any = true end
    end
    return any
end

--- Fonte principale scelta per l'unione automatica: quella dell'opera già esistente,
-- poi una fonte che Tascabile ha ancora (MangaDot, tolta, non torna principale), poi
-- la più letta di recente, poi quella in Libreria, poi quella in italiano.
function M.better_primary(a, b)
    local Registry = require("tascabile/sources/registry")
    local gone_a, gone_b = Registry.gone(a.source) ~= nil, Registry.gone(b.source) ~= nil
    if gone_a ~= gone_b then return gone_b end
    if (a.last_read_at or 0) ~= (b.last_read_at or 0) then return (a.last_read_at or 0) > (b.last_read_at or 0) end
    if (a.in_library and 1 or 0) ~= (b.in_library and 1 or 0) then return a.in_library and true or false end
    if (a.lang == "it") ~= (b.lang == "it") then return a.lang == "it" end
    return a.key < b.key
end

--- Unione automatica (decisione dell'utente: «Unisci da solo»): la serie ha un id
-- AniList ed è in Libreria (o già in un'opera); le altre voci con lo stesso id, in
-- Libreria o in un'opera, entrano nella sua opera. Le fonti scollegate a mano no.
function Methods:_auto_link(key)
    local entry = self.data.series[key]
    if not (entry and entry.anilist_id and M.linkable(entry)) or entry.unlinked then return end
    if not (entry.in_library or self:work(key)) then return end
    for k, other in pairs(self.data.series) do
        if k ~= key and other.anilist_id == entry.anilist_id and M.linkable(other) and not other.unlinked
            and (other.in_library or self:work(k)) and self:primary_key(k) ~= self:primary_key(key) then
            local wa, wb = self:work(key), self:work(k)
            local primary
            if wa then primary = wa.primary
            elseif wb then primary = wb.primary
            else primary = M.better_primary(entry, other) and key or k end
            self:link(key, k, { primary = primary })
        end
    end
end

-- -------------------------------------------------------------- eventi --

--- Ascolta i cambiamenti utili al tracciamento: `fn(kind, key, info)` con kind
-- "read" (info.value, info.ids), "status", "chapters", "linked".
function Methods:on_event(fn)
    self.listeners = self.listeners or {}
    self.listeners[#self.listeners + 1] = fn
end

function Methods:off_event(fn)
    for i, f in ipairs(self.listeners or {}) do
        if f == fn then table.remove(self.listeners, i) return end
    end
end

function Methods:_emit(kind, key, info)
    for _, fn in ipairs(self.listeners or {}) do
        local ok, err = pcall(fn, kind, key, info or {})
        if not ok then
            local has_logger, logger = pcall(require, "logger")
            if has_logger then logger.warn("Tascabile: evento della libreria", kind, err) end
        end
    end
end

function M.install(Library)
    for name, fn in pairs(Methods) do Library[name] = fn end
end

return M
