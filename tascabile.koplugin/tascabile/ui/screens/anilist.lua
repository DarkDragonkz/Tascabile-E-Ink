--[[--
Account AniList (mockup «Accesso» approvato l'08/12/2026).

Accesso: il file `anilist.txt` nella cartella di Tascabile, letto e cancellato
all'apertura. (L'accesso con il codice QR, che chiedeva al Network Gateway strade che
nessun gateway ha, è stato tolto nella 0.37.5.)

Con l'accesso fatto: utente, «Sincronizza ora», «Importa dalla lista» (In lettura,
Da leggere, In pausa: italiano prima), serie collegate, «Esci dall'account».
]]

local C = require("tascabile/ui/components")
local logger = require("logger")
local Logos = require("tascabile/ui/logos")

local Account = {}
Account.__index = Account

function Account.new(app)
    return setmetatable({ app = app, title = "AniList", page = 1 }, Account)
end

function Account:top_bar()
    return { title = "AniList" }
end

function Account:on_enter()
    self.app.ctx:check_anilist_file(self.app)
    local tracker = self.app.ctx.tracker
    if not self.listener then
        self.listener = function() self.app:refresh_soon(self) end
        tracker:on_change(self.listener)
    end
end

--- Ritorno dalla lettura (TS-UI-08): di nuovo il listener.
function Account:on_restore()
    self.left = nil
    if not self.listener then
        self.listener = function() self.app:refresh_soon(self) end
        self.app.ctx.tracker:on_change(self.listener)
    end
end

function Account:on_leave()
    self.left = true
    if self.listener then self.app.ctx.tracker:off_change(self.listener) self.listener = nil end
end

--- S-03: the series' links and the queue stay (al prossimo accesso riprendono): at once.
function Account:logout()
    local app, tracker = self.app, self.app.ctx.tracker
    local ok, err = tracker.account:clear()
    if ok then
        app:notice("Uscito da AniList: collegamenti e coda restano")
    else
        logger.warn("Tascabile: uscita da AniList non riuscita:", err)
        app:notice("Uscita da AniList non riuscita: " .. tostring(err or "errore"))
    end
    app:refresh()
end

function Account:tracked_count()
    local n = 0
    local lib = self.app.ctx.library
    for key, e in pairs(lib.data.series) do
        if e.tracking and not lib:is_secondary(key) then n = n + 1 end
    end
    return n
end

function Account:import()
    require("tascabile/core/anilist_import").start(self.app)
end

function Account:build(w, h)
    local app, theme = self.app, self.app.theme
    local tracker = app.ctx.tracker
    local account = tracker.account
    local inner = C.group_inner_w(w)
    local blocks = {}
    local user = account:user()
    local logged = account:logged_in()
    local head_sub
    if logged then
        head_sub = user and user.name and ("Collegato come " .. user.name) or "Collegato"
    elseif account:token() then
        head_sub = "AniList non accetta più l'accesso: collegati di nuovo"
    else
        head_sub = "Collega il tuo account"
    end
    blocks[#blocks + 1] = C.vgroup({ C.vspace(C.px(8)), C.group(theme, w, { C.row(theme, inner, {
        title = "AniList", subtitle = head_sub, bold = true, chevron = false,
        leading = Logos.widget(theme, "anilist", 34), leading_w = C.px(48), height = C.px(68),
    }) }, { no_top = true }) })

    if not logged then
        local rows = {
            C.row(theme, inner, { title = "Collega con il file anilist.txt", bold = true,
                subtitle = "Copia il token nella cartella di Tascabile; viene letto e cancellato",
                callback = function() self:show_file_help() end }),
        }
        blocks[#blocks + 1] = C.vgroup({ C.group_header(theme, w, "Accesso"), C.group(theme, w, rows) })
    else
        local rows = {
            C.row(theme, inner, { title = "Sincronizza ora", subtitle = tracker.last_error or "Lista letta all'apertura di Tascabile",
                callback = function()
                    app:online(function() tracker:pull({ force = true }) app:notice("Sincronizzazione avviata") end)
                end }),
            C.row(theme, inner, { title = "Importa dalla lista", subtitle = "In lettura, Da leggere, In pausa · italiano prima",
                callback = function() self:import() end }),
            C.row(theme, inner, { title = "Serie collegate", subtitle = "Solo manga · anche fuori dalla Libreria",
                right = tostring(self:tracked_count()), chevron = false }),
        }
        local queued = tracker:queue_size()
        if queued > 0 then
            rows[#rows + 1] = C.row(theme, inner, { title = "Invii in coda", right = tostring(queued), chevron = false,
                subtitle = "Partono appena c'è rete" })
        end
        blocks[#blocks + 1] = C.vgroup({ C.group_header(theme, w, "Account"), C.group(theme, w, rows) })
    end
    -- 0.40.0: the manga the last import did not add (before, from the summary in
    -- Tascabile's Libreria, now gone); added later by hand = no longer counted
    local last = tracker.data and tracker.data.last_import
    if type(last) == "table" then
        local left = require("tascabile/core/anilist_import").skipped(last, app.ctx.library)
        local n = #left.missing + #left.unreachable
        if n > 0 then
            blocks[#blocks + 1] = C.vgroup({ C.group_header(theme, w, "Importazione"), C.group(theme, w, {
                C.row(theme, inner, { title = "Non aggiunti", subtitle = "Dall'ultima importazione: da cercare a mano",
                    right = tostring(n), callback = function()
                        app:push(require("tascabile/ui/screens/import_missing").new(app)) end }),
            }) })
        end
    end
    blocks[#blocks + 1] = C.vgroup({ C.group_header(theme, w, "Dopo il collegamento"), C.group(theme, w, {
        C.row(theme, inner, { title = "Capitoli letti", subtitle = "A fine capitolo; tornare indietro chiede conferma", chevron = false }),
        C.row(theme, inner, { title = "Stati di lettura", subtitle = "Nei due sensi, con la stessa regola", chevron = false }),
        C.row(theme, inner, { title = "In conflitto", subtitle = "Vince il più avanti; rileggere non cambia nulla", chevron = false }),
    }) })
    if logged or account:token() then
        blocks[#blocks + 1] = C.group(theme, w, { C.row(theme, inner, { title = "Esci dall'account",
            subtitle = "Il token si cancella da questo Kindle", callback = function() self:logout() end }) })
    end
    return C.block_pages(theme, w, h, blocks, self, function(pg) self.page = pg app:refresh("page") end)
end

function Account:show_file_help()
    self.app:alert("1. Sul telefono o sul PC accedi ad AniList e crea un token (Impostazioni › Sviluppatori, client con "
        .. "indirizzo di ritorno https://anilist.co/api/v2/oauth/pin).\n"
        .. "2. Salva il token in un file anilist.txt (una riga sola, oppure token=…).\n"
        .. "3. Copia il file in koreader/settings/tascabile/ con il cavo USB.\n"
        .. "4. Riapri Tascabile: il file viene letto e subito cancellato.", "File anilist.txt")
end

return Account
