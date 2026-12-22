--[[--
Tracking AniList di una serie (mockup approvato l'08/12/2026):
- da dove viene il collegamento (il link nella pagina della fonte, o scelto a mano);
- capitolo sul Kindle e su AniList, stato di lettura (un tocco lo cambia);
- ultima sincronizzazione e invii in coda, «Sincronizza ora»;
- «Non è questo? Scegli il titolo giusto»: ricerca su AniList;
- «Scollega da AniList».
Senza accesso: «Accedi ad AniList» (schermata dell'account).

Qui c'è anche `Tracking.attach(app)`: le domande del tracciamento (tornare indietro
chiede sempre conferma) e il ridisegno quando arriva una sincronizzazione.
]]

local AniList = require("tascabile/network/anilist")
local C = require("tascabile/ui/components")
local Library = require("tascabile/storage/library")
local Logos = require("tascabile/ui/logos")
local Sheet = require("tascabile/ui/sheet")

local Tracking = {}
Tracking.__index = Tracking

function Tracking.new(app, key)
    local self = setmetatable({ app = app, key = key, page = 1, results = nil, searching = false }, Tracking)
    self.title = "Tracking AniList"
    return self
end

function Tracking:top_bar()
    return { title = self.title }
end

local function tracker_of(app) return app.ctx.tracker end

function Tracking:on_enter()
    if self.app.ctx.check_anilist_file then self.app.ctx:check_anilist_file(self.app) end
    local tracker = tracker_of(self.app)
    if not self.listener then
        self.listener = function() self.app:refresh_soon(self) end
        tracker:on_change(self.listener)
    end
    -- the latest from AniList when the page opens (silent offline)
    if tracker:tracking(self.key) and tracker:logged_in() then tracker:sync(self.key) end
    -- not linked yet: what AniList suggests for this title
    if not tracker:tracking(self.key) and not tracker:known_media(self.key) and not self.results then self:search() end
end

--- Ritorno dalla lettura (TS-UI-08): di nuovo il listener, senza rileggere AniList.
function Tracking:on_restore()
    -- a search in flight was cancelled with the window (revisione della 0.35.0)
    self.searching = false
    if not self.listener then
        self.listener = function() self.app:refresh_soon(self) end
        tracker_of(self.app):on_change(self.listener)
    end
end

function Tracking:on_leave()
    if self.listener then tracker_of(self.app):off_change(self.listener) self.listener = nil end
    self.app:save_ctx()
end

--- Le domande del tracciamento nella finestra di Tascabile, e il ridisegno della
-- schermata quando cambia qualcosa. Restituisce la funzione per staccarle.
function Tracking.attach(app)
    local tracker = tracker_of(app)
    local function ask(q, _, answer)
        local buttons = {}
        for _, b in ipairs(q.buttons) do
            buttons[#buttons + 1] = { text = b.text, bold = b == q.buttons[1], callback = function() answer(b.id) end }
        end
        Sheet.choice(q.title, q.text, buttons, { app = app, on_cancel = function() answer(nil) end })
    end
    local function changed()
        local screen = app:current()
        if screen and not app.closed then app:refresh_soon(screen) end
    end
    tracker:attach(ask)
    tracker:on_change(changed)
    return function()
        tracker:detach(ask)
        tracker:off_change(changed)
    end
end

function Tracking:entry()
    return self.app.ctx.tracker:entry(self.key)
end

--- X-2: «Annulla» sulla ricerca.
function Tracking:cancel_search()
    self.app:cancel_tasks(self)
    self.search_token = nil
    self.searching, self.results, self.error = false, {}, "Ricerca annullata"
    self.app:refresh_if_current(self)
end

function Tracking:search(query)
    local app = self.app
    local e = self:entry()
    query = query or self.query or (e and e.title) or ""
    self.query, self.searching, self.results, self.error = query, true, nil, nil
    self.wait_since = os.time()
    local client = tracker_of(app):client()
    local token = {}
    self.search_token = token
    app:online(function()
        if self.search_token ~= token then return end
        if not self.searching then
            self.searching, self.results, self.error = true, nil, nil
            app:refresh_if_current(self)
        end
        app:task(self, function() return client:search(query, 8) end, function(result, err)
            -- revisione della 0.36.0: an older search finishing later is not shown
            if self.search_token ~= token then return end
            self.search_token = nil
            self.searching = false
            self.results = result or {}
            self.error = not result and C.error_title(err) or nil
            app:refresh_if_current(self)
        end)
    end, function(err)
        if self.search_token ~= token then return end
        self.searching, self.results, self.error = false, {}, C.error_title(err)
    end)
    app:refresh()
end

function Tracking:choose(media)
    local app, tracker = self.app, tracker_of(self.app)
    local function apply()
        local ok, err = tracker:track(self.key, media, "search")
        if not ok then return app:alert(tostring(err)) end
        if app:save_ctx() then app:notice("Collegata a «" .. (media.title or "AniList") .. "»") end
        app:refresh()
    end
    -- S-03: on AniList the current entry stays as it is: no confirmation
    apply()
end

function Tracking:link_known()
    local tracker = tracker_of(self.app)
    local media = tracker:known_media(self.key)
    if not media then return end
    tracker:track(self.key, { id = media }, "link")
    self.app:save_ctx()
    self.app:refresh()
end

function Tracking:status_menu()
    local app, lib = self.app, self.app.ctx.library
    local e, p = self:entry()
    local items = {}
    for _, status in ipairs(Library.STATUSES) do
        local mark = (e.in_library and e.reading_status == status) and "✓ " or ""
        items[#items + 1] = { text = mark .. Library.STATUS_LABELS[status], callback = function()
            lib:set_status(p, status)
            app:save_data(lib)
            app:refresh()
        end }
    end
    app:menu("Stato di lettura", items)
end

--- S-03: on AniList the entry stays as it is: at once, with a notice.
function Tracking:untrack()
    local app = self.app
    tracker_of(app):untrack(self.key)
    app:notice("Scollegata da AniList: qui non si sincronizza più")
    app:refresh()
end

function Tracking:open_account()
    local Account = require("tascabile/ui/screens/anilist")
    self.app:push(Account.new(self.app))
end

local function chapter(n) return "Cap. " .. tostring(math.floor(tonumber(n) or 0)) end

function Tracking:build(w, h)
    local app, theme = self.app, self.app.theme
    local tracker = tracker_of(app)
    local lib = app.ctx.library
    local e, p = self:entry()
    local inner = C.group_inner_w(w)
    local blocks = {}
    if not e then return C.empty_state(theme, w, h, "Serie non trovata", "") end
    local t = e.tracking

    -- the series and where the link comes from
    local source = app.ctx:source(e.source)
    local via
    if t and t.via == "search" then
        via = "Scelto a mano su AniList"
    elseif t then
        via = "Collegato dal link nella pagina di " .. (source and source.name or e.source)
    else
        via = "Non collegata ad AniList"
    end
    blocks[#blocks + 1] = C.vgroup({ C.vspace(C.px(8)), C.group(theme, w, { C.row(theme, inner, {
        title = e.title or "", subtitle = via, bold = true, chevron = false,
        leading = Logos.widget(theme, t and "anilist" or e.source, 30), leading_w = C.px(44), height = C.px(64),
    }) }, { no_top = true }) })

    if not tracker:logged_in() then
        blocks[#blocks + 1] = C.group(theme, w, { C.row(theme, inner, {
            title = tracker.account:token() and "Accedi di nuovo ad AniList" or "Accedi ad AniList",
            subtitle = "Serve per sincronizzare capitoli e stati", bold = true,
            callback = function() self:open_account() end,
        }) })
    end

    if t then
        local n = lib:work_progress(p)
        local remote = t.remote ~= nil and chapter(t.remote) or "—"
        if t.checked_at and t.remote == 0 and not t.remote_status then remote = "non in lista" end
        local status = e.in_library and Library.STATUS_LABELS[e.reading_status] or "Fuori dalla Libreria"
        local rows = {
            C.row(theme, inner, { title = "Su questo Kindle", right = chapter(n), chevron = false }),
            C.row(theme, inner, { title = "Su AniList", right = remote, chevron = false,
                subtitle = t.remote_status and AniList.LABELS[t.remote_status] or nil }),
            C.row(theme, inner, { title = "Stato", right = status or "—", callback = function() self:status_menu() end }),
        }
        blocks[#blocks + 1] = C.vgroup({ C.group_header(theme, w, "Sincronizzazione"), C.group(theme, w, rows) })
        local parts = {}
        if t.checked_at then parts[#parts + 1] = "Sincronizzato alle " .. os.date("%H:%M", t.checked_at) end
        local q = tracker:queued(p)
        parts[#parts + 1] = q and "1 invio in coda" or "nessun invio in coda"
        if tracker.last_error then parts[#parts + 1] = tracker.last_error end
        blocks[#blocks + 1] = C.note(theme, w, table.concat(parts, " · ") ..
            ". Avanzare non chiede conferma; tornare indietro sì, sempre.")
        -- 0.44.2: inside LibriMela from its page margin, as the lists above
        local pad = C.page_pad(C.px(16))
        local bw = math.floor((w - pad * 2 - C.px(16)) / 2)
        blocks[#blocks + 1] = C.vgroup({ C.hgroup({ C.hspace(pad),
            C.button(theme, "Sincronizza ora", bw, function()
                if not tracker:logged_in() then return self:open_account() end
                app:online(function() tracker:pull({ force = true }) app:notice("Sincronizzazione avviata") end)
            end, { primary = true, height = C.px(44), size = 16 }),
            C.hspace(C.px(16)),
            C.button(theme, "Scollega da AniList", bw, function() self:untrack() end, { height = C.px(44), size = 16 }),
        }), C.vspace(C.px(8)) })
    else
        local known, from = tracker:known_media(p)
        if known then
            local src = app.ctx:source(from)
            blocks[#blocks + 1] = C.vgroup({ C.group_header(theme, w, "Dalla pagina della fonte"), C.group(theme, w, { C.row(theme, inner, {
                title = "AniList n. " .. known, subtitle = "Link nella pagina di " .. (src and src.name or from),
                leading = Logos.widget(theme, "anilist", 26), leading_w = C.px(40),
                trailing = C.button(theme, "Collega", C.px(120), function() self:link_known() end, { height = C.px(38), size = 14, primary = true }),
            }) }) })
        end
    end

    -- choose the right title
    local found = {}
    if self.searching then
        found[#found + 1] = C.wait_state(theme, w, C.px(150), { title = "Cerco «" .. (self.query or "") .. "»", text = "AniList",
            since = self.wait_since, on_cancel = function() self:cancel_search() end })
    elseif self.results then
        local rows = {}
        for _, m in ipairs(self.results) do
            local linked = t and t.media == m.id
            local sub = {}
            if m.format then sub[#sub + 1] = m.format == "MANGA" and "Manga" or (m.format == "ONE_SHOT" and "One shot" or m.format) end
            if m.year then sub[#sub + 1] = tostring(m.year) end
            if m.chapters then sub[#sub + 1] = m.chapters .. " capitoli" end
            rows[#rows + 1] = C.row(theme, inner, {
                title = m.title, subtitle = table.concat(sub, " · "),
                trailing = linked and C.text(theme, "Collegato", 15, { bold = true })
                    or C.button(theme, "Scegli", C.px(110), function() self:choose(m) end, { height = C.px(38), size = 14 }),
            })
        end
        if #rows > 0 then found[#found + 1] = C.group(theme, w, rows) end
        if #rows == 0 then found[#found + 1] = C.note(theme, w, self.error or "Nessun risultato su AniList.") end
    end
    blocks[#blocks + 1] = C.vgroup({
        C.group_header(theme, w, t and "Non è questo? Scegli il titolo giusto" or "Scegli il titolo su AniList"),
        C.group(theme, w, { C.row(theme, inner, {
            title = "Cerca su AniList", subtitle = self.query and ("«" .. self.query .. "»") or (e.title or ""),
            callback = function()
                app:prompt("Cerca su AniList", self.query or e.title or "", "Titolo", "Cerca", function(value)
                    if value and value ~= "" then self:search(value) end
                end)
            end,
        }) }),
        C.vgroup(found),
    })
    return C.block_pages(theme, w, h, blocks, self, function(pg) self.page = pg app:refresh("page") end)
end

return Tracking
