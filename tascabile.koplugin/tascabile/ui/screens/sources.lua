--[[--
Gestione delle fonti: attivazione/disattivazione, stato verificato e prova di
connessione (una richiesta alla pagina principale della fonte).
]]

local C = require("tascabile/ui/components")

local Sources = {}
Sources.__index = Sources

function Sources.new(app)
    return setmetatable({ app = app, title = "Fonti", checks = {}, page = 1 }, Sources)
end

function Sources:on_page(delta)
    local target = self.page + delta
    if target >= 1 and target <= (self.pages or 1) then
        self.page = target
        self.app:refresh("flip")
    end
end

--- Da dove arrivano le immagini di una fonte del gateway (dopo la verifica).
function Sources.images_note(source)
    if not (source.gateway and source.gateway_id) then return "" end
    return source:images_via_gateway() and " · immagini dal gateway" or " · immagini scaricate direttamente"
end

--- Stato della verifica: testo breve a destra e dettaglio sotto.
function Sources:check_status(source)
    local check = self.checks[source.id]
    if not check then return nil, "Una richiesta alla prima pagina del catalogo" end
    if check.running then return "In corso…", "Una richiesta alla prima pagina del catalogo" end
    if check.ok then return "Raggiungibile", check.count .. " titoli nella prima pagina" .. Sources.images_note(source) end
    return "Non raggiungibile", (check.err and check.err.message) or "Errore"
end

--- Mela: un gruppo per fonte (interruttore, lingua e tipo, avviso, verifica), a pagine.
--- Interruttore 18+ di una fonte: acceso solo dopo una conferma.
function Sources:toggle_adult(source)
    local app, s = self.app, self.app.ctx.settings
    if s:show_adult(source.id) then
        s:set_show_adult(source.id, false) app:save_data(s) app:refresh()
        return
    end
    app:confirm("Mostrare in " .. source.name .. " i titoli per adulti (segnalati 18+ o hentai)?", "Mostra", function()
        s:set_show_adult(source.id, true) app:save_data(s) app:refresh()
    end, { title = "Contenuti per adulti" })
end

