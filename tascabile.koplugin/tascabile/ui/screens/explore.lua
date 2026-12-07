--[[--
Esplora: ricerca globale (tutte le fonti o una sola) ed elenco delle fonti;
ogni fonte apre i propri cataloghi (`tascabile/ui/screens/source`).
]]

local C = require("tascabile/ui/components")
local FrameContainer = require("ui/widget/container/framecontainer")

local Explore = {}
Explore.__index = Explore

function Explore.new(app)
    return setmetatable({ app = app, title = "Esplora", scope = "all" }, Explore)
end

function Explore.open_listing(app, source, listing)
    local Catalog = require("tascabile/ui/screens/catalog")
    app:push(Catalog.new(app, { source = source, listing = listing }))
end

function Explore.open_source(app, source)
    app:push(require("tascabile/ui/screens/source").new(app, source))
end

--- Chiede il testo e mostra i risultati raggruppati per fonte.
function Explore.global_search(app, scope)
    app:prompt("Cerca manga e comics", "", "Titolo", "Cerca", function(query)
        query = (query or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if query == "" then return end
        local Search = require("tascabile/ui/screens/search")
        if app.tab ~= "explore" then app:switch("explore") end
        app:push(Search.new(app, query, scope or "all"))
    end)
end

function Explore:top_bar()
    local app = self.app
    if app.hub and app:hub() and #app:stack() == 1 then
        -- inside LibriMela: Download and Tascabile's settings as round buttons (its
        -- bottom bar has no room for them); the other sections are rows below
        local pending = app.ctx.queue:pending_count()
        return { title = "Esplora", actions = {
            { icon = "download", count = pending, callback = function()
                app:push(require("tascabile/ui/screens/downloads").new(app)) end },
            { icon = "settings", callback = function() app:open_section("more") end },
        } }
    end
    -- Mela: the search capsule is right below the title, a magnifier as well was doubled
    if C.style.mela then return { title = "Esplora", actions = {} } end
    return {
        title = "Esplora",
        actions = { { icon = "search", callback = function() Explore.global_search(self.app, self.scope) end } },
    }
end

--- Valore breve di una fonte nelle righe di LibriMela (una sola riga per fonte):
-- tipo e lingua (§22). Lo stato lo dice l'icona (Explore.source_icon).
function Explore:source_value(source)
    local kind = source.kind == "comic" and "Comics" or "Manga"
    return kind .. " · " .. (source.lang == "it" and "Italiano" or "Inglese")
end

--- Icona dello stato di una fonte, presente sia in LibriMela sia in Tascabile:
-- «warning» accesso limitato, «wifi» attraverso il Network Gateway, «explore» diretta.
function Explore.source_icon(source)
    if select(2, source:notice_text()) then return "warning" end
    if source.gateway and source.gateway_id then return "wifi" end
    return "explore"
end

--- Titolo del gruppo delle fonti: dice anche se il dispositivo è offline.
function Explore.sources_caption()
    return require("tascabile/network/status").offline() and "Fonti · sei offline" or "Fonti"
end

--- Dentro LibriMela (App:hub): le sezioni di Tascabile che la barra in basso di
-- LibriMela non ha, come righe di un gruppo «Tascabile». { label, value, callback }.
function Explore:hub_rows()
    local app = self.app
    local lib = app.ctx.library
    local updated, series = 0, 0
    for _, e in ipairs(lib:list("all", "updated")) do
        series = series + 1
        if (e.new_chapters or 0) > 0 then updated = updated + 1 end
    end
    -- icons that exist in LibriMela (iconFile) and in Tascabile
    return {
        { label = "Novità", icon = "bookmark", value = updated > 0 and (updated .. " serie") or "Nessuna",
          callback = function() app:open_section("updates") end },
        { label = "Libreria di Tascabile", icon = "library", value = tostring(series),
          callback = function() app:open_section("library") end },
        { label = "Cronologia", icon = "clock",
          callback = function() app:push(require("tascabile/ui/screens/history").new(app)) end },
    }
end

