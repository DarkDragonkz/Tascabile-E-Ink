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
    pcall(function() if self.app.ctx.library:verify_files() > 0 then self.app.ctx.library:save() end end)
    self.space = nil
    self.listener = self.app.ctx.queue:on_change(function(event)
        -- the space used changes only when files come or go, not at every page
        local t = event and event.type
        if t == "done" or t == "delete" or t == "clear" then self.space = nil end
        self.app:refresh_soon(self)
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
    return {
        title = "Download",
        actions = { { icon = "delete", callback = function() self:delete_read() end } },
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

function Downloads:rows()
    local app = self.app
    local ctx, q = app.ctx, app.ctx.queue
    local rows = {}
    local progress = q:progress()
    for _, job in ipairs(q:jobs()) do
        local entry = ctx.library:get(job.key)
        local ch = entry and ctx.library:find_chapter(job.key, job.chapter)
        local title = (entry and entry.title or job.key) .. " · " .. (ch and ch.label or job.chapter)
        local right, subtitle, mark
        if job.state == "running" then
            right = progress and progress.total and (progress.done .. "/" .. progress.total) or "Avvio…"
            subtitle = job.temporary and "Lettura online" or "In download"
            mark = "running"
        elseif job.state == "failed" then
            right = "Non riuscito"
            subtitle = job.error
            mark = "error"
        else
            -- same rule as the chapter rows (ui/chapter_status.lua): a chapter asked
            -- for reading goes on with the queue paused
            local waiting = q.paused and not job.interactive
            right = waiting and "In pausa" or "In coda"
            mark = waiting and "paused" or "unread"
        end
        rows[#rows + 1] = { title = title, subtitle = subtitle, right = right, mark = mark, failed = job.state == "failed",
            running = job.state == "running", callback = function() self:job_menu(job, title, entry) end }
    end
    return rows
end

function Downloads:on_page(delta)
    local target = self.page + delta
    if target >= 1 and target <= (self.pages or 1) then
        self.page = target
        self.app:refresh("flip")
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

--- Mela: scheda di stato in cima (stato, conteggi, capitolo in corso con la barra,
-- «Riprendi coda»/«Metti in pausa» e «Gestisci coda»), la coda in un gruppo con un
-- segno per stato, poi le serie sul dispositivo con lo spazio occupato (N-09).
function Downloads:build_mela(w, h, rows, downloaded)
    local app, theme = self.app, self.app.theme
    local q = app.ctx.queue
    local inner = C.group_inner_w(w)
    local pad = C.px(16)
    local failed, running = 0, nil
    for _, r in ipairs(rows) do
        if r.failed then failed = failed + 1 end
        if r.running then running = r end
    end
    -- status card
    local state = (#rows == 0 and "Nessun download in corso") or (q.paused and "Coda in pausa")
        or (running and "In download") or "In attesa"
    local counts = {}
    if #rows - failed > 0 then counts[#counts + 1] = (#rows - failed) .. " in coda" end
    if failed > 0 then counts[#counts + 1] = failed .. (failed == 1 and " non riuscito" or " non riusciti") end
    local text_w = inner - pad * 2
    local status_lines = {
        C.vspace(C.px(12)),
        C.hgroup({ C.hspace(pad), C.text(theme, state, 19, { bold = true, max_width = text_w }) }),
    }
    if #counts > 0 then
        status_lines[#status_lines + 1] = C.vspace(C.px(3))
        status_lines[#status_lines + 1] = C.hgroup({ C.hspace(pad), C.text(theme, table.concat(counts, " · "), 15, { color = theme.text2, max_width = text_w }) })
    end
    local p = q:progress()
    if running and p and p.total and p.total > 0 then
        status_lines[#status_lines + 1] = C.vspace(C.px(8))
        status_lines[#status_lines + 1] = C.hgroup({ C.hspace(pad), C.text(theme, running.title, 15, { max_width = text_w }) })
        status_lines[#status_lines + 1] = C.vspace(C.px(6))
        status_lines[#status_lines + 1] = C.hgroup({ C.hspace(pad), C.progress(theme, text_w, C.px(6), p.done / p.total) })
        status_lines[#status_lines + 1] = C.vspace(C.px(4))
        status_lines[#status_lines + 1] = C.hgroup({ C.hspace(pad), C.text(theme, p.done .. " di " .. p.total .. " pagine", 14, { color = theme.text2, max_width = text_w }) })
    end
    if #rows > 0 then
        local bw = math.floor((text_w - C.px(12)) / 2)
        status_lines[#status_lines + 1] = C.vspace(C.px(12))
        status_lines[#status_lines + 1] = C.hgroup({ C.hspace(pad),
            C.button(theme, q.paused and "Riprendi coda" or "Metti in pausa", bw, function()
                if q.paused then q:resume() else q:pause() end
                app:refresh()
            end, { primary = true }),
            C.hspace(C.px(12)),
            C.button(theme, "Gestisci coda", bw, function() self:queue_menu() end),
        })
    end
    status_lines[#status_lines + 1] = C.vspace(C.px(12))
    -- as wide as the group (a bare vgroup made the card only as wide as its text)
    local status = C.vgroup(status_lines)
    local top = { C.vspace(C.px(6)), C.group(theme, w, { C.left(inner, status:getSize().h, status) }) }
    -- series on the device (fixed part at the bottom): every series with files,
    -- in the Library or not (N-09), and the space Tascabile's files take
    local Device = require("tascabile/ui/screens/device")
    local function bottom_part(shown)
        local list = {}
        for i = 1, shown do
            local e = downloaded[i]
            list[#list + 1] = C.row(theme, inner, { title = e.title, subtitle = Device.describe(e),
                height = C.px(72), leading = C.cover(theme, app:cover_path(self, e.cover_url, Grid.referer_for(e.source)), C.px(36), C.px(54), ""),
                leading_w = C.px(48), callback = function() app:open_series(e) end })
        end
        if #downloaded == 0 then
            list[1] = C.row(theme, inner, { title = "Nessun capitolo scaricato", chevron = false })
        end
        if #downloaded > shown or q:cache_size() > 0 then
            list[#list + 1] = C.row(theme, inner, { title = "Mostra tutte le serie sul dispositivo",
                right = tostring(#downloaded), callback = function() self:open_device() end })
        end
        local space = self:space_used()
        local header = "Sul dispositivo" .. (space.total > 0 and (" · Spazio occupato: " .. text.bytes(space.total)) or "")
        return { C.group_header(theme, w, header), C.group(theme, w, list) }
    end
    local function height(list)
        local sum = 0
        for _, wd in ipairs(list) do sum = sum + wd:getSize().h end
        return sum
    end
    local row_h = C.px(64)
    local pager_h = C.px(48)
    local fixed = height(top) + C.px(44) -- + «Coda» header
    -- an empty queue leaves the page to the series on the device; otherwise as many
    -- series as fit with at least three rows of queue (fewer on a small screen)
    local shown = math.min(#downloaded, #rows == 0 and 5 or 2)
    local bottom = bottom_part(shown)
    while shown > 0 and #rows > 0 and h - fixed - height(bottom) - pager_h < row_h * 3 do
        shown = shown - 1
        bottom = bottom_part(shown)
    end
    local per = math.max(1, math.floor((h - fixed - height(bottom) - pager_h) / row_h))
    self.pages = math.max(1, math.ceil(#rows / per))
    if self.page > self.pages then self.page = self.pages end
    local queue = {}
    if #rows == 0 then
        queue[1] = C.row(theme, inner, { title = "La coda è vuota", subtitle = "Scarica capitoli dalla scheda di una serie", chevron = false })
    end
    for i = (self.page - 1) * per + 1, math.min(#rows, self.page * per) do
        local r = rows[i]
        queue[#queue + 1] = C.row(theme, inner, { title = r.title, subtitle = r.subtitle, right = r.right,
            height = row_h, leading = C.state_mark(theme, r.mark), leading_w = C.px(34), callback = r.callback })
    end
    local items = top
    items[#items + 1] = C.group_header(theme, w, "Coda")
    items[#items + 1] = C.group(theme, w, queue)
    if self.pages > 1 then
        items[#items + 1] = C.pager(theme, w, self.page, self.pages, function(pg) self:on_page(pg - self.page) end)
    end
    for _, wd in ipairs(bottom) do items[#items + 1] = wd end
    return C.vgroup(items)
end

function Downloads:build(w, h)
    local app, theme = self.app, self.app.theme
    local q = app.ctx.queue
    local items = {}
    local actions_h = C.px(64)
    local bw = math.floor((w - C.px(48)) / 2)
    items[#items + 1] = C.center(w, actions_h, C.hgroup({
        C.button(theme, q.paused and "Riprendi" or "Metti in pausa", bw, function()
            if q.paused then q:resume() else q:pause() end
            app:refresh()
        end, { primary = true }),
        C.hspace(C.px(16)),
        C.button(theme, "Riprova errori", bw, function() Bulk.retry_failed(app) end),
    }))
    local rows = self:rows()
    local pager_h = C.px(48)
    local per = math.max(1, math.floor((h - actions_h - C.px(40) - pager_h - C.px(200)) / C.px(65)))
    self.pages = math.max(1, math.ceil(#rows / per))
    if self.page > self.pages then self.page = self.pages end
    local downloaded = app.ctx.library:with_downloads("title")
    local function to_library()
        app.ctx.settings:set("library_filter", "downloaded")
        app:open_section("library")
    end
    local summary = #downloaded == 0 and "Nessun capitolo scaricato"
        or (#downloaded .. " serie con capitoli sul dispositivo")
    local first = downloaded[1]
    local function first_row(width)
        return C.row(theme, width, { title = first.title, subtitle = require("tascabile/ui/screens/device").describe(first),
            leading = C.cover(theme, app:cover_path(self, first.cover_url, Grid.referer_for(first.source)), C.px(40), C.px(60), ""),
            leading_w = C.px(52), callback = function() app:open_series(first) end })
    end
    if C.style.mela then return self:build_mela(w, h, rows, downloaded) end
    items[#items + 1] = C.section_title(theme, w, "In coda (" .. #rows .. ")", #rows > 0 and "Svuota la coda" or nil,
        function() Bulk.clear_queue(app) end)
    if #rows == 0 then
        items[#items + 1] = C.row(theme, w, { title = "Nessun download in corso", chevron = false })
    end
    for i = (self.page - 1) * per + 1, math.min(#rows, self.page * per) do
        items[#items + 1] = C.row(theme, w, rows[i])
        items[#items + 1] = C.separator(theme, w)
    end
    -- the pager only with more than one page («Pagina 1 di 1» said nothing)
    if self.pages > 1 then
        items[#items + 1] = C.pager(theme, w, self.page, self.pages, function(p) self:on_page(p - self.page) end)
    end
    items[#items + 1] = C.section_title(theme, w, "Scaricati", #downloaded > 0 and "Tutte" or nil, function() self:open_device() end)
    items[#items + 1] = C.row(theme, w, { title = summary, subtitle = app.ctx:download_dir(), chevron = false })
    if first then items[#items + 1] = first_row(w) end
    return C.vgroup(items)
end

return Downloads
