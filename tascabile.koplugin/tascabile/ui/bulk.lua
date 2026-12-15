--[[--
Azioni massive (N-08 dell'audit): una conferma che dice quanti elementi, di che
tipo, quanto spazio si libera e cosa succede ai progressi, poi l'esito.

Tre cose diverse, mai confuse:
- svuotare la **cache** della lettura online (copie temporanee);
- eliminare **download** (CBZ scaricati esplicitamente; i file importati mai);
- togliere una serie dalla **Libreria** (nessun file viene toccato).
Liberare spazio non cambia mai letture e progressi.
]]

local text = require("tascabile/util/text")

local Bulk = {}

local function plural(n, one, many) return n .. " " .. (n == 1 and one or many) end

local KEEP = "Letture e progressi restano salvati."

--- Toglie una serie dalla Libreria: nessun file cancellato, quindi subito, senza
-- conferma, con un avviso (decisione dell'utente, gruppo 4). Stesso testo della
-- Libreria unificata di LibriMela (librimela_library). `Library:remove` toglie anche il
-- preferito: l'avviso lo dice.
Bulk.REMOVED = "Tolta dalla Libreria · progressi e capitoli restano"
Bulk.REMOVED_FAVORITE = "Tolta dalla Libreria e dai Preferiti · progressi e capitoli restano"

--- Toglie `key` dalla Libreria e restituisce l'avviso da mostrare.
function Bulk.remove(lib, key)
    local entry = lib:get(key)
    local favorite = entry and entry.favorite
    lib:remove(key)
    return favorite and Bulk.REMOVED_FAVORITE or Bulk.REMOVED
end

function Bulk.remove_from_library(app, key)
    local lib = app.ctx.library
    local notice = Bulk.remove(lib, key)
    if app:save_data(lib) then app:notice(notice) end
    app:refresh()
end

--- Svuota la cache della lettura online.
function Bulk.clear_cache(app, on_done)
    local q = app.ctx.queue
    local n, bytes = q:cache_size()
    if n == 0 then return app:notice("La cache della lettura online è vuota") end
    app:confirm("Svuotare la cache della lettura online?\n" .. plural(n, "capitolo", "capitoli") .. " in cache, "
        .. text.bytes(bytes) .. " da liberare.\nI capitoli scaricati e i file importati non vengono toccati. " .. KEEP,
        "Svuota", function()
            local removed, err = q:evict_online(0)
            app:notice(plural(removed, "capitolo tolto", "capitoli tolti") .. " dalla cache" .. (err and "\n" .. err or ""))
            if on_done then on_done() end
            app:refresh()
        end, { title = "Cache" })
end

--- Elimina i download permanenti che passano il filtro (di una serie con `key`,
-- di tutte con nil). `what`: descrizione al plurale ("capitoli già letti").
function Bulk.delete_downloads(app, key, filter, what, on_done)
    local q = app.ctx.queue
    local n, bytes = q:downloads_size(key, filter)
    -- S-07: one series says its own word (a comic has «numeri»); all series «capitoli»
    local entry = key and app.ctx.library:get(key)
    local kind = entry and entry.kind
    local function units(k) return text.units(kind, k) end
    if n == 0 then return app:notice("Nessun " .. units(1) .. " da eliminare") end
    app:confirm("Eliminare " .. n .. " " .. (what or (units(n) .. (n == 1 and " scaricato" or " scaricati"))) .. "?\n"
        .. "Si liberano " .. text.bytes(bytes) .. ". I file vengono cancellati dal dispositivo: per rileggerli offline "
        .. "andranno scaricati di nuovo. I file importati non vengono toccati. " .. KEEP,
        "Elimina", function()
            local removed, err = q:delete_downloads(key, filter)
            app:notice(removed .. " " .. units(removed) .. (removed == 1 and " eliminato" or " eliminati") .. (err and "\n" .. err or ""))
            if on_done then on_done() end
            app:refresh()
        end, { title = "Elimina download" })
end

--- Svuota la coda: in attesa, in corso e non riusciti.
function Bulk.clear_queue(app)
    local q = app.ctx.queue
    local n = #q:jobs()
    if n == 0 then return app:notice("La coda è vuota") end
    app:confirm("Togliere dalla coda " .. plural(n, "capitolo", "capitoli") .. "?\n"
        .. (q.current and "Il download in corso si ferma. " or "")
        .. "Le pagine già scaricate di quei capitoli vengono cancellate. "
        .. "I capitoli già scaricati restano. " .. KEEP,
        "Svuota la coda", function()
            local removed = q:clear()
            app:notice(plural(removed, "capitolo tolto", "capitoli tolti") .. " dalla coda")
            app:refresh()
        end, { title = "Coda dei download" })
end

--- Toglie dalla coda i capitoli non riusciti.
function Bulk.remove_failed(app)
    local q = app.ctx.queue
    local n = q:failed_count()
    if n == 0 then return app:notice("Nessun download non riuscito") end
    -- S-03: at once, with a notice (they can be downloaded again from the series page);
    -- their partial pages are temporary files, not the user's: the notice names them
    local partial = q:clear_finished()
    app:notice(plural(n, "capitolo non riuscito tolto", "capitoli non riusciti tolti") .. " dalla coda"
        .. ((partial or 0) > 0 and ", con le pagine parziali" or ""))
    app:refresh()
end

--- Riprova i capitoli non riusciti (con la coda in pausa restano in attesa).
function Bulk.retry_failed(app)
    local q = app.ctx.queue
    local n = q:failed_count()
    if n == 0 then return app:notice("Nessun download non riuscito") end
    q:retry_failed()
    app:notice(plural(n, "capitolo di nuovo", "capitoli di nuovo") .. " in coda"
        .. (q.paused and " (coda in pausa: riprendila per scaricarli)" or ""), q.paused and 3 or nil)
    app:refresh()
end

return Bulk
