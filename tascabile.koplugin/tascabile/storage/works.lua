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

--- Data dell'ultima lettura come numero (0 se manca o se l'indice ha un valore strano).
local function read_at(entry)
    return tonumber(entry.last_read_at) or 0
end

local function deep_copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = deep_copy(v) end
    return out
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
            elseif not primary.tracking and entry.tracking_off then
                -- 0.39.3: «Scollega da AniList» is a choice for the work
                primary.tracking_off, entry.tracking_off = true, nil
            end
            if read_at(entry) > read_at(primary) then primary.last_read_at = entry.last_read_at end
        end
    end
end

local function is_gone(entry)
    -- 0.39.3: only a source really taken out (MangaDot), never one missing by an error
    return entry ~= nil and require("tascabile/sources/registry").retired(entry.source)
end
M.is_gone = is_gone

--- Capitolo di `data` per il capitolo in corso `last` di `old_key`: lo stesso numero (con
-- numeri ripetuti, quello nella stessa posizione relativa della lista), altrimenti il più
-- vicino sotto quel numero. Il secondo valore dice se il numero è lo stesso.
function Methods:_matching_chapter(old_key, last, data)
    local n = tonumber(last.number)
    local same, below = {}, nil
    for i, ch in ipairs(data.chapters) do
        local cn = tonumber(ch.number)
        if cn == n then same[#same + 1] = i
        elseif cn and cn < n and (not below or cn > tonumber(data.chapters[below].number)) then below = i end
    end
    if #same == 1 then return data.chapters[same[1]], true end
    if #same > 1 then
        local old_chapters = self:peek_chapter_data(old_key).chapters
        local oi
        for i, c in ipairs(old_chapters) do
            if c.id == last.id then oi = i break end
        end
        local total = #old_chapters
        local best = same[1]
        if oi and total > 0 then
            local where = oi / total
            for _, i in ipairs(same) do
                if math.abs(i / #data.chapters - where) < math.abs(best / #data.chapters - where) then best = i end
            end
        end
        return data.chapters[best], true
    end
    return below and data.chapters[below] or nil, false
end

--- Lo stesso capitolo (per numero) nelle altre fonti collegate: `{ { key, chapter }, … }`,
-- dalle liste già salvate, senza rete.
function Methods:same_chapter_elsewhere(key, chapter_id)
    local out = {}
    local ch = self:find_chapter(key, chapter_id)
    if not (ch and tonumber(ch.number)) then return out end
    for _, k in ipairs(self:members(key)) do
        if k ~= key then
            local twin, same = self:_matching_chapter(key, ch, self:peek_chapter_data(k))
            if twin and same then out[#out + 1] = { key = k, chapter = twin } end
        end
    end
    return out
end

--- Capitolo in corso di `old_key` → `new_key`, per numero di capitolo: con lo stesso numero
-- anche pagina e percentuale, altrimenti il capitolo più vicino sotto quel numero. Mai
-- indietro: se la nuova voce è già a un capitolo uguale o più avanti, o l'ha letta più di
-- recente, resta com'è. `before`: le date di lettura prima dell'unione (l'unione le porta
-- tutte al massimo dell'opera). Era dello spostamento da MangaDot (0.31–0.38); dalla 0.39.2
-- lo usa il collegamento a una serie di una fonte tolta.
function Methods:carry_progress(old_key, new_key, before)
    local old, new = self.data.series[old_key], self.data.series[new_key]
    local last = old and old.last_chapter
    local n = last and tonumber(last.number)
    if not (new and n) then return false end
    before = before or {}
    local cur = new.last_chapter
    if cur then
        local cn = tonumber(cur.number)
        if cn and cn >= n then return false end
        local new_at = before[new_key] or read_at(new)
        local old_at = before[old_key] or read_at(old)
        if new_at > old_at then return false end
    end
    -- 0.39.4: looked up without keeping the file in memory; opened only to write, so a
    -- work already settled costs nothing at the next opening and saves nothing
    local ch, same = self:_matching_chapter(old_key, last, self:peek_chapter_data(new_key))
    if not ch then return false end
    if cur and cur.id == ch.id then return false end
    local data, store = self:chapter_data(new_key)
    if same then
        local p = self:progress(old_key, last.id)
        if p and not data.read[ch.id] then
            data.progress[ch.id] = { page = p.page, pages = p.pages, percent = p.percent, at = p.at }
            store:mark_dirty()
        end
        new.last_chapter = { id = ch.id, label = ch.label, order = ch.order, number = ch.number,
            page = last.page, pages = last.pages, percent = last.percent }
    else
        new.last_chapter = { id = ch.id, label = ch.label, order = ch.order, number = ch.number }
    end
    new.last_read_at = math.max(read_at(new), read_at(old))
    self.store:mark_dirty()
    return true
end

--- Opere con una fonte tolta (MangaDot):
-- - se la principale è tolta, passa a una fonte che c'è: `prefer` se è attiva, altrimenti
--   la migliore delle altre (stato, Libreria, preferito, raccolte, tracciamento);
-- - la principale prende il capitolo in corso della fonte tolta letta per ultima.
-- `before`: le date di lettura di prima dell'unione, quando c'è stata.
function Methods:_settle_gone(work, prefer, before)
    local series = self.data.series
    before = before or {}
    if is_gone(series[work.primary]) then
        local best
        if prefer and prefer ~= work.primary and series[prefer] and contains(work.members, prefer)
            and not is_gone(series[prefer]) then
            best = prefer
        else
            for _, k in ipairs(work.members) do
                local e = series[k]
                if e and k ~= work.primary and not is_gone(e) and (not best or M.better_primary(e, series[best])) then
                    best = k
                end
            end
        end
        if not best then return end
        self:_set_primary(work, best)
    end
    local from
    local function at(k) return before[k] or read_at(series[k]) end
    for _, k in ipairs(work.members) do
        local e = series[k]
        if e and k ~= work.primary and is_gone(e) and e.last_chapter and (not from or at(k) > at(from)) then
            from = k
        end
    end
    if from then self:carry_progress(from, work.primary, before) end
end

--- Opere collegate prima della 0.39.2 (o con «Rendi principale» nella 0.39.0–0.39.1): la
-- principale di una fonte tolta passa a una fonte che c'è, che prende il capitolo in corso.
-- All'apertura della libreria; non cambia niente nelle opere senza fonti tolte.
-- 0.40.0: work by work, each all or nothing: an error in one (a strange value in the index)
-- puts that work back as it was, goes to the log, and the others are settled anyway.
function Methods:settle_gone_works()
    local failed = 0
    for id, work in pairs(self:_works()) do
        if type(work) == "table" and type(work.members) == "table" and self.data.series[work.primary] then
            local touched = false
            for _, k in ipairs(work.members) do
                if is_gone(self.data.series[k]) then touched = true break end
            end
            if touched then
                local saved = { work = deep_copy(work), entries = {} }
                for _, k in ipairs(work.members) do
                    if self.data.series[k] then saved.entries[k] = deep_copy(self.data.series[k]) end
                end
                local ok, err = pcall(self._settle_gone, self, work)
                if not ok then
                    failed = failed + 1
                    for k in pairs(work) do work[k] = nil end
                    for k, v in pairs(saved.work) do work[k] = v end
                    for key, copy in pairs(saved.entries) do
                        local entry = self.data.series[key]
                        for k in pairs(entry) do entry[k] = nil end
                        for k, v in pairs(copy) do entry[k] = v end
                    end
                    local has_logger, logger = pcall(require, "logger")
                    if has_logger and logger and logger.warn then
                        logger.warn("Tascabile: opera con MangaDot non sistemata:", tostring(id), tostring(err))
                    end
                end
            end
        end
    end
    return failed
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
    -- reading dates before the merge, which raises them to the latest of the work
    local before = {}
    for _, k in ipairs(self:members(key)) do before[k] = read_at(self.data.series[k]) end
    for _, k in ipairs(self:members(other)) do before[k] = read_at(self.data.series[k]) end
    local works = self:_works()
    local wa, ida = self:work(key)
    local wb, idb = self:work(other)
    if wa and wa == wb then
        if opts.primary and contains(wa.members, opts.primary) then self:_set_primary(wa, opts.primary) end
        self:_settle_gone(wa, other, before)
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
    self:_settle_gone(work, other, before)
    self.store:mark_dirty()
    self:_emit("linked", work.primary)
    return work
end

--- Passa la principale a `key`: Libreria, stato, raccolte e tracciamento (anche la scelta
-- «Scollega da AniList», 0.39.3) vanno a lei.
function Methods:_set_primary(work, key)
    if work.primary == key then return end
    local old, new = self.data.series[work.primary], self.data.series[key]
    for _, f in ipairs(M.LIBRARY_FIELDS) do new[f] = old[f] end
    new.collections = copy_set(old.collections)
    if old.tracking then new.tracking, old.tracking = old.tracking, nil end
    if old.tracking_off then
        if not new.tracking then new.tracking_off = true end
        old.tracking_off = nil
    end
    new.anilist_id = new.anilist_id or old.anilist_id
    if read_at(old) > read_at(new) then new.last_read_at = old.last_read_at end
    work.primary = key
    self:_mirror(key)
    self.store:mark_dirty()
end

--- La fonte diventa la principale: la Libreria mostra lei, e il tracciamento passa a lei.
-- Se la vecchia principale è di una fonte tolta, la nuova prende anche il capitolo in corso
-- (0.39.3); una fonte tolta non torna principale finché nell'opera c'è una fonte attiva.
function Methods:make_primary(key)
    local work = self:work(key)
    if not work then return nil, "la serie non ha altre fonti" end
    self:_set_primary(work, key)
    self:_settle_gone(work)
    return work
end

--- Toglie la fonte dall'opera. Capitoli, progressi e download restano; la fonte
-- esce dalla Libreria (come «Rimuovi») e non si riunisce più da sola.
function Methods:unlink(key)
    local work, id = self:work(key)
    if not work then return nil, "la serie non ha altre fonti" end
    if work.primary == key then
        -- 0.39.3: a source Tascabile still has comes first, not MangaDot
        local next_key
        for _, k in ipairs(work.members) do
            local e = self.data.series[k]
            if k ~= key and e and (not next_key or (is_gone(self.data.series[next_key]) and not is_gone(e))) then
                next_key = k
            end
        end
        if next_key then self:_set_primary(work, next_key) end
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
    local gone_a, gone_b = is_gone(a), is_gone(b)
    if gone_a ~= gone_b then return gone_b end
    if read_at(a) ~= read_at(b) then return read_at(a) > read_at(b) end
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
