--[[--
Cronologia di lettura (ultimi 200 capitoli aperti), dalla più recente.
]]

local Bridge = require("tascabile/reader/bridge")
local C = require("tascabile/ui/components")
local Grid = require("tascabile/ui/grid")

local History = {}
History.__index = History

function History.new(app)
    return setmetatable({ app = app, title = "Cronologia", page = 1 }, History)
end

function History:on_page(delta)
    local target = self.page + delta
    if target >= 1 and target <= (self.pages or 1) then self.page = target self.app:refresh("flip") end
end

function History:build(w, h)
    local app, theme = self.app, self.app.theme
    local lib = app.ctx.library
    local items = {}
    for _, item in ipairs(lib:history()) do
        local entry = lib:get(item.key)
        if entry then
            local ch = lib:find_chapter(item.key, item.chapter)
            local progress = lib:progress(item.key, item.chapter)
            local pct = progress and progress.percent and math.floor(progress.percent * 100) .. "%" or ""
            items[#items + 1] = {
                key = entry.key, source = entry.source, title = entry.title, cover_url = entry.cover_url,
                subtitle = (ch and ch.label or item.chapter) .. " · " .. os.date("%d/%m %H:%M", item.at),
                badge = pct, chapter = item.chapter, entry = entry,
            }
        end
    end
    if #items == 0 then return C.empty_state(theme, w, h, "Cronologia vuota", "I capitoli aperti compariranno qui.") end
    local opts = {
        on_tap = function(item)
            local ok, err = Bridge.read(app.ctx, item.key, item.chapter, { app = app })
            if not ok and err then app:alert(err) end
        end,
        on_hold = function(item) app:open_series(item.entry) end,
    }
    return (C.paged(theme, w, h, function(body_h)
        local body, L = Grid.build_list(app, self, items, self.page, w, body_h, opts)
        self.pages = math.max(1, math.ceil(#items / L.per_page))
        if self.page > self.pages then
            self.page = self.pages
            body = Grid.build_list(app, self, items, self.page, w, body_h, opts)
        end
        return body, self.pages
    end, function() return self.page end, function(p) self:on_page(p - self.page) end))
end

return History
