--[[--
Le serie di Tascabile nella Home e nella Libreria di LibriMela 4 (Content API 1,
modulo `librimela/content/registry`, caricato da LibriMela prima di Tascabile).

Ogni serie salvata è **una voce**, accanto ai libri: anche senza capitoli scaricati,
e una volta sola anche con centinaia di capitoli sul Kindle. LibriMela la ordina con
i libri, la disegna come un libro (copertina dalla cache di Tascabile, titolo,
didascalia «Cap. 181 · 10%») e ci passa tocchi e azioni.

Responsabilità:
- **Tascabile**: serie, capitoli, download, avanzamento per capitolo; decide quali
  file sono suoi (`owns`): solo i percorsi registrati per un capitolo di una serie
  ancora in libreria (`library.data.paths`), mai per titolo o nome del file. Un CBZ
  spostato, o di una serie tolta dalla libreria, resta un documento locale.
- **LibriMela**: elenco, ordinamento, filtri, ricerca, barre.
- **KOReader**: lettura e avanzamento dentro il documento.

Disegnare le voci non usa la rete: copertine solo se già in cache.
Senza LibriMela non si registra niente. Fino alla 0.36 lo stesso contratto serviva
anche alla Library di SimpleUI: tolto nella 0.37.0 (decisione dell'utente, 13/12/2026).
]]

local logger = require("logger")
local text = require("tascabile/util/text")

local M = {}

M.PROVIDER_ID = "tascabile"
M.API_VERSION = 1

local registered = false
local hosts = {}  -- host API -> true, where the provider is registered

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
-- S-12 (0.43.3): con LibriMela fino alla 4.10 le novità vanno in fondo («Cap. 182 · 5% ·
-- 1 nuovo»): LibriMela toglie le ultime parti che non entrano, e così resta la percentuale
-- del capitolo. LibriMela 4.11.0 legge invece la percentuale dall'ultima parte
-- (`cardStats`): lì restano in testa (`opts.news_first`). Con `opts.new_badge` (Content API
-- MINOR 4, LibriMela 4.11.1) LibriMela mostra da sé `new_count`: la didascalia non le ripete.
function M.caption(entry, opts)
    local Grid = require("tascabile/ui/grid")
    local sub = Grid.from_entry(entry).subtitle
    if M.untouched(entry) then
        sub = "Da leggere"
    elseif not opened(entry) then
        local done, total = tonumber(entry.completed_count) or 0, tonumber(entry.chapter_count) or 0
        sub = total > 0 and (done .. " di " .. total .. " letti") or (done .. (done == 1 and " letto" or " letti"))
    end
    local new = tonumber(entry.new_chapters) or 0
    if new > 0 and not (opts and opts.new_badge) then
        local news = new == 1 and "1 nuovo" or (new .. " nuovi")
        sub = (opts and opts.news_first) and (news .. " · " .. sub) or (sub .. " · " .. news)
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
        -- 0.39.3: a secondary source of a work (MangaDot with its files) is not a series of
        -- its own: the primary stands for it, once
        local key = library:primary_key(e.key)
        if not seen[key] then
            seen[key] = true
            list[#list + 1] = library:get(key)
        end
    end
    return list
end

--- Copertina della serie per LibriMela: quella in cache, altrimenti la chiede (0.43.3).
-- Prima la chiedevano solo le schermate di Tascabile: una serie mai vista lì restava
-- senza copertina nella Libreria e nella Home di LibriMela. Quando arriva, LibriMela
-- ridisegna. Mai una fonte tolta da Tascabile (MangaDot): solo la copertina in cache.
local function cover_for(ctx, entry)
    local url = entry.cover_url
    if not url or url == "" or not ctx.covers then return nil end
    local okR, Sources = pcall(require, "tascabile/sources/registry")
    if okR and entry.source and Sources.gone(entry.source) then
        local ok, p = pcall(ctx.covers.path, ctx.covers, url)
        return ok and type(p) == "string" and p or nil
    end
    local def = okR and entry.source and Sources.definition(entry.source)
    local referer = def and def.base_url and (def.base_url .. "/") or nil
    local ok, p = pcall(ctx.covers.request, ctx.covers, url, referer, M.cover_arrived)
    return ok and type(p) == "string" and p or nil
end
M.cover_for = cover_for

--- Nomi delle raccolte di Tascabile a cui appartiene la serie (`entry.collections` è un
-- insieme nome → true), in ordine alfabetico; lista vuota se nessuna.
function M.collections(entry)
    local out = {}
    if type(entry.collections) == "table" then
        for name, inside in pairs(entry.collections) do
            if inside and type(name) == "string" and name ~= "" then out[#out + 1] = name end
        end
    end
    table.sort(out, function(a, b)
        local ka, kb = text.sort_key(a), text.sort_key(b)
        if ka ~= kb then return ka < kb end
        return a < b
    end)
    return out
end

--- Voci per LibriMela: tutte le serie in libreria.
-- Campi facoltativi per LibriMela 4 (D4.10, ignorati da chi non li conosce):
-- `source` (nome della fonte: due serie omonime di fonti diverse restano distinte)
-- e `new_count` (capitoli nuovi, lo stesso numero della didascalia).
-- Con `opts.v11` (Content API 1.1, LibriMela 4.3+): `status`, `progress`, `storage`,
-- `favorite`, e le serie scaricate fuori dalla libreria; `progress_label` (MINOR 3).
function M.items(ctx, opts)
    local library = ctx.library
    local v11 = opts and opts.v11
    -- S-12: where the news goes in the caption (see M.caption)
    local okL, LM = pcall(require, "tascabile/ui/librimela")
    local caption_opts = { new_badge = opts and opts.new_badge == true,
        news_first = okL and type(LM.v19) == "function" and LM.v19() ~= nil or false }
    -- a finished or removed download changes "offline" and the captions: one
    -- listener for the session, on the queue of the shared context
    if not listening and ctx.queue and ctx.queue.on_change then
        listening = true
        ctx.queue:on_change(function() M.changed_soon() end)
        -- the collections of a series changed (Content API MINOR 5: `collections`)
        if library.on_event then
            library:on_event(function(kind) if kind == "collections" then M.changed_soon() end end)
        end
    end
    local offline = offline_keys(library)
    local items = {}
    for _, entry in ipairs(series_list(library, { device = v11 })) do
        local cover = cover_for(ctx, entry)
        local item = {
            key = entry.key,
            title = entry.title or entry.key,
            authors = entry.author,
            kind = kind_of(entry),
            caption = M.caption(entry, caption_opts),
            cover_file = cover,
            recent_time = entry.last_read_at,
            added_time = entry.added_at,
            offline = offline[entry.key] or false,
            unread = M.untouched(entry),
            source = source_name(entry.source),
            new_count = tonumber(entry.new_chapters) or 0,
            search_text = (type(entry.alt_titles) == "table" and table.concat(entry.alt_titles, " ")
                or tostring(entry.alt_titles or "")) .. " " .. tostring(entry.source or ""),
            -- Content API MINOR 5 (LibriMela 4.15): Tascabile's collections of the series
            -- (⋯ › Raccolte…), for LibriMela's «Raccolta» filter. Always given: older
            -- LibriMela ignore an unknown field
            collections = M.collections(entry),
        }
        if v11 then
            item.status = M.status(entry)
            -- Content API MINOR 6 (LibriMela 4.17, X-5): «In pausa» and «Abbandonata» are one
            -- status for KOReader, but not the same word
            item.status_label = entry.reading_status == "paused"
                and require("tascabile/storage/library").STATUS_LABELS.paused or nil
            item.progress = M.progress(entry)
            -- S-12 (Content API MINOR 3, LibriMela 4.10.37): the bar measures the series,
            -- while the caption has the chapter's own percent («Numero 1 · 12%»)
            item.progress_label = "serie"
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
    -- 0.39.2: nothing to download from a source taken out of Tascabile (MangaDot)
    if entry.source and entry.source ~= "local" and not tctx:gone(entry.source) then
        out[#out + 1] = { id = "download", text = "Scarica " .. text.units(entry.kind, 2) .. "…" }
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
            text = "Elimina " .. text.units(entry.kind, 2) .. " scaricati (" .. n .. ")…", confirm = {
                title = "Elimina download",
                text = "Eliminare " .. n .. " " .. text.units(entry.kind, n) .. (n == 1 and " scaricato" or " scaricati")
                    .. " di «" .. title .. "»?\nSi liberano " .. text.bytes(bytes)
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
        -- no file is deleted: at once, with a notice (owner's decision, group 4).
        -- LibriMela treats `library_remove` as destructive unless told otherwise, and then
        -- adds its own generic confirmation: say it is not.
        out[#out + 1] = { id = "library_remove", text = "Togli dalla Libreria", destructive = false }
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
        if not info.enabled then return { ok = false, error = "Nessun " .. text.units(entry.kind, 1) .. " da riprendere." } end
        -- S-01: like the tap, back to LibriMela when the chapter closes
        local ok, err = M.read(tctx, key, info.chapter.id, with({ direct = true }))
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
        return saved(require("tascabile/ui/bulk").remove(library, key))
    elseif id == "mark_read" or id == "mark_unread" then
        -- A-8: at once (S-03), and Tascabile's notice with «Annulla» says it (LibriMela's
        -- short message has no button): so no `message` for LibriMela
        local units = text.units(entry.kind, 2)
        local result
        local ok, err = require("tascabile/ui/undo").reads(tctx, key,
            function() library:set_read_upto(key, nil, id == "mark_read") end,
            id == "mark_read" and ("Tutti i " .. units .. " segnati come letti")
                or ("Tutti i " .. units .. " segnati come non letti"),
            { save = function()
                result = saved(nil)
                return result.ok, result.error
              end,
              on_change = function() M.changed() end })
        if not ok then return result or { ok = false, changed = true, error = tostring(err) } end
        return { ok = true, changed = true }
    elseif id == "x_delete" then
        if not tctx.queue then return { ok = false, error = "Download non disponibili." } end
        local removed, err = tctx.queue:delete_downloads(key, nil)
        if removed == 0 then return { ok = false, error = err or ("Nessun " .. text.units(entry.kind, 1) .. " da eliminare.") } end
        return { ok = true, changed = true, message = removed .. " " .. text.units(entry.kind, removed)
            .. (removed == 1 and " eliminato" or " eliminati") .. (err and ("\n" .. err) or "") }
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
-- A file of the online cache is named hash(serie, capitolo) (`downloads/queue.lua`), with
-- « (N)» when the name was taken. Once the cache deletes it the path is not registered any
-- more, but LibriMela keeps it in its History and asks describe() at every redraw: the
-- chapter comes from Tascabile's reading history (every online reading writes there, up to
-- 200 entries). The map is rebuilt only when the history changes.
local online_memo = { sig = nil, map = nil }

local function history_signature(history)
    local h = history[1]
    if type(h) ~= "table" then return tostring(#history) .. "|?" end
    return table.concat({ #history, tostring(h.key), tostring(h.chapter), tostring(h.at) }, "|")
end

local function online_chapter(library, path)
    local OnlineNames = require("tascabile/storage/online_names")
    local id = OnlineNames.id_of(path)
    if not id then return nil end
    local history = type(library.data.history) == "table" and library.data.history or {}
    local sig = history_signature(history)
    if online_memo.sig ~= sig or online_memo.library ~= library then
        local map = {}
        for _, h in ipairs(history) do
            -- a damaged entry is skipped alone (revisione 0.37.2): the others keep their name
            local chapter = type(h) == "table" and h.chapter
            if type(h) == "table" and type(h.key) == "string"
                and (type(chapter) == "string" or type(chapter) == "number") then
                chapter = tostring(chapter)
                -- today's name, and the one of 0.8.0 and earlier
                for _, file in ipairs({ OnlineNames.file_name(h.key, chapter), OnlineNames.old_file_name(h.key, chapter) }) do
                    local k = OnlineNames.id_of(file)
                    if not map[k] then map[k] = { h.key, chapter, h.at } end
                end
            end
        end
        online_memo.sig, online_memo.map, online_memo.library = sig, map, library
    end
    local hit = online_memo.map[id]
    if hit then return hit[1], hit[2], hit[3] end
    return nil
end

-- `opts` come per `owns` (T-02: con `device`, anche le serie scaricate fuori dalla
-- libreria, che il fornitore di LibriMela 1.1 dichiara sue).
function M.describe(ctx, path, opts)
    if not M.owns(ctx, path, opts) then return nil end
    local library = ctx.library
    local key, chapter_id, label, learn_at
    local mapped, from_history, cached = false, false, false
    local ref = library.data.paths and library.data.paths[path]
    if ref then key, chapter_id = ref.key, ref.chapter end
    local OnlineNames = require("tascabile/storage/online_names")
    local online = type(ctx.online_dir) == "function" and ctx:online_dir() or nil
    local in_cache = online and path:sub(1, #online + 1) == online .. "/" and OnlineNames.id_of(path) ~= nil
    if not key then -- capitolo letto online: lo sa il lettore (Bridge.state.reading)
        local Bridge = package.loaded["tascabile/reader/bridge"]
        local r = Bridge and Bridge.state and Bridge.state.reading
        if r and r.path == path then key, chapter_id = r.key, r.chapter end
    end
    if not key and type(ctx.online_names) == "function" then
        -- read online and already deleted by the cache: the persistent map (0.37.3)
        local okN, k, c, l = pcall(function() return ctx:online_names():find(path) end)
        if okN and k then key, chapter_id, label, mapped = k, c, l, true end
    end
    if not key then -- readings from before 0.37.3: from Tascabile's reading history
        key, chapter_id, learn_at = online_chapter(library, path)
        from_history = key ~= nil
    elseif in_cache and not mapped and type(ctx.online_names) == "function" then
        -- a file still in the online cache (revisione della 0.37.6, caso D): the map's name,
        -- if it is the same chapter; otherwise the map learns it below
        local okN, k, c, l = pcall(function() return ctx:online_names():find(path) end)
        if okN and k == key and c == tostring(chapter_id) and l then
            label = l
        else
            cached = true
        end
    end
    local entry = key and library:get(key)
    if not entry then return nil end
    local out = { series = entry.title or tostring(key) }
    -- with the map's name no chapter archive is loaded (LibriMela asks for its whole history)
    local ch = not label and chapter_id and library:find_chapter(key, chapter_id)
    if label then
        out.chapter = text.chapter_label(label)
    elseif ch and (ch.label or ch.number) then
        -- S-07: «Numero» for comics, also with the source's English label («Issue 2»)
        out.chapter = ch.label and text.chapter_label(tostring(ch.label))
            or (text.unit_word(entry.kind) .. " " .. tostring(ch.number))
        -- an old entry (0.37.3) or a reading known from the history: the map learns the name,
        -- so the archive is opened once and not at the next start (revisione della 0.37.3)
        if (mapped or from_history or cached) and type(ctx.online_names) == "function" then
            pcall(function()
                local names = ctx:online_names()
                local at
                if mapped then
                    local id = OnlineNames.id_of(path)
                    at = id and names.names[id] and names.names[id][3]
                elseif cached then
                    -- the download date: the file's own (the eviction order stays true)
                    at = require("tascabile/util/fs").mtime(path) or 0
                else
                    at = learn_at
                end
                names:learn(path, key, chapter_id, at, out.chapter)
            end)
        end
    end
    out.source = source_name(entry.source)
    out.cover_file = cover_for(ctx, entry)
    return out
end

--- S-01: tocco su una serie nella Home («Continua a leggere») o nella Libreria di
-- LibriMela. Una serie già aperta nel lettore riprende subito il suo capitolo, come un
-- libro, e chiuso il capitolo si torna a LibriMela (`direct`); una serie mai aperta, o
-- senza un capitolo da riprendere (in pari, completata), apre la scheda. La scheda resta
-- nel tocco lungo («Apri la scheda della serie») e a fine capitolo («Torna a Esplora»).
function M.open_item(tctx, open, key, sctx)
    -- host_origin: where the host was (LibriMela: "home" | "library"), for its lit tab
    local where = { origin = "library", host_origin = sctx and sctx.origin }
    local entry = tctx.library:get(key)
    local err
    if entry and opened(entry) then
        local info = require("tascabile/ui/resume").for_series(tctx.library, key)
        if info.enabled and info.chapter then
            local ok
            ok, err = M.read(tctx, key, info.chapter.id,
                { origin = where.origin, host_origin = where.host_origin, direct = true }, true)
            if ok then return end
        end
    end
    -- the series page; a reading that did not start says why over it
    open(key, nil, where)
    if err then
        local InfoMessage = require("ui/widget/infomessage")
        require("ui/uimanager"):show(InfoMessage:new({ text = err }))
    end
end

--- Registra il fornitore. `get_ctx()` dà il contesto di Tascabile; `open(key, tab, opts)`
-- apre Tascabile (scheda di una serie o una sezione).
function M.register(get_ctx, open)
    local todo = {}
    local lm = M.librimela_api()
    if lm and not hosts[lm] then todo[1] = lm end
    if #todo == 0 then return registered end
    -- 0.44.1: the covers folder, absolute. Without it LibriMela takes
    -- <KOReader settings>/tascabile, which on the Kindle is relative («./settings»), and
    -- drops every cover of Tascabile in Home and Libreria.
    local function abs_dir(c)
        return type(c) == "table" and type(c.data_dir) == "string" and c.data_dir:sub(1, 1) == "/"
            and c.data_dir or nil
    end
    local okc, c = pcall(get_ctx)
    local cover_dir = okc and abs_dir(c) or nil
    local provider
    provider = {
        id = M.PROVIDER_ID,
        label = "Tascabile",
        cover_dir = cover_dir,
        search_label = "Cerca «%1» nelle fonti di Tascabile",
        -- Content API 1.1 (LibriMela 4.3+): declared actions, status, progress, provenance,
        -- series downloaded outside the library. The 1.0 rows (`actions`, `menu`) are gone
        -- (0.37.5): LibriMela no longer reads them.
        capabilities = M.CAPABILITIES,
        -- LibriMela's options pass through (Content API MINOR 4: `new_badge`)
        items = function(o)
            local ctx = get_ctx()
            -- 0.44.3 (review of 0.44.1, 5): the context was not there at the first
            -- registration (and LibriMela registers once): the folder now, as soon as it is.
            -- LibriMela reads `cover_dir` from this table at each cover.
            if provider.cover_dir == nil then provider.cover_dir = abs_dir(ctx) end
            return M.items(ctx, { v11 = true, new_badge = type(o) == "table" and o.new_badge == true })
        end,
        owns = function(path) return M.owns(get_ctx(), path, { device = true }) end,
        describe = function(path) return M.describe(get_ctx(), path, { device = true }) end,
        item_actions = function(key) return M.item_actions(get_ctx(), key) end,
        run = function(key, id, sctx, done) return M.run(get_ctx(), open, key, id, sctx, done) end,
        open = function(key, sctx) M.open_item(get_ctx(), open, key, sctx) end,
        search_online = function(query)
            -- LibriMela 4.2+: a search started from Cerca keeps Cerca lit
            local tab = require("tascabile/ui/librimela").current_tab()
            open(nil, "search", { origin = "library", query = query, host_origin = tab })
        end,
    }
    for _, host in ipairs(todo) do
        local ok, err = host.register(provider)
        if ok then
            hosts[host] = true
            registered = true
        else
            logger.warn("Tascabile: registrazione dei contenuti non riuscita:", err)
        end
    end
    return registered
end

--- Le serie sono cambiate (download, lettura, libreria): LibriMela rilegge le voci.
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

local covers_pending

--- Una copertina è arrivata: LibriMela rilegge tutto e ridisegna, quindi una volta ogni 2
-- secondi e non per ognuna (C5: con 30 mancanti erano fino a 30 ridisegni).
function M.cover_arrived()
    if covers_pending or not registered then return end
    covers_pending = true
    require("ui/uimanager"):scheduleIn(2, function()
        covers_pending = false
        M.changed()
    end)
end

--- Legge un capitolo ricordando da dove si è partiti (per il ritorno dal lettore).
-- `quiet`: l'errore non si mostra (lo mostra chi chiama).
function M.read(tctx, key, chapter_id, origin, quiet)
    local Bridge = require("tascabile/reader/bridge")
    Bridge.state.origin = origin
    local ok, err = Bridge.read(tctx, key, chapter_id, {})
    if not ok then
        Bridge.state.origin = nil
        if err and not quiet then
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
    listening = nil
    pending, covers_pending = nil, nil
end

return M
