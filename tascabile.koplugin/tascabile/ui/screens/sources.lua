--[[--
Gestione delle fonti: attivazione/disattivazione, stato verificato e prova di
connessione (una richiesta alla pagina principale della fonte).
]]

local C = require("tascabile/ui/components")

local Sources = {}
Sources.__index = Sources

function Sources.new(app)
    return setmetatable({ app = app, title = "Fonti", checks = {} }, Sources)
end

function Sources:check(source)
    local app = self.app
    self.checks[source.id] = { running = true }
    app:refresh()
    app:online(function()
        app:task(self, function()
            local listing = source.listings[1]
            local res, err = source:catalog(listing.id, 1, {}, { show_adult = false })
            if not res then return nil, err end
            return { count = #res.items }
        end, function(result, err)
            self.checks[source.id] = result and { ok = true, count = result.count } or { ok = false, err = err }
            app:refresh_if_current(self)
        end)
    end)
end

function Sources:build(w, h)
    local _ = h
    local app, theme = self.app, self.app.theme
    local s = app.ctx.settings
    local items = { C.vspace(C.px(8)) }
    for _, source in ipairs(app.ctx:all_sources()) do
        local enabled = s:source_enabled(source.id)
        local check = self.checks[source.id]
        local status
        if check and check.running then status = "Verifica in corso…"
        elseif check and check.ok then status = "Raggiungibile · " .. check.count .. " titoli nella prima pagina"
        elseif check then status = "Non raggiungibile: " .. ((check.err and check.err.message) or "errore")
        end
        items[#items + 1] = C.section_title(theme, w, source.name)
        items[#items + 1] = C.hgroup({ C.hspace(C.px(16)), C.text(theme,
            (source.lang == "it" and "Italiano" or "Inglese") .. " · " .. (source.kind == "comic" and "Comics" or "Manga") .. " · " .. source.base_url:gsub("^https://", ""),
            14, { color = theme.text2, max_width = w - C.px(32) }) })
        local notice, limited = source:notice_text()
        if notice then
            items[#items + 1] = C.vspace(C.px(4))
            items[#items + 1] = C.hgroup({ C.hspace(C.px(16)), C.textbox(theme, (limited and "⚠ " or "") .. notice, w - C.px(32), 14, { color = theme.text2 }) })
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
                s:set_source_enabled(source.id, not enabled) s:save() app:refresh()
            end, { primary = enabled }),
            C.hspace(C.px(16)),
            C.button(theme, "Verifica connessione", bw, function() self:check(source) end, { disabled = check and check.running }),
        })
        items[#items + 1] = C.vspace(C.px(12))
        items[#items + 1] = C.separator(theme, w)
    end
    items[#items + 1] = C.vspace(C.px(8))
    items[#items + 1] = C.hgroup({ C.hspace(C.px(16)), C.textbox(theme,
        "Tascabile legge solo pagine pubbliche delle fonti, non aggira paywall o DRM e non esegue codice dei siti. Le verifiche anti-bot passano solo dal tuo Network Gateway, se lo imposti.",
        w - C.px(32), 14, { color = theme.text2 }) })
    return C.vgroup(items)
end

return Sources
