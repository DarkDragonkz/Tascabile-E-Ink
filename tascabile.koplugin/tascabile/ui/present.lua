--[[--
Apertura dei dialoghi dopo la fine del tocco che li ha chiesti.

Contesto (provato nell'emulatore di KOReader il 30/11/2026): fino alla v0.2.2 il
widget di Tascabile aveva un metodo `toast`, e UIManager tratta come *toast* ogni
widget con quel campo. Risultato: i dialoghi venivano inseriti sotto Tascabile
(invisibili) e il tocco proseguiva fino al dialogo appena aperto, che si chiudeva.
Sul Kindle menu di download, cestino e ricerca sembravano non fare nulla.

La causa è corretta in `ui/app.lua` (metodo rinominato `notice`). Questo modulo resta
come difesa: aprire il dialogo al giro successivo del ciclo di UIManager garantisce
che il tocco che l'ha chiesto sia già concluso.
]]

local Present = {}

--- Mostra `widget` al prossimo giro di UIManager; `after(widget)` dopo l'apertura
-- (es. mostrare la tastiera). Restituisce subito il widget.
function Present.show(widget, after)
    local UIManager = require("ui/uimanager")
    UIManager:nextTick(function()
        -- full-screen windows (folders, QR): LibriMela's top drawer works there too
        if widget.covers_fullscreen then require("tascabile/ui/librimela").enable_top_drawer(widget) end
        UIManager:show(widget)
        if after then after(widget) end
    end)
    return widget
end

return Present
