--[[--
Home: "Continua a leggere" (dati reali della libreria, utilizzabile offline)
e accessi rapidi a cataloghi, aggiornamenti, download e fonti.
Nessun contenuto si aggiorna da solo: la Home cambia solo quando cambiano i dati.
]]

local Bridge = require("tascabile/reader/bridge")
local C = require("tascabile/ui/components")
local Grid = require("tascabile/ui/grid")

local Home = {}
Home.__index = Home

function Home.new(app)
    return setmetatable({ app = app, title = "Tascabile" }, Home)
end

function Home:top_bar()
    local app = self.app
    return {
        title = "Tascabile",
        actions = {
            { icon = "search", callback = function() require("tascabile/ui/screens/explore").global_search(app) end },
            { icon = "settings", callback = function() app:switch("more") end },
        },
    }
end

function Home:on_show() end

local function continue_item(entry)
    local item = Grid.from_entry(entry)
    item.badge = nil
    return item
end

function Home:resume(entry)
    local ch = entry.last_chapter
    if not ch then return self.app:open_series(entry) end
    local ok, err = Bridge.read(self.app.ctx, entry.key, ch.id, { app = self.app })
    if not ok and err then self.app:alert(err) end
end

function Home:links()
    local app, ctx = self.app, self.app.ctx
    local Explore = require("tascabile/ui/screens/explore")
    local links = {}
    for _, source in ipairs(ctx:enabled_sources()) do
        local label = (source.kind == "comic" and "Comics in " or "Manga in ") .. (source.lang == "it" and "italiano" or "inglese")
        links[#links + 1] = { title = label, right = source.name, callback = function()
            Explore.open_listing(app, source, source.listings[1])
        end }
    end
    local updates = 0
    for _, e in ipairs(ctx.library:list("all")) do
        if (e.new_chapters or 0) > 0 then updates = updates + 1 end
    end
    local queue_jobs = #ctx.queue:jobs()
    links[#links + 1] = { title = "Ultimi aggiornamenti", right = updates > 0 and (updates .. " serie") or nil,
        callback = function() app:push(require("tascabile/ui/screens/updates").new(app)) end }
    links[#links + 1] = { title = "Download", right = queue_jobs > 0 and (queue_jobs .. " in coda") or nil,
        callback = function() app:push(require("tascabile/ui/screens/downloads").new(app)) end }
    links[#links + 1] = { title = "Gestione delle fonti",
        callback = function() app:push(require("tascabile/ui/screens/sources").new(app)) end }
    return links
end

function Home:build(w, h)
    local app, theme = self.app, self.app.theme
    local ctx = app.ctx
    local cont = ctx.library:continue_reading(3)

    -- bottom part first: its real height decides how large the covers can be
    local bottom = { C.separator(theme, w), C.vspace(C.px(4)), C.section_title(theme, w, "Esplora") }
    for _, l in ipairs(self:links()) do
        bottom[#bottom + 1] = C.row(theme, w, l)
        bottom[#bottom + 1] = C.separator(theme, w)
    end
    local bottom_group = C.vgroup(bottom)
    local title = C.section_title(theme, w, "Continua a leggere",
        #ctx.library:history(1) > 0 and "Cronologia" or nil,
        function() app:push(require("tascabile/ui/screens/history").new(app)) end)
    local grid_h = h - bottom_group:getSize().h - title:getSize().h - C.px(8)

    local middle
    if #cont == 0 then
        middle = C.center(w, math.min(grid_h, C.px(160)), C.textbox(theme,
            "Qui compariranno i capitoli che stai leggendo.\nCerca un titolo in Esplora o apri la Libreria.",
            w - C.px(64), 16, { align = "center", color = theme.text2 }))
    else
        local list = {}
        for _, e in ipairs(cont) do list[#list + 1] = continue_item(e) end
        middle = Grid.build(app, self, list, 1, w, grid_h, 3, {
            rows = 1,
            progress = true,
            on_tap = function(item) self:resume(item.entry) end,
            on_hold = function(item) app:open_series(item.entry) end,
        })
    end
    return C.vgroup({ title, middle, C.vspace(C.px(8)), bottom_group })
end

return Home
