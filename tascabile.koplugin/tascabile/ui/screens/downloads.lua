--[[--
Download: coda (in corso, in attesa, errori) con pausa, ripresa, nuovo
tentativo e annullamento, più l'elenco dei capitoli già scaricati per serie.
]]

local C = require("tascabile/ui/components")
local Grid = require("tascabile/ui/grid")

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
    self.listener = self.app.ctx.queue:on_change(function() self.app:refresh_soon(self) end)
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

function Downloads:top_bar()
    local q = self.app.ctx.queue
    return {
        title = "Download",
        actions = {
            { icon = "delete", callback = function() self:delete_read() end },
            { icon = q.paused and "play" or "pause", callback = function()
                if q.paused then q:resume() else q:pause() end
                self.app:refresh()
            end },
        },
    }
end

--- Elimina i CBZ già letti di tutte le serie (i progressi restano).
function Downloads:delete_read()
    local app, lib, q = self.app, self.app.ctx.library, self.app.ctx.queue
    local function is_read(key, id) return lib:is_read(key, id) end
    local n = q:count_downloads(nil, is_read)
    local all_n = q:count_downloads(nil)
    app:menu("Elimina capitoli scaricati", {
        { text = "Già letti, in tutte le serie (" .. n .. ")", enabled = n > 0, callback = function()
            app:confirm("Eliminare " .. n .. " capitoli già letti?\nI progressi di lettura restano salvati.", "Elimina", function()
                local done, err = q:delete_downloads(nil, is_read)
                app:notice(done .. (done == 1 and " capitolo eliminato" or " capitoli eliminati") .. (err and "\n" .. err or ""))
                app:refresh()
            end)
        end },
        { text = "Svuota la cache della lettura online", callback = function()
            local removed, err = q:evict_online(0)
            app:notice(removed .. " capitoli rimossi dalla cache" .. (err and "\n" .. err or ""))
            app:refresh()
        end },
        { text = "Scaricati in totale: " .. all_n .. " (per eliminarne altri apri la serie)", enabled = false },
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
            mark = q.paused and "paused" or "running"
        elseif job.state == "failed" then
            right = "Errore"
            subtitle = job.error
            mark = "error"
        else
            right = q.paused and "In pausa" or "In coda"
            mark = q.paused and "paused" or "unread"
        end
        rows[#rows + 1] = { title = title, subtitle = subtitle, right = right, mark = mark, failed = job.state == "failed",
            running = job.state == "running", callback = function()
            app:menu(title, {
                { text = "Riprova", enabled = job.state == "failed", callback = function() job.state = "queued" q:resume() end },
                { text = "Annulla", callback = function() q:cancel(job.key, job.chapter) app:refresh() end },
                { text = "Apri la serie", enabled = entry ~= nil, callback = function() app:open_series(entry) end },
            })
        end }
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

--- Mela: stato della coda in cima (con l'avanzamento), la coda in un gruppo con un
-- segno per stato, poi le serie sul dispositivo; pausa ed eliminazione sono i
-- pulsanti tondi in alto (niente pulsanti doppi nella pagina).
function Downloads:build_mela(w, h, rows, downloaded, to_library)
    local app, theme = self.app, self.app.theme
    local q, lib = app.ctx.queue, app.ctx.library
    local inner = C.group_inner_w(w)
    local pad = C.px(16)
    local failed, running = 0, nil
    for _, r in ipairs(rows) do
        if r.failed then failed = failed + 1 end
        if r.running then running = r end
    end
    -- status card
    local state = (#rows == 0 and "Nessun download in corso") or (q.paused and "In pausa")
        or (running and "In download") or "In attesa"
    local counts = {}
    if #rows - failed > 0 then counts[#counts + 1] = (#rows - failed) .. " in coda" end
    if failed > 0 then counts[#counts + 1] = failed .. (failed == 1 and " non riuscito" or " non riusciti") end
    local status_lines = {
        C.vspace(C.px(12)),
        C.hgroup({ C.hspace(pad), C.text(theme, state, 19, { bold = true, max_width = inner - pad * 2 }) }),
    }
    if #counts > 0 then
        status_lines[#status_lines + 1] = C.vspace(C.px(3))
        status_lines[#status_lines + 1] = C.hgroup({ C.hspace(pad), C.text(theme, table.concat(counts, " · "), 15, { color = theme.text2, max_width = inner - pad * 2 }) })
    end
    local p = q:progress()
    if running and p and p.total and p.total > 0 then
        status_lines[#status_lines + 1] = C.vspace(C.px(8))
        status_lines[#status_lines + 1] = C.hgroup({ C.hspace(pad), C.text(theme, running.title, 15, { max_width = inner - pad * 2 }) })
        status_lines[#status_lines + 1] = C.vspace(C.px(6))
        status_lines[#status_lines + 1] = C.hgroup({ C.hspace(pad), C.progress(theme, inner - pad * 2, C.px(6), p.done / p.total) })
    end
    status_lines[#status_lines + 1] = C.vspace(C.px(12))
    -- as wide as the group (a bare vgroup made the card only as wide as its text)
    local status = C.vgroup(status_lines)
    local status_rows = { C.left(inner, status:getSize().h, status) }
    if q.paused and #rows > failed then
        status_rows[#status_rows + 1] = C.row(theme, inner, { title = "Riprendi i download", height = C.px(52),
            callback = function() q:resume() app:refresh() end })
    end
    local top = { C.vspace(C.px(6)), C.group(theme, w, status_rows) }
    -- downloaded series (fixed part at the bottom)
    local read_n = q:count_downloads(nil, function(key, id) return lib:is_read(key, id) end)
    local bottom_rows = {}
    -- an empty queue leaves the page to the series on the device
    local shown_series = math.min(#downloaded, #rows == 0 and 5 or 2)
    for i = 1, shown_series do
        local e = downloaded[i]
        bottom_rows[#bottom_rows + 1] = C.row(theme, inner, { title = e.title,
            subtitle = (e.downloaded_count or 0) .. ((e.downloaded_count or 0) == 1 and " capitolo" or " capitoli"),
            height = C.px(72), leading = C.cover(theme, app:cover_path(self, e.cover_url, Grid.referer_for(e.source)), C.px(36), C.px(54), ""),
            leading_w = C.px(48), callback = function() app:open_series(e) end })
    end
    if #downloaded == 0 then
        bottom_rows[1] = C.row(theme, inner, { title = "Nessun capitolo scaricato", chevron = false })
    else
        -- the Library shows only the series added to it
        local in_lib = 0
        for _, e in ipairs(downloaded) do if e.in_library then in_lib = in_lib + 1 end end
        if #downloaded > shown_series then
            bottom_rows[#bottom_rows + 1] = C.row(theme, inner, { title = "Altre serie scaricate",
                right = tostring(#downloaded - shown_series), chevron = in_lib > 0, callback = in_lib > 0 and to_library or nil })
        elseif in_lib > 0 then
            bottom_rows[#bottom_rows + 1] = C.row(theme, inner, { title = "Mostra in Libreria",
                right = in_lib .. " serie", callback = to_library })
        end
    end
    if read_n > 0 then
        bottom_rows[#bottom_rows + 1] = C.row(theme, inner, { title = "Elimina capitoli già letti",
            right = tostring(read_n), callback = function() self:delete_read() end })
    end
    local bottom = { C.group_header(theme, w, "Sul dispositivo"), C.group(theme, w, bottom_rows) }
    -- queue: as many rows as fit between the two
    local used = 0
    for _, wd in ipairs(top) do used = used + wd:getSize().h end
    for _, wd in ipairs(bottom) do used = used + wd:getSize().h end
    local extra = failed > 0 and 2 or 0
    local row_h = C.px(64)
    local space = h - used - C.px(44) - extra * C.px(52) - C.px(48)
    local per = math.max(1, math.floor(space / row_h))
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
    if failed > 0 then
        queue[#queue + 1] = C.row(theme, inner, { title = "Riprova i non riusciti", right = tostring(failed),
            callback = function() q:retry_failed() app:refresh() end })
        queue[#queue + 1] = C.row(theme, inner, { title = "Togli dalla coda i non riusciti",
            callback = function() q:clear_finished() app:refresh() end })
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
        C.button(theme, "Riprova errori", bw, function() q:retry_failed() app:refresh() end),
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
        return C.row(theme, width, { title = first.title, subtitle = (first.downloaded_count or 0) .. " scaricati",
            leading = C.cover(theme, app:cover_path(self, first.cover_url, Grid.referer_for(first.source)), C.px(40), C.px(60), ""),
            leading_w = C.px(52), callback = function() app:open_series(first) end })
    end
    if C.style.mela then return self:build_mela(w, h, rows, downloaded, to_library) end
    items[#items + 1] = C.section_title(theme, w, "In coda (" .. #rows .. ")", #rows > 0 and "Svuota errori" or nil,
        function() q:clear_finished() app:refresh() end)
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
    items[#items + 1] = C.section_title(theme, w, "Scaricati", #downloaded > 0 and "Libreria" or nil, to_library)
    items[#items + 1] = C.row(theme, w, { title = summary, subtitle = app.ctx:download_dir(), chevron = false })
    if first then items[#items + 1] = first_row(w) end
    return C.vgroup(items)
end

return Downloads
