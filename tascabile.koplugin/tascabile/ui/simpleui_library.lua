--[[--
Le serie di Tascabile nella Library di SimpleUI (contenuti esterni, contratto
`features/library/sui_external_content`, API 1: vedi `docs/SIMPLEUI.md`) e, con lo
stesso contratto, nella Home e nella Libreria di LibriMela 4 (`librimela/content/registry`).

Ogni serie salvata è **una voce** della Library, accanto ai libri: anche senza
capitoli scaricati, e una volta sola anche con centinaia di capitoli sul Kindle.
SimpleUI la ordina con i libri, la disegna come un libro (copertina dalla cache di
Tascabile, titolo, didascalia «Cap. 181 · 10%») e ci passa tocchi e pressioni lunghe.

Responsabilità:
- **Tascabile**: serie, capitoli, download, avanzamento per capitolo; decide quali
  file sono suoi (`owns`): solo i percorsi registrati per un capitolo di una serie
  ancora in libreria (`library.data.paths`), mai per titolo o nome del file. Un CBZ
  spostato, o di una serie tolta dalla libreria, resta un documento locale.
- **SimpleUI**: elenco, ordinamento, filtri, ricerca, barre.
- **KOReader**: lettura e avanzamento dentro il documento.

Disegnare la Library non usa la rete: copertine solo se già in cache.
Con una SimpleUI senza questa estensione non si registra niente e restano la
scheda e i moduli di prima.
]]

local logger = require("logger")

local M = {}

M.PROVIDER_ID = "tascabile"
M.API_VERSION = 1

local registered = false
local hosts = {}  -- host API -> true, where the provider is registered
local api_cache

--- LibriMela (4.0+) offre lo stesso contratto (API 1) per la sua Home e la sua
-- Libreria: `librimela/content/registry`, caricato da LibriMela prima di
-- Tascabile. Lo si cerca solo tra i moduli già caricati: nessuna dipendenza.
M.LIBRIMELA_MODULE = "librimela/content/registry"
function M.librimela_api()
    local reg = package.loaded[M.LIBRIMELA_MODULE]
    if type(reg) == "table" and reg.API_VERSION == M.API_VERSION
            and type(reg.register) == "function" and type(reg.changed) == "function" then
        return reg
    end
    return nil
end

--- Estensione dei contenuti esterni di SimpleUI, se c'è e parla la versione 1.
-- Si cerca solo con SimpleUI attivo (il suo nucleo già caricato).
function M.api()
    if api_cache ~= nil then return api_cache or nil end
    if not package.loaded["infra/sui_core"] then return nil end
    local ext = package.loaded["features/library/sui_external_content"]
    if not ext then
        local ok, mod = pcall(require, "features/library/sui_external_content")
        ext = ok and mod or nil
    end
    if type(ext) == "table" and ext.API_VERSION == M.API_VERSION
            and type(ext.register) == "function" and type(ext.changed) == "function" then
        api_cache = ext
        return ext
    end
    api_cache = false
    return nil
end

function M.available() return M.api() ~= nil end

--- Almeno un capitolo aperto nel lettore.
local function opened(entry)
    return (entry.last_chapter and (entry.last_chapter.label or entry.last_chapter.id)) and true or false
end

--- Mai toccata: nessun capitolo aperto e nessuno segnato come letto. È la regola di
-- «Da leggere», di `unread` e dello stato "unread" (M.status) senza una scelta esplicita.
function M.untouched(entry)
    return not opened(entry) and (tonumber(entry.completed_count) or 0) == 0
end

