--[[--
Account AniList (mockup «Accesso» approvato l'08/12/2026).

Accesso:
- con il Network Gateway: un codice QR da inquadrare con il telefono; si accede ad
  AniList, si approva Tascabile e il Kindle si collega da solo (il gateway passa il
  token una volta sola, network/gateway.lua);
- senza gateway (o con un gateway che non ha ancora questa funzione): il file
  `anilist.txt` nella cartella di Tascabile, letto e cancellato all'apertura.

Con l'accesso fatto: utente, «Sincronizza ora», «Importa dalla lista» (In lettura,
Da leggere, In pausa: italiano prima), serie collegate, «Esci dall'account».
]]

local AniList = require("tascabile/network/anilist")
local C = require("tascabile/ui/components")
local Logos = require("tascabile/ui/logos")

local Account = {}
Account.__index = Account

Account.POLL_SECONDS = 4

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

--- Ritorno dalla lettura (TS-UI-08): di nuovo il listener, e l'attesa del codice QR.
function Account:on_restore()
    self.left = nil
    if not self.listener then
        self.listener = function() self.app:refresh_soon(self) end
        self.app.ctx.tracker:on_change(self.listener)
    end
    if self.qr and self.qr.state == "waiting" then self:poll_later() end
    -- a request in flight was cancelled with the window
    if self.qr and self.qr.state == "asking" then self.qr = nil end
end

function Account:on_leave()
    self.left = true
    if self.listener then self.app.ctx.tracker:off_change(self.listener) self.listener = nil end
    self:stop_poll()
end

function Account:stop_poll()
    if self.poll_fn then
        local ok, UIManager = pcall(require, "ui/uimanager")
        if ok and UIManager.unschedule then UIManager:unschedule(self.poll_fn) end
        self.poll_fn = nil
    end
end

--- Codice QR dal Network Gateway.
function Account:start_qr()
    local app = self.app
    local gateway = app.ctx.gateway
    if not gateway then
        self.qr = { state = "error", message = "Nessun Network Gateway impostato: usa il file anilist.txt." }
        return app:refresh()
    end
    local token = {}
    self.qr_token = token
    self.qr = { state = "asking" }
    app:refresh()
    app:online(function()
        -- revisione della 0.35.0: the Wi-Fi came on after the offline notice
        if self.qr_token ~= token then return end
        self.qr_token = nil
        if not (self.qr and self.qr.state == "asking") then
            self.qr = { state = "asking" }
            app:refresh_if_current(self)
        end
        app:task(self, function() return gateway:anilist_login() end, function(res, err)
            if not res then
                self.qr = { state = "error", message = C.error_title(err) }
            else
                self.qr = { state = "waiting", code = res.code, url = res.url, expires = os.time() + (res.expires_in or 600) }
                self:poll_later()
            end
            app:refresh_if_current(self)
        end)
    end, function(err)
        self.qr = { state = "error", message = C.error_title(err) }
        app:refresh_if_current(self) -- TS-UI-03
    end)
end

function Account:poll_later()
    self:stop_poll()
    local ok, UIManager = pcall(require, "ui/uimanager")
    if not (ok and UIManager.scheduleIn) then return end
    self.poll_fn = function()
        self.poll_fn = nil
        self:poll()
    end
    UIManager:scheduleIn(Account.POLL_SECONDS, self.poll_fn)
end

function Account:poll()
    local app = self.app
    local qr = self.qr
    if self.left or not qr or qr.state ~= "waiting" then return end
    if os.time() > qr.expires then
        self.qr = { state = "expired" }
        return app:refresh_if_current(self)
    end
    local gateway = app.ctx.gateway
    if not gateway then return end
    app:task(self, function() return gateway:anilist_poll(qr.code) end, function(res, err)
        if self.left then return end
        if not res then
            -- a lost answer is not the end: try again until the code expires
            self.qr.last_error = C.error_title(err)
            return self:poll_later()
        end
        if res.status == "pending" then return self:poll_later() end
        if res.status == "expired" then
            self.qr = { state = "expired" }
            return app:refresh_if_current(self)
        end
        self:logged(res.token)
    end)
end

--- Token arrivato: si salva (mai mostrato) e si legge subito la lista.
function Account:logged(token)
    local app, tracker = self.app, self.app.ctx.tracker
    if not AniList.valid_token(token) then
        self.qr = { state = "error", message = "Il token ricevuto non è valido." }
        return app:refresh_if_current(self)
    end
    tracker.account:set_token(token, nil)
    tracker.data.pulled_at = nil
    self.qr = nil
    app:notice("AniList collegato")
    tracker:pull({ force = true })
    app:refresh_if_current(self)
