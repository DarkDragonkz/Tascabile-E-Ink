--[[--
Download: coda (in corso, in attesa, errori) con pausa, ripresa, nuovo
tentativo, annullamento e svuotamento, più le serie sul dispositivo e lo spazio
occupato. Le azioni massive confermano numero e spazio (ui/bulk.lua, N-08).
]]

local Bulk = require("tascabile/ui/bulk")
local C = require("tascabile/ui/components")
local Grid = require("tascabile/ui/grid")
local text = require("tascabile/util/text")

local Downloads = {}
Downloads.__index = Downloads

function Downloads.new(app)
    return setmetatable({ app = app, title = "Download", page = 1 }, Downloads)
end

-- The queue listener lives only while the screen is in a stack (App calls on_enter /
-- on_leave exactly once each), so creating a Downloads object for delete_read()
-- leaves nothing behind.
function Downloads:on_enter()
    if self.listener then return end
    -- files deleted outside Tascabile stop counting (N-06)
    -- a failure must not keep the screen from opening, but it goes to KOReader's log
    local ok, err = pcall(function() if self.app.ctx.library:verify_files() > 0 then self.app.ctx.library:save() end end)
    if not ok then
        local has_logger, logger = pcall(require, "logger")
        if has_logger and logger then logger.warn("Tascabile: verifica dei file non riuscita:", err) end
    end
    self.space = nil
    self.listener = self.app.ctx.queue:on_change(function(event)
        -- the space used changes only when files come or go, not at every page
        local t = event and event.type
        if t == "done" or t == "delete" or t == "clear" then self.space = nil end
        self:patch_soon()
    end)
end

--- Ritorno dalla lettura (App:restore): di nuovo in ascolto della coda.
function Downloads:on_restore()
    self:on_enter()
end

function Downloads:on_leave()
    if self.listener then
        self.app.ctx.queue:off_change(self.listener)
        self.listener = nil
    end
end

--- In alto solo «Libera spazio» (cestino): pausa e ripresa sono nella pagina, una
-- volta sola.
function Downloads:top_bar()
    local n = #self.app.ctx.queue:jobs()
    return {
        title = "Download",
        trailing = n > 0 and (text.thousands(n) .. (n == 1 and " elemento" or " elementi")) or nil,
        -- B-4 (0.46.0): the trash says what it does
        actions = { { icon = "delete", label = "Libera spazio", callback = function() self:delete_read() end } },
    }
end

