--[[--
Scelta di una cartella o di un file (§30): una schermata di Tascabile al posto
del PathChooser di KOReader, con gli stessi gruppi, righe e pager delle altre.
Mostra solo cartelle (e, per i file, quelli che passano il filtro); i nomi
nascosti restano fuori. Non crea, rinomina né cancella niente.
]]

local C = require("tascabile/ui/components")
local fs = require("tascabile/util/fs")

local Files = {}
Files.__index = Files

--- opts: { title, path, select = "dir" | "file", filter = function(name), on_choose = function(path) }
function Files.new(app, opts)
    local self = setmetatable({
        app = app, title = opts.title or "Scegli", select = opts.select or "dir",
        filter = opts.filter, on_choose = opts.on_choose, page = 1,
    }, Files)
    self.path = Files.existing(opts.path)
    return self
end

local function parent(path)
    local up = path:match("^(.*)/[^/]+$")
    if not up or up == "" then return "/" end
    return up
end
Files.parent = parent

local function join(dir, name)
    return (dir == "/" and "" or dir) .. "/" .. name
end

--- La cartella esistente più vicina a `path` (la cartella dei download può
-- non esistere ancora).
function Files.existing(path)
    path = type(path) == "string" and path:gsub("/+$", "") or ""
    if path == "" then return "/" end
    while path ~= "/" and not fs.is_dir(path) do path = parent(path) end
    return path
end

--- Cartelle e file (se richiesti) dentro `path`, in ordine alfabetico.
function Files.entries(path, select, filter)
    local dirs, files = {}, {}
    for _, name in ipairs(fs.list(path)) do
        if name:sub(1, 1) ~= "." then
            local full = join(path, name)
            if fs.is_dir(full) then
                dirs[#dirs + 1] = name
            elseif select == "file" and fs.is_file(full) and (not filter or filter(name)) then
                files[#files + 1] = name
            end
        end
    end
    local function by_name(a, b) return a:lower() < b:lower() end
    table.sort(dirs, by_name)
    table.sort(files, by_name)
    return dirs, files
end

function Files:top_bar()
    return { title = self.title }
end

function Files:go(path)
    self.path, self.page = path, 1
    self.app:refresh()
end

function Files:choose(path)
    local on_choose = self.on_choose
    self.app:pop()
    if on_choose then on_choose(path) end
end

function Files:on_page(delta)
    local target = self.page + delta
    if target < 1 or target > (self.pages or 1) then return end
    self.page = target
    self.app:refresh("flip")
end

function Files:items()
    local items = {}
    local dirs, files = Files.entries(self.path, self.select, self.filter)
    items[#items + 1] = { section = "Posizione" }
    items[#items + 1] = { title = self.path == "/" and "/" or self.path:match("([^/]+)$"), subtitle = self.path,
        icon = "folder", chevron = false }
    if self.path ~= "/" then
        items[#items + 1] = { title = "Cartella superiore", icon = "back", callback = function() self:go(parent(self.path)) end }
    end
    if self.select == "file" then
        items[#items + 1] = { section = "File" }
        if #files == 0 then
            items[#items + 1] = { title = "Nessun file adatto in questa cartella", chevron = false }
        end
        for _, name in ipairs(files) do
            local full = join(self.path, name)
            items[#items + 1] = { title = name, icon = "book", callback = function() self:choose(full) end }
        end
    end
    if #dirs > 0 then
        items[#items + 1] = { section = "Cartelle" }
        for _, name in ipairs(dirs) do
            local full = join(self.path, name)
            items[#items + 1] = { title = name, icon = "folder", callback = function() self:go(full) end }
        end
    end
    return items
end

function Files:build(w, h)
    local app, theme = self.app, self.app.theme
    local More = require("tascabile/ui/screens/more")
    local mela = C.style.mela
    local inner = mela and C.group_inner_w(w) or w
    local pad = C.px(16)
    local footer
    if self.select == "dir" then
        footer = C.vgroup({ C.vspace(C.px(8)),
            C.hgroup({ C.hspace(pad), C.button(theme, "Usa questa cartella", w - pad * 2,
                function() self:choose(self.path) end, { primary = true }) }),
            C.vspace(C.px(8)) })
    end
    local widgets, heights, sections = {}, {}, {}
    for i, it in ipairs(self:items()) do
        if it.section then
            widgets[i] = mela and C.group_header(theme, w, it.section) or C.section_title(theme, w, it.section)
            heights[i] = widgets[i]:getSize().h + (mela and 2 or 0)
            sections[i] = true
        else
            local opts = { title = it.title, subtitle = it.subtitle, callback = it.callback, chevron = it.chevron }
            if it.icon then
                opts.leading = C.icon(theme, it.icon, C.px(24))
                opts.leading_w = C.px(40)
            end
            local row = C.row(theme, inner, opts)
            widgets[i] = mela and row or C.vgroup({ row, C.separator(theme, w) })
            heights[i] = widgets[i]:getSize().h + (mela and 1 or 0)
        end
    end
    local avail = h - (footer and footer:getSize().h or 0)
    local pages = More.paginate(heights, sections, avail)
    local pager_h = 0
    if #pages > 1 then
        pager_h = C.px(48)
        pages = More.paginate(heights, sections, avail - pager_h)
    end
    self.pages = #pages
    if self.page > #pages then self.page = #pages end
    local out, run = {}, {}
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
    local parts = { C.top(w, avail - pager_h, C.vgroup(out)) }
    if pager_h > 0 then
        parts[#parts + 1] = C.pager(theme, w, self.page, self.pages, function(p) self:on_page(p - self.page) end)
    end
    if footer then parts[#parts + 1] = footer end
    return C.vgroup(parts)
end

return Files