end

function Account:confirm_logout()
    local app, tracker = self.app, self.app.ctx.tracker
    app:confirm("Uscire dall'account AniList?\nIl token si cancella da questo Kindle. I collegamenti delle serie e la coda restano: al prossimo accesso riprendono.",
        "Esci", function()
            tracker.account:clear()
            app:refresh()
        end, { title = "Esci da AniList" })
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

function Account:qr_block(w)
    local theme = self.app.theme
    local qr = self.qr
    local items = {}
    if qr and qr.state == "waiting" then
        local size = math.min(C.px(280), math.floor(w * 0.45))
        local ok, QRWidget = pcall(require, "ui/widget/qrwidget")
        if ok and QRWidget then
            items[#items + 1] = C.center(w, size + C.px(16), QRWidget:new({ text = qr.url, width = size, height = size }))
        else
            items[#items + 1] = C.center(w, C.px(50), C.button(theme, "Mostra il codice QR", math.floor(w / 2), function()
                require("tascabile/ui/sheet").qr("Accesso ad AniList", qr.url, { app = self.app })
            end))
        end
        local left = math.max(0, qr.expires - os.time())
        items[#items + 1] = C.center(w, C.px(30), C.text(theme, "Codice: " .. qr.code .. " · scade tra "
            .. string.format("%d:%02d", math.floor(left / 60), left % 60), 16, { bold = true }))
        items[#items + 1] = C.note(theme, w, "1. Inquadra il codice con il telefono.  2. Accedi ad AniList e approva Tascabile.  "
            .. "3. Il Kindle si collega da solo." .. (qr.last_error and ("\n" .. qr.last_error) or ""))
    elseif qr and qr.state == "asking" then
        items[#items + 1] = C.note(theme, w, "Chiedo il codice al Network Gateway…")
    elseif qr and (qr.state == "error" or qr.state == "expired") then
        items[#items + 1] = C.note(theme, w, qr.state == "expired" and "Il codice è scaduto." or qr.message)
    end
    return C.vgroup(items)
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
    }) }) })

    if not logged then
        local rows = {
            C.row(theme, inner, { title = "Accedi con il codice QR", subtitle = "Passa dal tuo Network Gateway",
                bold = true, callback = function() self:start_qr() end }),
            C.row(theme, inner, { title = "Senza gateway: file anilist.txt",
                subtitle = "Copia il token nella cartella di Tascabile; viene letto e cancellato",
                callback = function() self:show_file_help() end }),
        }
        blocks[#blocks + 1] = C.vgroup({ C.group_header(theme, w, "Accesso"), C.group(theme, w, rows) })
        blocks[#blocks + 1] = self:qr_block(w)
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
    blocks[#blocks + 1] = C.vgroup({ C.group_header(theme, w, "Dopo il collegamento"), C.group(theme, w, {
        C.row(theme, inner, { title = "Capitoli letti", subtitle = "A fine capitolo; tornare indietro chiede conferma", chevron = false }),
        C.row(theme, inner, { title = "Stati di lettura", subtitle = "Nei due sensi, con la stessa regola", chevron = false }),
        C.row(theme, inner, { title = "In conflitto", subtitle = "Vince il più avanti; rileggere non cambia nulla", chevron = false }),
    }) })
    if logged or account:token() then
        blocks[#blocks + 1] = C.group(theme, w, { C.row(theme, inner, { title = "Esci dall'account",
            subtitle = "Il token si cancella da questo Kindle", callback = function() self:confirm_logout() end }) })
    end
    return C.block_pages(theme, w, h, blocks, self, function(pg) self.page = pg app:refresh("flip") end)
end

function Account:show_file_help()
    self.app:alert("1. Sul telefono o sul PC accedi ad AniList e crea un token (Impostazioni › Sviluppatori, client con "
        .. "indirizzo di ritorno https://anilist.co/api/v2/oauth/pin).\n"
        .. "2. Salva il token in un file anilist.txt (una riga sola, oppure token=…).\n"
        .. "3. Copia il file in koreader/settings/tascabile/ con il cavo USB.\n"
        .. "4. Riapri Tascabile: il file viene letto e subito cancellato.", "File anilist.txt")
end

return Account
