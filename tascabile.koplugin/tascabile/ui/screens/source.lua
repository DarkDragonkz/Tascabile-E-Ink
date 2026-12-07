--[[--
Pagina di una fonte: cataloghi disponibili, ricerca solo in questa fonte e
avviso sulle limitazioni note (es. verifica Cloudflare di Read Comics Online).
]]

local C = require("tascabile/ui/components")

local SourceScreen = {}
SourceScreen.__index = SourceScreen

function SourceScreen.new(app, source)
    return setmetatable({ app = app, source = source, title = source.name }, SourceScreen)
end

function SourceScreen:search()
    local app, source = self.app, self.source
    app:prompt("Cerca in " .. source.name, "", "Titolo", "Cerca", function(q)
        q = (q or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if q == "" then return end
        app:push(require("tascabile/ui/screens/catalog").new(app, { source = source, query = q }))
    end)
end

function SourceScreen:top_bar()
    return { title = self.source.name, actions = { { icon = "search", callback = function() self:search() end } } }
end

function SourceScreen:build(w, h)
    local _ = h
    local app, theme, source = self.app, self.app.theme, self.source
    local lang = source.lang == "it" and "Italiano" or "Inglese"
    local kind = source.kind == "comic" and "Comics occidentali" or "Manga, manhwa, manhua"
    local pad = C.style.mela and C.px(20) or C.px(16)
    local items = {
        C.vspace(C.px(10)),
        C.hgroup({ C.hspace(pad), C.text(theme, lang .. " · " .. kind .. " · " .. source.base_url:gsub("^https://", ""), 15,
            { color = theme.text2, max_width = w - pad * 2 }) }),
    }
    local notice, limited = source:notice_text()
    if notice then
        items[#items + 1] = C.vspace(C.px(8))
        items[#items + 1] = C.hgroup({ C.hspace(pad), C.textbox(theme, (limited and "⚠ " or "") .. notice, w - pad * 2, 15) })
    end
    local Explore = require("tascabile/ui/screens/explore")
    if C.style.mela then
        -- Mela: the catalogues as one rounded group, the search in its own
        local inner = C.group_inner_w(w)
        local rows = {}
        for _, listing in ipairs(source.listings) do
            rows[#rows + 1] = C.row(theme, inner, { title = listing.title,
                callback = function() Explore.open_listing(app, source, listing) end })
        end
        items[#items + 1] = C.group_header(theme, w, "Cataloghi")
        items[#items + 1] = C.group(theme, w, rows)
        items[#items + 1] = C.vspace(C.px(16))
        items[#items + 1] = C.group(theme, w, { C.row(theme, inner, { title = "Cerca in " .. source.name,
            callback = function() self:search() end }) })
        return C.vgroup(items)
    end
    items[#items + 1] = C.vspace(C.px(8))
    items[#items + 1] = C.section_title(theme, w, "Cataloghi")
    for _, listing in ipairs(source.listings) do
        items[#items + 1] = C.row(theme, w, { title = listing.title, callback = function() Explore.open_listing(app, source, listing) end })
        items[#items + 1] = C.separator(theme, w)
    end
    items[#items + 1] = C.row(theme, w, { title = "Cerca in " .. source.name, callback = function() self:search() end })
    items[#items + 1] = C.separator(theme, w)
    return C.vgroup(items)
end

return SourceScreen
