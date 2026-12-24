--[[--
Cache delle copertine su disco.

- Un file per URL (`covers/<hash>.<ext>`), riutilizzato tra le sessioni: le
  copertine si scaricano una volta sola.
- I download avvengono uno alla volta in sottoprocesso (mai più di una
  decodifica/rete contemporanea), e a ogni copertina pronta viene chiamato il
  callback della schermata che l'ha richiesta, che ridisegna solo se è ancora
  visibile.
- Limite di 2 MB per copertina e, dalla 0.27.0, di 10000 pixel per lato e 16
  milioni di pixel, letti dall'intestazione prima che KOReader la decodifichi;
  dimensione totale della cache entro 60 MB (`Covers.MAX_MB`): oltre il limite si
  tolgono le copertine meno recenti, mai quelle delle serie in Libreria o in
  «Continua a leggere» (`Context:trim_covers`, una volta per sessione e a fine
  aggiornamenti, non a ogni copertina).
]]

local Async = require("tascabile/network/async")
local fs = require("tascabile/util/fs")
local hash = require("tascabile/util/hash")

local Covers = {}
Covers.__index = Covers

local MAX_COVER = 2 * 1024 * 1024
-- limits in pixels, read from the header before KOReader decodes the cover: a
-- small file can declare a huge image (T3); real covers stay well below
Covers.MAX_SIDE = 10000
Covers.MAX_PIXELS = 16 * 1000 * 1000
Covers.STATUS_RETRY = 300
-- T-22: after a passing error (timeout, server, 429, Cloudflare) the cover is asked
-- again after this many seconds, not excluded until KOReader restarts
Covers.TRANSIENT_RETRY = 300
local TRANSIENT = { offline = true, network = true, timeout = true, server = true, rate_limited = true,
    cloudflare = true }
-- The same for the user's Network Gateway: no answer, or too busy to give one.
local function passing(err)
    if type(err) ~= "table" then return false end
    if TRANSIENT[err.kind or ""] then return true end
    return err.kind == "gateway" and (err.code == "BUSY"
        or require("tascabile/downloads/queue").waits_for_network(err))
end
local EXTS = { "jpg", "png", "webp", "gif" }

function Covers.new(ctx)
    return setmetatable({
        ctx = ctx,
        dir = ctx.data_dir .. "/covers",
        queue = {},
        queued = {},
        failed = {},
        screen = 0, -- goes up when the screen changes: what was asked before is not needed
        retry_at = {}, -- url -> when a cover that hit a passing error may be asked again
        clock = os.time,
        running = false,
        status_tried = {}, -- source id -> when /v1/status was last asked for its covers
    }, Covers)
end

-- MangaWorld: some covers are several MB (up to 13.6, animated GIFs); the site has its own
-- 240×360 miniature. Only for those too large: it is less sharp than the cover.
local function miniature(cover_url)
    local file = cover_url:match("^https://cdn%.mangaworld%.me/mangas/([%w_%-]+%.%a+)")
    return file and "https://www.mangaworld.me/thumbs/card/mangas/" .. file
end

--- L'indirizzo da chiedere per una copertina salvata, letto senza riscrivere la Libreria
-- (all'apertura della serie l'indirizzo della scheda prende il suo posto). Atsumaru:
-- - 14/12/2026: le serie aperte dopo il cambio del sito hanno una «-w360.webp» che il
--   CDN non ha (404); lo stesso poster c'è come «-medium.webp» (360×540);
-- - 0.43.3: le serie salvate prima hanno il poster originale, fino a 7,5 MB (oltre
--   MAX_COVER): anche lì la media. Se il CDN non l'ha, `request` ripiega sull'originale.
local ATSU_POSTER = "^(https://cdn%.atsu%.moe/static/posters/[%w_]+)"
function Covers.fix(cover_url)
    if type(cover_url) == "string" and cover_url:find("^https://cdn%.atsu%.moe/") then
        local fixed = cover_url:gsub("%-w%d+%.webp$", "-medium.webp")
        local base = cover_url:match(ATSU_POSTER .. "%.%a+$")
        if base then fixed = base .. "-medium.webp" end
        return fixed
    end
    return cover_url
end

local function cached(dir, url)
    local base = dir .. "/" .. hash.key(url)
    for _, ext in ipairs(EXTS) do
        local p = base .. "." .. ext
        if fs.is_file(p) then return p end
    end
    return nil
end

--- Percorso locale della copertina se già in cache: quella dell'indirizzo da chiedere,
-- altrimenti quella già scaricata con l'indirizzo salvato (nessun nuovo scaricamento).
function Covers:path(cover_url)
    if not cover_url or cover_url == "" then return nil end
    local fixed = Covers.fix(cover_url)
    return cached(self.dir, fixed) or (fixed ~= cover_url and cached(self.dir, cover_url)) or nil
