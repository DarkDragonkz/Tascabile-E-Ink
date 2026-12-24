--[[--
Fogli d'azione, conferme e avvisi con un solo aspetto per finestra.

- **Dentro LibriMela** (UI Integration API ≥ 1.2, LibriMela 4.0.0-alpha.13 o più
  recente): i menu sono il foglio d'azioni di LibriMela (`api.menu`); conferme,
  campi di testo e avvisi restano i widget di KOReader, che LibriMela ridisegna
  con i suoi hook (`dialogs.lua`). Così un dialogo di Tascabile è uguale a uno di
  LibriMela.
- **Stile Mela senza LibriMela** (o con un LibriMela più vecchio): fogli costruiti
  qui, con le misure e i grigi di LibriMela (foglio in basso con «Annulla» a parte,
  avviso centrato con due pulsanti affiancati).
- I widget di KOReader restano solo come ripiego, se un foglio di LibriMela o
  di Mela non si può costruire. Dalla 0.40.0 non c'è più uno stile «nativo»
  (Scaffale e Indice sono stati tolti).

I campi di testo usano sempre InputDialog di KOReader (tastiera di sistema), con
gli stessi testi ovunque: titolo, suggerimento, «Annulla» e il verbo dell'azione.

I widget costruiti qui hanno gli stessi campi dei dialoghi di KOReader che
sostituiscono (`buttons`, `text`, `ok_callback`, `kind`), così il resto del
codice e le prove non cambiano.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local FrameContainer = require("ui/widget/container/framecontainer")
local UIManager = require("ui/uimanager")

local C = require("tascabile/ui/components")

local Screen = Device.screen

local Sheet = {}

--- La finestra di Tascabile aperta, se c'è (App:show / App:_teardown).
Sheet.window = nil

--- "librimela" o "mela" (vedi l'intestazione). I fogli di LibriMela
-- (UI API MINOR 6, `available()`) valgono sopra il lettore e nelle finestre che
-- hanno l'aspetto di LibriMela (agganciate o con lo stile «librimela»); una
-- finestra di Tascabile da sola, nel suo stile, ha anche i suoi fogli: un aspetto
-- solo per finestra.
function Sheet.mode()
    local LM = require("tascabile/ui/librimela")
    local w = Sheet.window
    if LM.blocks() and (not w or w.host == "librimela" or C.style.id == "librimela") then return "librimela" end
    return "mela"
end

-- ----------------------------------------------------------------- overlay --

--- Finestra trasparente a tutto schermo: disegna `card` in (ox, oy); un tocco fuori
-- dalla scheda chiude (se `dismissable`). Il tasto Indietro chiude sempre.
local Overlay = InputContainer:extend({
    name = "tascabile_sheet",
    modal = true,
    dismissable = true,
})

function Overlay:init()
    self.dimen = Geom:new({ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() })
    self.ges_events = {
        TapOutsideTascabile = { GestureRange:new({ ges = "tap", range = self.dimen }) },
    }
    if Device:hasKeys() then
        self.key_events = { CloseTascabile = { { Device.input.group.Back } } }
    end
    self[1] = self.card
end

function Overlay:getSize() return self.dimen end

function Overlay:paintTo(bb, x, y)
    self.card:paintTo(bb, x + (self.ox or 0), y + (self.oy or 0))
end

function Overlay:dismiss(run)
    if self.closed then return end
    self.closed = true
    UIManager:close(self, "ui")
    if run then run() end
    if self.on_close then self.on_close() end
end

function Overlay:onTapOutsideTascabile()
    if self.dismissable then self:dismiss(self.cancel_callback) end
    return true
end

function Overlay:onCloseTascabile()
    self:dismiss(self.cancel_callback)
    return true
end

-- the card swallows taps on its background (only its buttons act)
local function solid(card)
    local sz = card:getSize()
    return C.tap(card, function() end, function() end, sz.w, sz.h)
end

--- Tema dell'app, oppure (dal lettore, senza finestra di Tascabile) dalle impostazioni.
local function theme_for(opts)
    local theme = opts.theme or (opts.app and opts.app.theme)
    if theme then return theme end
    local s = opts.settings
    local Theme = require("tascabile/ui/theme")
    local Blitbuffer = require("ffi/blitbuffer")
    local color = Theme.use_color(s)
    return Theme.new("mela", color, Blitbuffer, Screen.night_mode and true or false)
end

-- ------------------------------------------------------------ action sheet --

--- Testo di una voce senza il «✓ » iniziale (la scelta attuale ha un segno a destra).
local function split_check(text)
    text = text or ""
    if text:sub(1, 4) == "✓ " then return text:sub(5), true end
    return text, false
end

--- Foglio d'azioni Mela: titolo grigio, voci centrate separate da un filo,
-- «Annulla» in una scheda a parte. nil se le voci non entrano nello schermo.
local function mela_sheet(theme, title, items, opts)
    local W, H = Screen:getWidth(), Screen:getHeight()
    local margin = C.px(12)
    local card_w = math.min(W - margin * 2, C.px(620))
    local rows_n = #items
    local row_h = C.px(54)
    local title_h = title and title ~= "" and C.px(56) or 0
    local cancel_h = C.px(56)
    local function total(rh) return title_h + rh * rows_n + C.px(10) + cancel_h + margin * 2 end
    while total(row_h) > H * 0.86 and row_h > C.px(42) do row_h = row_h - C.px(2) end
    if total(row_h) > H * 0.86 then return nil end

    local overlay
    -- 0.40.3: the content is the card minus its border (3 px on the Colorsoft), as wide
    -- as the card: KOReader's FrameContainer measures it from the content
    local border = math.max(1, C.px(1))
    local inner_w = card_w - 2 * border
    local lines = {}
    if title_h > 0 then
        lines[#lines + 1] = C.center(inner_w, title_h,
            C.text(theme, title, 15, { color = theme.text2, max_width = inner_w - C.px(40) }))
    end
    local buttons = {}
    for _, item in ipairs(items) do
        local label, checked = split_check(item.text)
        local enabled = item.enabled ~= false
        if #lines > 0 then lines[#lines + 1] = C.box(inner_w, 1, theme.separator) end
        local text = C.text(theme, label, 18, { bold = item.bold or checked,
            color = enabled and theme.text or theme.separator, max_width = inner_w - C.px(96) })
        local cell
        if checked then
            cell = C.overlap(inner_w, row_h, {
                C.center(inner_w, row_h, text),
                C.hgroup({ C.hspace(inner_w - C.px(44)), C.center(C.px(28), row_h, C.icon(theme, "check", C.px(24))) }),
            })
        else
            cell = C.center(inner_w, row_h, text)
        end
        local run = function()
            if enabled then overlay:dismiss(item.callback) end
        end
        lines[#lines + 1] = C.tap(cell, run, nil, inner_w, row_h)
        buttons[#buttons + 1] = { { text = item.text, enabled = enabled, callback = run } }
    end
    local function card(content, h)
        return FrameContainer:new({
            bordersize = border, color = theme.separator, padding = 0, margin = 0,
            radius = C.px(18), background = theme.bg, width = card_w, height = h, content,
        })
    end
    local main = card(C.vgroup(lines), nil)
    local cancel_label = C.text(theme, opts.cancel_text or "Annulla", 18, { bold = true, color = theme.text })
    local cancel = C.tap(card(C.center(inner_w, cancel_h - 2 * border, cancel_label), cancel_h),
        function() overlay:dismiss(opts.on_cancel) end, nil, card_w, cancel_h)
    local stack = C.vgroup({ solid(main), C.vspace(C.px(10)), cancel })
    local sz = stack:getSize()
    overlay = Overlay:new({
        card = stack, kind = "buttons", name = opts.name or "tascabile_sheet", title = title, buttons = buttons,
        ox = math.floor((W - sz.w) / 2), oy = H - sz.h - margin,
        cancel_callback = opts.on_cancel, on_close = opts.on_close,
    })
    return overlay
end

--- Voci per il foglio di LibriMela. Con la UI API 1.5 la scelta attuale («✓ » in
-- testa) diventa `checked = true`, con il segno di LibriMela (richiesta 12);
-- prima resta il «✓ » nel testo.
function Sheet.lm_items(items, checked_api)
    if not checked_api then return items end
    local out = {}
    for i, item in ipairs(items) do
        local label, checked = split_check(item.text)
        if checked then
            local copy = {}
            for k, v in pairs(item) do copy[k] = v end
            copy.text, copy.checked = label, true
            out[i] = copy
        else
            out[i] = item
        end
    end
    return out
end

--- Voci che un foglio mostra senza scorrere: quello Mela stringe le righe fino a
-- 42 px nell'86% dello schermo (la stessa misura vale per il dialogo di KOReader),
-- quello di LibriMela le tiene leggibili nell'80% (Actions.rowHeight); in
-- orizzontale entrano meno voci.
function Sheet.capacity(lm, has_title)
    local H = Screen:getHeight()
    if lm then return math.max(4, math.floor((H * 0.8 - C.px(120)) / C.px(40))) end
    local fixed = (has_title and C.px(56) or 0) + C.px(10) + C.px(56) + C.px(12) * 2
    return math.max(4, math.floor((H * 0.86 - fixed) / C.px(42)))
end

--- Un menu di azioni più lungo dello schermo non scorre e non nasconde voci: le
-- ultime passano a un secondo foglio, aperto dalla riga «Altre azioni (n)…». Solo per
-- i menu di azioni (`opts.split`): un elenco di scelte resta un elenco che scorre.
function Sheet.split(title, items, cap, opts)
    if #items <= cap then return items end
    local head, rest = {}, {}
    for i, item in ipairs(items) do
        if i < cap then head[#head + 1] = item else rest[#rest + 1] = item end
    end
    head[#head + 1] = { text = "Altre azioni (" .. #rest .. ")…", callback = function()
        Sheet.menu(title, rest, { app = opts.app, theme = opts.theme, settings = opts.settings, name = opts.name,
            split = true })
    end }
    return head
end

--- Menu di scelte. items = { { text, callback, enabled, icon, bold } … }.
-- opts: { app, theme, on_close, now, split } — `now`: mostra subito (non al giro dopo);
-- `split`: menu di azioni, le voci che non entrano vanno in «Altre azioni (n)…».
-- Restituisce il widget mostrato (o true per il foglio di LibriMela).
function Sheet.menu(title, items, opts)
    opts = opts or {}
    local mode = Sheet.mode()
    local LM = require("tascabile/ui/librimela")
    local api = LM.bricks_api()
    local lm = api and type(api.menu) == "function" and (mode == "librimela" or (opts.app and opts.app.host == "librimela"))
    -- action menus, also in KOReader's dialog: in landscape it scrolled
    -- and hid the last items. Lists of choices (31 genres) keep one scrolling list.
    if opts.split then
        items = Sheet.split(title, items, Sheet.capacity(lm, title and title ~= ""), opts)
    end
    if lm then
        UIManager:nextTick(function()
            -- T-01 (LM-020): the whole title. LibriMela's sheet keeps a short one in
            -- its title row and wraps a longer one in the card (Actions.splitTitle)
            local ok, sheet = pcall(api.menu, { title = title, items = Sheet.lm_items(items, LM.v15()), on_close = opts.on_close })
            if not (ok and sheet) then Sheet.native_menu(title, items, opts, true) end
        end)
        return true
    end
    if mode == "mela" then
        local sheet = mela_sheet(theme_for(opts), title, items, opts)
        if sheet then
            if opts.now then UIManager:show(sheet, "ui") return sheet end
            return require("tascabile/ui/present").show(sheet)
        end
    end
    return Sheet.native_menu(title, items, opts)
end

function Sheet.native_menu(title, items, opts, now)
    opts = opts or {}
    local ButtonDialog = require("ui/widget/buttondialog")
    local dialog
    local buttons = {}
    for _, item in ipairs(items) do
        buttons[#buttons + 1] = { {
            text = item.text,
            enabled = item.enabled ~= false,
            callback = function()
                UIManager:close(dialog)
                if item.callback then item.callback() end
            end,
        } }
    end
    dialog = ButtonDialog:new({ name = opts.name, title = title, title_align = "center", buttons = buttons })
    if opts.on_close then
        local on_close = dialog.onCloseWidget
        dialog.onCloseWidget = function(this, ...)
            opts.on_close()
            if on_close then return on_close(this, ...) end
        end
    end
    if now or opts.now then
        UIManager:show(dialog)
        return dialog
    end
    return require("tascabile/ui/present").show(dialog)
end

-- ------------------------------------------------------------------ alert --

--- Avviso Mela centrato: titolo in grassetto, testo, pulsanti affiancati sotto un filo.
-- buttons = { { text, callback, bold } … } (al massimo due affiancati, altrimenti in colonna).
local function mela_alert(theme, title, text, buttons, opts)
    local W, H = Screen:getWidth(), Screen:getHeight()
    local card_w = math.min(W - C.px(64), C.px(520))
    local border = math.max(1, C.px(1))
    local inner_w = card_w - 2 * border
    local overlay
    local lines = { C.vspace(C.px(22)) }
    if title and title ~= "" then
        lines[#lines + 1] = C.center(inner_w, C.px(30), C.text(theme, title, 19, { bold = true, max_width = inner_w - C.px(40) }))
        lines[#lines + 1] = C.vspace(C.px(6))
    end
    local bh = C.px(54)
    local scroll
    if text and text ~= "" then
        local tw = inner_w - C.px(48)
        local box = C.textbox(theme, text, tw, 17, { align = "center", color = title and theme.text2 or theme.text })
        -- the buttons always stay on screen (long release notes, landscape): beyond the
        -- room left by title, image and buttons the text scrolls inside the card
        local n = #buttons == 2 and 1 or #buttons
        local room = H - C.px(64) - C.px(22) - (title and title ~= "" and C.px(36) or 0) - C.px(20)
            - n * (bh + 1) - (opts.widget and (opts.widget:getSize().h + C.px(14)) or 0)
        room = math.max(C.px(120), room)
        if box:getSize().h > room then
            box:free()
            local ScrollTextWidget = require("ui/widget/scrolltextwidget")
            scroll = ScrollTextWidget:new({
                text = text, face = C.face(17), width = tw, height = room,
                fgcolor = title and theme.text2 or theme.text, bgcolor = theme.bg,
                alignment = "left", scroll_by_pan = true,
            })
            box = scroll
        end
        lines[#lines + 1] = C.center(inner_w, box:getSize().h, box)
    end
    if opts.widget then
        -- an image under the text (the QR code of a series)
        lines[#lines + 1] = C.vspace(C.px(14))
        lines[#lines + 1] = C.center(inner_w, opts.widget:getSize().h, opts.widget)
    end
    lines[#lines + 1] = C.vspace(C.px(20))
    if #buttons > 0 then
        lines[#lines + 1] = C.box(inner_w, 1, theme.separator)
        local function cell(b, w)
            local t = C.text(theme, b.text, 18, { bold = b.bold, color = theme.text, max_width = w - C.px(16) })
            return C.tap(C.center(w, bh, t), function() overlay:dismiss(b.callback) end, nil, w, bh)
        end
        if #buttons == 2 then
            local half = math.floor((inner_w - 1) / 2)
            lines[#lines + 1] = C.hgroup({ cell(buttons[1], half), C.box(1, bh, theme.separator), cell(buttons[2], inner_w - half - 1) })
        else
            for i, b in ipairs(buttons) do
                if i > 1 then lines[#lines + 1] = C.box(inner_w, 1, theme.separator) end
                lines[#lines + 1] = cell(b, inner_w)
            end
        end
    end
    local card = FrameContainer:new({
        bordersize = border, color = theme.separator, padding = 0, margin = 0,
        radius = C.px(18), background = theme.bg, width = card_w, C.vgroup(lines),
    })
    local sz = card:getSize()
    overlay = Overlay:new({
        card = solid(card), ox = math.floor((W - card_w) / 2), oy = math.floor((H - sz.h) / 2),
        cancel_callback = opts.on_cancel, dismissable = opts.dismissable ~= false,
    })
    if scroll then
        -- the scrolled text repaints inside this window
        scroll.dialog = overlay
        if scroll.text_widget then scroll.text_widget.dialog = overlay end
        overlay.scroll = scroll
    end
    return overlay
end

--- Avviso con più scelte in colonna e «Annulla» in fondo (un errore e le strade
-- per uscirne). buttons = { { text, callback, bold } … }. opts: { theme, app, settings }.
function Sheet.choice(title, text, buttons, opts)
    opts = opts or {}
    local list = {}
    for _, b in ipairs(buttons) do list[#list + 1] = b end
    list[#list + 1] = { text = "Annulla", bold = true, callback = opts.on_cancel }
    local alert = mela_alert(theme_for(opts), title, text, list, { on_cancel = opts.on_cancel })
    alert.kind, alert.text, alert.buttons_list = "choice", text, list
    alert.title = alert.title or title
    return require("tascabile/ui/present").show(alert)
end

--- Conferma: «Annulla» e il verbo dell'azione (`ok_text`). opts: { title, theme, app }.
function Sheet.confirm(text, ok_text, on_ok, opts)
    opts = opts or {}
    ok_text = ok_text or "OK"
    if Sheet.mode() == "librimela" then
        -- LibriMela 1.3: its confirm (KOReader's ConfirmBox drawn as an iOS alert)
        local lm = require("tascabile/ui/librimela").v13("confirm")
        local ok, box = pcall(function()
            return lm and lm.confirm({ title = opts.title, text = text, ok_label = ok_text,
                cancel_label = "Annulla", on_ok = on_ok, on_cancel = opts.on_cancel })
        end)
        if ok and box then
            box.kind, box.text, box.ok_text, box.ok_callback = box.kind or "confirm", box.text or text, ok_text, box.ok_callback or on_ok
            box.cancel_callback = box.cancel_callback or opts.on_cancel
            return box
        end
    end
    if Sheet.mode() == "mela" then
        local alert = mela_alert(theme_for(opts), opts.title, text, {
            { text = "Annulla", callback = opts.on_cancel },
            { text = ok_text, bold = true, callback = on_ok },
        }, { on_cancel = opts.on_cancel })
        alert.kind, alert.text, alert.ok_text, alert.ok_callback = "confirm", text, ok_text, on_ok
        alert.cancel_callback = opts.on_cancel
        return require("tascabile/ui/present").show(alert)
    end
    local ConfirmBox = require("ui/widget/confirmbox")
    return require("tascabile/ui/present").show(ConfirmBox:new({
        text = opts.title and (opts.title .. "\n\n" .. text) or text,
        ok_text = ok_text, cancel_text = "Annulla", ok_callback = on_ok, cancel_callback = opts.on_cancel,
    }))
end

--- Avviso. `timeout` (secondi): si chiude da solo, senza pulsante; senza: pulsante «OK».
function Sheet.message(text, timeout, opts)
    opts = opts or {}
    if Sheet.mode() == "librimela" then
        -- LibriMela 1.3: toast (closes by itself) or alert (until a tap)
        local LM = require("tascabile/ui/librimela")
        local lm = timeout and LM.v13("toast") or LM.v13("alert")
        local full = opts.title and (opts.title .. "\n\n" .. text) or text
        local ok, box = pcall(function()
            if not lm then return nil end
            if timeout then return lm.toast({ text = full, timeout = timeout }) end
            return lm.alert({ text = full })
        end)
        if ok and box then
            box.kind, box.text = box.kind or "info", box.text or full
            return box
        end
    end
    if Sheet.mode() == "mela" then
        local alert = mela_alert(theme_for(opts), opts.title, text,
            timeout and {} or { { text = "OK", bold = true } }, {})
        alert.kind, alert.text, alert.timeout = "info", text, timeout
        require("tascabile/ui/present").show(alert)
        if timeout then
            UIManager:scheduleIn(timeout, function() alert:dismiss() end)
        end
        return alert
    end
    local InfoMessage = require("ui/widget/infomessage")
    return require("tascabile/ui/present").show(InfoMessage:new({
        text = opts.title and (opts.title .. "\n\n" .. text) or text, timeout = timeout }))
end

--- A-8: avviso dopo un'azione fatta subito (S-03: nessuna conferma prima) con
-- «Annulla», che la disfa, e «OK». Si chiude da solo dopo `opts.timeout` secondi
-- (Sheet.UNDO_SECONDS); `opts.on_close` arriva sempre, una volta, a finestra chiusa
-- (dopo `on_undo` se è stato toccato «Annulla»). Sempre il foglio Mela: l'avviso
-- breve di LibriMela (toast) non ha pulsanti. opts: { theme, app, settings, timeout, on_close }.
Sheet.UNDO_SECONDS = 8
function Sheet.undo(text, on_undo, opts)
    opts = opts or {}
    local alert = mela_alert(theme_for(opts), nil, text, {
        { text = "Annulla", callback = on_undo },
        { text = "OK", bold = true },
    }, {})
    alert.kind, alert.text, alert.undo_callback = "undo", text, on_undo
    alert.on_close = opts.on_close
    -- the seconds count from the moment it is on screen
    require("tascabile/ui/present").show(alert, function()
        UIManager:scheduleIn(opts.timeout or Sheet.UNDO_SECONDS, function() alert:dismiss() end)
    end)
    return alert
end

--- Attesa con un solo pulsante «Annulla» (S-11): il tocco fuori dalla scheda non
-- annulla (prima bastava toccare lo schermo); il tasto Indietro sì. `text_of()` dà il
-- testo, riletto ogni `opts.every` secondi (2): cambiato, si ridisegna solo la scheda;
-- un secondo valore (0..1) è quanto è fatto: una barra sotto il testo (X-2).
-- opts: { on_cancel, cancel_text (invece di «Annulla»), after (dopo l'apertura), every,
-- on_tick (a ogni giro, prima di rileggere il testo), check (secondi tra due on_tick,
-- se più spesso di `every`), theme, app, settings }.
-- Restituisce la finestra: `poll()` rilegge il testo, `cancel()` è «Annulla».
function Sheet.wait(title, text_of, opts)
    opts = opts or {}
    local theme = theme_for(opts)
    local function build(text, fraction)
        return mela_alert(theme, title, text, { { text = opts.cancel_text or "Annulla", bold = true, callback = opts.on_cancel } },
            { on_cancel = opts.on_cancel, dismissable = false,
              widget = fraction and C.progress(theme, C.px(300), C.px(10), fraction) or nil })
    end
    local first, done = text_of()
    local alert = build(first, done)
    alert.kind, alert.title, alert.text, alert.text_of = "wait", title, first, text_of
    function alert:poll()
        if self.closed then return end
        local text, fraction = text_of()
        if text == self.text then return end
        local fresh = build(text, fraction)
        -- the new card's «Annulla» acts on this window, the one on screen
        fresh.dismiss = function(_, run) return self:dismiss(run) end
        local before = self.card:getSize()
        local x0, y0 = self.ox, self.oy
        local x1, y1 = x0 + before.w, y0 + before.h
        self.card, self.ox, self.oy, self.text = fresh.card, fresh.ox, fresh.oy, text
        self[1] = self.card
        local sz = self.card:getSize()
        -- the old card and the new one (a shorter text leaves nothing behind)
        x0, y0 = math.min(x0, self.ox), math.min(y0, self.oy)
        x1, y1 = math.max(x1, self.ox + sz.w), math.max(y1, self.oy + sz.h)
        local area = Geom:new({ x = x0, y = y0, w = x1 - x0, h = y1 - y0 })
        UIManager:setDirty(self, function() return "ui", area end)
    end
    function alert:cancel() self:dismiss(opts.on_cancel) end
    local every = opts.every or 2
    -- on_tick may run more often than the text is read again: a check costs nothing on
    -- screen, a new text is a refresh of the card
    local step = math.min(opts.check or every, every)
    local waited = 0
    local function tick()
        if alert.closed then return end
        -- T-7: what is waited for may be here already (it closes this window)
        if opts.on_tick then opts.on_tick() end
        if alert.closed then return end
        waited = waited + step
        if waited >= every - 0.001 then
            waited = 0
            alert:poll()
        end
        UIManager:scheduleIn(step, tick)
    end
    return require("tascabile/ui/present").show(alert, function()
        UIManager:scheduleIn(step, tick)
        if opts.after then opts.after(alert) end
    end)
end

--- Codice QR di un indirizzo (§30): nella finestra di Tascabile o di LibriMela
-- (titolo, indirizzo, codice, «Chiudi»); senza QRWidget il QRMessage di KOReader.
function Sheet.qr(title, text, opts)
    opts = opts or {}
    local ok, QRWidget = pcall(require, "ui/widget/qrwidget")
    if ok and QRWidget then
        local size = math.min(C.px(320), math.floor(Screen:getWidth() * 0.5))
        local qr = QRWidget:new({ text = text, width = size, height = size })
        local alert = mela_alert(theme_for(opts), title, text, { { text = "Chiudi", bold = true } }, { widget = qr })
        alert.kind, alert.text = "qr", text
        return require("tascabile/ui/present").show(alert)
    end
    local QRMessage = require("ui/widget/qrmessage")
    local size = math.floor(Screen:getWidth() * 0.7)
    return require("tascabile/ui/present").show(QRMessage:new({ text = text, width = size, height = size }))
end

--- Campo di testo (InputDialog di KOReader, ridisegnato da LibriMela quando è attivo).
-- opts: { value, hint, number, password, description }.
function Sheet.input(title, ok_text, on_ok, opts)
    opts = opts or {}
    if Sheet.mode() == "librimela" and not opts.password and not opts.description then
        -- LibriMela 1.3: its text field (InputDialog with the keyboard open)
        local lm = require("tascabile/ui/librimela").v13("input")
        local ok, box = pcall(function()
            return lm and lm.input({ title = title, text = opts.value or "", hint = opts.hint,
                ok_label = ok_text or "OK", cancel_label = "Annulla",
                input_type = opts.number and "number" or nil, on_done = on_ok })
        end)
        if ok and box then
            box.kind = box.kind or "input"
            return box
        end
    end
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    dialog = InputDialog:new({
        title = title,
        input = opts.value or "",
        input_hint = opts.hint,
        description = opts.description,
        input_type = opts.number and "number" or nil,
        text_type = opts.password and "password" or nil,
        buttons = { {
            { text = "Annulla", id = "close", callback = function() UIManager:close(dialog) end },
            { text = ok_text or "OK", is_enter_default = true, callback = function()
                local value = dialog:getInputText()
                UIManager:close(dialog)
                on_ok(value)
            end },
        } },
    })
    return require("tascabile/ui/present").show(dialog, function(d) d:onShowKeyboard() end)
end

Sheet._Overlay = Overlay
return Sheet
