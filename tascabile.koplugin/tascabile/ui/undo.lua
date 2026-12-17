--[[--
A-8: segnare letti o non letti in blocco si può annullare.

«Segna tutto come letto» resta immediato, senza conferma (decisione dell'utente
dell'08/12/2026, S-03). Dopo l'azione un avviso dice cosa è successo e offre
«Annulla» per qualche secondo (`Sheet.undo`):
- la Libreria torna com'era: capitoli letti, avanzamento, novità, ultimo capitolo, su
  tutte le fonti dell'opera (`Library:reads_snapshot` / `restore_reads`);
- AniList: l'invio di quest'opera resta in coda finché l'avviso è aperto
  (`Tracker:hold`). «Annulla» rimette coda, collegamento e domande come prima
  (`Tracker:restore`): AniList non ha ricevuto niente. Chiuso l'avviso senza
  annullare, l'invio parte come sempre (`Tracker:release`).
]]

local Undo = {}

Undo.UNDONE = "Annullato: letture come prima"

--- Esegue `change()` (cambia le letture della serie `key`), salva e mostra `message`
-- con «Annulla». opts: { app, save (function → ok, err; predefinito library:save),
-- on_change (dopo l'azione annullata: ridisegno) }. Restituisce ok, err del salvataggio.
function Undo.reads(ctx, key, change, message, opts)
    opts = opts or {}
    local lib, tracker = ctx.library, ctx.tracker
    local save = opts.save or function() return lib:save() end
    local snap = lib:reads_snapshot(key)
    local held = tracker and tracker.hold and tracker:hold(key) or nil
    local ok, err = pcall(change)
    if not ok then
        if held then tracker:release(held) end
        error(err, 0)
    end
    local saved, save_err = save()
    if not saved then
        -- not saved: nothing to undo on the device; the AniList send goes as usual
        if held then tracker:release(held) end
        return saved, save_err
    end
    local Sheet = require("tascabile/ui/sheet")
    local undone = false
    Sheet.undo(message, function()
        undone = true
        lib:restore_reads(snap)
        if held then tracker:restore(held) end
        save()
        if opts.on_change then pcall(opts.on_change) end
        Sheet.message(Undo.UNDONE, 2, { app = opts.app, settings = ctx.settings })
    end, { app = opts.app, settings = ctx.settings, on_close = function()
        if not undone and held then tracker:release(held) end
    end })
    return true
end

return Undo
