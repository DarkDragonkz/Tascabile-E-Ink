--[[--
Stato di un capitolo rispetto al dispositivo (N-04/N-05 dell'audit): una regola
sola per la scheda della serie, il Download Manager e i menu.

Stati, dal più "attivo":
- `running`    in download adesso
- `paused`     in coda, ma la coda è in pausa
- `queued`     in coda
- `failed`     download non riuscito (resta in coda finché non si riprova o si toglie)
- `missing`    il file registrato non c'è più (cancellato o spostato fuori da Tascabile)
- `damaged`    il file c'è ma non si può aprire (CBZ troncato o non valido)
- `imported`   file di una cartella importata (Tascabile non lo cancella mai da solo)
- `downloaded` scaricato esplicitamente (si elimina da «Elimina capitoli scaricati»)
- `cached`     copia temporanea della lettura online (si svuota con la cache)
- `online`     nessun file: si legge solo con la rete
]]

local Status = {}

Status.LABELS = {
    running = "In download", paused = "In pausa", queued = "In coda", failed = "Non riuscito",
    missing = "File mancante", damaged = "File danneggiato", imported = "Importato",
    downloaded = "Scaricato", cached = "In cache", online = "Online",
}

--- Icona accanto alla parola (§25 e V-13: mai solo testo o solo colore); stessa
-- forma nella scheda della serie e nel Download Manager. S-15: un file già sul
-- dispositivo ha la spunta, uno stato; la freccia è il pulsante ⬇ che scarica (S-08).
Status.ICONS = {
    running = "download", paused = "pause", queued = "clock", failed = "warning",
    missing = "warning", damaged = "warning", imported = "check", downloaded = "check",
    cached = "cache", online = "offline",
}

--- Leggibile senza rete?
Status.OFFLINE = { imported = true, downloaded = true, cached = true }

--- Stato di un capitolo: nome, informazioni del download (o il lavoro della coda)
-- e, per un file danneggiato, il motivo. opts.quick: senza leggere gli archivi.
function Status.get(ctx, key, chapter_id, opts)
    local queue = ctx.queue
    local job = queue:find(key, chapter_id)
    if job then
        if job.state == "running" then return "running", job end
        if job.state == "failed" then return "failed", job end
        -- a chapter asked for reading goes on with the queue paused (N-07)
        if queue.paused and not job.interactive then return "paused", job end
        return "queued", job
    end
    return ctx.library:file_state(key, chapter_id, opts)
end

--- Testo breve per la riga del capitolo (nil: niente da dire). `offline`: il
-- dispositivo è senza rete, un capitolo solo online non si apre.
function Status.short(state, opts)
    opts = opts or {}
    -- a chapter of an imported folder without its file (forgotten): nothing to read
    if state == "online" and opts.local_series then return "Nessun file" end
    -- a source taken out of Tascabile (MangaDot): only what was downloaded opens
    if state == "online" and opts.gone then return "Non scaricato" end
    if state == "online" then return opts.offline and "Solo online" or nil end
    if state == "imported" and opts.local_series then return nil end -- every chapter is
    return Status.LABELS[state]
end

return Status
