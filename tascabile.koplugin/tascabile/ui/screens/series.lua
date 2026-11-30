--[[--
Scheda della serie: copertina, metadati, azioni principali ed elenco dei
capitoli paginato con lo stato di ognuno (letto, non letto, parziale,
scaricato, in download), ordine crescente/decrescente e selezione multipla.

I dati in libreria sono mostrati subito (anche offline); la fonte viene
interrogata solo se mancano i capitoli o sono più vecchi di 30 minuti, oppure
con "Aggiorna informazioni".
]]

local Bridge = require("tascabile/reader/bridge")
local C = require("tascabile/ui/components")
local Grid = require("tascabile/ui/grid")
local Library = require("tascabile/storage/library")
local text = require("tascabile/util/text")

local Series = {}
Series.__index = Series

local STALE_SECONDS = 30 * 60

function Series.new(app, item)
    local ctx = app.ctx
    local key = item.key
    -- make sure the series exists in the library index (progress and downloads need it)
    local entry = ctx.library:get(key) or ctx.library:upsert({
        key = key, source = item.source, id = item.id, title = item.title,
        cover_url = item.cover_url, kind = item.kind, lang = item.lang, adult = item.adult,
    })
    local self = setmetatable({
        app = app, key = key, entry = entry, page = 1,
        loading = false, error = nil, selecting = false, selected = {},
        description_open = false,
    }, Series)
    self.title = entry.title
    self.source = entry.source ~= "local" and ctx:source(entry.source) or nil
    self.queue_listener = ctx.queue:on_change(function() app:refresh_soon(self) end)
    return self
end

function Series:on_leave()
    self.app.ctx.queue:off_change(self.queue_listener)
    self.app.ctx:save()
end

