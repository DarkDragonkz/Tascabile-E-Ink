--[[--
Aggiornamenti della libreria: controlla, una serie alla volta e solo su
richiesta, i nuovi capitoli delle serie salvate (niente controlli automatici
in background che consumerebbero batteria e Wi-Fi).
]]

local logger = require("logger")
local C = require("tascabile/ui/components")
local Grid = require("tascabile/ui/grid")
local text = require("tascabile/util/text")

local Updates = {}
Updates.__index = Updates

function Updates.new(app)
    return setmetatable({ app = app, title = "Novità", running = false, done = 0, total = 0, page = 1, errors = {}, gone = {} }, Updates)
end

function Updates:top_bar()
    return { title = "Novità",
        actions = { { icon = "refresh", callback = function() self:start() end } } }
end

--- Controlla le serie della libreria; `only` (insieme di chiavi) limita il
-- controllo alle serie indicate, per «Riprova» su quelle non riuscite.
function Updates:start(only)
    if self.running then return end
    local app = self.app
    local lib = app.ctx.library
    local queue, gone = {}, {}
    for _, entry in ipairs(lib:list("all", "title")) do
        if entry.source ~= "local" and entry.reading_status ~= "dropped" and (not only or only[entry.key]) then
            if app.ctx:source(entry.source) then
                queue[#queue + 1] = entry
            elseif app.ctx:gone(entry.source) then
                -- a source Tascabile no longer has: said, not skipped in silence
                gone[#gone + 1] = entry
            end
        end
    end
    self.running, self.done, self.total, self.errors, self.offline = true, 0, #queue, {}, nil
    self.stopped = nil
    if not only then self.gone = gone end
    -- one check at a time: a later «Aggiorna» (or «Annulla») takes the place of this one,
    -- also when it was only waiting for the Wi-Fi
    local run = {}
    self.run = run
    local function next_one()
        if self.run ~= run then return end
        local entry = table.remove(queue, 1)
        if not entry or app.closed then
            self.running = false
            -- B-1 (0.46.0): when the last check ended, said at the top of the page
            -- (not when nothing could be checked, nor after «Riprova» on a few series)
            if not app.closed and not only and (self.total == 0 or #self.errors < self.total) then
                app.ctx.settings:set("updates_checked_at", os.time())
                pcall(app.ctx.settings.save, app.ctx.settings)
            end
            app:save_data(lib)
            -- a quiet moment for the cover cache: within its limit, Library covers kept
            pcall(app.ctx.trim_covers, app.ctx)
            app:refresh_if_current(self)
            return
        end
        local source = app.ctx:source(entry.source)
        app:task(self, function() return source:chapters(entry.id) end, function(chapters, err)
            if self.run ~= run then return end
            self.done = self.done + 1
            -- the series' own work is protected: an error is that series' error,
            -- never a run stuck «in corso» with «Aggiorna» doing nothing
            local ok, why = true, nil
            if chapters then
                local done, result, reason = pcall(lib.set_chapters, lib, entry.key, chapters)
                if done then why = reason else ok, why = false, result end
            end
            if not ok then
                logger.warn("Tascabile: aggiornamento di", entry.key, "non riuscito:", why)
                self.errors[#self.errors + 1] = { key = entry.key, title = entry.title or entry.key,
                    err = { kind = "parse", message = "Errore nel salvare i capitoli: " .. tostring(why) } }
            elseif why == "empty" then
                self.errors[#self.errors + 1] = { key = entry.key, title = entry.title or entry.key,
                    err = { kind = "parse", message = "La fonte non ha restituito capitoli: resta l'elenco salvato." } }
            elseif not chapters then
                self.errors[#self.errors + 1] = { key = entry.key, title = entry.title or entry.key,
                    err = err or { message = "errore" } }
            end
            app:refresh_soon(self)
            next_one()
        end)
    end
    app:online(function()
        if self.run ~= run or self.left then return end
        local waited = self.offline ~= nil
        self.running, self.offline = true, nil
        if waited then app:refresh_if_current(self) end
        next_one()
    end, function(err)
        -- offline: nothing is checked until KOReader brings the Wi-Fi up
        self.running, self.offline = false, err
    end)
    app:refresh()
end

--- Ritorno dalla lettura: il controllo in corso è stato annullato con la finestra.
function Updates:on_restore()
    self.run = nil -- also one that was waiting for the Wi-Fi
    if self.running then self.running, self.stopped = false, true end
end

--- X-2: «Annulla» sul controllo: le serie già controllate restano aggiornate.
function Updates:cancel_check()
    if not self.running then return end
    self.app:cancel_tasks(self)
    self.running, self.stopped, self.run = false, true, nil
    self.app:save_data(self.app.ctx.library)
    self.app:refresh_if_current(self)
end

--- Di nuovo, solo le serie non riuscite nell'ultimo controllo.
function Updates:retry_failed()
    local only = {}
    for _, e in ipairs(self.errors) do only[e.key] = true end
    self:start(only)
end

--- Righe sugli errori: offline (tutta la riga riprova) oppure serie non riuscite.
function Updates:error_rows(w)
    local theme = self.app.theme
    local row_w = C.group_inner_w(w)
    local rows = {}
    if self.offline then
        rows[1] = C.row(theme, row_w, { title = C.error_title(self.offline), subtitle = self.offline.message,
            right = "Riprova", height = C.px(72), callback = function() self:start() end })
    elseif not self.running and #self.errors > 0 then
        local first = self.errors[1]
        local n = #self.errors
        rows[1] = C.row(theme, row_w, {
            title = n == 1 and "1 serie non controllata" or (n .. " serie non controllate"),
            subtitle = first.title .. ": " .. C.error_title(first.err, first.err.message or "errore")
                .. (n > 1 and string.format(" (e altre %d)", n - 1) or ""),
            right = "Riprova", height = C.px(72), callback = function() self:retry_failed() end })
    end
    if not self.running and #self.gone > 0 then
        local first, n = self.gone[1], #self.gone
        local gone = self.app.ctx:gone(first.source)
        rows[#rows + 1] = C.row(theme, row_w, {
            title = n == 1 and "1 serie da una fonte non più disponibile"
                or (n .. " serie da fonti non più disponibili"),
            subtitle = first.title .. " (" .. (gone and gone.name or first.source) .. "): collegala da «Gestisci fonti»"
                .. (n > 1 and string.format(" (e altre %d)", n - 1) or ""),
            right = "Apri", height = C.px(72), callback = function() self.app:open_series(first) end })
    end
    if #rows == 0 then return nil end
    return C.vgroup({ C.group(theme, w, rows), C.vspace(C.px(12)) })
end

function Updates:on_page(delta)
    local target = self.page + delta
    if target >= 1 and target <= (self.pages or 1) then self.page = target self.app:refresh("page") end
end

function Updates:build(w, h)
    local app, theme = self.app, self.app.theme
    local items = {}
    local status
    if self.offline then status = "Controllo non avviato: il dispositivo è offline."
    elseif self.running then status = string.format("Controllo in corso: %d di %d serie", self.done, self.total)
    elseif self.stopped then status = string.format("Controllo fermato: %d di %d serie", self.done, self.total)
    elseif self.total > 0 then status = string.format("Controllate %d serie", self.done) .. (#self.errors > 0 and (" · " .. #self.errors .. " errori") or "")
    elseif Updates.checked_label(app.ctx.settings) then status = Updates.checked_label(app.ctx.settings)
    else status = "Tocca l'icona di aggiornamento in alto per cercare nuovi capitoli nelle serie della libreria." end
    local list = {}
    for _, entry in ipairs(app.ctx.library:list("all", "updated")) do
        if (entry.new_chapters or 0) > 0 then list[#list + 1] = entry end
    end
    local pad = C.page_pad(C.px(20))
    local stats = #list > 0 and not self.running and not self.offline
        and select(2, pcall(self.stats, self, w - pad * 2)) -- an error: the grey line instead
    if type(stats) ~= "table" then stats = nil end
    if self.running and not self.offline then
        items[#items + 1] = C.vgroup({ C.vspace(C.px(6)), C.wait_line(theme, w, { text = status,
            fraction = self.total > 0 and self.done / self.total or nil, on_cancel = function() self:cancel_check() end }),
            C.vspace(C.px(6)) })
    elseif stats then
        -- 0.45.0 («Mela × giornale»): with news, the numbers instead of the grey line
        items[#items + 1] = C.vgroup({ C.vspace(C.px(12)), C.hgroup({ C.hspace(pad), stats }), C.vspace(C.px(10)) })
    else
        -- the state as grey text under the header, like LibriMela's subtitles
        items[#items + 1] = C.vgroup({ C.vspace(C.px(8)), C.hgroup({ C.hspace(pad),
            C.text(theme, status, 15, { color = theme.text2, max_width = w - pad * 2 }) }), C.vspace(C.px(12)) })
    end
    -- B-1 (0.46.0): when the last check was, and «Segna tutte come viste»
    local bar = #list > 0 and not self.running and self:seen_bar(w - pad * 2, list, stats and true or false) or nil
    if bar then items[#items + 1] = C.vgroup({ C.hgroup({ C.hspace(pad), bar }), C.vspace(C.px(12)) }) end
    local err_rows = self:error_rows(w)
    if err_rows then items[#items + 1] = err_rows end
    if #list == 0 then
        items[#items + 1] = C.empty_state(theme, w, C.px(260), "Nessun nuovo capitolo", self.total > 0 and "La libreria è aggiornata." or nil)
        return C.vgroup(items)
    end
    local avail = h
    for _, it in ipairs(items) do avail = avail - it:getSize().h end
    items[#items + 1] = C.paged(theme, w, avail, function(body_h)
        local rows, pages = self:rows(list, w, body_h)
        return rows, pages
    end, function() return self.page end, function(p) self:on_page(p - self.page) end)
    return C.vgroup(items)
end

--- «Ultimo controllo: oggi alle 14:32» (ieri, o il giorno), nil se mai controllato.
function Updates.checked_label(settings, now)
    local at = tonumber(settings and settings:get("updates_checked_at"))
    if not at then return nil end
    now = now or os.time()
    local day = os.date("%Y-%m-%d", at)
    local when
    if day == os.date("%Y-%m-%d", now) then when = "oggi"
    elseif day == os.date("%Y-%m-%d", now - 86400) then when = "ieri"
    else when = "il " .. os.date("%d/%m", at) end
    return "Ultimo controllo: " .. when .. " alle " .. os.date("%H:%M", at)
end

--- Riga sotto i numeri: quando è stato l'ultimo controllo e la capsula «Segna tutte
-- come viste» (B-1, 0.46.0). nil se non entra.
function Updates:seen_bar(inner, list, with_time)
    local theme = self.app.theme
    local label = "Segna tutte come viste"
    local bw = C.text(theme, label, 15, { bold = true }):getSize().w + C.px(36)
    local h = C.px(44) -- S-11
    local button = C.button(theme, label, bw, function() self:mark_all_seen(list) end,
        { outline = true, height = h, size = 15 })
    -- the time only under the numbers (without them the grey line above says the state)
    local checked = with_time and Updates.checked_label(self.app.ctx.settings) or nil
    local left_w = inner - bw - C.px(12)
    if left_w < C.px(60) then return C.hgroup({ button }) end
    local left = checked and C.text(theme, checked, 14, { color = theme.text2, max_width = left_w }) or C.hspace(1)
    return C.hgroup({ C.left(left_w, h, left), C.hspace(C.px(12)), button }, "center")
end

--- Tutte le novità diventano viste (i capitoli restano non letti); «Annulla» le rimette.
function Updates:mark_all_seen(list)
    local app = self.app
    local lib = app.ctx.library
    local snaps = {}
    for _, e in ipairs(list) do
        snaps[#snaps + 1] = lib:reads_snapshot(e.key)
        lib:mark_new_seen(e.key)
    end
    if not app:save_data(lib) then return end
    self.page = 1
    app:refresh()
    local n = #list
    require("tascabile/ui/sheet").undo(n == 1 and "Novità di 1 serie segnate come viste"
        or ("Novità di " .. n .. " serie segnate come viste"), function()
        for _, s in ipairs(snaps) do lib:restore_reads(s) end
        app:save_data(lib)
        app:refresh_if_current(self)
    end, { app = app, settings = app.ctx.settings })
end

--- Numeri grandi in cima (0.45.0): capitoli nuovi (nel colore di richiamo), serie, e
-- quante serie ha guardato l'ultimo controllo. nil se non entrano in `max_w`.
function Updates:stats(max_w)
    local theme = self.app.theme
    local chapters, series = 0, 0
    for _, entry in ipairs(self.app.ctx.library:list("all", "updated")) do
        local n = tonumber(entry.new_chapters) or 0
        if n > 0 then chapters, series = chapters + n, series + 1 end
    end
    local parts = { C.stat(theme, text.thousands(chapters), chapters == 1 and "Capitolo nuovo" or "Capitoli nuovi", { highlight = true }),
        C.hspace(C.px(34)), C.stat(theme, text.thousands(series), "Serie") }
    if self.total > 0 then
        parts[#parts + 1] = C.hspace(C.px(34))
        parts[#parts + 1] = C.stat(theme, text.thousands(self.done), "Controllate")
    end
    local row = C.hgroup(parts, "top")
    if row:getSize().w > max_w then return nil end
    return row
end

--- «+3 / NUOVI» a destra della riga di una serie.
local function new_stat(theme, n)
    return C.stat(theme, "+" .. n, n == 1 and "Nuovo" or "Nuovi", { highlight = true, size = 28, align = "right" })
end

--- Elenco delle serie con capitoli nuovi: copertina piccola, titolo, fonte e
-- quanti capitoli nuovi; il tocco apre la scheda già filtrata sui nuovi.
function Updates:rows(list, w, body_h)
    local app, theme = self.app, self.app.theme
    local row_h, thumb_w, thumb_h = C.px(88), C.px(48), C.px(72)
    local sep_h = C.separator(theme, w):getSize().h
    local per_page = math.max(1, math.floor(body_h / (row_h + sep_h)))
    self.pages = math.max(1, math.ceil(#list / per_page))
    if self.page > self.pages then self.page = self.pages end
    local out = {}
    local row_w = C.group_inner_w(w)
    local first = (self.page - 1) * per_page + 1
    for i = first, math.min(#list, first + per_page - 1) do
        local e = list[i]
        local src = e.source and app.ctx:source(e.source)
        local path = app:cover_path(self, e.cover_url, Grid.referer_for(e.source), e.source)
        out[#out + 1] = C.row(theme, row_w, {
            title = e.title or e.key,
            subtitle = src and src.name or nil,
            trailing = new_stat(theme, e.new_chapters),
            height = row_h,
            leading = C.cover(theme, path, thumb_w, thumb_h, ""),
            leading_w = thumb_w + C.px(14),
            callback = function()
                app.chapter_filter = "new"
                app:open_series(e)
            end,
        })
    end
    -- one rounded group (its inset rules replace the separators)
    return C.group(theme, w, out), self.pages
end

return Updates
