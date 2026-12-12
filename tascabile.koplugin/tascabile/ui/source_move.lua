--[[--
Domanda fatta una volta sola, all'apertura dopo l'aggiornamento: spostare le serie di
una fonte tolta (MangaDot) sulla fonte che la sostituisce (Atsumaru)? La logica dello
spostamento è in `core/source_move.lua`; qui la domanda, la ricerca di ogni serie
nella fonte nuova per id AniList (`anilist_import.find`) e il riepilogo.

La risposta (o l'assenza di rete) si ricorda in `library.source_moves[<fonte>]`:
- «Sposta» o «Annulla»: la domanda non torna; le serie rimaste si collegano a mano
  da «Gestisci fonti»;
- senza rete, o con Tascabile chiuso a metà: la domanda torna all'apertura dopo.
]]

local Import = require("tascabile/core/anilist_import")
local Move = require("tascabile/core/source_move")
local Registry = require("tascabile/sources/registry")

local M = {}

local function moves(lib)
    if type(lib.data.source_moves) ~= "table" then lib.data.source_moves = {} end
    return lib.data.source_moves
end

local function remember(lib, from, value)
    moves(lib)[from] = value
    lib.store:mark_dirty()
    lib:save()
end

local function plural(n, one, many)
    return n == 1 and ("1 " .. one) or (n .. " " .. many)
end

--- Prima fonte tolta con serie da spostare e domanda non ancora fatta:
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
    local ctx = app.ctx
    local from, to, list = M.pending(ctx)
    if not from then return false end
    remember(ctx.library, from, "asked")
    local old_name, new_name = Registry.RETIRED[from].name, ctx:source(to).name
    app:confirm(old_name .. " non è più tra le fonti di Tascabile: la sostituisce " .. new_name .. ".\n\n"
        .. "Spostare " .. plural(#list, "serie", "serie") .. " su " .. new_name .. "? "
        .. "I capitoli letti e quello in corso passano per numero; i capitoli già scaricati "
        .. "restano leggibili da Download.\n\n"
        .. "Puoi farlo anche dopo, una serie alla volta, da «Gestisci fonti».",
        "Sposta", function() M.run(app, from, to, list) end, { title = old_name .. " non c'è più" })
    return true
end

--- Sposta le serie `list` (fonte `from`) su `to`, una alla volta, poi un riepilogo.
function M.run(app, from, to, list)
    local ctx = app.ctx
    local lib = ctx.library
    local source = ctx:source(to)
    local old_name = Registry.RETIRED[from] and Registry.RETIRED[from].name or from
    local moved, missing, failed = 0, {}, {}
    local function finish()
        lib:save()
        local parts = { plural(moved, "serie spostata", "serie spostate") .. " su " .. source.name .. "." }
        if #missing > 0 then
            parts[#parts + 1] = "Non trovate su " .. source.name .. ": " .. table.concat(missing, ", ") .. "."
        end
        if #failed > 0 then
            parts[#parts + 1] = "Non riuscite (rete o fonte non raggiungibile): " .. table.concat(failed, ", ") .. "."
        end
        if #missing > 0 or #failed > 0 then
            parts[#parts + 1] = "Restano in Libreria come «" .. old_name .. " · non più disponibile»: "
                .. "si collegano a mano da «Gestisci fonti»."
        end
        app:alert(table.concat(parts, "\n\n"), "Spostamento da " .. old_name)
        app:refresh()
    end
    local i = 0
    local function next_one()
        i = i + 1
        local entry = list[i]
        if app.closed then
            -- closed halfway: what is left is asked again at the next opening
            remember(lib, from, nil)
            return
        end
        if not entry then return finish() end
        if not entry.anilist_id then
            missing[#missing + 1] = entry.title or entry.key
            return next_one()
        end
        app:task(M, function()
            return Import.find({ source }, { media = entry.anilist_id,
                info = { title = entry.title, titles = Move.titles(entry) } })
        end, function(found)
            if found and found.series then
                if Move.move(lib, entry.key, found.series) then
                    moved = moved + 1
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
    app:online(function()
        app:notice("Sposto " .. plural(#list, "serie", "serie") .. " su " .. source.name .. "…")
        next_one()
    end, function(err)
        -- no network: asked again at the next opening
        remember(lib, from, nil)
        app:alert((err and err.message or "Nessuna connessione.")
            .. "\n\nLa domanda torna alla prossima apertura di Tascabile.", "Spostamento da " .. old_name)
    end)
end

return M