--- Dentro LibriMela 1.2: didascalia e gruppi costruiti da LibriMela (come «Altro» e
-- «Cerca»); nil se un mattone manca, e allora si usano quelli di Tascabile.
function Explore:lm_groups(w, sources)
    local lm = C.lm_blocks()
    if not lm or #sources == 0 then return nil end
    local app = self.app
    local margin = C.px(16)
    local gw = w - margin * 2
    local scope = lm.group({ width = gw, rows = { { label = "Cerca in", value = self:scope_label(),
        callback = function() self:choose_scope() end } } })
    local caption = lm.groupCaption(Explore.sources_caption(), gw)
    local rows = {}
    for _, source in ipairs(sources) do
        rows[#rows + 1] = { label = source.name, icon = Explore.source_icon(source), value = self:source_value(source),
            callback = function() Explore.open_source(app, source) end }
    end
    local list = lm.group({ width = gw, rows = rows })
    if not (scope and caption and list) then return nil end
    local function inset(wd) return C.hgroup({ C.hspace(margin), wd }) end
    local out = { inset(scope), C.vspace(C.px(18)) }
    local src_at
    if app:hub() then
        local hub_caption = lm.groupCaption("Tascabile", gw)
        local hub_rows = {}
        for _, r in ipairs(self:hub_rows()) do
            hub_rows[#hub_rows + 1] = { label = r.label, icon = r.icon, value = r.value, chevron = true, callback = r.callback }
        end
        local hub = lm.group({ width = gw, rows = hub_rows })
        if not (hub_caption and hub) then return nil end
        out[#out + 1] = inset(hub_caption)
        out[#out + 1] = inset(hub)
        out[#out + 1] = C.vspace(C.px(18))
    end
    src_at = #out + 1
    out[#out + 1] = inset(caption)
    out[#out + 1] = inset(list)
    return out, src_at
end

function Explore:scope_label()
    if self.scope == "all" then return "Tutte le fonti" end
    local s = self.app.ctx:source(self.scope)
    return s and s.name or "Tutte le fonti"
end

function Explore:choose_scope()
    local app = self.app
    -- V-02: the current choice ticked, as in every other menu
    local function mark(id) return (self.scope or "all") == id and "✓ " or "" end
    local items = { { text = mark("all") .. "Tutte le fonti", callback = function() self.scope = "all" app:refresh() end } }
    for _, s in ipairs(app.ctx:enabled_sources()) do
        items[#items + 1] = { text = mark(s.id) .. s.name, callback = function() self.scope = s.id app:refresh() end }
    end
    app:menu("Cerca in", items)
end

function Explore:source_subtitle(source)
    local lang = source.lang == "it" and "Italiano" or "Inglese"
    local kind = source.kind == "comic" and "Comics" or "Manga, manhwa, manhua"
    return lang .. " · " .. kind .. (select(2, source:notice_text()) and " · accesso limitato"
        or (source.gateway and source.gateway_id and " · via gateway" or ""))
end

--- Mela: search capsule, then «Cerca in» and the sources as rounded groups.
-- In orizzontale, se non ci sta in altezza: ricerca e sezioni a sinistra, fonti a destra.
function Explore:build_mela(w, h)
    local items, src_at = self:mela_parts(w)
    local one = C.vgroup(items)
    if not h or not src_at or w <= h * 1.15 or one:getSize().h <= h then return one end
    -- the sources (name and kind on one row) get the wider column
    local lw = math.floor(w * 0.42)
    local left = self:mela_parts(lw)
    local right, r_at = self:mela_parts(w - lw)
    local top, list = {}, { C.vspace(C.px(4)) }
    for i = 1, src_at - 1 do top[#top + 1] = left[i] end
    for i = r_at, #right do list[#list + 1] = right[i] end
    return C.hgroup({ C.top(lw, h, C.vgroup(top)), C.top(w - lw, h, C.vgroup(list)) }, "top")
end

--- Le parti di Esplora (Mela) per la larghezza `w`, e dove cominciano le fonti.
function Explore:mela_parts(w)
    local app, theme = self.app, self.app.theme
    local pad = C.px(18)
    local inner = C.group_inner_w(w)
    local items = {
        C.vspace(C.px(4)),
        C.hgroup({ C.hspace(pad), C.search_field(theme, w - pad * 2, "Cerca titoli",
            function() Explore.global_search(app, self.scope) end) }),
        C.vspace(C.px(8)),
    }
    local sources = app.ctx:enabled_sources()
    local lm, lm_src = self:lm_groups(w, sources)
    if lm then
        for _, wd in ipairs(lm) do items[#items + 1] = wd end
        return items, lm_src and (lm_src + 3)
    end
    items[#items + 1] = C.group(theme, w, { C.row(theme, inner, { title = "Cerca in", right = self:scope_label(),
        height = C.px(52), callback = function() self:choose_scope() end }) })
    if app.hub and app:hub() then
        -- inside LibriMela without its building blocks (API 1.1 or older): same rows
        items[#items + 1] = C.group_header(theme, w, "Tascabile")
        local hub = {}
        for _, r in ipairs(self:hub_rows()) do
            hub[#hub + 1] = C.row(theme, inner, { title = r.label, right = r.value, height = C.px(52), callback = r.callback,
                leading = C.icon(theme, r.icon, C.px(22)), leading_w = C.px(38) })
        end
        items[#items + 1] = C.group(theme, w, hub)
    end
    if #sources == 0 then
        items[#items + 1] = C.empty_state(theme, w, C.px(300), "Nessuna fonte attiva",
            "Attiva almeno una fonte in " .. app:settings_path("Fonti", "Gestione delle fonti") .. ".", "Gestisci fonti",
            function() app:push(require("tascabile/ui/screens/sources").new(app)) end)
        return items
    end
    local src_at = #items + 1
    items[#items + 1] = C.group_header(theme, w, Explore.sources_caption())
    local rows = {}
    for _, source in ipairs(sources) do
        rows[#rows + 1] = C.row(theme, inner, { title = source.name, subtitle = self:source_subtitle(source),
            leading = C.icon(theme, Explore.source_icon(source), C.px(22)), leading_w = C.px(38),
            callback = function() Explore.open_source(app, source) end })
    end
    items[#items + 1] = C.group(theme, w, rows)
    return items, src_at
end

function Explore:build(w, h)
    if C.style.mela then return self:build_mela(w, h) end
    local app, theme = self.app, self.app.theme
    local pad = C.px(16)
    local field_h = C.px(52)
    local field = C.tap(C.hgroup({
        C.hspace(pad),
        FrameContainer:new({
            bordersize = C.px(1), color = theme.separator, background = theme.card,
            radius = C.RADIUS, padding = 0, width = w - pad * 2, height = field_h,
            C.hgroup({ C.hspace(C.px(12)), C.center(C.px(32), field_h, C.icon(theme, "search", C.px(26))),
                C.hspace(C.px(8)), C.left(w - pad * 2 - C.px(60), field_h, C.text(theme, "Cerca titoli", 18, { color = theme.text2 })) }),
        }),
    }), function() Explore.global_search(app, self.scope) end, nil, w, C.px(60))

    local items = { C.vspace(C.px(12)), field }
    items[#items + 1] = C.row(theme, w, { title = "Cerca in", right = self:scope_label(), height = C.px(52),
        callback = function() self:choose_scope() end })
    items[#items + 1] = C.separator(theme, w)
    items[#items + 1] = C.vspace(C.px(8))
    items[#items + 1] = C.section_title(theme, w, Explore.sources_caption())

    local sources = app.ctx:enabled_sources()
    for _, source in ipairs(sources) do
        items[#items + 1] = C.row(theme, w, {
            title = source.name,
            subtitle = self:source_subtitle(source),
            leading = C.icon(theme, Explore.source_icon(source), C.px(22)), leading_w = C.px(38),
            callback = function() Explore.open_source(app, source) end,
        })
        items[#items + 1] = C.separator(theme, w)
    end
    if #sources == 0 then
        items[#items + 1] = C.empty_state(theme, w, C.px(300), "Nessuna fonte attiva",
            "Attiva almeno una fonte in " .. app:settings_path("Fonti", "Gestione delle fonti") .. ".", "Gestisci fonti",
            function() app:push(require("tascabile/ui/screens/sources").new(app)) end)
    end
    local _ = h
    return C.vgroup(items)
end

return Explore