--- Didascalia sotto la copertina: il capitolo e quanto è letto *di quel capitolo*,
-- mai una percentuale della serie; prima le novità se ce ne sono. Una serie mai aperta
-- ma con capitoli segnati come letti dice quanti («12 di 12 letti»).
function M.caption(entry)
    local Grid = require("tascabile/ui/grid")
    local sub = Grid.from_entry(entry).subtitle
    if M.untouched(entry) then
        sub = "Da leggere"
    elseif not opened(entry) then
        local done, total = tonumber(entry.completed_count) or 0, tonumber(entry.chapter_count) or 0
        sub = total > 0 and (done .. " di " .. total .. " letti") or (done .. (done == 1 and " letto" or " letti"))
    end
    local new = tonumber(entry.new_chapters) or 0
    if new > 0 then
        sub = (new == 1 and "1 nuovo" or (new .. " nuovi")) .. " · " .. sub
    end
    return sub
end

--- Almeno un capitolo leggibile senza rete: un file registrato che esiste ancora.
local function offline_keys(library)
    local fs = require("tascabile/util/fs")
    local out = {}
    for path, ref in pairs(library.data.paths or {}) do
        if ref and ref.key and not out[ref.key] and fs.is_file(path) then out[ref.key] = true end
    end
    return out
end

--- Nome delle serie importate da cartelle (fonte "local"), come nella Libreria di Tascabile.
M.LOCAL_SOURCE_NAME = "File locali"

--- Nome leggibile della fonte ("MangaWorld"), o nil se la fonte non è nota.
-- T-06: le cartelle importate hanno un nome anche loro (filtro «Fonte» di LibriMela).
local function source_name(id)
    if id == "local" then return M.LOCAL_SOURCE_NAME end
    local okR, Sources = pcall(require, "tascabile/sources/registry")
    local def = okR and id and Sources.definition(id)
    if def then return def.name end
    -- a source taken out of Tascabile (MangaDot): its series keep the name, so they
    -- stay in LibriMela's «Fonte» filter like in Tascabile's Library
    local gone = okR and id and Sources.gone(id)
    return gone and gone.name or nil
end
M.source_name = source_name

local listening

--- Manga o fumetto: dalla serie, altrimenti dalla fonte (le fonti di comics).
local function kind_of(entry)
    if entry.kind == "comic" then return "comic" end
    if entry.kind == nil and entry.source then
        local okR, Sources = pcall(require, "tascabile/sources/registry")
        local def = okR and Sources.definition(entry.source)
        if def and def.kind == "comic" then return "comic" end
    end
    return "manga"
end

--- Content API 1.1 (LibriMela 4.3): provenienza della serie, come la schermata
-- «Sul dispositivo»: importata, scaricata, salvata in Libreria, solo cache, online.
function M.storage(entry)
    local Library = require("tascabile/storage/library")
    local kind = Library.device_kind(entry)
    if kind == "imported" then return "imported" end
    if kind == "library" or kind == "downloaded" then return "downloaded" end
    if entry.in_library then return "saved" end
    if kind == "cached" then return "cache" end
    return "online"
end

-- «In pausa» (AniList PAUSED) è «in sospeso» come «Abbandonati»: KOReader ha un solo stato
local STATUS_FOR = { plan = "unread", reading = "reading", paused = "abandoned", completed = "finished", dropped = "abandoned" }

--- Stato di lettura (1.1): quello scelto in Tascabile; senza scelta, dai capitoli letti.
function M.status(entry)
    if STATUS_FOR[entry.reading_status or ""] and entry.reading_status ~= "plan" then
        return STATUS_FOR[entry.reading_status]
    end
    local total, done = tonumber(entry.chapter_count) or 0, tonumber(entry.completed_count) or 0
    if total > 0 and done >= total then return "finished" end
    if M.untouched(entry) then return "unread" end
    return "reading"
end

--- Avanzamento della serie 0..1 dai capitoli completati (N-13), nil se non si sa.
function M.progress(entry)
    local total, done = tonumber(entry.chapter_count) or 0, tonumber(entry.completed_count) or 0
    if total <= 0 or done <= 0 then return nil end
    return math.min(1, done / total)
end

