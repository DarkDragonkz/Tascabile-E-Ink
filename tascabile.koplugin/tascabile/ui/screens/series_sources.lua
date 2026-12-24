--[[--
Fonti della serie (mockup approvato l'08/12/2026, come «Manage» di Paperback):
- «Collegate»: le fonti dell'opera, la principale segnata; «Rendi principale» e
  «Scollega» (con conferma: capitoli, progressi e download restano salvati);
- «Trovata anche in · italiano prima»: la stessa serie cercata per titolo nelle altre
  fonti di manga attive, MangaWorld prima di WeebCentral; «+ Collega» la unisce;
- «Cerca in un'altra fonte…»: un altro titolo da cercare.
Le letture valgono per numero di capitolo su tutte le fonti (storage/works.lua).
]]

local C = require("tascabile/ui/components")
local logger = require("logger")
local Grid = require("tascabile/ui/grid")
local Logos = require("tascabile/ui/logos")
local Works = require("tascabile/storage/works")
local text = require("tascabile/util/text")

local SeriesSources = {}
SeriesSources.__index = SeriesSources

local MAX_PER_SOURCE = 3
local ROW_H = 84

--- Copertina della serie con il logo della fonte nell'angolo: si vede subito se è
-- la serie giusta (richiesta dell'utente dell'08/12/2026).
function SeriesSources:thumb(series, name)
    local app, theme = self.app, self.app.theme
    local tw, th, out = C.px(46), C.px(68), C.px(6)
    local path = series.cover_url and app:cover_path(self, series.cover_url, Grid.referer_for(series.source), series.source) or nil
    local cover = C.cover(theme, path, tw, th, "")
    local logo = Logos.widget(theme, series.source, 22, name)
    local ls = logo:getSize()
    logo.overlap_offset = { tw + out - ls.w, th + out - ls.h }
    return C.overlap(tw + out, th + out, { cover, logo }), tw + out
end

function SeriesSources.new(app, series_screen)
    local self = setmetatable({ app = app, series = series_screen, key = series_screen.key, page = 1,
        found = nil, searching = false, query = nil }, SeriesSources)
    self.title = "Fonti di «" .. (series_screen.entry.title or "") .. "»"
    return self
end

function SeriesSources:top_bar()
    return { title = self.title }
end

function SeriesSources:on_enter()
    if not self.found and not self.searching then self:search() end
end

--- Ritorno dalla lettura: ricerca e collegamento in volo sono stati annullati.
function SeriesSources:on_restore()
    self.searching, self.linking = false, nil
end

--- Al ritorno nella scheda della serie: fonti e intestazione da rimisurare.
function SeriesSources:on_leave()
    local series = self.series
    if series then
        local lib = self.app.ctx.library
        local back = self.unlinked and self.unlinked[series.key]
        local here = lib:get(series.key)
        if back and lib:get(back) and not (here and here.in_library)
            and lib:primary_key(series.key) ~= lib:primary_key(back) then
            -- the source on the page was unlinked here: the page goes back to the work
            series:switch_source(lib:primary_key(back))
        elseif series.gone and lib:primary_key(series.key) ~= series.key then
            -- 0.39.2: a source that is gone was replaced as primary: the page shows the new one
            series:switch_source(lib:primary_key(series.key))
        end
        series.entry = lib:get(series.key) or series.entry
        series.header_cache = nil
    end
    self.app:save_ctx()
end

--- Fonti di manga attive dove cercare, l'italiano prima (decisione dell'utente:
-- «La priorità va sui manga in italiano»).
function SeriesSources.search_sources(ctx)
    local list = {}
    for _, source in ipairs(ctx:enabled_sources()) do
        if source.kind ~= "comic" and source.search then list[#list + 1] = source end
    end
    table.sort(list, function(a, b)
        if (a.lang == "it") ~= (b.lang == "it") then return a.lang == "it" end
        return a.id < b.id
    end)
    return list
end

--- Titolo da cercare: quello della serie, senza le parentesi («Berserk (Deluxe)»).
function SeriesSources.query_for(entry)
    local title = text.trim((entry.title or ""):gsub("%b()", ""):gsub("%b[]", ""))
    return title ~= "" and title or (entry.title or "")
end

--- X-2: «Annulla» sulla ricerca nelle altre fonti: resta quello che è arrivato.
function SeriesSources:cancel_search()
    self.app:cancel_tasks(self)
    self.search_token = nil
    self.searching, self.found, self.failed, self.linking = false, {}, false, nil
    self.stopped = true
    self.app:refresh_if_current(self)
end

function SeriesSources:search(query)
    local app = self.app
    local lib = app.ctx.library
    query = query or self.query or SeriesSources.query_for(lib:get(lib:primary_key(self.key)) or self.series.entry)
    self.query = query
    self.wait_since, self.stopped = os.time(), nil
    self.searching, self.found, self.error, self.failed = true, nil, nil, nil
    local sources = SeriesSources.search_sources(app.ctx)
    local token = {}
    self.search_token = token
    app:online(function()
        if self.search_token ~= token then return end
        if not self.searching then
            self.searching, self.found, self.error, self.failed = true, nil, nil, nil
            app:refresh_if_current(self)
        end
        app:task(self, function()
            local found, errors = {}, {}
            for _, source in ipairs(sources) do
                local res, err = source:search(query, 1, {})
                if res then
                    local n = 0
                    for _, item in ipairs(res.items or {}) do
                        if n >= MAX_PER_SOURCE then break end
                        found[#found + 1] = item
                        n = n + 1
                    end
                else
                    errors[#errors + 1] = source.name .. ": " .. C.error_title(err)
                end
            end
            return { items = found, errors = errors }
        end, function(result, err)
            -- revisione della 0.36.0: an older search finishing later is not shown
            if self.search_token ~= token then return end
            self.search_token = nil
            self.searching = false
            if result then
                self.found = result.items
                self.error = #result.errors > 0 and table.concat(result.errors, " · ") or nil
                -- no source answered: "not found" would be wrong
                self.failed = #result.errors > 0 and #result.errors >= #sources
            else
                self.found, self.error, self.failed = {}, C.error_title(err), true
            end
            app:refresh_if_current(self)
        end)
    end, function(err)
        if self.search_token ~= token then return end
        self.searching, self.found, self.error, self.failed = false, {}, C.error_title(err), true
    end)
    app:refresh()
end

--- Collega un risultato: legge la scheda nella sua fonte (capitoli compresi), poi
-- la unisce all'opera della serie.
function SeriesSources:link(item)
    local app, ctx = self.app, self.app.ctx
    local source = ctx:source(item.source)
    if not source then return app:notice("Fonte non attiva") end
    self.linking = item.key
    app:refresh()
    -- revisione della 0.35.0: two taps while offline, then the Wi-Fi: one link only
    local token = {}
    self.link_token = token
    app:online(function()
        if self.link_token ~= token then return end
        self.link_token = nil
        if self.linking ~= item.key then
            self.linking = item.key
            app:refresh_if_current(self)
        end
        app:task(self, function() return source:series(item.id) end, function(result, err)
            self.linking = nil
            if not result then
                app:alert(C.error_title(err), "Collegamento non riuscito")
                return app:refresh_if_current(self)
            end
            local lib = ctx.library
            local chapters = result.chapters
            result.chapters = nil
            lib:upsert(result)
            if chapters then lib:set_chapters(result.key, chapters) end
            local ok, why = lib:link(lib:primary_key(self.key), result.key)
            if not ok then
                app:alert(tostring(why), "Collegamento non riuscito")
            else
                self.unlinked = nil -- the page is of this work now
                if app:save_data(lib) then app:notice("Collegata: " .. (source.name or item.source)) end
            end
            app:refresh_if_current(self)
        end)
    end, function(err)
        -- not «non riuscito» yet: KOReader is asking to turn the Wi-Fi on, and if it
        -- comes on the link starts by itself
        self.linking = nil
        app:refresh_if_current(self)
        app:notice(C.error_title(err))
    end)
end

--- S-03: deletes nothing (capitoli letti, progressi e download restano): at once.
function SeriesSources:unlink(key)
    local app, lib = self.app, self.app.ctx.library
    local entry = lib:get(key)
    local source = app.ctx:source(entry.source)
    local name = source and source.name or entry.source
    local rest = lib:primary_key(key)
    if rest == key then
        for _, k in ipairs(lib:members(key)) do if k ~= key then rest = k break end end
    end
    local ok, err = lib:unlink(key)
    if not ok then
        logger.warn("Tascabile: fonte non scollegata:", err)
        app:notice(name .. " non scollegata: " .. tostring(err or "errore"))
        return app:refresh()
    end
    self.unlinked = self.unlinked or {}
    self.unlinked[key] = rest ~= key and rest or nil
    if app:save_data(lib) then app:notice(name .. " scollegata: letture, progressi e download restano") end
    app:refresh()
end

--- Descrizione di una fonte collegata: lingua, capitoli, ultimo aggiornamento.
function SeriesSources:describe(entry)
    local parts = {}
    if entry.lang == "it" then parts[#parts + 1] = "Italiano" elseif entry.lang == "en" then parts[#parts + 1] = "Inglese" end
    -- a source taken out of Tascabile (MangaDot): said here too, where it is replaced
    local gone = self.app.ctx:gone(entry.source)
    if gone then parts[#parts + 1] = gone.status end
    local listed = #self.app.ctx.library:chapter_data(entry.key).chapters
    local n = listed > 0 and listed or (entry.chapter_count or 0)
    parts[#parts + 1] = text.thousands(n) .. " " .. text.units(entry.kind, n)
    local fetched = self.app.ctx.library:chapter_data(entry.key).fetched_at
    if fetched and os.date("%Y%m%d", fetched) == os.date("%Y%m%d") then parts[#parts + 1] = "aggiornata oggi" end
    return table.concat(parts, " · ")
end

function SeriesSources:on_page(delta)
    local target = self.page + delta
    if target >= 1 and target <= (self.pages or 1) then
        self.page = target
        self.app:refresh("page")
    end
end

function SeriesSources:build(w, h)
    local app, theme, lib = self.app, self.app.theme, self.app.ctx.library
    local inner = C.group_inner_w(w)
    local blocks = {}
    blocks[#blocks + 1] = C.note(theme, w,
        "Le letture valgono per numero di capitolo su tutte le fonti. La fonte principale è quella che vedi in Libreria.")
    local members = lib:members(self.key)
    local linked = {}
    local rows = {}
    for i, k in ipairs(members) do
        local entry = lib:get(k)
        linked[k] = true
        local source = app.ctx:source(entry.source)
        local name = source and source.name or Logos.info(entry.source).name
        local primary = i == 1
        local trailing
        if primary then
            trailing = C.tag(theme, "Principale") -- 0.45.0: a black tag
        else
            local bw = C.px(170)
            local unlink = C.button(theme, "Scollega", C.px(44), function() self:unlink(k) end,
                { height = C.px(44), size = 14, icon = "close" })
            -- 0.39.3: a source that is gone (MangaDot) does not become primary again
            if require("tascabile/storage/works").is_gone(entry) then
                trailing = unlink
            else
                trailing = C.hgroup({
                    C.button(theme, "Rendi principale", bw, function()
                        lib:make_primary(k) app:save_data(lib) app:refresh()
                    end, { height = C.px(44), size = 14 }),
                    C.hspace(C.px(8)),
                    unlink,
                }, "center")
            end
        end
        local thumb, thumb_w = self:thumb(entry, name)
        rows[#rows + 1] = C.row(theme, inner, {
            title = name, subtitle = self:describe(entry), bold = true,
            leading = thumb, leading_w = thumb_w + C.px(12),
            trailing = trailing, height = C.px(ROW_H),
            hold = (#members > 1) and function() self:unlink(k) end or nil,
        })
    end
    blocks[#blocks + 1] = C.vgroup({ C.group_header(theme, w, "Collegate"), C.group(theme, w, rows) })

    local others = {}
    local status
    if self.searching then
        status = nil -- the wait card below (X-2)
    elseif self.found then
        for _, item in ipairs(self.found) do
            if not linked[item.key] and Works.linkable(item) then others[#others + 1] = item end
        end
        if #others == 0 then
            status = self.stopped and "Ricerca annullata." or self.failed and "Ricerca nelle altre fonti non riuscita: riprova più tardi."
                or ("Nessun'altra fonte trovata per «" .. (self.query or "") .. "».")
        end
    end
    local found_rows = {}
    for _, item in ipairs(others) do
        local source = app.ctx:source(item.source)
        local name = source and source.name or item.source
        local lang = item.lang == "it" and "Italiano" or (item.lang == "en" and "Inglese" or nil)
        local sub = { name }
        if lang then sub[#sub + 1] = lang end
        if item.subtitle and item.subtitle ~= "" then sub[#sub + 1] = item.subtitle end
        local busy = self.linking == item.key
        local thumb, thumb_w = self:thumb(item, name)
        found_rows[#found_rows + 1] = C.row(theme, inner, {
            title = item.title, subtitle = table.concat(sub, " · "), subtitle_lines = 2,
            leading = thumb, leading_w = thumb_w + C.px(12),
            trailing = C.button(theme, busy and "Collego…" or "+ Collega", C.px(130), function()
                if not self.linking then self:link(item) end
            end, { height = C.px(44), size = 14, disabled = busy }),
            height = C.px(ROW_H),
        })
    end
    local found_block = { C.group_header(theme, w, "Trovata anche in · italiano prima") }
    if #found_rows > 0 then found_block[#found_block + 1] = C.group(theme, w, found_rows) end
    if self.searching then
        local n = #SeriesSources.search_sources(app.ctx)
        found_block[#found_block + 1] = C.wait_state(theme, w, C.px(150), { title = "Cerco «" .. (self.query or "") .. "»",
            text = n == 1 and "In un'altra fonte" or ("In " .. n .. " fonti"), since = self.wait_since,
            on_cancel = function() self:cancel_search() end })
    end
    if status then found_block[#found_block + 1] = C.note(theme, w, status) end
    if self.error then found_block[#found_block + 1] = C.note(theme, w, self.error) end
    blocks[#blocks + 1] = C.vgroup(found_block)
    blocks[#blocks + 1] = C.group(theme, w, { C.row(theme, inner, {
        title = "Cerca in un'altra fonte…", subtitle = "Un altro titolo, se il nome è diverso",
        callback = function()
            app:prompt("Cerca la serie", self.query or "", "Titolo", "Cerca", function(value)
                value = text.trim(value or "")
                if value ~= "" then self:search(value) end
            end)
        end,
    }) })

    return C.block_pages(theme, w, h, blocks, self, function(pg) self.page = pg app:refresh("page") end)
end

return SeriesSources
