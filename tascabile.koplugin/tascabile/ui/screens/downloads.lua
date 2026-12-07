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
        local right, subtitle
        if job.state == "running" then
            right = progress and progress.total and (progress.done .. "/" .. progress.total) or "Avvio…"
            subtitle = job.temporary and "Lettura online" or "In download"
        elseif job.state == "failed" then
            right = "Errore"
            subtitle = job.error
        else
            right = q.paused and "In pausa" or "In coda"
        end
        rows[#rows + 1] = { title = title, subtitle = subtitle, right = right, callback = function()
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
    local downloaded = app.ctx.library:list("downloaded", "title")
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
    if C.style.mela then
        -- Mela: the queue and the downloaded series as rounded groups
        local inner = C.group_inner_w(w)
        items[#items + 1] = C.group_header(theme, w, "In coda (" .. #rows .. ")")
        local queue = {}
        if #rows == 0 then
            queue[1] = C.row(theme, inner, { title = "Nessun download in corso", chevron = false })
        end
        for i = (self.page - 1) * per + 1, math.min(#rows, self.page * per) do
            queue[#queue + 1] = C.row(theme, inner, rows[i])
        end
        local failed = 0
        for _, r in ipairs(rows) do if r.right == "Errore" then failed = failed + 1 end end
        if failed > 0 then
            queue[#queue + 1] = C.row(theme, inner, { title = "Togli dalla coda i download non riusciti",
                callback = function() q:clear_finished() app:refresh() end })
        end
        items[#items + 1] = C.group(theme, w, queue)
        if self.pages > 1 then
            items[#items + 1] = C.pager(theme, w, self.page, self.pages, function(p) self:on_page(p - self.page) end)
        end
        items[#items + 1] = C.group_header(theme, w, "Scaricati")
        local done = { C.row(theme, inner, { title = summary, subtitle = app.ctx:download_dir(), chevron = false }) }
        if first then done[#done + 1] = first_row(inner) end
        if #downloaded > 0 then
            done[#done + 1] = C.row(theme, inner, { title = "Mostra in Libreria", callback = to_library })
        end
        items[#items + 1] = C.group(theme, w, done)
        return C.vgroup(items)
    end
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