--- Serie da mostrare: quelle in libreria; con `opts.device` (LibriMela 1.1) anche
-- quelle con capitoli sul dispositivo fuori dalla libreria, come il Download Manager.
local function series_list(library, opts)
    local list = library:list("all", "last_read")
    if not (opts and opts.device) then return list end
    local seen = {}
    for _, e in ipairs(list) do seen[e.key] = true end
    for _, e in ipairs(library:with_downloads("last_read")) do
        if not seen[e.key] then list[#list + 1] = e end
    end
    return list
end

--- Voci per SimpleUI: tutte le serie in libreria.
-- Campi facoltativi per LibriMela 4 (D4.10, ignorati da chi non li conosce):
-- `source` (nome della fonte: due serie omonime di fonti diverse restano distinte)
-- e `new_count` (capitoli nuovi, lo stesso numero della didascalia).
-- Con `opts.v11` (Content API 1.1, LibriMela 4.3+): `status`, `progress`, `storage`,
-- `favorite`, e le serie scaricate fuori dalla libreria.
function M.items(ctx, opts)
    local library = ctx.library
    local v11 = opts and opts.v11
    -- a finished or removed download changes "offline" and the captions: one
    -- listener for the session, on the queue of the shared context
    if not listening and ctx.queue and ctx.queue.on_change then
        listening = true
        ctx.queue:on_change(function() M.changed_soon() end)
    end
    local offline = offline_keys(library)
    local items = {}
    for _, entry in ipairs(series_list(library, { device = v11 })) do
        local cover = entry.cover_url and ctx.covers:path(entry.cover_url) or nil
        local item = {
            key = entry.key,
            title = entry.title or entry.key,
            authors = entry.author,
            kind = kind_of(entry),
            caption = M.caption(entry),
            cover_file = cover,
            recent_time = entry.last_read_at,
            added_time = entry.added_at,
            offline = offline[entry.key] or false,
            unread = M.untouched(entry),
            source = source_name(entry.source),
            new_count = tonumber(entry.new_chapters) or 0,
            search_text = (type(entry.alt_titles) == "table" and table.concat(entry.alt_titles, " ")
                or tostring(entry.alt_titles or "")) .. " " .. tostring(entry.source or ""),
        }
        if v11 then
            item.status = M.status(entry)
            item.progress = M.progress(entry)
            item.storage = M.storage(entry)
            item.favorite = entry.favorite == true
            -- T-05: last chapter published (seconds), for an order «Aggiornati»
            item.updated_time = tonumber(entry.updated_at)
        end
        items[#items + 1] = item
    end
    return items
end

--- Il file appartiene a una serie *in libreria*? Solo per percorso registrato.
-- In più i file temporanei della lettura online (`cache/online`): sono sempre di
-- Tascabile e mai documenti dell'utente, anche se finiscono nella cronologia.
-- Con `opts.device` (LibriMela 1.1) anche i file delle serie scaricate fuori dalla
-- libreria, che lì compaiono come voci.
function M.owns(ctx, path, opts)
    if type(path) ~= "string" then return false end
    local online = type(ctx.online_dir) == "function" and ctx:online_dir() or nil
    if online and path:sub(1, #online + 1) == online .. "/" then return true end
    local ref = ctx.library.data.paths and ctx.library.data.paths[path]
    if not ref then return false end
    local entry = ctx.library:get(ref.key)
    if entry == nil then return false end
    if entry.in_library == true then return true end
    if opts and opts.device then
        local kind = require("tascabile/storage/library").device_kind(entry)
        return kind == "downloaded" or kind == "imported"
    end
    return false
end

-- ------------------------------------------------- azioni (Content API 1.1) --

M.CAPABILITIES = { "favorite", "collections", "library", "download", "status" }

--- Azioni di una serie per il menu ⋯ e la pressione lunga di LibriMela 4.3+.
function M.item_actions(tctx, key)
    local entry = tctx.library:get(key)
    if not entry then return {} end
    local Resume = require("tascabile/ui/resume")
    local info = Resume.for_series(tctx.library, key)
    local out = {}
    if info.enabled then out[#out + 1] = { id = "resume", text = info.text } end
    out[#out + 1] = { id = "info", text = "Apri la scheda della serie" }
    if (tonumber(entry.new_chapters) or 0) > 0 then
        out[#out + 1] = { id = "x_news", icon = "clock", text = "Mostra le novità (" .. entry.new_chapters .. ")" }
    end
    if entry.source and entry.source ~= "local" then
        out[#out + 1] = { id = "download", text = "Scarica capitoli…" }
    end
    out[#out + 1] = { id = entry.favorite and "unfavorite" or "favorite" }
    -- T-04: the same «Segna tutto come…» and «Elimina capitoli scaricati» of the
    -- series page. Marking is reversible, so (as in the series page) no confirmation
    -- (owner's decision, 08/12/2026); deleting files keeps its confirmation.
    local title = entry.title or key
    local total, done = tonumber(entry.chapter_count) or 0, tonumber(entry.completed_count) or 0
    if total > 0 and done < total then
        out[#out + 1] = { id = "mark_read", text = "Segna tutto come letto" }
    end
    if done > 0 then
        out[#out + 1] = { id = "mark_unread", text = "Segna tutto come non letto" }
    end
    local queue = tctx.queue
    local n, bytes = 0, 0
    if queue and entry.source ~= "local" then n, bytes = queue:downloads_size(key) end
    if n > 0 then
        out[#out + 1] = { id = "x_delete", destructive = true,
            text = "Elimina capitoli scaricati (" .. n .. ")…", confirm = {
                title = "Elimina download",
                text = "Eliminare " .. n .. (n == 1 and " capitolo scaricato" or " capitoli scaricati")
                    .. " di «" .. title .. "»?\nSi liberano " .. require("tascabile/util/text").bytes(bytes)
                    .. ". Per rileggerli offline andranno scaricati di nuovo. I file importati non vengono "
                    .. "toccati. Letture e progressi restano salvati.",
                ok_label = "Elimina",
            } }
    end
    if entry.in_library then
        local Library = require("tascabile/storage/library")
        local current = Library.STATUS_LABELS[entry.reading_status or ""]
        out[#out + 1] = { id = "x_status", icon = "check",
            text = "Stato di lettura" .. (current and (" · " .. current) or "") .. "…" }
        if #tctx.library:collections() > 0 then out[#out + 1] = { id = "collections" } end
        out[#out + 1] = { id = "library_remove", text = "Togli dalla Libreria", confirm = {
            title = "Togli dalla Libreria",
            text = "Togliere «" .. (entry.title or key) .. "» dalla Libreria di Tascabile?\n"
                .. "Progressi e capitoli scaricati restano salvati.",
            ok_label = "Togli",
        } }
    else
        out[#out + 1] = { id = "library_add", text = "Aggiungi alla Libreria…" }
    end
    return out
end

--- Menu di Tascabile sopra LibriMela; `done(result)` alla scelta.
local function pick(title, rows, done, tctx)
    local Sheet = require("tascabile/ui/sheet")
    local items = {}
    for _, r in ipairs(rows) do
        items[#items + 1] = { text = r.text, callback = function()
            local ok, result = pcall(r.run)
            done(ok and (result or { ok = true, changed = true }) or { ok = false, error = tostring(result) })
        end }
    end
    Sheet.menu(title, items, { settings = tctx.settings })
end

--- Esegue un'azione dichiarata. `open(key, tab, opts)` apre Tascabile.
function M.run(tctx, open, key, id, sctx, done)
    local library = tctx.library
    local entry = library:get(key)
    if not entry then return { ok = false, error = "Serie non trovata in Tascabile." } end
    local Library = require("tascabile/storage/library")
    local where = { origin = "library", host_origin = sctx and sctx.origin }
    local function with(extra)
        local o = {}
        for k, v in pairs(where) do o[k] = v end
        for k, v in pairs(extra or {}) do o[k] = v end
        return o
    end
    local function saved(message)
        local ok, err = library:save()
        if not ok then
            -- never "done" when it was not saved (TS-UI-05)
            logger.warn("Tascabile: salvataggio non riuscito:", err)
            return { ok = false, changed = true, error = "Salvataggio non riuscito: " .. tostring(err or "errore") }
        end
        return { ok = true, changed = true, message = message }
    end
    if id == "resume" then
        local info = require("tascabile/ui/resume").for_series(library, key)
        if not info.enabled then return { ok = false, error = "Nessun capitolo da riprendere." } end
        local ok, err = M.read(tctx, key, info.chapter.id, with())
        return { ok = ok and true or false, error = (not ok) and err or nil }
    elseif id == "info" or id == "open" then
        open(key, nil, with())
        return { ok = true }
    elseif id == "x_news" then
        open(key, nil, with({ chapter_filter = "new" }))
        return { ok = true }
    elseif id == "download" then
        open(key, nil, with({ after = function(app)
            local stack = app:stack()
            local top = stack[#stack]
            if top and type(top.download_menu) == "function" then top:download_menu() end
        end }))
        return { ok = true }
    elseif id == "favorite" or id == "unfavorite" then
        local adding = id == "favorite" and not entry.in_library
        library:set_favorite(key, id == "favorite")
        return saved(id == "favorite" and (adding and "Aggiunta ai preferiti e alla Libreria" or "Aggiunta ai preferiti")
            or "Tolta dai preferiti")
    elseif id == "library_remove" then
        library:remove(key)
        return saved("Tolta dalla Libreria · progressi e capitoli restano")
    elseif id == "mark_read" or id == "mark_unread" then
        library:set_read_upto(key, nil, id == "mark_read")
        return saved(id == "mark_read" and "Tutti i capitoli segnati come letti"
            or "Tutti i capitoli segnati come non letti")
    elseif id == "x_delete" then
        if not tctx.queue then return { ok = false, error = "Download non disponibili." } end
        local removed, err = tctx.queue:delete_downloads(key, nil)
        if removed == 0 then return { ok = false, error = err or "Nessun capitolo da eliminare." } end
        return { ok = true, changed = true, message = removed .. (removed == 1 and " capitolo eliminato"
            or " capitoli eliminati") .. (err and ("\n" .. err) or "") }
    elseif id == "library_add" or id == "x_status" then
        local rows = {}
        for _, status in ipairs(Library.STATUSES) do
            local mark = (entry.in_library and entry.reading_status == status) and "✓ " or ""
            rows[#rows + 1] = { text = mark .. Library.STATUS_LABELS[status], run = function()
                local was_in = entry.in_library
                library:set_status(key, status)
                return saved((was_in and "Stato di lettura · " or "Aggiunta alla Libreria · ")
                    .. Library.STATUS_LABELS[status])
            end }
        end
        pick(entry.in_library and "Stato di lettura" or "Aggiungi alla Libreria come…", rows, done, tctx)
        return nil
    elseif id == "collections" then
        local rows = {}
        for _, name in ipairs(library:collections()) do
            local inside = entry.collections and entry.collections[name]
            rows[#rows + 1] = { text = (inside and "✓ " or "") .. name, run = function()
                library:set_in_collection(key, name, not inside)
                return saved((inside and "Tolta da «" or "Aggiunta a «") .. name .. "»")
            end }
        end
        if #rows == 0 then return { ok = false, error = "Nessuna raccolta in Tascabile." } end
        pick("Raccolte", rows, done, tctx)
        return nil
    end
    return { ok = false, error = "Azione non disponibile." }
end

--- Cosa è un file di Tascabile, per la tendina del lettore di LibriMela (D4.1):
-- { series, chapter, source, cover_file } (stringhe, ognuna facoltativa) o nil.
-- Solo dati locali: libreria, capitolo in lettura (file online), copertina in cache.
-- Mai una percentuale: l'avanzamento che LibriMela mostra è quello del capitolo.
-- `opts` come per `owns` (T-02: con `device`, anche le serie scaricate fuori dalla
-- libreria, che il fornitore di LibriMela 1.1 dichiara sue).
function M.describe(ctx, path, opts)
    if not M.owns(ctx, path, opts) then return nil end
    local library = ctx.library
    local key, chapter_id
    local ref = library.data.paths and library.data.paths[path]
    if ref then key, chapter_id = ref.key, ref.chapter end
    if not key then -- capitolo letto online: lo sa il lettore (Bridge.state.reading)
        local Bridge = package.loaded["tascabile/reader/bridge"]
        local r = Bridge and Bridge.state and Bridge.state.reading
        if r and r.path == path then key, chapter_id = r.key, r.chapter end
    end
    local entry = key and library:get(key)
    if not entry then return nil end
    local out = { series = entry.title or tostring(key) }
    local ch = chapter_id and library:find_chapter(key, chapter_id)
    if ch and (ch.label or ch.number) then
        out.chapter = ch.label and tostring(ch.label) or ("Capitolo " .. tostring(ch.number))
    end
    out.source = source_name(entry.source)
    if entry.cover_url and ctx.covers then
        local okC, cover = pcall(ctx.covers.path, ctx.covers, entry.cover_url)
        if okC and type(cover) == "string" then out.cover_file = cover end
    end
    return out
end

--- Stato della Library al momento di entrare in una serie, per ritrovarlo al ritorno.
function M.library_state(fc)
    if not fc then return nil end
    return { path = fc.path, page = fc.page }
end

--- Rimette la Library dov'era (cartella o vista piatta, pagina): dopo la lettura
-- KOReader riapre il file manager nella cartella del capitolo.
function M.restore_library(state)
    if not state or not state.path then return end
    local FileManager = package.loaded["apps/filemanager/filemanager"]
    local fm = FileManager and FileManager.instance
    local fc = fm and fm.file_chooser
    if not fc then return end
    pcall(function()
        if fc.path ~= state.path then fc:changeToPath(state.path) end
        if state.page and fc.page ~= state.page and fc.page_num and state.page <= fc.page_num then
            fc:onGotoPage(state.page)
        end
    end)
end

--- La finestra di Tascabile aperta dalla Library: alla chiusura SimpleUI lascia la
-- Library a schermo (invece di mostrare la schermata iniziale).
function M.keep_library(widget)
    local ext = M.api()
    if ext and type(ext.keepLibrary) == "function" then pcall(ext.keepLibrary, widget) end
end

--- Registra il fornitore. `get_ctx()` dà il contesto di Tascabile; `open(key, tab, opts)`
-- apre Tascabile (scheda di una serie o una sezione).
function M.register(get_ctx, open)
    -- every host that speaks API 1: SimpleUI's Library and/or LibriMela's
    local todo = {}
    for _, find in ipairs({ M.api, M.librimela_api }) do
        local host = find()
        if host and not hosts[host] then todo[#todo + 1] = host end
    end
    if #todo == 0 then return registered end
    local provider = {
        id = M.PROVIDER_ID,
        label = "Tascabile",
        search_label = "Cerca «%1» nelle fonti di Tascabile",
        items = function() return M.items(get_ctx()) end,
        owns = function(path) return M.owns(get_ctx(), path) end,
        describe = function(path) return M.describe(get_ctx(), path) end,
        open = function(key, sctx)
            -- host_origin: where the host was (LibriMela: "home" | "library"), for its lit tab
            open(key, nil, { origin = "library", library_state = M.library_state(sctx and sctx.fc),
                host_origin = sctx and sctx.origin })
        end,
        actions = function(key, sctx)
            local tctx = get_ctx()
            local Resume = require("tascabile/ui/resume")
            local info = Resume.for_series(tctx.library, key)
            local state = M.library_state(sctx and sctx.fc)
            local rows = {}
            if info.enabled then
                rows[#rows + 1] = { text = info.text, callback = function()
                    M.read(tctx, key, info.chapter.id, { origin = "library", library_state = state,
                        host_origin = sctx and sctx.origin })
                end }
            end
            rows[#rows + 1] = { text = "Apri la scheda della serie", callback = function()
                open(key, nil, { origin = "library", library_state = state, host_origin = sctx and sctx.origin })
            end }
            local entry = tctx.library:get(key)
            if entry and (entry.new_chapters or 0) > 0 then
                rows[#rows + 1] = { text = "Mostra le novità (" .. entry.new_chapters .. ")", callback = function()
                    open(key, nil, { origin = "library", library_state = state, chapter_filter = "new",
                        host_origin = sctx and sctx.origin })
                end }
            end
            return rows
        end,
        menu = function()
            return {
                { text = "Esplora fonti", callback = function() open(nil, "explore", { origin = "library" }) end },
                { text = "Novità", callback = function() open(nil, "updates", { origin = "library" }) end },
                { text = "Download", callback = function() open(nil, "downloads", { origin = "library" }) end },
                { text = "Impostazioni di Tascabile", callback = function() open(nil, "more", { origin = "library" }) end },
            }
        end,
        search_online = function(query)
            -- LibriMela 4.2+: a search started from Cerca keeps Cerca lit
            local tab = require("tascabile/ui/librimela").current_tab()
            open(nil, "search", { origin = "library", query = query, host_origin = tab })
        end,
    }
    -- LibriMela 4.3+ (Content API 1.1): declared actions, status, progress, provenance,
    -- series downloaded outside the library. The 1.0 rows stay for SimpleUI and for
    -- LibriMela up to 4.2 (4.3 would show both: none here).
    local function provider_for(host)
        if host ~= M.librimela_api() or (tonumber(host.MINOR) or 0) < 1 then return provider end
        local p = {}
        for k, v in pairs(provider) do p[k] = v end
        p.actions = nil
        p.capabilities = M.CAPABILITIES
        p.items = function() return M.items(get_ctx(), { v11 = true }) end
        p.owns = function(path) return M.owns(get_ctx(), path, { device = true }) end
        p.describe = function(path) return M.describe(get_ctx(), path, { device = true }) end
        p.item_actions = function(key) return M.item_actions(get_ctx(), key) end
        p.run = function(key, id, sctx, done) return M.run(get_ctx(), open, key, id, sctx, done) end
        return p
    end
    for _, host in ipairs(todo) do
        local ok, err = host.register(provider_for(host))
        if ok then
            hosts[host] = true
            registered = true
        else
            logger.warn("Tascabile: registrazione dei contenuti non riuscita:", err)
        end
    end
    return registered
end

--- Le serie sono cambiate (download, lettura, libreria): SimpleUI rilegge le voci.
function M.changed()
    if not registered then return end
    for host in pairs(hosts) do pcall(host.changed, M.PROVIDER_ID) end
end

local pending

--- Come `changed`, una volta sola per giro dell'interfaccia (la coda avvisa spesso).
function M.changed_soon()
    if pending or not registered then return end
    pending = true
    require("ui/uimanager"):nextTick(function()
        pending = false
        M.changed()
    end)
end

--- Legge un capitolo ricordando da dove si è partiti (per il ritorno dal lettore).
function M.read(tctx, key, chapter_id, origin)
    local Bridge = require("tascabile/reader/bridge")
    Bridge.state.origin = origin
    local ok, err = Bridge.read(tctx, key, chapter_id, {})
    if not ok then
        Bridge.state.origin = nil
        if err then
            local InfoMessage = require("ui/widget/infomessage")
            require("ui/uimanager"):show(InfoMessage:new({ text = err }))
        end
    end
    return ok, err
end

-- tests
function M._reset()
    registered = false
    hosts = {}
    api_cache = nil
    listening = nil
    pending = nil
end

return M
