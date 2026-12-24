--[[--
Importazione dalla lista AniList (decisioni dell'utente dell'08/12/2026):
- le liste «In lettura», «Da leggere» e «In pausa» (In rilettura conta come In
  lettura); solo manga;
- ogni manga si cerca prima nelle fonti in italiano (MangaWorld), poi in inglese
  (Atsumaru e WeebCentral, «prende l'inglese»): la serie giusta è quella con lo
  stesso id AniList nella sua pagina;
- trovato: aggiunto alla Libreria con lo stato di AniList, collegato al tracciamento,
  capitoli letti fino al capitolo di AniList;
- già in Libreria con lo stesso id: solo collegato (nessun doppione);
- un riepilogo resta in Libreria: aggiunti, solo in inglese, non trovati.

La ricerca gira a gruppi in un sottoprocesso (solo rete); la libreria si cambia
nel processo principale, gruppo per gruppo.
]]

local AniList = require("tascabile/network/anilist")
local Works = require("tascabile/storage/works")
local text = require("tascabile/util/text")

local M = {}

M.LISTS = { CURRENT = true, REPEATING = true, PLANNING = true, PAUSED = true }
M.BATCH = 4
M.CANDIDATES = 2

--- Forma di confronto di un titolo: minuscolo, senza accenti, solo lettere e cifre.
function M.norm(title)
    local s = text.sort_key(title or "")
    return (s:gsub("[^%w]", ""))
end

--- Manga della lista da importare: nelle tre liste e non ancora in Tascabile.
-- `known`: { [id AniList] = chiave } delle serie già collegate o con l'id.
function M.wanted(collection, known)
    local list = {}
    for media, item in pairs(collection or {}) do
        local id = tonumber(media) or (type(item) == "table" and item.media)
        if id and type(item) == "table" and M.LISTS[item.status or ""] and not known[id] then
            local info = item.info or {}
            if info.format ~= "NOVEL" then list[#list + 1] = { media = id, status = item.status, progress = item.progress or 0, info = info } end
        end
    end
    table.sort(list, function(a, b) return a.media < b.media end)
    return list
end

--- Serie già in Tascabile per id AniList (collegate o con l'id nella pagina).
function M.known(library)
    local known = {}
    for key, e in pairs(library.data.series) do
        if Works.linkable(e) then
            if e.tracking and e.tracking.media then known[e.tracking.media] = library:primary_key(key) end
            if e.anilist_id and (e.in_library or library:work(key)) and not known[e.anilist_id] then
                known[e.anilist_id] = library:primary_key(key)
            end
        end
    end
    return known
end

--- Cerca un manga nelle fonti (`sources` in ordine: italiano prima). Solo rete.
-- Restituisce { media, series = scheda con capitoli, source } oppure { media, missing = true }.
function M.find(sources, item)
    local titles = {}
    local seen = {}
    for _, t in ipairs(item.info.titles or {}) do
        local n = M.norm(t)
        if n ~= "" and not seen[n] then seen[n] = true titles[#titles + 1] = t end
        if #titles >= 3 then break end
    end
    if #titles == 0 and item.info.title then titles[1] = item.info.title end
    local asked, failed = 0, 0
    for _, source in ipairs(sources) do
        local checked = {}
        for _, query in ipairs(titles) do
            local res = source:search(query, 1, {})
            asked = asked + 1
            if not res then failed = failed + 1 end
            local items = res and res.items or {}
            -- same title first, then the first results
            local order = {}
            for _, r in ipairs(items) do if seen[M.norm(r.title)] then order[#order + 1] = r end end
            for i, r in ipairs(items) do if i <= M.CANDIDATES then order[#order + 1] = r end end
            for _, r in ipairs(order) do
                if not checked[r.id] then
                    checked[r.id] = true
                    -- a source with a light card (`series_info`, Atsumaru) is checked
                    -- without its chapter list, fetched only for the right series
                    local info = source.series_info and source:series_info(r.id) or source:series(r.id)
                    if info and tonumber(info.anilist_id) == item.media then
                        local series = info.chapters and info or source:series(r.id)
                        if not series then
                            -- the right series, but its chapters did not arrive: try again later
                            return { media = item.media, missing = true, unreachable = true }
                        end
                        return { media = item.media, series = series, source = source.id, lang = source.lang }
                    end
                end
            end
        end
    end
    -- no source answered: not "not found", to be tried again
    return { media = item.media, missing = true, unreachable = asked > 0 and failed == asked or nil }
end

--- Segna un manga non importato nel riepilogo: `kind` è "missing" o "unreachable".
-- Il numero AniList resta accanto al titolo: la lista dei non trovati (dal riepilogo
-- in Libreria) toglie quelli aggiunti dopo.
function M.note_skipped(summary, kind, item)
    local title = item.info.title or ("AniList " .. item.media)
    summary[kind] = summary[kind] or {}
    local list = summary[kind]
    list[#list + 1] = title
    summary.media = summary.media or {}
    summary.media[title] = item.media
end

--- Applica un risultato nella libreria: aggiunge, collega, segna letti.
function M.apply(ctx, item, found, summary)
    local lib, tracker = ctx.library, ctx.tracker
    local status = AniList.TO_LOCAL[item.status] or "plan"
    if not found or found.missing then
        M.note_skipped(summary, found and found.unreachable and "unreachable" or "missing", item)
        return nil
    end
    -- AniList is the source of these changes: nothing goes back into the queue
    tracker.applying = true
    local ok, key, merged, was_in = pcall(M._store, lib, found.series, status)
    if not ok then
        tracker.applying = false
        error(key, 0)
    end
    local primary = lib:get(key)
    if not primary.tracking then
        primary.tracking = { media = item.media, title = item.info.title, chapters = item.info.chapters, via = "link" }
        primary.tracking_off = nil
    end
    -- AniList's chapter and status are the starting point on both sides
    local t = primary.tracking
    t.synced, t.synced_status = item.progress or 0, item.status
    t.remote, t.remote_status, t.checked_at = item.progress or 0, item.status, tracker.clock()
    pcall(lib.mark_read_upto_number, lib, key, item.progress or 0)
    tracker.applying = false
    lib.store:mark_dirty()
    if merged then
        summary.merged[#summary.merged + 1] = primary.title
    elseif not was_in then
        summary.added = summary.added + 1
        if found.lang ~= "it" then summary.english = summary.english + 1 end
    end
    return key
end

--- Salva la scheda trovata con lo stato di AniList; restituisce la chiave della
-- serie principale, se si è unita a un'altra fonte e se era già in Libreria.
function M._store(lib, found_series, status)
    local series = {}
    for k, v in pairs(found_series) do series[k] = v end
    local chapters = series.chapters
    series.chapters = nil
    local entry = lib:upsert(series)
    if chapters then lib:set_chapters(entry.key, chapters) end
    local key = lib:primary_key(entry.key)
    local primary = lib:get(key)
    local was_in = primary.in_library
    lib:set_status(key, status)
    local merged = lib:work(key) ~= nil and #lib:members(key) > 1
    return lib:primary_key(key), merged, was_in
end

--- Collega le serie già in Libreria con l'id AniList della lista (nessuna ricerca).
function M.link_known(ctx, collection, known)
    local lib, tracker = ctx.library, ctx.tracker
    local n = 0
    for id, key in pairs(known) do
        local e = lib:get(key)
        local remote = collection[id] or collection[tostring(id)]
        if e and not e.tracking and not e.tracking_off and remote then
            e.tracking = { media = id, via = "link" }
            tracker:_reconcile(key, remote)
            n = n + 1
        end
    end
    return n
end

local function manga_sources(ctx)
    local list = {}
    for _, source in ipairs(ctx:enabled_sources()) do
        if source.kind ~= "comic" and source.search and source.series then list[#list + 1] = source end
    end
    table.sort(list, function(a, b)
        if (a.lang == "it") ~= (b.lang == "it") then return a.lang == "it" end
        return a.id < b.id
    end)
    return list
end
M.manga_sources = manga_sources

--- Manga dell'ultima importazione ancora da aggiungere: { missing = {titoli},
-- unreachable = {titoli} }, senza quelli entrati in Tascabile dopo (per id AniList).
function M.skipped(summary, library)
    local known = library and M.known(library) or {}
    local media = type(summary) == "table" and summary.media or {}
    local out = { missing = {}, unreachable = {} }
    for kind, list in pairs(out) do
        for _, title in ipairs(type(summary) == "table" and summary[kind] or {}) do
            local id = media[title]
            if not (id and known[id]) then list[#list + 1] = title end
        end
    end
    return out
end

--- Riepilogo da mostrare in Libreria (resta finché non si chiude).
function M.summary_text(s)
    local parts = { "Da AniList: " .. s.added .. (s.added == 1 and " manga aggiunto" or " manga aggiunti") }
    if s.english > 0 then parts[#parts + 1] = s.english .. " solo in inglese" end
    if #s.merged > 0 then parts[#parts + 1] = (#s.merged == 1 and (s.merged[1] .. " unita") or (#s.merged .. " unite")) .. " con un'altra fonte" end
    if s.linked > 0 then parts[#parts + 1] = s.linked .. " già in Libreria collegate" end
    if #s.missing > 0 then parts[#parts + 1] = #s.missing .. (#s.missing == 1 and " non trovato" or " non trovati") end
    if s.unreachable and #s.unreachable > 0 then parts[#parts + 1] = #s.unreachable .. " da riprovare (fonti non raggiungibili)" end
    return table.concat(parts, " · ")
end

--- Avvia l'importazione dalla schermata (con avvisi di avanzamento).
function M.start(app)
    local ctx = app.ctx
    local tracker = ctx.tracker
    if not tracker:logged_in() then return app:alert("Accedi prima ad AniList.", "Importa dalla lista") end
    if M.running then return app:notice("Importazione già in corso") end
    local sources = manga_sources(ctx)
    if #sources == 0 then return app:alert("Nessuna fonte di manga attiva.", "Importa dalla lista") end
    app:notice("Leggo la lista AniList…", 3)
    app:online(function()
        -- here, not before: offline KOReader keeps this waiting for the Wi-Fi, and a second
        -- tap meanwhile would start two of them
        if M.running or app.closed then return end
        M.running = true
        tracker:pull({ force = true, on_done = function(collection, err)
            if not collection then
                M.running = false
                return app:alert(err and (type(err) == "table" and err.message or tostring(err)) or "Lista AniList non letta.", "Importa dalla lista")
            end
            local known = M.known(ctx.library)
            local summary = { added = 0, english = 0, merged = {}, missing = {}, unreachable = {}, failed = {}, linked = 0,
                at = os.time() }
            summary.linked = M.link_known(ctx, collection, known)
            local todo = M.wanted(collection, known)
            local total, done = #todo, 0
            local function finish()
                M.running = false
                tracker.data.last_import = summary
                tracker.store:mark_dirty()
                ctx:save()
                -- T-20: the window was closed meanwhile: the data is saved, no alert on it
                if app.closed then return end
                app:alert(M.summary_text(summary) .. (#summary.missing > 0 and ("\n\nNon trovati: " .. table.concat(summary.missing, ", ")) or "")
                    .. (#summary.unreachable > 0 and ("\n\nDa riprovare con la rete: " .. table.concat(summary.unreachable, ", ")) or "")
                    .. (#summary.failed > 0 and ("\n\nNon aggiunti per un errore: " ..table.concat(summary.failed, ", ") .. ".") or "")
                    .. (summary.error and ("\n\nRicerca interrotta: " .. summary.error .. ". Riprova più tardi: i manga già aggiunti restano.") or "")
                    .. ((#summary.missing + #summary.unreachable) > 0 and "\n\nLa lista resta in " .. (app.settings_path and app:settings_path("AniList", "Non aggiunti") or "Altro › AniList › Non aggiunti") .. ": da lì li cerchi." or ""),
                    "Importa dalla lista")
                app:refresh()
            end
            local function next_batch()
                if #todo == 0 then return finish() end
                if app.closed then
                    -- T-20: no searches for a closed window; the rest is retried next time
                    for _, item in ipairs(todo) do M.note_skipped(summary, "unreachable", item) end
                    todo = {}
                    return finish()
                end
                local batch = {}
                while #todo > 0 and #batch < M.BATCH do batch[#batch + 1] = table.remove(todo, 1) end
                app:notice(string.format("Cerco nelle fonti: %d di %d…", done + #batch, total), 3)
                require("tascabile/network/async").run(function()
                    local out = {}
                    for _, item in ipairs(batch) do out[#out + 1] = M.find(sources, item) end
                    return out
                end, function(results, berr)
                    if not results then
                        -- what was found so far stays; the rest is retried next time
                        for _, item in ipairs(batch) do M.note_skipped(summary, "unreachable", item) end
                        for _, item in ipairs(todo) do M.note_skipped(summary, "unreachable", item) end
                        todo = {}
                        summary.error = type(berr) == "table" and berr.message or tostring(berr)
                        return finish()
                    end
                    for i, item in ipairs(batch) do
                        local ok, aerr = pcall(M.apply, ctx, item, results[i], summary)
                        if not ok then
                            -- T-20: never lost in silence: in the summary and in the log
                            M.note_skipped(summary, "failed", item)
                            require("tascabile/util/log").warn("AniList: importazione di",
                                item.info and item.info.title or item.media, "non riuscita:", tostring(aerr))
                        end
                    end
                    done = done + #batch
                    ctx.library:save()
                    next_batch()
                end)
            end
            next_batch()
        end })
    end, function(err)
        app:alert(type(err) == "table" and err.message or tostring(err), "Importa dalla lista")
    end)
end

return M