function Sources:build_mela(w, h)
    local app, theme = self.app, self.app.theme
    local s = app.ctx.settings
    local inner = C.group_inner_w(w)
    local pad = C.px(16)
    local blocks = {}
    for _, source in ipairs(app.ctx:all_sources()) do
        local enabled = s:source_enabled(source.id)
        local function toggle() s:set_source_enabled(source.id, not enabled) app:save_data(s) app:refresh() end
        -- language, kind and address under «Attiva»: one row less, so the 18+ switch
        -- does not push a source onto a page of its own
        local rows = {
            C.row(theme, inner, { title = "Attiva", trailing = C.switch(theme, enabled, toggle), height = C.px(60),
                subtitle = (source.lang == "it" and "Italiano" or "Inglese") .. " · " .. (source.kind == "comic" and "Comics" or "Manga")
                    .. " · " .. (source.base_url or ""):gsub("^https://", ""),
                callback = toggle }),
        }
        if source.adult_content then
            local function adult() self:toggle_adult(source) end
            rows[#rows + 1] = C.row(theme, inner, { title = "Contenuti per adulti", subtitle = "Titoli 18+ e hentai",
                trailing = C.switch(theme, s:show_adult(source.id), adult), height = C.px(60), callback = adult })
        end
        local notice, limited = source:notice_text()
        if notice then
            rows[#rows + 1] = C.vgroup({ C.vspace(C.px(10)),
                C.hgroup({ C.hspace(pad), C.notice(theme, inner - pad * 2, notice, limited, 14, theme.text2) }),
                C.vspace(C.px(10)) })
        end
        local right, detail = self:check_status(source)
        local running = self.checks[source.id] and self.checks[source.id].running
        rows[#rows + 1] = C.row(theme, inner, { title = "Verifica connessione", subtitle = detail, subtitle_lines = 3, right = right,
            callback = not running and function() self:check(source) end or nil, chevron = not running })
        blocks[#blocks + 1] = C.vgroup({ C.group_header(theme, w, source.name), C.group(theme, w, rows) })
    end
    local note = C.vgroup({ C.vspace(C.px(14)), C.hgroup({ C.hspace(C.px(20)), C.textbox(theme,
        "Tascabile legge solo pagine pubbliche delle fonti, non aggira paywall o DRM e non esegue codice dei siti. Le verifiche anti-bot passano solo dal tuo Network Gateway, se lo imposti.",
        w - C.px(40), 14, { color = theme.text2 }) }) })
    blocks[#blocks + 1] = note
    local function paginate(avail)
        local pages, cur, used = {}, {}, 0
        for _, b in ipairs(blocks) do
            local bh = b:getSize().h
            if #cur > 0 and used + bh > avail then pages[#pages + 1] = cur cur, used = {}, 0 end
            cur[#cur + 1] = b
            used = used + bh
        end
        if #cur > 0 then pages[#pages + 1] = cur end
        return pages
    end
    local pages = paginate(h)
    local ph = C.px(48)
    if #pages > 1 then pages = paginate(h - ph) end
    self.pages = #pages
    if self.page > self.pages then self.page = self.pages end
    local body = C.top(w, #pages > 1 and h - ph or h, C.vgroup(pages[self.page]))
    if #pages == 1 then return body end
    return C.vgroup({ body, C.pager(theme, w, self.page, self.pages, function(pg) self.page = pg app:refresh("flip") end) })
end

--- Ritorno dalla lettura: una verifica in volo è stata annullata con la finestra.
function Sources:on_restore()
    for id, check in pairs(self.checks) do
        if check.running then self.checks[id] = nil end
    end
end

function Sources:check(source)
    local app = self.app
    -- revisione della 0.35.0: KOReader runs `fn` later if the Wi-Fi comes on after the
    -- offline notice; only the latest request runs, and it shows «in corso» again
    local token = {}
    self.check_tokens = self.check_tokens or {}
    self.check_tokens[source.id] = token
    self.checks[source.id] = { running = true }
    app:refresh()
    app:online(function()
        if self.check_tokens[source.id] ~= token then return end
        self.check_tokens[source.id] = nil
        if not (self.checks[source.id] and self.checks[source.id].running) then
            self.checks[source.id] = { running = true }
            app:refresh_if_current(self)
        end
        local gateway = source.gateway
        app:task(self, function()
            local listing = source.listings[1]
            -- with the gateway: its image route for this source, read again every time
            local gateway_status = source.gateway and source.gateway_id and (source.gateway:status())
            local res, err = source:catalog(listing.id, 1, {}, { show_adult = false })
            if not res then
                if type(err) == "table" then err.gateway_status = gateway_status end
                return nil, err
            end
            return { count = #res.items, gateway_status = gateway_status }
        end, function(result, err)
            local gateway_status = (result and result.gateway_status) or (type(err) == "table" and err.gateway_status)
            if gateway_status then app.ctx:remember_gateway_status(gateway_status, nil, gateway) end
            self.checks[source.id] = result and { ok = true, count = result.count } or { ok = false, err = err }
            app:refresh_if_current(self)
        end)
    end, function(err)
        self.checks[source.id] = { ok = false, err = err }
        app:refresh_if_current(self) -- TS-UI-03: not «in corso» while the Wi-Fi is off
    end)
end

function Sources:build(w, h)
    if C.style.mela then return self:build_mela(w, h) end
    local app, theme = self.app, self.app.theme
    local s = app.ctx.settings
    -- one block per source, on pages (§1.2: every screen within its height)
    local blocks = { C.vspace(C.px(8)) }
    for _, source in ipairs(app.ctx:all_sources()) do
        local items = {}
        local enabled = s:source_enabled(source.id)
        local check = self.checks[source.id]
        local status
        if check and check.running then status = "Verifica in corso…"
        elseif check and check.ok then status = "Raggiungibile · " .. check.count .. " titoli nella prima pagina" .. Sources.images_note(source)
        elseif check then status = "Non raggiungibile: " .. ((check.err and check.err.message) or "errore")
        end
        items[#items + 1] = C.section_title(theme, w, source.name)
        items[#items + 1] = C.hgroup({ C.hspace(C.px(16)), C.text(theme,
            (source.lang == "it" and "Italiano" or "Inglese") .. " · " .. (source.kind == "comic" and "Comics" or "Manga") .. " · " .. source.base_url:gsub("^https://", ""),
            14, { color = theme.text2, max_width = w - C.px(32) }) })
        local notice, limited = source:notice_text()
        if notice then
            items[#items + 1] = C.vspace(C.px(4))
            items[#items + 1] = C.hgroup({ C.hspace(C.px(16)), C.notice(theme, w - C.px(32), notice, limited, 14, theme.text2) })
        end
        if status then
            items[#items + 1] = C.vspace(C.px(4))
            items[#items + 1] = C.hgroup({ C.hspace(C.px(16)), C.textbox(theme, status, w - C.px(32), 14) })
        end
        items[#items + 1] = C.vspace(C.px(8))
        local bw = math.floor((w - C.px(48)) / 2)
        items[#items + 1] = C.hgroup({
            C.hspace(C.px(16)),
            C.button(theme, enabled and "Attiva ✓" or "Disattivata", bw, function()
                s:set_source_enabled(source.id, not enabled) app:save_data(s) app:refresh()
            end, { primary = enabled }),
            C.hspace(C.px(16)),
            C.button(theme, "Verifica connessione", bw, function() self:check(source) end, { disabled = check and check.running }),
        })
        if source.adult_content then
            items[#items + 1] = C.vspace(C.px(8))
            items[#items + 1] = C.hgroup({ C.hspace(C.px(16)), C.button(theme,
                "Contenuti per adulti: " .. (s:show_adult(source.id) and "visibili" or "nascosti"), w - C.px(32),
                function() self:toggle_adult(source) end) })
        end
        items[#items + 1] = C.vspace(C.px(12))
        items[#items + 1] = C.separator(theme, w)
        blocks[#blocks + 1] = C.vgroup(items)
    end
    blocks[#blocks + 1] = C.vgroup({ C.vspace(C.px(8)), C.hgroup({ C.hspace(C.px(16)), C.textbox(theme,
        "Tascabile legge solo pagine pubbliche delle fonti, non aggira paywall o DRM e non esegue codice dei siti. Le verifiche anti-bot passano solo dal tuo Network Gateway, se lo imposti.",
        w - C.px(32), 14, { color = theme.text2 }) }) })
    return C.block_pages(theme, w, h, blocks, self, function(pg) self.page = pg app:refresh("flip") end)
end

return Sources