--- Spazio occupato dai file di Tascabile (download e cache; i file importati sono
-- dell'utente e non contano), calcolato una volta e di nuovo solo quando i file cambiano.
function Downloads:space_used()
    if not self.space then
        local q = self.app.ctx.queue
        local _, dl = q:downloads_size(nil)
        local _, cache = q:cache_size()
        self.space = { downloads = dl, cache = cache, total = dl + cache }
    end
    return self.space
end

--- Liberare spazio: download già letti, tutti i download, cache (N-08: tre cose
-- diverse, con numero e spazio nella conferma). I progressi restano sempre.
function Downloads:delete_read()
    local app, lib, q = self.app, self.app.ctx.library, self.app.ctx.queue
    local function is_read(key, id) return lib:is_read(key, id) end
    local n, n_bytes = q:downloads_size(nil, is_read)
    local all_n, all_bytes = q:downloads_size(nil)
    local cache_n, cache_bytes = q:cache_size()
    app:menu("Libera spazio", {
        { text = "Capitoli già letti (" .. n .. " · " .. text.bytes(n_bytes) .. ")", enabled = n > 0, callback = function()
            Bulk.delete_downloads(app, nil, is_read, n == 1 and "capitolo già letto" or "capitoli già letti")
        end },
        { text = "Tutti i capitoli scaricati (" .. all_n .. " · " .. text.bytes(all_bytes) .. ")", enabled = all_n > 0, callback = function()
            Bulk.delete_downloads(app, nil, nil)
        end },
        { text = "Cache della lettura online (" .. cache_n .. " · " .. text.bytes(cache_bytes) .. ")", enabled = cache_n > 0, callback = function()
            Bulk.clear_cache(app)
        end },
        { text = "Serie sul dispositivo…", callback = function() self:open_device() end },
    })
end

function Downloads:open_device(kind)
    self.app:push(require("tascabile/ui/screens/device").new(self.app, kind))
end

--- Menu di un capitolo della coda. «Riprova» rimette in coda solo lui: con la coda
-- in pausa resta in attesa (prima riprendeva tutta la coda, come N-07).
function Downloads:job_menu(job, title, entry)
    local app, q = self.app, self.app.ctx.queue
    app:menu(title, {
        { text = "Riprova", enabled = job.state == "failed", callback = function()
            q:enqueue(job.key, { job.chapter })
            if q.paused then app:notice("Di nuovo in coda (coda in pausa: riprendila per scaricarlo)", 3) end
            app:refresh()
        end },
        { text = job.state == "failed" and "Togli dalla coda" or "Annulla", callback = function() q:cancel(job.key, job.chapter) app:refresh() end },
        { text = "Apri la serie", enabled = entry ~= nil, callback = function() app:open_series(entry) end },
    })
end

--- Righe della coda: titolo breve, stato vero (§27). Pagine solo dove un file di
-- avanzamento le ha contate: in corso, oppure interrotto dalla pausa o da un errore.
function Downloads:rows()
    local app = self.app
    local ctx, q = app.ctx, app.ctx.queue
    local Resume = require("tascabile/ui/resume")
    local rows = {}
    local focus, focus_p = q:focus()
    for _, job in ipairs(q:jobs()) do
        local entry = ctx.library:get(job.key)
        local ch = entry and ctx.library:find_chapter(job.key, job.chapter)
        local series = entry and entry.title or job.key
        local label = ch and ch.label or tostring(job.chapter)
        local title = series .. " · " .. Resume.short_label(label)
        local p = (job == focus) and focus_p or job.partial
        local pages = p and p.total and (text.thousands(p.done) .. " di " .. text.thousands(p.total) .. " pagine") or nil
        local right, subtitle, icon
        if job.state == "running" then
            right = job.temporary and "Lettura online" or "In download"
            subtitle = pages or "Avvio…"
            icon = "download"
        elseif job.state == "failed" then
            right = "Non riuscito"
            subtitle = job.error
            icon = "warning"
        elseif job.partial then
            -- interrupted with pages on the device: paused, not just waiting
            right = q.paused and not job.interactive and "In pausa" or "In coda"
            subtitle = pages
            icon = right == "In pausa" and "pause" or "clock"
        else
            right = "In coda"
            subtitle = "Non avviato"
            icon = "clock"
        end
        rows[#rows + 1] = { title = title, full_title = series .. " · " .. text.chapter_label(label), subtitle = subtitle,
            right = right, icon = icon, failed = job.state == "failed", running = job.state == "running", job = job,
            live = job == focus,
            callback = function() self:job_menu(job, title, entry) end }
    end
    return rows
end

--- Quello che una riga della coda mostra: cambiato, la riga si ridisegna.
local function row_print(r)
    return table.concat({ r.title or "", r.subtitle or "", r.right or "", r.icon or "", tostring(r.live and r.running) }, "\1")
end

--- S-11: dopo un cambio in coda (raggruppati come App:refresh_soon) si ridisegnano
-- solo le righe cambiate e la scheda di stato. Se cambia la lista della pagina
-- (un capitolo entra o esce, le pagine, lo spazio sul dispositivo) si ricostruisce tutto.
function Downloads:patch_soon()
    if self.patch_pending then return end
    local ok, UIManager = pcall(require, "ui/uimanager")
    if not ok or not UIManager.scheduleIn then return self.app:refresh_soon(self) end
    self.patch_pending = true
    UIManager:scheduleIn(0.8, function()
        self.patch_pending = false
        self:patch()
    end)
end

function Downloads:patch()
    local app = self.app
    if app.closed or not self.listener or app:current() ~= self then return end
    local rows = self:rows()
    local shown = self.shown_rows
    local start = shown and (self.page - 1) * (self.per or 0)
    local same = shown and self.space ~= nil and self.live and #rows == self.n_rows and #rows > 0
    if same then
        for i, old in ipairs(shown) do
            if rows[start + i] == nil or rows[start + i].job ~= old.row.job then same = false break end
        end
    end
    if not same then return app:refresh() end
    local changed = {}
    for i, old in ipairs(shown) do
        local r = rows[start + i]
        if row_print(r) ~= old.print then
            old.row, old.print = r, row_print(r)
            if not old.live:update() then return app:refresh() end
            changed[#changed + 1] = old.live
        end
    end
    if not self.live:update() then return app:refresh() end
    -- the top bar counts the elements: the same number here
    app:refresh_region(self.live)
    for _, live in ipairs(changed) do app:refresh_region(live) end
end

function Downloads:on_page(delta)
    local target = self.page + delta
    if target >= 1 and target <= (self.pages or 1) then
        self.page = target
        self.app:refresh("page")
    end
end

--- Gestione della coda (N-08): riprovare o togliere i non riusciti, svuotarla.
-- Ogni azione massiva conferma numero e conseguenze (ui/bulk.lua).
function Downloads:queue_menu()
    local app, q = self.app, self.app.ctx.queue
    local n, failed = #q:jobs(), q:failed_count()
    app:menu("Coda dei download", {
        { text = "Riprova i non riusciti (" .. failed .. ")", enabled = failed > 0, callback = function() Bulk.retry_failed(app) end },
        { text = "Togli i non riusciti (" .. failed .. ")", enabled = failed > 0, callback = function() Bulk.remove_failed(app) end },
        { text = "Svuota la coda (" .. n .. ")", enabled = n > 0, callback = function() Bulk.clear_queue(app) end },
    })
end

-- il capitolo in corso, se è dell'utente (non quello che Tascabile prepara da solo, T-8)
local function running(q)
    return q.current and not (q.current.job and q.current.job.prefetch) and q.current or nil
end

--- Scheda di stato (mockup 03): stato della coda; il capitolo in corso o interrotto
-- con percentuale, barra e pagine solo se contate; «N in attesa»; «Riprendi
-- coda»/«Metti in pausa» e «Gestisci coda». Ricostruita da sola durante il download.
function Downloads:status_card(w, rows)
    local app, theme = self.app, self.app.theme
    local q = app.ctx.queue
    local pad = C.px(16)
    local text_w = w - pad * 2
    local failed, waiting = 0, 0
    local focus, p = q:focus()
    local focus_row
    for _, r in ipairs(rows) do
        if r.failed then failed = failed + 1
        elseif r.job == focus then focus_row = r
        else waiting = waiting + 1 end
    end
    local state
    if #rows == 0 then state = "Nessun download in corso"
    elseif q.paused then state = "Coda in pausa"
    elseif q.waiting and not q.current then
        state = q.waiting.gateway and "In attesa del Network Gateway"
            or (q.waiting.network or not q.waiting.name) and "In attesa della rete"
            or "In attesa della fonte"
    elseif running(q) then state = q.current.job.temporary and "Preparazione per la lettura" or "In download"
    elseif failed == #rows then state = failed == 1 and "Download non riuscito" or "Download non riusciti"
    else state = "In attesa" end
    local function line(left, right)
        local r = right and right ~= "" and C.text(theme, right, 14, { color = theme.text2 })
        local rw = r and r:getSize().w or 0
        local l = C.text(theme, left, 14, { color = theme.text2, max_width = text_w - rw - C.px(8) })
        return C.hgroup({ C.hspace(pad), C.left(text_w - rw, l:getSize().h, l), r or C.hspace(0) })
    end
    local others = {}
    local overall = q.overall and q:overall()
    if overall and overall.total > 1 and focus_row and not focus_row.job.temporary then
        others[#others + 1] = "capitolo " .. text.thousands(math.min(overall.done + 1, overall.total))
            .. " di " .. text.thousands(overall.total)
    end
    if waiting > 0 then others[#others + 1] = text.thousands(waiting) .. " in attesa" end
    if failed > 0 then others[#others + 1] = failed .. (failed == 1 and " non riuscito" or " non riusciti") end
    -- 0.45.0 («Mela × giornale»): with a chapter under way the state is a small-caps
    -- label over the chapter (serif) and its big percentage, like «Continua a leggere»
    local lines = { C.vspace(C.px(14)) }
    if focus_row then
        lines[#lines + 1] = C.hgroup({ C.hspace(pad), C.label_text(theme, C.upper(state), 12, { max_width = text_w }) })
    else
        lines[#lines + 1] = C.hgroup({ C.hspace(pad), C.text(theme, state, 20, { bold = true, max_width = text_w }) })
    end
    local function minutes(at)
        local mins = math.max(1, math.ceil(((at or 0) - os.time()) / 60))
        return mins .. (mins == 1 and " minuto" or " minuti")
    end
    if q.waiting and not q.current and not q.paused and #rows > 0 then
        local why = q.waiting.gateway and "Il Network Gateway non risponde."
            or (q.waiting.network or not q.waiting.name) and "Connessione assente."
            or (q.waiting.name .. " non risponde.")
        lines[#lines + 1] = C.vspace(C.px(4))
        lines[#lines + 1] = C.hgroup({ C.hspace(pad), C.textbox(theme, why .. " Le pagine già scaricate restano; "
            .. "nuovo tentativo tra " .. minutes(q.waiting.retry_at) .. " o al ritorno della rete.",
            text_w, 14, { color = theme.text2, bg = theme.surface or theme.bg }) })
    elseif running(q) and not q.paused and q.blocked then
        -- another source stopped while this one goes on: say which and when it retries
        for _, b in ipairs(q:blocked()) do
            if b.scope ~= "network" then
                lines[#lines + 1] = C.vspace(C.px(4))
                lines[#lines + 1] = C.hgroup({ C.hspace(pad), C.textbox(theme, b.name .. " non risponde: i suoi capitoli "
                    .. "riprovano tra " .. minutes(b.retry_at) .. ".", text_w, 14, { color = theme.text2, bg = theme.surface or theme.bg }) })
            end
        end
    end
    if focus_row then
        local pct = p and p.total and p.total > 0 and math.floor(p.done * 100 / p.total) or nil
        local pw = pct and C.tint(theme, C.title_text(theme, pct .. "%", 34)) or nil
        local tw = text_w - (pw and pw:getSize().w + C.px(10) or 0)
        local t = C.title_text(theme, focus_row.full_title, 20, { max_width = tw })
        lines[#lines + 1] = C.vspace(C.px(6))
        lines[#lines + 1] = C.hgroup({ C.hspace(pad), C.left(tw, math.max(t:getSize().h, pw and pw:getSize().h or 0), t),
            pw and C.right(text_w - tw, pw:getSize().h, pw) or C.hspace(0) })
        if pct then
            lines[#lines + 1] = C.vspace(C.px(8))
            lines[#lines + 1] = C.hgroup({ C.hspace(pad), C.progress(theme, text_w, C.px(theme.highlight and 10 or 8), p.done / p.total) })
            lines[#lines + 1] = C.vspace(C.px(6))
            lines[#lines + 1] = line(text.thousands(p.done) .. " di " .. text.thousands(p.total) .. " pagine", table.concat(others, " · "))
        else
            lines[#lines + 1] = C.vspace(C.px(4))
            lines[#lines + 1] = line(focus_row.subtitle or "", table.concat(others, " · "))
        end
    elseif #others > 0 then
        lines[#lines + 1] = C.vspace(C.px(4))
        lines[#lines + 1] = line(table.concat(others, " · "))
    elseif #rows == 0 then
        lines[#lines + 1] = C.vspace(C.px(4))
        lines[#lines + 1] = line("Scarica capitoli dalla scheda di una serie")
    end
    if #rows > 0 then
        local bw = math.floor((text_w - C.px(12)) / 2)
        local can_run = #rows > failed
        lines[#lines + 1] = C.vspace(C.px(14))
        lines[#lines + 1] = C.hgroup({ C.hspace(pad),
            can_run and q.waiting and not q.current and not q.paused and C.button(theme, "Riprova ora", bw, function()
                q:network_back()
                app:refresh()
            end, { primary = true, height = C.px(44) })
            or can_run and C.button(theme, q.paused and "Riprendi coda" or "Metti in pausa", bw, function()
                if q.paused then q:resume() else q:pause() end
                app:refresh()
            end, { primary = true, height = C.px(44) })
            or C.button(theme, "Riprova i non riusciti", bw, function() Bulk.retry_failed(app) end, { primary = true, height = C.px(44) }),
            C.hspace(C.px(12)),
            C.button(theme, "Gestisci coda", bw, function() self:queue_menu() end, { outline = true, height = C.px(44) }),
        })
    end
    lines[#lines + 1] = C.vspace(C.px(14))
    local FrameContainer = require("ui/widget/container/framecontainer")
    local body = C.vgroup(lines)
    return FrameContainer:new({
        bordersize = 0, padding = 0, margin = 0, radius = C.px(14),
        background = theme.surface or theme.bg,
        C.left(w, body:getSize().h, body),
    })
end

--- Durante un download la scheda di stato si aggiorna ogni pochi secondi da sola
-- (C.live + App:refresh_region): il resto della schermata non si ricostruisce.
function Downloads:schedule_tick()
    if self.ticking then return end
    local ok, UIManager = pcall(require, "ui/uimanager")
    if not ok or not UIManager.scheduleIn then return end
    self.ticking = true
    UIManager:scheduleIn(3, function()
        self.ticking = false
        local app = self.app
        if not self.listener or app:current() ~= self or not running(app.ctx.queue) or not self.live then return end
        local p = app.ctx.queue:progress()
        local key = p and (tostring(p.done) .. "/" .. tostring(p.total))
        if key ~= self.last_tick then
            self.last_tick = key
            if self.live:update() then app:refresh_region(self.live) else app:refresh() end
        end
        self:schedule_tick()
    end)
end

--- Mela, come il mockup 03: scheda di stato, «Coda» con un'icona per stato e le
-- pagine dove note, poi «Sul dispositivo» con lo spazio occupato e le serie con
-- capitoli scaricati (anche fuori dalla Libreria, N-09). La coda prende tutto lo
-- spazio che resta (V-07): le serie sul dispositivo sono al più due con la coda piena.
function Downloads:build_mela(w, h, rows, downloaded)
    local app, theme = self.app, self.app.theme
    local q = app.ctx.queue
    -- 0.44.2: inside LibriMela the status card keeps to the page's margin, as the title
    -- and the lists (it stuck out of both)
    local flat = C.flat_groups()
    local margin = flat and flat.margin or C.px(16)
    local inner = C.group_inner_w(w)
    self.live = C.live(w - margin * 2, function() return self:status_card(w - margin * 2, self:rows()) end)
    if running(q) then self:schedule_tick() end
    local top = { C.vspace(C.px(4)), C.hgroup({ C.hspace(margin), self.live }) }
    local Device = require("tascabile/ui/screens/device")
    local space = self:space_used()
    local function bottom_part(shown)
        local list = {}
        for i = 1, shown do
            local e = downloaded[i]
            list[#list + 1] = C.row(theme, inner, { title = e.title, subtitle = Device.describe(e),
                height = C.px(64), leading = C.cover(theme, app:cover_path(self, e.cover_url, Grid.referer_for(e.source), e.source), C.px(32), C.px(48), ""),
                leading_w = C.px(46), callback = function() app:open_series(e) end })
        end
        -- S-11 (P-13): no empty boxes. Nothing on the device: no «Sul dispositivo» at
        -- all; only the online cache: the header with its link
        if #downloaded == 0 and space.cache == 0 then return {} end
        local parts = { C.group_header(theme, w, "Sul dispositivo", space.total > 0 and ("Spazio occupato: " .. text.bytes(space.total)) or nil) }
        -- a full queue may leave room for no series: then only the link, not an empty group
        if #list > 0 then parts[#parts + 1] = C.group(theme, w, list) end
        if #downloaded > shown or space.cache > 0 then
            -- only the online cache on the device: say that, not «(0) series»
            local label = #downloaded > 0 and ("Mostra tutte le serie sul dispositivo (" .. #downloaded .. ")")
                or ("Letture online in cache (" .. text.bytes(space.cache) .. ")")
            local link = C.highlight_text(theme, label, 16)
            parts[#parts + 1] = C.tap(C.center(w, C.px(44), link), function() self:open_device() end, nil, w, C.px(44))
        end
        return parts
    end
    local function height(list)
        local sum = 0
        for _, wd in ipairs(list) do sum = sum + wd:getSize().h end
        return sum
    end
    local row_h = C.px(60)
    local pager_h = C.px(48)
    local fixed = height(top) + (#rows > 0 and C.group_header(theme, w, "Coda"):getSize().h + C.px(4) or 0)
    local shown = math.min(#downloaded, #rows == 0 and 5 or 2)
    local bottom = bottom_part(shown)
    -- room for three queue rows (or the «empty» row), in portrait and landscape alike
    local need = #rows > 0 and row_h * 3 + pager_h or 0
    while shown > 0 and h - fixed - height(bottom) < need do
        shown = shown - 1
        bottom = bottom_part(shown)
    end
    -- rows per page from the space left, the same in every state of the queue (V-07);
    -- without a pager when everything fits
    local room = h - fixed - height(bottom)
    local per = math.max(1, math.floor(room / row_h))
    if #rows > per then per = math.max(1, math.floor((room - pager_h) / row_h)) end
    self.pages = math.max(1, math.ceil(#rows / per))
    if self.page > self.pages then self.page = self.pages end
    local queue = {}
    -- S-11: each row redraws by itself (Downloads:patch)
    self.per, self.n_rows, self.shown_rows = per, #rows, {}
    for i = (self.page - 1) * per + 1, math.min(#rows, self.page * per) do
        local slot = { row = rows[i], print = row_print(rows[i]) }
        slot.live = C.live(inner, function()
            local r = slot.row
            -- the chapter in the status card: its pages only there, which updates by itself
            -- (the row would keep an older count: «5 di 8» against «3 di 8»)
            local subtitle = r.live and r.running and "Avanzamento nella scheda in alto" or r.subtitle
            return C.row(theme, inner, { title = r.title, subtitle = subtitle, right = r.right, size = 17,
                height = row_h, leading = C.icon(theme, r.icon, C.px(22)), leading_w = C.px(38), callback = r.callback })
        end)
        self.shown_rows[#self.shown_rows + 1] = slot
        queue[#queue + 1] = slot.live
    end
    local items = top
    -- S-11 (P-13): an empty queue is said by the status card above, not by a group of its own
    if #rows > 0 then
        items[#items + 1] = C.group_header(theme, w, "Coda")
        items[#items + 1] = C.group(theme, w, queue)
    end
    if self.pages > 1 then
        items[#items + 1] = C.pager(theme, w, self.page, self.pages, function(pg) self:on_page(pg - self.page) end)
    end
    for _, wd in ipairs(bottom) do items[#items + 1] = wd end
    return C.vgroup(items)
end

function Downloads:build(w, h)
    return self:build_mela(w, h, self:rows(), self.app.ctx.library:with_downloads("title"))
end

return Downloads
