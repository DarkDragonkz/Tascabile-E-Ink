--[[--
Spostamento delle serie di una fonte tolta (MangaDot, 12/12/2026) sulla fonte che la
sostituisce (Atsumaru), con le funzioni delle opere a più fonti:

1. la serie nuova entra nella libreria con i suoi capitoli;
2. si collega alla vecchia (`link`): le letture passano per numero di capitolo
   (`_sync_reads`); se la vecchia era la principale, la nuova prende il suo posto con
   presenza in Libreria, stato, preferito, raccolte, tracciamento e id AniList;
3. il capitolo in corso passa per numero, con pagina e percentuale (`_sync_reads`
   porta solo «letto»);
4. la vecchia si scollega (`unlink`) e ricorda dove è andata (`moved_to`, così
   «Continua a leggere» mostra solo la nuova): esce dalla Libreria ma tiene capitoli,
   letture, progressi e download. I CBZ restano dove sono, sotto la vecchia chiave: si aprono
   ancora da Download → Sul dispositivo.

Niente viene cancellato: se un passo fallisce, la vecchia serie resta in Libreria.
]]

local Registry = require("tascabile/sources/registry")

local M = {}

--- Serie della fonte `from` da spostare: in Libreria o in un'opera, non scollegate a
-- mano. In ordine di titolo.
function M.candidates(lib, from)
    local out = {}
    for key, entry in pairs(lib.data.series) do
        if entry.source == from and not entry.unlinked and (entry.in_library or lib:work(key)) then
            out[#out + 1] = entry
        end
    end
    table.sort(out, function(a, b)
        local ta, tb = (a.title or a.key):lower(), (b.title or b.key):lower()
        if ta ~= tb then return ta < tb end
        return a.key < b.key
    end)
    return out
end

--- Capitolo in corso della vecchia fonte → stesso numero nella nuova (pagina e
-- percentuale), se la nuova non ha una lettura più recente.
function M.carry_progress(lib, old_key, new_key)
    local old, new = lib:get(old_key), lib:get(new_key)
    local last = old and old.last_chapter
    if not (new and last and tonumber(last.number)) then return false end
    if new.last_chapter and (new.last_read_at or 0) > (old.last_read_at or 0) then return false end
    local data, store = lib:chapter_data(new_key)
    for _, ch in ipairs(data.chapters) do
        if tonumber(ch.number) == tonumber(last.number) then
            local p = lib:progress(old_key, last.id)
            if p and not data.read[ch.id] then
                data.progress[ch.id] = { page = p.page, pages = p.pages, percent = p.percent, at = p.at }
                store:mark_dirty()
            end
            new.last_chapter = { id = ch.id, label = ch.label, order = ch.order, number = ch.number,
                page = last.page, pages = last.pages, percent = last.percent }
            new.last_read_at = math.max(new.last_read_at or 0, old.last_read_at or 0)
            lib.store:mark_dirty()
            return true
        end
    end
    return false
end

--- Sposta la serie `old_key` su `series` (scheda completa, capitoli compresi, della
-- fonte nuova). Restituisce la chiave nuova oppure nil, motivo.
function M.move(lib, old_key, series)
    local old = lib:get(old_key)
    if not old then return nil, "serie sconosciuta" end
    if not (series and series.source and series.id) or series.source == old.source
        or not Registry.definition(series.source) then
        return nil, "fonte di destinazione non valida"
    end
    local was_primary = lib:primary_key(old_key) == old_key
    local chapters = series.chapters
    series.chapters = nil
    local new_key = lib:upsert(series).key
    if chapters then lib:set_chapters(new_key, chapters) end
    local ok, why = lib:link(old_key, new_key, { primary = was_primary and new_key or nil })
    if not ok then return nil, why end
    if was_primary and lib:primary_key(new_key) ~= new_key then lib:make_primary(new_key) end
    M.carry_progress(lib, old_key, new_key)
    lib:unlink(old_key)
    -- «Continua a leggere» shows the new entry only (the old one keeps its data)
    old.moved_to = new_key
    lib.store:mark_dirty()
    return new_key
end

--- Titoli con cui cercare la serie nella fonte nuova (il primo è quello salvato).
function M.titles(entry)
    local list = { entry.title }
    for _, t in ipairs(entry.alt_titles or {}) do list[#list + 1] = t end
    return list
end

return M
