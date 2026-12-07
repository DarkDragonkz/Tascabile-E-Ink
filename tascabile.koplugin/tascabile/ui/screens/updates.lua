--[[--
Aggiornamenti della libreria: controlla, una serie alla volta e solo su
richiesta, i nuovi capitoli delle serie salvate (niente controlli automatici
in background che consumerebbero batteria e Wi-Fi).
]]

local C = require("tascabile/ui/components")
local Grid = require("tascabile/ui/grid")

local Updates = {}
Updates.__index = Updates

function Updates.new(app)
    return setmetatable({ app = app, title = app.integrated and "Novità" or "Aggiornamenti", running = false, done = 0, total = 0, page = 1, errors = {} }, Updates)
end

function Updates:top_bar()
    return { title = self.app.integrated and "Novità" or "Aggiornamenti",
        actions = { { icon = "refresh", callback = function() self:start() end } } }
end

function Updates:start()
    if self.running then return end
    local app = self.app
    local lib = app.ctx.library
    local queue = {}
    for _, entry in ipairs(lib:list("all", "title")) do
        if entry.source ~= "local" and app.ctx:source(entry.source) and entry.reading_status ~= "dropped" then
            queue[#queue + 1] = entry
        end
    end
    self.running, self.done, self.total, self.errors = true, 0, #queue, {}
    local function next_one()
        local entry = table.remove(queue, 1)
        if not entry or app.closed then
            self.running = false
            lib:save()
            app:refresh_if_current(self)
            return
        end
        local source = app.ctx:source(entry.source)
        app:task(self, function() return source:chapters(entry.id) end, function(chapters, err)
            self.done = self.done + 1
            if chapters then
                lib:set_chapters(entry.key, chapters)
            else
                self.errors[#self.errors + 1] = entry.title .. ": " .. ((err and err.message) or "errore")
            end
            app:refresh_soon(self)
            next_one()
        end)
    end
    app:online(next_one)
    app:refresh()
end

function Updates:on_page(delta)
    local target = self.page + delta
    if target >= 1 and target <= (self.pages or 1) then self.page = target self.app:refresh("flip") end
end

function Updates:build(w, h)
    local app, theme = self.app, self.app.theme
    local items = {}
    local status
    if self.running then status = string.format("Controllo in corso: %d di %d serie", self.done, self.total)
    elseif self.total > 0 then status = string.format("Controllate %d serie", self.done) .. (#self.errors > 0 and (" · " .. #self.errors .. " errori") or "")
    else status = "Tocca ↻ per cercare nuovi capitoli nelle serie della libreria." end
    if C.style.mela then
        -- Mela: the state as grey text under the header, like LibriMela's subtitles
        items[#items + 1] = C.vgroup({ C.vspace(C.px(8)), C.hgroup({ C.hspace(C.px(20)),
            C.text(theme, status, 15, { color = theme.text2, max_width = w - C.px(40) }) }), C.vspace(C.px(12)) })
    else
        items[#items + 1] = C.row(theme, w, { title = status, chevron = false, height = C.px(56) })
    end
    for i = 1, math.min(3, #self.errors) do
        items[#items + 1] = C.hgroup({ C.hspace(C.px(16)), C.text(theme, self.errors[i], 13, { color = theme.text2, max_width = w - C.px(32) }) })
    end
    local list = {}
    for _, entry in ipairs(app.ctx.library:list("all", "updated")) do
        if (entry.new_chapters or 0) > 0 then list[#list + 1] = entry end
    end
    if #list == 0 then
        items[#items + 1] = C.empty_state(theme, w, C.px(260), "Nessun nuovo capitolo", self.total > 0 and "La libreria è aggiornata." or nil)
        return C.vgroup(items)
    end
    local avail = h - C.px(56) - C.px(20) * math.min(3, #self.errors)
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
        local path = app:cover_path(self, e.cover_url, Grid.referer_for(e.source))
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
