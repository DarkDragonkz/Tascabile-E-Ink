--[[--
Cronologia (§29, N-11). Due viste sulle stesse sessioni di lettura (gli ultimi 200
capitoli aperti, che restano tutte salvate):
- «Serie»: una riga per serie, dalla più recente, con l'ultimo capitolo letto e
  l'avanzamento; il tocco apre la scheda della serie.
- «Capitoli»: ogni capitolo una volta sola (all'ultima apertura, con quante volte è
  stato aperto), raggruppati per giorno; il tocco riapre il capitolo, il tocco lungo
  la serie.
]]

local Bridge = require("tascabile/reader/bridge")
local C = require("tascabile/ui/components")
local Grid = require("tascabile/ui/grid")
local Resume = require("tascabile/ui/resume")

local History = {}
History.__index = History

local MONTHS = { "gennaio", "febbraio", "marzo", "aprile", "maggio", "giugno", "luglio",
    "agosto", "settembre", "ottobre", "novembre", "dicembre" }

function History.new(app)
    return setmetatable({ app = app, title = "Cronologia", page = 1, view = "series" }, History)
end

function History:on_page(delta)
    local target = self.page + delta
    if target >= 1 and target <= (self.pages or 1) then self.page = target self.app:refresh("page") end
end

--- Giorno di `at` rispetto a `now`: «Oggi», «Ieri», «5 dicembre» (con l'anno se diverso).
function History.day_label(at, now)
    now = now or os.time()
    local d, n = os.date("*t", at), os.date("*t", now)
    local function day_start(t) return os.time({ year = t.year, month = t.month, day = t.day, hour = 12 }) end
    local diff = math.floor((day_start(n) - day_start(d)) / 86400 + 0.5)
    if diff == 0 then return "Oggi" end
    if diff == 1 then return "Ieri" end
    local label = d.day .. " " .. MONTHS[d.month]
    if d.year ~= n.year then label = label .. " " .. d.year end
    return label
end

--- Momento di `at` in breve: «oggi 16:22», «ieri 09:10», «5 dicembre».
function History.when(at, now)
    local day = History.day_label(at, now)
    if day == "Oggi" or day == "Ieri" then return day:lower() .. " " .. os.date("%H:%M", at) end
    return day
end

local function percent_text(progress, read)
    if read then return "letto" end
    local pct = Resume.percent(progress)
    return pct and (pct .. "%") or nil
end

--- Righe delle due viste dalle sessioni salvate; niente è tolto dai dati.
-- Restituisce series (una per serie) e chapters (una per capitolo, con `opens`).
function History.collect(lib)
    local series, chapters = {}, {}
    local seen_series, seen_chapter = {}, {}
    for _, item in ipairs(lib:history()) do
        local entry = lib:get(item.key)
        if entry then
            local ck = item.key .. "\0" .. tostring(item.chapter)
            local c = seen_chapter[ck]
            if c then
                c.opens = c.opens + 1
            else
                local ch = lib:find_chapter(item.key, item.chapter)
                c = { entry = entry, key = item.key, chapter = item.chapter, at = item.at, opens = 1,
                    label = ch and ch.label or tostring(item.chapter), progress = lib:progress(item.key, item.chapter),
                    read = lib:is_read(item.key, item.chapter) }
                seen_chapter[ck] = c
                chapters[#chapters + 1] = c
            end
            if not seen_series[item.key] then
                seen_series[item.key] = true
                series[#series + 1] = { entry = entry, key = item.key, last = c }
            end
        end
    end
    return series, chapters
end

--- Elementi da impaginare: { section = "…" } oppure una riga (opts di C.row).
function History:items(inner)
    local app, theme = self.app, self.app.theme
    local series, chapters = History.collect(app.ctx.library)
    local now = os.time()
    local out = {}
    local cover_w, cover_h = C.px(32), C.px(48)
    local function cover(entry)
        return C.cover(theme, app:cover_path(self, entry.cover_url, Grid.referer_for(entry.source), entry.source), cover_w, cover_h, "")
    end
    if self.view == "series" then
        out[#out + 1] = { section = "Serie lette di recente" }
        for _, s in ipairs(series) do
            local last = s.last
            local parts = { "Ultimo: " .. Resume.short_label(last.label) }
            local pct = percent_text(last.progress, last.read)
            if pct then parts[#parts + 1] = pct end
            parts[#parts + 1] = History.when(last.at, now)
            out[#out + 1] = { title = s.entry.title, subtitle = table.concat(parts, " · "), height = C.px(70),
                leading = cover(s.entry), leading_w = C.px(46),
                callback = function() app:open_series(s.entry) end }
        end
    else
        local day
        for _, c in ipairs(chapters) do
            local label = History.day_label(c.at, now)
            if label ~= day then
                day = label
                out[#out + 1] = { section = label }
            end
            local parts = { os.date("%H:%M", c.at) }
            local pct = percent_text(c.progress, c.read)
            if pct then parts[#parts + 1] = pct end
            if c.opens > 1 then parts[#parts + 1] = "aperto " .. c.opens .. " volte" end
            out[#out + 1] = { title = c.entry.title .. " · " .. Resume.short_label(c.label), subtitle = table.concat(parts, " · "),
                height = C.px(70), leading = cover(c.entry), leading_w = C.px(46),
                callback = function()
                    local ok, err = Bridge.read(app.ctx, c.key, c.chapter, { app = app })
                    if not ok and err then app:alert(err) end
                end,
                hold = function() app:open_series(c.entry) end }
        end
    end
    return out, #series
end

function History:build(w, h)
    local app, theme = self.app, self.app.theme
    local More = require("tascabile/ui/screens/more")
    local mela = C.style.mela
    local inner = mela and C.group_inner_w(w) or w
    local items, n_series = self:items(inner)
    if n_series == 0 then return C.empty_state(theme, w, h, "Cronologia vuota", "I capitoli aperti compariranno qui.") end
    local pad = C.px(16)
    local seg = C.segmented(theme, w - pad * 2, { { id = "series", label = "Serie" }, { id = "chapters", label = "Capitoli" } },
        self.view, function(id) self.view, self.page = id, 1 app:refresh() end)
    local head = C.vgroup({ C.vspace(C.px(6)), C.hgroup({ C.hspace(pad), seg }), C.vspace(C.px(2)) })
    local widgets, heights, sections = {}, {}, {}
    for i, it in ipairs(items) do
        if it.section then
            widgets[i] = mela and C.group_header(theme, w, it.section)
                or C.section_title(theme, w, it.section)
            heights[i] = widgets[i]:getSize().h + (mela and 2 or 0)
            sections[i] = true
        else
            local row = C.row(theme, inner, it)
            widgets[i] = mela and row or C.vgroup({ row, C.separator(theme, w) })
            heights[i] = widgets[i]:getSize().h + (mela and 1 or 0)
        end
    end
    local avail = h - head:getSize().h
    local pages = More.paginate(heights, sections, avail)
    local pager_h = 0
    if #pages > 1 then
        pager_h = C.px(48)
        pages = More.paginate(heights, sections, avail - pager_h)
    end
    self.pages = #pages
    if self.page > #pages then self.page = #pages end
    local out, run = { head }, {}
    local function close_run()
        if #run > 0 then out[#out + 1] = mela and C.group(theme, w, run) or C.vgroup(run) end
        run = {}
    end
    local cont = pages[self.page].continued
    if cont then out[#out + 1] = widgets[cont] end
    for _, idx in ipairs(pages[self.page]) do
        if sections[idx] then
            close_run()
            out[#out + 1] = widgets[idx]
        else
            run[#run + 1] = widgets[idx]
        end
    end
    close_run()
    if #pages <= 1 then return C.top(w, h, C.vgroup(out)) end
    return C.vgroup({
        C.top(w, h - pager_h, C.vgroup(out)),
        C.pager(theme, w, self.page, self.pages, function(p) self:on_page(p - self.page) end),
    })
end

return History