function Series:on_enter()
    local data = self.app.ctx.library:chapter_data(self.key)
    local stale = not data.fetched_at or (os.time() - data.fetched_at) > STALE_SECONDS
    if self.source and (#data.chapters == 0 or stale or not self.entry.description) then
        self:fetch()
    end
end

function Series:fetch()
    if not self.source or self.loading then return end
    local app, source, id = self.app, self.source, self.entry.id
    self.loading = true
    self.error = nil
    app:online(function()
        app:task(self, function() return source:series(id) end, function(result, err)
            self.loading = false
            if not result then
                self.error = err
            else
                local lib = app.ctx.library
                local chapters = result.chapters
                result.chapters = nil
                lib:upsert(result)
                lib:set_chapters(self.key, chapters)
                lib:save()
                self.entry = lib:get(self.key)
                self.title = self.entry.title
            end
            app:refresh_if_current(self)
        end)
    end)
end

function Series:top_bar()
    if self.selecting then
        return {
            title = self:selected_count() .. " selezionati",
            actions = {
                { icon = "download", callback = function() self:download_selected() end },
                { icon = "delete", callback = function() self:delete_selected() end },
                { icon = "check", callback = function() self:mark_selected(true) end },
                { icon = "close", callback = function() self.selecting = false self.selected = {} self.app:refresh() end },
            },
        }
    end
    local actions = { { icon = "search", callback = function() self:ask_chapter() end } }
    actions[#actions + 1] = { icon = "download", callback = function() self:download_menu() end }
    if self.source then
        actions[#actions + 1] = { icon = "delete", callback = function() self:delete_menu() end }
    end
    actions[#actions + 1] = { icon = "more", callback = function() self:more_menu() end }
    return { title = self.entry.title, actions = actions }
end

--- Capitolo cercato: numero esatto, altrimenti il più vicino; testo non numerico
-- confrontato con etichetta e titolo. Restituisce la posizione nell'elenco mostrato.
function Series.find_chapter(list, query)
    query = text.trim(tostring(query or "")):lower():gsub(",", ".")
    if query == "" then return nil end
    local n = tonumber(query) or text.first_number(query)
    if n then
        local best, best_d
        for i, ch in ipairs(list) do
            if ch.number then
                local d = math.abs(ch.number - n)
                if not best_d or d < best_d then best, best_d = i, d end
                if d == 0 then return i, true end
            end
        end
        if best then return best, false end
    end
    for i, ch in ipairs(list) do
        local hay = ((ch.label or "") .. " " .. (ch.title or "")):lower()
        if hay:find(query, 1, true) then return i, true end
    end
    return nil
end

--- Pagina che contiene la posizione `index` dell'elenco.
function Series:page_of(index)
    local first, rest = self.first_rows or 3, self.rest_rows or 10
    if index <= first then return 1 end
    return 2 + math.floor((index - first - 1) / rest)
end

--- "Vai al capitolo": porta alla pagina del capitolo e lo evidenzia (▶).
function Series:ask_chapter()
    local list = self:chapters()
    if #list == 0 then return self.app:notice("Nessun capitolo da cercare") end
    local nums = {}
    for _, ch in ipairs(list) do if ch.number then nums[#nums + 1] = ch.number end end
    table.sort(nums)
    local hint = #nums > 0 and string.format("Numero, da %s a %s", text.number_label(nums[1]), text.number_label(nums[#nums]))
        or "Numero o titolo"
    C.ask("Vai al capitolo", hint, "Vai", function(value)
        local index, exact = Series.find_chapter(list, value)
        if not index then return self.app:notice("Nessun capitolo trovato") end
        self.highlight = list[index].id
        self.page = self:page_of(index)
        self.app:refresh("flip")
        if not exact then self.app:notice("Capitolo più vicino: " .. (list[index].label or "")) end
    end)
end

--- Elimina CBZ della serie: già letti, tutti, oppure una selezione.
function Series:delete_menu()
    local app, lib, queue = self.app, self.app.ctx.library, self.app.ctx.queue
    local function is_read(_, id) return lib:is_read(self.key, id) end
    local read_n = queue:count_downloads(self.key, is_read)
    local all_n = queue:count_downloads(self.key)
    if all_n == 0 then return app:notice("Nessun capitolo scaricato in questa serie") end
    local function run(label, filter)
        app:confirm("Eliminare " .. label .. "?\nI progressi di lettura restano salvati.", "Elimina", function()
            local n = queue:delete_downloads(self.key, filter)
            app:notice(n .. (n == 1 and " capitolo eliminato" or " capitoli eliminati"))
            app:refresh()
        end)
    end
    app:menu("Elimina capitoli scaricati", {
        { text = "Già letti (" .. read_n .. ")", enabled = read_n > 0, callback = function()
            run(read_n .. (read_n == 1 and " capitolo già letto" or " capitoli già letti"), is_read)
        end },
        { text = "Tutti gli scaricati (" .. all_n .. ")", callback = function()
            run("tutti i " .. all_n .. " capitoli scaricati", nil)
        end },
        { text = "Seleziona capitoli…", callback = function() self.selecting = true app:refresh() end },
    })
end

function Series:delete_selected()
    local app, queue = self.app, self.app.ctx.queue
    local selected = self.selected
    local n = queue:count_downloads(self.key, function(_, id) return selected[id] ~= nil end)
    if n == 0 then return app:notice("Nessuno dei capitoli selezionati è scaricato") end
    app:confirm("Eliminare " .. n .. (n == 1 and " capitolo scaricato" or " capitoli scaricati") .. "?\nI progressi di lettura restano salvati.",
        "Elimina", function()
            queue:delete_downloads(self.key, function(_, id) return selected[id] ~= nil end)
            self.selecting, self.selected = false, {}
            app:notice(n .. (n == 1 and " capitolo eliminato" or " capitoli eliminati"))
            app:refresh()
        end)
end

-- ----------------------------------------------------------------- dati --

function Series:chapters()
    local data = self.app.ctx.library:chapter_data(self.key)
    local list = {}
    for i, ch in ipairs(data.chapters) do list[i] = ch end
    if self.app.ctx.settings:get("chapter_order") == "desc" then
        local n = #list
        for i = 1, math.floor(n / 2) do list[i], list[n - i + 1] = list[n - i + 1], list[i] end
    end
    return list, data
end

function Series:selected_count()
    local n = 0
    for _ in pairs(self.selected) do n = n + 1 end
    return n
end

--- Primo capitolo da leggere: quello in corso, altrimenti il primo non letto.
function Series:next_to_read()
    local lib = self.app.ctx.library
    local data = lib:chapter_data(self.key)
    local last = self.entry.last_chapter
    if last and not data.read[last.id] then
        local ch = lib:find_chapter(self.key, last.id)
        if ch then return ch, true end
    end
    for _, ch in ipairs(data.chapters) do
        if not data.read[ch.id] then return ch, last ~= nil end
    end
    return data.chapters[1], false
end

-- -------------------------------------------------------------- azioni --

function Series:read(chapter)
    local ok, err = Bridge.read(self.app.ctx, self.key, chapter.id, { app = self.app })
    if not ok and err then self.app:alert(err) end
end

function Series:toggle_library()
    local lib = self.app.ctx.library
    if self.entry.in_library then
        self.app:confirm("Rimuovere “" .. self.entry.title .. "” dalla libreria?\nProgressi e capitoli scaricati restano salvati.",
            "Rimuovi", function()
                lib:remove(self.key)
                lib:save()
                self.app:refresh()
            end)
    else
        lib:add(self.key)
        lib:save()
        self.app:notice("Aggiunto alla libreria")
        self.app:refresh()
    end
end

function Series:enqueue(ids)
    if #ids == 0 then return self.app:notice("Nessun capitolo da scaricare") end
    local ctx = self.app.ctx
    self.app:online(function()
        local added = ctx.queue:enqueue(self.key, ids)
        if ctx.queue.paused then
            self.app:notice(added .. " capitoli in coda (coda in pausa: riprendila da Download)", 3)
        else
            self.app:notice(added .. " capitoli in coda")
        end
        self.app:refresh()
    end)
end

function Series:download_menu()
    if not self.source then return self.app:notice("Serie locale: i file sono già sul dispositivo") end
    local lib = self.app.ctx.library
    local data = lib:chapter_data(self.key)
    local function pick(filter, limit, from_id)
        local ids = {}
        local start = false
        local next_ch = self:next_to_read()
        from_id = from_id or (next_ch and next_ch.id)
        for _, ch in ipairs(data.chapters) do
            if ch.id == from_id then start = true end
            if filter(ch, start) and not lib:download(self.key, ch.id) then ids[#ids + 1] = ch.id end
            if limit and #ids >= limit then break end
        end
        return ids
    end
    local items = {}
    -- after "Vai al capitolo": download from the chapter that was found
    local marked = self.highlight and lib:find_chapter(self.key, self.highlight)
    if marked then
        for _, n in ipairs({ 5, 10, 25 }) do
            items[#items + 1] = { text = string.format("%d da %s", n, marked.label or ""), callback = function()
                self:enqueue(pick(function(_, s) return s end, n, marked.id))
            end }
        end
    end
    items[#items + 1] = { text = "Prossimi 5 da leggere", callback = function() self:enqueue(pick(function(ch, s) return s and not data.read[ch.id] end, 5)) end }
    items[#items + 1] = { text = "Prossimi 10 da leggere", callback = function() self:enqueue(pick(function(ch, s) return s and not data.read[ch.id] end, 10)) end }
    for _, it in ipairs({
        { text = "Tutti i non letti", callback = function() self:enqueue(pick(function(ch) return not data.read[ch.id] end)) end },
        { text = "Tutti (" .. #data.chapters .. ")", callback = function()
            self.app:confirm("Scaricare tutti i " .. #data.chapters .. " capitoli?", "Scarica", function()
                self:enqueue(pick(function() return true end))
            end)
        end },
        { text = "Seleziona capitoli…", callback = function() self.selecting = true self.app:refresh() end },
    }) do items[#items + 1] = it end
    self.app:menu("Scarica capitoli", items)
end

function Series:download_selected()
    local ids = {}
    for _, ch in ipairs(self.app.ctx.library:chapter_data(self.key).chapters) do
        if self.selected[ch.id] then ids[#ids + 1] = ch.id end
    end
    self.selecting, self.selected = false, {}
    self:enqueue(ids)
end

function Series:mark_selected(value)
    local lib = self.app.ctx.library
    for id in pairs(self.selected) do lib:set_read(self.key, id, value) end
    lib:save()
    self.selecting, self.selected = false, {}
    self.app:refresh()
end

function Series:status_menu()
    local lib = self.app.ctx.library
    local items = {}
    for _, status in ipairs(Library.STATUSES) do
        local mark = self.entry.reading_status == status and "✓ " or ""
        items[#items + 1] = { text = mark .. Library.STATUS_LABELS[status], callback = function()
            lib:set_status(self.key, status)
            lib:save()
            self.app:refresh()
        end }
    end
    self.app:menu("Stato di lettura", items)
end

function Series:collections_menu()
    local app, lib = self.app, self.app.ctx.library
    local items = {}
    for _, name in ipairs(lib:collections()) do
        local inside = self.entry.collections and self.entry.collections[name]
        items[#items + 1] = { text = (inside and "✓ " or "") .. name, callback = function()
            lib:set_in_collection(self.key, name, not inside)
            lib:save()
            app:refresh()
        end }
    end
    items[#items + 1] = { text = "+ Nuova raccolta…", callback = function()
        app:prompt("Nuova raccolta", "", "Nome", "Crea", function(name)
            local ok, err = lib:create_collection(name)
            if not ok then return app:notice("Raccolta non creata: " .. tostring(err)) end
            lib:set_in_collection(self.key, require("tascabile/util/text").trim(name), true)
            lib:save()
            app:refresh()
        end)
    end }
    app:menu("Raccolte", items)
end

function Series:more_menu()
    local app, lib = self.app, self.app.ctx.library
    local entry = self.entry
    app:menu(entry.title, {
        { text = "Aggiorna informazioni", enabled = self.source ~= nil, callback = function() self:fetch() app:refresh() end },
        { text = "Stato di lettura…", callback = function() self:status_menu() end },
        { text = entry.favorite and "Togli dai preferiti" or "Aggiungi ai preferiti", callback = function()
            lib:set_favorite(self.key, not entry.favorite)
            lib:save()
            app:refresh()
        end },
        { text = "Raccolte…", callback = function() self:collections_menu() end },
        { text = "Segna tutto come letto", callback = function() lib:set_read_upto(self.key, nil, true) lib:save() app:refresh() end },
        { text = "Segna tutto come non letto", callback = function() lib:set_read_upto(self.key, nil, false) lib:save() app:refresh() end },
        { text = "Ordine: " .. (app.ctx.settings:get("chapter_order") == "desc" and "dal più recente" or "dal primo"), callback = function()
            local s = app.ctx.settings
            s:set("chapter_order", s:get("chapter_order") == "desc" and "asc" or "desc")
            s:save()
            self.page = 1
            app:refresh("flip")
        end },
        { text = "Riferimento alla fonte (QR)", enabled = entry.url ~= nil, callback = function()
            local QRMessage = require("ui/widget/qrmessage")
            require("tascabile/ui/present").show(QRMessage:new({ text = entry.url, width = math.floor(app.dimen.w * 0.7), height = math.floor(app.dimen.w * 0.7) }))
        end },
        { text = entry.in_library and "Rimuovi dalla libreria" or "Aggiungi alla libreria", callback = function() self:toggle_library() end },
    })
end

function Series:chapter_menu(ch)
    local app, lib, queue = self.app, self.app.ctx.library, self.app.ctx.queue
    local read = lib:is_read(self.key, ch.id)
    local downloaded = lib:download(self.key, ch.id)
    local state = queue:state(self.key, ch.id)
    local items = {
        { text = "Leggi", callback = function() self:read(ch) end },
        { text = read and "Segna come non letto" or "Segna come letto", callback = function()
            lib:set_read(self.key, ch.id, not read) lib:save() app:refresh()
        end },
        { text = "Segna letti fino a qui", callback = function() lib:set_read_upto(self.key, ch.order, true) lib:save() app:refresh() end },
    }
    if self.source then
        if downloaded and not downloaded.temporary then
            items[#items + 1] = { text = "Elimina il file scaricato", callback = function()
                app:confirm("Eliminare il CBZ di “" .. ch.label .. "”?\nIl progresso di lettura resta salvato.", "Elimina", function()
                    queue:delete_download(self.key, ch.id)
                    app:refresh()
                end)
            end }
        elseif state then
            items[#items + 1] = { text = "Annulla download", callback = function() queue:cancel(self.key, ch.id) app:refresh() end }
        else
            items[#items + 1] = { text = "Scarica", callback = function() self:enqueue({ ch.id }) end }
        end
    end
    items[#items + 1] = { text = "Seleziona più capitoli", callback = function()
        self.selecting = true
        self.selected[ch.id] = true
        app:refresh()
    end }
    app:menu(ch.label, items)
end

function Series:on_page(delta)
    local total = self:page_count()
    local target = math.max(1, math.min(total, self.page + delta))
    if target ~= self.page then
        self.page = target
        self.app:refresh("flip")
    end
end

--- Pagina 1: intestazione + `first_rows` capitoli; dalle successive solo elenco.
function Series:page_count()
    local list = self:chapters()
    local first, rest = self.first_rows or 3, self.rest_rows or 10
    if #list <= first then return 1 end
    return 1 + math.ceil((#list - first) / rest)
end

function Series:page_range(page, total)
    local first, rest = self.first_rows or 3, self.rest_rows or 10
    if page == 1 then return 1, math.min(total, first) end
    local s = first + (page - 2) * rest + 1
    return s, math.min(total, s + rest - 1)
end

-- -------------------------------------------------------------- layout --

function Series:header(w)
    local app, theme, entry = self.app, self.app.theme, self.entry
    local pad = C.px(16)
    local cover_w = math.floor(w * 0.27)
    local cover_h = math.floor(cover_w * 1.5)
    local info_w = w - cover_w - pad * 3
    local cover_path = app:cover_path(self, entry.cover_url, Grid.referer_for(entry.source))
    local source_name = self.source and self.source.name or "File locali"
    local meta = {}
    if entry.author and entry.author ~= "" then meta[#meta + 1] = entry.author end
    if entry.artist and entry.artist ~= "" and entry.artist ~= entry.author then meta[#meta + 1] = "Disegni: " .. entry.artist end
    local facts = {}
    if entry.status then facts[#facts + 1] = entry.status end
    facts[#facts + 1] = entry.lang == "it" and "Italiano" or (entry.lang == "en" and "Inglese" or nil)
    facts[#facts + 1] = source_name
    local count_line = (entry.chapter_count or 0) .. (entry.kind == "comic" and " issue" or " capitoli")
    if entry.updated_at then count_line = count_line .. " · agg. " .. os.date("%d/%m/%Y", entry.updated_at) end
    if (entry.unread_count or 0) > 0 then count_line = count_line .. " · " .. entry.unread_count .. " da leggere" end

    local next_ch, resuming = self:next_to_read()
    local read_label = next_ch and ((resuming and "Continua: " or "Inizia: ") .. next_ch.label) or "Nessun capitolo"
    local status_label = entry.in_library and ("✓ " .. (Library.STATUS_LABELS[entry.reading_status] or "In libreria")) or "+ Aggiungi alla libreria"

    local alt = entry.alt_titles and entry.alt_titles[1]
    local info = {
        C.textbox(theme, entry.title or "", info_w, 22, { bold = true, height = C.px(84) }),
    }
    if alt then info[#info + 1] = C.text(theme, alt, 14, { color = theme.text2, max_width = info_w }) end
    if #meta > 0 then info[#info + 1] = C.text(theme, table.concat(meta, " · "), 15, { max_width = info_w }) end
    info[#info + 1] = C.text(theme, table.concat(facts, " · "), 14, { color = theme.text2, max_width = info_w })
    info[#info + 1] = C.text(theme, count_line, 14, { color = theme.text2, max_width = info_w })
    if entry.favorite then info[#info + 1] = C.text(theme, "★ Preferito", 14, { color = theme.text2 }) end
    info[#info + 1] = C.vspace(C.px(10))
    info[#info + 1] = C.button(theme, read_label, info_w, function() if next_ch then self:read(next_ch) end end,
        { primary = true, disabled = not next_ch })
    info[#info + 1] = C.vspace(C.px(8))
    info[#info + 1] = C.button(theme, status_label, info_w, function()
        if entry.in_library then self:status_menu() else self:toggle_library() end
    end, { hold = function() self:toggle_library() end })

    return C.hgroup({
        C.hspace(pad), C.cover(theme, cover_path, cover_w, cover_h, entry.title), C.hspace(pad),
        C.vgroup(info),
    }, "top"), cover_h
end

function Series:chapter_row(ch, data, w)
    local app, theme = self.app, self.app.theme
    local queue = app.ctx.queue
    local read = data.read[ch.id]
    local progress = data.progress[ch.id]
    local dl = data.downloads[ch.id]
    local state = queue:state(self.key, ch.id)
    local mark
    if self.selecting then
        mark = self.selected[ch.id] and "☑" or "☐"
    elseif self.highlight == ch.id then
        mark = "▶"
    elseif read then
        mark = "✓"
    elseif progress and (progress.percent or 0) > 0 then
        mark = "◐"
    else
        mark = "●"
    end
    local right
    if state == "running" then
        local p = queue:progress()
        right = p and p.total and string.format("↓ %d/%d", p.done, p.total) or "↓"
    elseif state == "queued" then right = "In coda"
    elseif state == "failed" then right = "Errore"
    elseif dl and not dl.temporary then right = "Scaricato"
    elseif progress and not read and progress.percent then right = math.floor(progress.percent * 100) .. "%"
    end
    local sub = {}
    if ch.volume then sub[#sub + 1] = "Vol. " .. text.number_label(ch.volume) end
    if ch.title and ch.title ~= "" and ch.title ~= ch.label then sub[#sub + 1] = ch.title end
    if ch.date then sub[#sub + 1] = os.date("%d/%m/%Y", ch.date) end
    return C.row(theme, w, {
        title = ch.label,
        subtitle = #sub > 0 and table.concat(sub, " · ") or nil,
        bold = not read,
        right = right,
        chevron = false,
        height = C.px(60),
        leading = C.text(theme, mark, 18, { color = read and theme.text2 or theme.text }),
        leading_w = C.px(32),
        callback = function()
            if self.selecting then
                self.selected[ch.id] = not self.selected[ch.id] or nil
                app:refresh()
            else
                self:read(ch)
            end
        end,
        hold = function() self:chapter_menu(ch) end,
    })
end


function Series:build(w, h)
    local theme = self.app.theme
    local pager_h = C.px(48)
    local row_h = C.px(60) + math.max(1, C.px(1))
    local list, data = self:chapters()
    local top = {}

    if self.page == 1 then
        top[#top + 1] = C.vspace(C.px(12))
        top[#top + 1] = (self:header(w))
        local desc = self.entry.description
        if desc and desc ~= "" then
            top[#top + 1] = C.vspace(C.px(12))
            local box = C.textbox(theme, desc, w - C.px(32), 15, { color = theme.text2, height = C.px(66) })
            top[#top + 1] = C.tap(C.hgroup({ C.hspace(C.px(16)), box }), function()
                local TextViewer = require("ui/widget/textviewer")
                require("tascabile/ui/present").show(TextViewer:new({ title = self.entry.title, text = desc .. "\n\n" .. table.concat(self.entry.genres or {}, " · ") }))
            end)
        end
        if self.entry.genres and #self.entry.genres > 0 then
            top[#top + 1] = C.vspace(C.px(6))
            top[#top + 1] = C.hgroup({ C.hspace(C.px(16)), C.text(theme, table.concat(self.entry.genres, " · "), 14,
                { color = theme.text2, max_width = w - C.px(32) }) })
        end
        top[#top + 1] = C.vspace(C.px(8))
    else
        top[#top + 1] = C.row(theme, w, { title = "Vai al capitolo…", right = #list .. (self.entry.kind == "comic" and " issue" or " capitoli"), chevron = false,
            height = C.px(48), size = 17, callback = function() self:ask_chapter() end })
    end
    top[#top + 1] = C.separator(theme, w)

    local status
    if self.loading then status = "Aggiornamento dalla fonte…"
    elseif self.error then status = self.error.message end
    if status then
        top[#top + 1] = C.hgroup({ C.hspace(C.px(16)), C.textbox(theme, status, w - C.px(32), 14, { color = theme.text2 }) })
    end
    local top_group = C.vgroup(top)
    if #list == 0 then
        return C.vgroup({ top_group, C.center(w, C.px(120), C.text(theme,
            self.loading and "Caricamento dei capitoli…" or "Nessun capitolo disponibile", 17, { color = theme.text2 })) })
    end

    -- rows that fit: measured on the real header of page 1 and on the compact title of the others
    local available = h - top_group:getSize().h - pager_h
    local fit = math.max(1, math.floor(available / row_h))
    if self.page == 1 then
        self.first_rows = fit
        self.rest_rows = self.rest_rows or math.max(1, math.floor((h - pager_h - C.px(50)) / row_h))
    else
        self.rest_rows = fit
    end
    local pages = self:page_count()
    if self.page > pages then
        self.page = pages
        return self:build(w, h)
    end
    local items = { top_group }
    local s, e = self:page_range(self.page, #list)
    for i = s, e do
        items[#items + 1] = self:chapter_row(list[i], data, w)
        items[#items + 1] = C.separator(theme, w)
    end
    return C.vgroup({
        C.top(w, h - pager_h, C.vgroup(items)),
        C.pager(theme, w, self.page, pages, function(p) self:on_page(p - self.page) end),
    })
end

return Series
