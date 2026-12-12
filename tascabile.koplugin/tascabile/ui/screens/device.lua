--[[--
Serie sul dispositivo (N-09 dell'audit): tutte le serie con file locali, anche
quelle mai aggiunte alla Libreria, divise per tipo:
- salvate in Libreria con capitoli scaricati;
- non in Libreria ma con capitoli scaricati;
- importate da una cartella;
- solo nella cache della lettura online.
Un download non aggiunge la serie alla Libreria né ai preferiti: qui si
raggiungono comunque, e si possono aggiungere con la pressione lunga.
]]

local Bulk = require("tascabile/ui/bulk")
local C = require("tascabile/ui/components")
local Grid = require("tascabile/ui/grid")
local Library = require("tascabile/storage/library")

local Device = {}
Device.__index = Device

Device.KINDS = { "all", "library", "downloaded", "imported", "cached" }
Device.KIND_LABELS = {
    all = "Tutte", library = "In Libreria", downloaded = "Non in Libreria",
    imported = "Importate", cached = "Solo in cache",
}
local ORDER = { library = 1, downloaded = 2, imported = 3, cached = 4 }

function Device.new(app, kind)
    return setmetatable({ app = app, title = "Sul dispositivo", page = 1, kind = kind or "all" }, Device)
end

function Device:top_bar()
    return {
        title = "Sul dispositivo",
        actions = { { icon = "filter", callback = function() self:kind_menu() end } },
    }
end

function Device:kind_menu()
    local items = {}
    for _, k in ipairs(Device.KINDS) do
        items[#items + 1] = { text = (k == self.kind and "✓ " or "") .. Device.KIND_LABELS[k], callback = function()
            self.kind, self.page = k, 1
            self.app:refresh("flip")
        end }
    end
    self.app:menu("Mostra", items)
end

local function plural(n, one, many) return n .. " " .. (n == 1 and one or many) end

--- Testo sotto il titolo: tipo e quanti capitoli, di che genere.
function Device.describe(entry)
    local kind = Library.device_kind(entry)
    local parts = { Device.KIND_LABELS[kind] or "" }
    if (entry.downloaded_count or 0) > 0 then parts[#parts + 1] = plural(entry.downloaded_count, "scaricato", "scaricati") end
    if kind == "imported" then
        parts[#parts + 1] = plural(entry.imported_count or entry.downloaded_count or 0, "file", "file")
    end
    if (entry.cached_count or 0) > 0 then parts[#parts + 1] = entry.cached_count .. " in cache" end
    if (entry.missing_count or 0) > 0 then parts[#parts + 1] = plural(entry.missing_count, "file mancante", "file mancanti") end
    return table.concat(parts, " · ")
end

function Device:items()
    local lib = self.app.ctx.library
    local list = lib:with_downloads("title", { cached = true })
    local items = {}
    for _, entry in ipairs(list) do
        local kind = Library.device_kind(entry)
        if self.kind == "all" or self.kind == kind then
            items[#items + 1] = {
                key = entry.key, source = entry.source, title = entry.title, cover_url = entry.cover_url,
                kind = entry.kind, subtitle = Device.describe(entry), entry = entry, group = ORDER[kind] or 9,
            }
        end
    end
    -- grouped by kind (saved first), alphabetical inside a group (with_downloads)
    for i, it in ipairs(items) do it.pos = i end
    table.sort(items, function(a, b)
        if a.group ~= b.group then return a.group < b.group end
        return a.pos < b.pos
    end)
    return items
end

function Device:hold_menu(entry)
    local app, lib = self.app, self.app.ctx.library
    local items = {
        { text = "Apri la serie", callback = function() app:open_series(entry) end },
    }
    if not entry.in_library then
        items[#items + 1] = { text = "Aggiungi alla Libreria", callback = function()
            lib:add(entry.key)
            if app:save_data(lib) then app:notice("“" .. entry.title .. "” aggiunta alla Libreria") end
            app:refresh()
        end }
    end
    if entry.source ~= "local" and (entry.downloaded_count or 0) > 0 then
        items[#items + 1] = { text = "Elimina i capitoli scaricati…", callback = function()
            Bulk.delete_downloads(app, entry.key, nil)
        end }
    end
    app:menu(entry.title, items)
end

function Device:on_page(delta)
    local target = self.page + delta
    if target >= 1 and target <= (self.pages or 1) then self.page = target self.app:refresh("flip") end
end

function Device:build(w, h)
    local app, theme = self.app, self.app.theme
    local items = self:items()
    if #items == 0 then
        return C.empty_state(theme, w, h, "Niente sul dispositivo",
            self.kind == "all" and "I capitoli scaricati e le cartelle importate compariranno qui."
                or ("Nessuna serie: " .. Device.KIND_LABELS[self.kind]:lower() .. "."))
    end
    local opts = {
        on_tap = function(item) app:open_series(item.entry) end,
        on_hold = function(item) self:hold_menu(item.entry) end,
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

return Device
