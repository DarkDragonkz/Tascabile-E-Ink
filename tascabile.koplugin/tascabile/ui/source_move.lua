--[[--
Domanda fatta all'apertura dopo l'aggiornamento: spostare le serie di una fonte tolta
(MangaDot) sulla fonte che la sostituisce (Atsumaru)? La logica dello spostamento è in
`core/source_move.lua`; qui la domanda, la ricerca di ogni serie nella fonte nuova per
id AniList (`anilist_import.find`), l'avanzamento e il riepilogo.

`library.source_moves[<fonte>]` si scrive solo con una risposta definitiva:
- «Annulla» → "declined": la domanda non torna; le serie si collegano a mano da
  «Gestisci fonti»;
- giro finito senza errori di rete né di salvataggio → "done" (le serie non trovate
  restano e si collegano a mano).
In ogni altro caso (Tascabile chiuso a metà, rete persa, salvataggio fallito, KOReader
spento) lo stato resta vuoto e la domanda torna all'apertura dopo, solo per le serie
rimaste: quelle già spostate sono scollegate e `Move.candidates` le salta. Ogni serie
spostata si salva subito.
]]

local Import = require("tascabile/core/anilist_import")
local Move = require("tascabile/core/source_move")
local Registry = require("tascabile/sources/registry")
local logger = require("logger")

local M = {}

--- Finestra con una domanda aperta o uno spostamento in corso (una alla volta).
M.busy = nil

local function moves(lib)
    if type(lib.data.source_moves) ~= "table" then lib.data.source_moves = {} end
    return lib.data.source_moves
end

-- saves the Library; on failure, the reason (also in the log)
local function save(lib)
    local ok, err = lib:save()
    if ok then return nil end
    logger.warn("Tascabile: spostamento, salvataggio non riuscito:", err)
    return tostring(err or "errore sconosciuto")
end

local function plural(n, one, many)
    return n == 1 and ("1 " .. one) or (n .. " " .. many)
end

local function is_busy()
    return M.busy ~= nil and not M.busy.closed
end

--- Prima fonte tolta con serie da spostare e nessuna risposta definitiva:
-- from, to, list oppure nil.
function M.pending(ctx)
    local lib = ctx.library
    local done = moves(lib)
    local ids = {}
    for id in pairs(Registry.RETIRED) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, from in ipairs(ids) do
        local to = Registry.RETIRED[from].successor
        if not done[from] and to and Registry.definition(to) then
            local list = Move.candidates(lib, from)
            if #list > 0 then return from, to, list end
        end
    end
    return nil
end

--- Fa la domanda se serve. true se l'ha fatta.
function M.offer(app)
    if is_busy() then return false end
    local ctx = app.ctx
    local from, to, list = M.pending(ctx)
    if not from then return false end
    M.busy = app
    local old_name, new_name = Registry.RETIRED[from].name, ctx:source(to).name
    app:confirm(old_name .. " non è più tra le fonti di Tascabile: la sostituisce " .. new_name .. ".\n\n"
        .. "Spostare " .. plural(#list, "serie", "serie") .. " su " .. new_name .. "? "
        .. "I capitoli letti e quello in corso passano per numero; i capitoli già scaricati "
        .. "restano leggibili da Download.\n\n"
        .. "Puoi farlo anche dopo, una serie alla volta, da «Gestisci fonti».",
        "Sposta", function() M.run(app, from, to, list) end, {
            title = old_name .. " non c'è più",
            on_cancel = function()
                M.busy = nil
                moves(ctx.library)[from] = "declined"
                ctx.library.store:mark_dirty()
                local err = save(ctx.library)
                if err then app:alert("Risposta non salvata: " .. err .. "\n\nLa domanda torna alla prossima apertura.") end
            end,
        })
    return true
end

--- Sposta le serie `list` (fonte `from`) su `to`, una alla volta, poi un riepilogo.
function M.run(app, from, to, list)
    M.busy = app
    local ctx = app.ctx
    local lib = ctx.library
    local source = ctx:source(to)
    local old_name = Registry.RETIRED[from] and Registry.RETIRED[from].name or from
    local moved, missing, failed = 0, {}, {}
    local save_error
    local function finish()
        M.busy = nil
        if #failed == 0 and not save_error then
            moves(lib)[from] = "done"
            lib.store:mark_dirty()
            save_error = save(lib)
            if save_error then moves(lib)[from] = nil end
        end
        local parts = { plural(moved, "serie spostata", "serie spostate") .. " su " .. source.name .. "." }
        if #missing > 0 then
            parts[#parts + 1] = "Non trovate su " .. source.name .. ": " .. table.concat(missing, ", ") .. "."
        end
        if #failed > 0 then
            parts[#parts + 1] = "Non riuscite (rete o fonte non raggiungibile): " .. table.concat(failed, ", ") .. "."
        end
        if save_error then
            parts[#parts + 1] = "Spostamento non salvato (" .. save_error .. "): Tascabile riprova alla chiusura."
        end
        if #missing > 0 then
            parts[#parts + 1] = "Quelle non trovate restano come «" .. old_name .. " · non più disponibile»: "
                .. "si collegano a mano da «Gestisci fonti»."
        end
        if #failed > 0 or save_error then
            parts[#parts + 1] = "La domanda torna alla prossima apertura di Tascabile, per le serie rimaste."
        end
        app:alert(table.concat(parts, "\n\n"), "Spostamento da " .. old_name)
        app:refresh()
    end
    local i = 0
    local function next_one()
        -- closed halfway: nothing marked, the question comes back for what is left
        if app.closed then
            M.busy = nil
            return
        end
        i = i + 1
        local entry = list[i]
        if not entry then return finish() end
        if not entry.anilist_id then
            missing[#missing + 1] = entry.title or entry.key
            return next_one()
        end
        app:notice(string.format("Sposto: %d di %d…", i, #list), 3)
        app:task(M, function()
            return Import.find({ source }, { media = entry.anilist_id,
                info = { title = entry.title, titles = Move.titles(entry) } })
        end, function(found)
            if found and found.series then
                if Move.move(lib, entry.key, found.series) then
                    moved = moved + 1
                    -- saved one by one: a crash keeps what was moved
                    save_error = save(lib) or save_error
                else
                    failed[#failed + 1] = entry.title or entry.key
                end
            elseif found and found.unreachable then
                failed[#failed + 1] = entry.title or entry.key
            else
                missing[#missing + 1] = entry.title or entry.key
            end
            next_one()
        end)
    end
    app:online(next_one, function(err)
        -- no network: nothing marked, asked again at the next opening
        M.busy = nil
        app:alert((err and err.message or "Nessuna connessione.")
            .. "\n\nLa domanda torna alla prossima apertura di Tascabile.", "Spostamento da " .. old_name)
    end)
end

return M
