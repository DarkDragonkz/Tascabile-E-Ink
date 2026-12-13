--[[--
Aggiornamenti della libreria: controlla, una serie alla volta e solo su
richiesta, i nuovi capitoli delle serie salvate (niente controlli automatici
in background che consumerebbero batteria e Wi-Fi).
]]

local logger = require("logger")
local C = require("tascabile/ui/components")
local Grid = require("tascabile/ui/grid")

local Updates = {}
Updates.__index = Updates

function Updates.new(app)
    return setmetatable({ app = app, title = app.integrated and "Novità" or "Aggiornamenti", running = false, done = 0, total = 0, page = 1, errors = {}, gone = {} }, Updates)
end

function Updates:top_bar()
    return { title = self.app.integrated and "Novità" or "Aggiornamenti",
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
    if not only then self.gone = gone end
    local function next_one()
        local entry = table.remove(queue, 1)
        if not entry or app.closed then
            self.running = false
            app:save_data(lib)
            -- a quiet moment for the cover cache: within its limit, Library covers kept
            pcall(app.ctx.trim_covers, app.ctx)
            app:refresh_if_current(self)
            return
        end
        local source = app.ctx:source(entry.source)
        app:task(self, function() return source:chapters(entry.id) end, function(chapters, err)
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
        self.offline = nil
        next_one()
    end, function(err)
        -- offline: nothing is checked until KOReader brings the Wi-Fi up
        self.running, self.offline = false, err
    end)
    app:refresh()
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
    local mela = C.style.mela
    local row_w = mela and C.group_inner_w(w) or w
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
    if mela then return C.vgroup({ C.group(theme, w, rows), C.vspace(C.px(12)) }) end
    local list = {}
    for _, r in ipairs(rows) do list[#list + 1] = r list[#list + 1] = C.separator(theme, w) end
    return C.vgroup(list)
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
    elseif self.total > 0 then status = string.format("Controllate %d serie", self.done) .. (#self.errors > 0 and (" · " .. #self.errors .. " errori") or "")
    else status = "Tocca l'icona di aggiornamento in alto per cercare nuovi capitoli nelle serie della libreria." end
    if C.style.mela then
        -- Mela: the state as grey text under the header, like LibriMela's subtitles
        items[#items + 1] = C.vgroup({ C.vspace(C.px(8)), C.hgroup({ C.hspace(C.px(20)),
            C.text(theme, status, 15, { color = theme.text2, max_width = w - C.px(40) }) }), C.vspace(C.px(12)) })
    else
        items[#items + 1] = C.row(theme, w, { title = status, chevron = false, height = C.px(56) })
    end
    local err_rows = self:error_rows(w)
    if err_rows then items[#items + 1] = err_rows end
    local list = {}
    for _, entry in ipairs(app.ctx.library:list("all", "updated")) do
        if (entry.new_chapters or 0) > 0 then list[#list + 1] = entry end
    end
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

local function new_label(n)
    return n == 1 and "1 nuovo" or (n .. " nuovi")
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
    local mela = C.style.mela
    local row_w = mela and C.group_inner_w(w) or w
    local first = (self.page - 1) * per_page + 1
    for i = first, math.min(#list, first + per_page - 1) do
        local e = list[i]
        local src = e.source and app.ctx:source(e.source)
        local path = app:cover_path(self, e.cover_url, Grid.referer_for(e.source), e.source)
        out[#out + 1] = C.row(theme, row_w, {
            title = e.title or e.key,
            subtitle = src and src.name or nil,
            right = new_label(e.new_chapters),
            height = row_h,
            leading = C.cover(theme, path, thumb_w, thumb_h, ""),
            leading_w = thumb_w + C.px(14),
            callback = function()
                app.chapter_filter = "new"
                app:open_series(e)
            end,
        })
        if not mela then out[#out + 1] = C.separator(theme, w) end
    end
    -- Mela: one rounded group (its inset rules replace the separators)
    if mela then return C.group(theme, w, out), self.pages end
    return C.vgroup(out), self.pages
end

return Updates