end

--- Chiede la copertina: se manca la mette in coda; `on_ready(path)` quando arriva.
function Covers:request(cover_url, referer, on_ready)
    if not cover_url or cover_url == "" then return nil end
    local p = self:path(cover_url)
    if p then return p end
    local saved = cover_url
    cover_url = Covers.fix(cover_url)
    if self.failed[cover_url] then return nil end
    local again = self.retry_at[cover_url]
    if again and self.clock() < again then return nil end
    -- N-14: offline, no request at all (it would fail and the cover would stay
    -- marked as missing after the network comes back)
    if require("tascabile/network/status").offline() then return nil end
    local entry = self.queued[cover_url]
    if entry then
        entry.screen = self.screen
        if on_ready then entry.callbacks[#entry.callbacks + 1] = on_ready end
        return nil
    end
    -- the saved address, if different: asked when the CDN has no medium (404)
    entry = { url = cover_url, fallback = saved ~= cover_url and saved or nil, referer = referer,
        callbacks = { on_ready }, screen = self.screen }
    self.queued[cover_url] = entry
    self.queue[#self.queue + 1] = entry
    self:_pump()
    return nil
end

--- Vero se l'immagine dichiara dimensioni accettabili per una copertina; altrimenti
-- nil, errore. Un'intestazione che non si legge passa: la decide KOReader.
function Covers.check_size(path)
    local w, h = require("tascabile/util/imagesize").from_file(path, MAX_COVER)
    if not w or not h then return true end
    if w > Covers.MAX_SIDE or h > Covers.MAX_SIDE or w * h > Covers.MAX_PIXELS then
        return nil, { kind = "too_large", message = string.format("Copertina troppo grande (%d×%d pixel).", w, h) }
    end
    return true
end

--- Annulla le richieste in attesa (es. quando si cambia schermata).
function Covers:clear_pending()
    self.screen = self.screen + 1
    for i = #self.queue, 1, -1 do
        local entry = self.queue[i]
        self.queued[entry.url] = nil
        self.queue[i] = nil
    end
end

-- One cover, in the background process. `via`: the source, when its images go through the
-- Network Gateway. Returns its path, or nil and the error.
local function fetch(http, dir, entry, via)
    local base = dir .. "/" .. hash.key(entry.url)
    local part = base .. ".part"
    local function get(url)
        if via then return via:download_image(url, part, { max_bytes = MAX_COVER }) end
        return http:download_image(url, part, { headers = entry.referer and { Referer = entry.referer } or nil,
            max_bytes = MAX_COVER, retries = 1 })
    end
    local kind, err = get(entry.url)
    if not kind and entry.fallback and type(err) == "table" and err.kind == "not_found" then
        kind, err = get(entry.fallback)
    end
    local size_ok, size_err
    if kind then size_ok, size_err = Covers.check_size(part) end
    local small = miniature(entry.url)
    if small and not size_ok and type(size_err or err) == "table" and (size_err or err).kind == "too_large" then
        kind, err = get(small)
        if kind then size_ok, size_err = Covers.check_size(part) end
    end
    if not kind then
        os.remove(part) -- the error page of the site
        return nil, err
    end
    if not size_ok then
        os.remove(part)
        return nil, size_err
    end
    local final = base .. "." .. kind
    os.remove(final)
    local renamed, rename_err = os.rename(part, final)
    if not renamed then
        -- T-22: never a path that does not exist to the screen
        os.remove(part)
        return nil, { kind = "fs", message = "Copertina non salvata: " .. tostring(rename_err) }
    end
    return final
end

--- Al massimo quante copertine dello stesso sito in un processo, con la stessa connessione
-- (C5). La prima va da sola: si vede subito.
Covers.BATCH = 6
-- A group stops after this many seconds, or at the first cover the site does not give for a
-- passing error: the ones left go back in the queue, unless the screen changed. A slow site
-- shows its covers as they come and does not hold the covers of the next screen.
Covers.BATCH_SECONDS = 3

-- The next covers of the queue that can go together with `entry`.
function Covers:_companions(entry)
    local batch, host = { entry }, entry.url:match("^%a+://([^/]+)")
    local i = 1
    while host and #batch < Covers.BATCH and self.queue[i] do
        local other = self.queue[i]
        if other.url:match("^%a+://([^/]+)") == host then
            batch[#batch + 1] = table.remove(self.queue, i)
        else
            i = i + 1
        end
    end
    return batch
end

-- The outcome of one cover, in the main process.
function Covers:_arrived(entry, path, err)
    self.queued[entry.url] = nil
    if path then
        self.retry_at[entry.url] = nil
        for _, cb in ipairs(entry.callbacks) do
            if cb then pcall(cb, path) end
        end
    elseif passing(err) then
        -- a missing network or a busy site is not a missing cover: asked again later
        -- (offline: as soon as the network is back, N-14)
        if err.cut or err.kind ~= "offline" and err.kind ~= "network" then
            self.retry_at[entry.url] = self.clock() + Covers.TRANSIENT_RETRY
        end
    else
        self.failed[entry.url] = true
        if type(err) == "table" and err.kind == "fs" then
            require("tascabile/util/log").warn("copertina:", tostring(err.message))
        end
    end
end

-- The covers a group did not get to: first in the queue again, in their order.
function Covers:_put_back(entries)
    for i = #entries, 1, -1 do
        local entry = entries[i]
        if entry.screen == self.screen then
            table.insert(self.queue, 1, entry)
        else
            self.queued[entry.url] = nil
        end
    end
end

function Covers:_pump()
    if self.running then return end
    if #self.queue == 0 then self.going = nil return end
    local entry = table.remove(self.queue, 1)
    self.running = true
    local http = self.ctx.http
    -- covers of a source whose images go through the Network Gateway (images:true in
    -- /v1/status) are downloaded by it; an unknown or old state is read first, once
    -- (again after 5 minutes if the gateway did not answer)
    local owner = self.ctx.gateway_image_owner and self.ctx:gateway_image_owner(entry.url)
    local now = os.time()
    local refresh = owner and owner.gateway and owner.gateway.images_stale and owner.gateway:images_stale(now)
        and now - (self.status_tried[owner.id] or 0) >= Covers.STATUS_RETRY
    if refresh then self.status_tried[owner.id] = now end
    local gateway_then = owner and owner.gateway
    local batch = self.going and not owner and self:_companions(entry) or { entry }
    self.going = true
    local dir = self.dir
    Async.run(function()
        local status = refresh and owner:refresh_gateway_images(now) or nil
        local via = owner and owner:images_via_gateway() and owner or nil
        local results = { gateway_status = status }
        local keep = batch[2] and http.keep_connections
        if keep then http:keep_connections() end
        local started = self.clock()
        for i, one in ipairs(batch) do
            local ok, path, err = pcall(fetch, http, dir, one, via)
            if not ok then path, err = nil, { kind = "internal", message = tostring(path) } end
            results[i] = { path = path, err = err }
            if type(err) == "table" and TRANSIENT[err.kind or ""] then
                results.stopped = true
                break
            end
            if self.clock() - started >= Covers.BATCH_SECONDS then break end
        end
        if keep then http:drop_connections() end
        return results
    end, function(results, err)
        local gateway_status = type(results) == "table" and results.gateway_status
        if gateway_status and self.ctx.remember_gateway_status then
            -- read: the 5-minute pause applies only after a gateway that did not answer
            self.status_tried = {}
            pcall(self.ctx.remember_gateway_status, self.ctx, gateway_status, nil, gateway_then)
        end
        self.running = false
        -- the process of several covers did not finish: nobody knows which one, later again
        if type(results) ~= "table" and batch[2] then err = { kind = "network", cut = true } end
        local left = {}
        for i, one in ipairs(batch) do
            local r = type(results) == "table" and results[i]
            if not r and type(results) == "table" then
                left[#left + 1] = one
            else
                r = r or { err = err }
                self:_arrived(one, r.path, r.err)
            end
        end
        self:_put_back(left)
        if type(results) == "table" and results.stopped then self.going = nil end -- the next one alone
        self:_pump()
    end)
end

--- Limite della cache delle copertine (decisione dell'utente, 12/2026).
Covers.MAX_MB = 60

--- Rimuove le copertine più vecchie oltre `max_mb`, tranne quelle di `keep_urls`
-- (insieme di URL: le serie in Libreria). Restituisce quante ne ha tolte.
function Covers:trim(max_mb, keep_urls)
    local keep = {}
    for u in pairs(keep_urls or {}) do
        keep[hash.key(u)] = true
        keep[hash.key(Covers.fix(u))] = true
    end
    local files, total = {}, 0
    for _, name in ipairs(fs.list(self.dir)) do
        local p = self.dir .. "/" .. name
        local size = fs.size(p) or 0
        -- error pages left by the versions before 0.50.0 (a cover arriving now is recent)
        if name:find("%.part$") and os.time() - (fs.mtime(p) or 0) > 3600 and os.remove(p) then size = 0 end
        total = total + size
        if size > 0 and not keep[name:match("^([^%.]+)")] then
            files[#files + 1] = { path = p, size = size, mtime = fs.mtime(p) or 0 }
        end
    end
    local limit = (max_mb or Covers.MAX_MB) * 1024 * 1024
    if total <= limit then return 0 end
    table.sort(files, function(a, b) return a.mtime < b.mtime end)
    local removed = 0
    for _, f in ipairs(files) do
        if total <= limit then break end
        os.remove(f.path)
        total = total - f.size
        removed = removed + 1
    end
    return removed
end

return Covers
