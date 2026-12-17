--[[--
Integrazione grafica con LibriMela 4 (plugin `librimela.koplugin`), solo attraverso
la sua **UI Integration API** pubblica e versionata (`librimela/integration/ui`,
versione 1; contratto in `docs/development/UI_API.md` del repository LibriMela).
È separata dalla Content API (`ui/librimela_library.lua`), che dice *cosa* compare
nelle liste di LibriMela; questa dice *come* appare Tascabile dentro LibriMela:

- barra di stato di LibriMela in alto (tocco = pannello rapido di LibriMela) e la
  sua barra in basso, con accesa la scheda da cui si è arrivati (Home, Libreria o
  Esplora);
- colori, caratteri e misure di LibriMela (stile interno `librimela`);
- menu contestuali come fogli d'azione di LibriMela.

Se LibriMela non è installato, non è attivo (interfaccia nativa di KOReader) o
ha un'altra versione dell'API, non succede niente: Tascabile resta com'è.
Nessun `require` di LibriMela: si legge solo `package.loaded`.
]]

local M = {}

M.MODULE = "librimela/integration/ui"
M.API_VERSION = 1
M.HOST_NAME = "LibriMela"

--- API di LibriMela utilizzabile ora, oppure nil.
function M.api()
    local api = package.loaded[M.MODULE]
    if type(api) ~= "table" or api.API_VERSION ~= M.API_VERSION then return nil end
    if type(api.active) ~= "function" or type(api.attach) ~= "function" then return nil end
    local ok, on = pcall(api.active)
    if not (ok and on == true) then return nil end
    return api
end

function M.available()
    return M.api() ~= nil
end

--- LibriMela c'è e non è spento, ma la sua UI API non è quella che Tascabile sa usare
-- (altra versione, oppure senza `attach`): Tascabile resta da solo e chiede di
-- aggiornare LibriMela, invece di dire di attivarlo (0.40.4, R8).
function M.refused()
    local api = package.loaded[M.MODULE]
    if type(api) ~= "table" or M.api() then return false end
    if api.API_VERSION == M.API_VERSION and type(api.attach) == "function" then return false end
    if type(api.active) ~= "function" then return true end
    local ok, on = pcall(api.active)
    return ok and on == true
end

--- API per i mattoni (menu, tokens, iconFile, confirm, alert, toast, input…), oppure
-- nil. Con la MINOR 6 (LibriMela 4.10.14) basta `available()`: LibriMela è
-- l'interfaccia scelta, anche dentro un libro, dove `active()` è falso. Più vecchio:
-- `active()`, come prima. Barre e schede (`attach`, cassetto) restano su `M.api()`.
function M.bricks_api()
    local api = package.loaded[M.MODULE]
    if type(api) ~= "table" or api.API_VERSION ~= M.API_VERSION then return nil end
    if type(api.active) ~= "function" or type(api.attach) ~= "function" then return nil end
    local gate = api.active
    if (tonumber(api.MINOR) or 0) >= 6 and type(api.available) == "function" then gate = api.available end
    local ok, on = pcall(gate)
    if not (ok and on == true) then return nil end
    return api
end

local function warn(name, err)
    local ok, logger = pcall(require, "logger")
    if ok and logger then logger.warn("Tascabile: errore in LibriMela", name, err) end
end

local function pass(name, ok, ...)
    if ok then return ... end
    warn(name, (...))
    return nil
end

local safe_cache = setmetatable({}, { __mode = "k" })

--- L'API `api` vista attraverso un involucro: ogni sua funzione gira in `pcall` e, se
-- LibriMela lancia un errore, restituisce nil (e lo scrive nel registro). Chi chiama
-- tratta nil come «non disponibile» e usa il componente di Tascabile. I campi che non
-- sono funzioni (`MINOR`, `API_VERSION`) passano invariati.
function M.safe(api)
    if type(api) ~= "table" then return nil end
    local proxy = safe_cache[api]
    if proxy then return proxy end
    proxy = setmetatable({}, { __index = function(_, k)
        if type(api[k]) ~= "function" then return api[k] end
        return function(...) return pass(k, pcall(api[k], ...)) end
    end })
    safe_cache[api] = proxy
    return proxy
end

--- S-05: LibriMela è l'interfaccia in uso, anche dentro un capitolo (dove `active()` è
-- falso). Allora le impostazioni di Tascabile che LibriMela comanda già (barra di stato,
-- «Inverti la direzione») non si mostrano e non agiscono.
function M.hosting()
    return M.bricks_api() ~= nil
end

--- I «mattoni» delle schermate di LibriMela (UI Integration API 1.2, LibriMela
-- 4.0.0-alpha.13): largeTitle, groupCaption, searchField, group, segmented,
-- roundButton. nil con LibriMela più vecchio, spento o assente: allora Tascabile
-- usa i suoi componenti Mela (stesso aspetto, ricostruito).
function M.blocks()
    local api = M.bricks_api()
    if not api or (tonumber(api.MINOR) or 0) < 2 then return nil end
    for _, f in ipairs({ "largeTitle", "groupCaption", "searchField", "group", "segmented", "roundButton" }) do
        if type(api[f]) ~= "function" then return nil end
    end
    return M.safe(api)
end

--- Funzione `name` della MINOR 3 (LibriMela 4.1.0: switch, progressBar,
-- emptyState, errorState, backButton, confirm, alert, toast, input, `count` di
-- roundButton, `subtitle`/`switch` nelle righe), oppure nil: con la 1.2 o più
-- vecchio Tascabile usa i suoi componenti, come prima.
function M.v13(name)
    local api = M.blocks()
    if not api or (tonumber(api.MINOR) or 0) < 3 then return nil end
    if name and type(api[name]) ~= "function" then return nil end
    return api
end

--- Funzione `name` della MINOR 9 (LibriMela 4.11.0, aspetto «Mela × giornale»:
-- screenHead, sectionLabel, tabs), oppure nil: con LibriMela più vecchio resta tutto
-- come prima.
function M.v19(name)
    local api = M.blocks()
    if not api or (tonumber(api.MINOR) or 0) < 9 then return nil end
    if name and type(api[name]) ~= "function" then return nil end
    return api
end

--- La UI API se ha almeno la MINOR `minor` (e la funzione `name`, se data), oppure nil.
-- Come le altre: attraverso l'involucro `safe` (un errore di LibriMela dà nil).
function M.minor_api(minor, name)
    local api = M.blocks()
    if not api or (tonumber(api.MINOR) or 0) < minor then return nil end
    if name and type(api[name]) ~= "function" then return nil end
    return api
end

--- Icone di LibriMela (`lm-<nome>.svg`) che hanno lo stesso significato di quelle di
-- Tascabile: solo queste passano a `roundButton`, le altre restano di Tascabile.
-- (not `back`: LibriMela's is a curved «return» arrow, Tascabile's back is the chevron)
M.ICONS = { close = true, more = true, search = true, filter = true, menu = true }

--- Icone che LibriMela ha solo da una certa versione (`download`: 4.10.1): passano a
-- LibriMela solo se `iconFile` trova il file, altrimenti resta quella di Tascabile.
M.LATER_ICONS = { download = true }

--- File dell'icona `name` di LibriMela (`api.iconFile`), oppure nil.
function M.icon_file(name)
    local api = M.bricks_api()
    if not api or type(api.iconFile) ~= "function" then return nil end
    local ok, f = pcall(api.iconFile, name)
    return ok and type(f) == "string" and f ~= "" and f or nil
end

--- true se il pulsante tondo con l'icona `name` può essere quello di LibriMela.
function M.has_icon(name)
    if M.ICONS[name] then return true end
    return M.LATER_ICONS[name] == true and M.icon_file(name) ~= nil
end

--- Funzione `name` della MINOR 4 (LibriMela 4.2.0: enableTopDrawer, openTopDrawer,
-- isTopDrawerGesture, currentTab), oppure nil con la 1.3 o più vecchio.
function M.v14(name)
    local api = M.api()
    if not api or (tonumber(api.MINOR) or 0) < 4 then return nil end
    if name and type(api[name]) ~= "function" then return nil end
    return M.safe(api)
end

--- MINOR 5 (LibriMela 4.10.0: `tokens().colors.highlight` e `highlight_on`,
-- `count` come stringa di cifre e `badge_outside` di roundButton, `checked` nelle
-- voci di `menu`). true solo con la 1.5 o più nuova.
function M.v15()
    local api = M.bricks_api()
    return api ~= nil and (tonumber(api.MINOR) or 0) >= 5
end

--- Arancio di LibriMela dai token (MINOR 5): colore "#RRGGBB" o nil, e se LibriMela
-- lo usa (`highlight_on`: colori attivi). Senza i campi: nil, nil (come prima).
function M.highlight(tokens)
    if type(tokens) ~= "table" then return nil, nil end
    local c = type(tokens.colors) == "table" and tokens.colors or {}
    local hex = type(c.highlight) == "string" and c.highlight:match("^#%x%x%x%x%x%x$") and c.highlight or nil
    local on = tokens.highlight_on
    if type(on) ~= "boolean" then on = nil end
    return hex, on
end

--- «Correzione colori» di LibriMela (UI API MINOR 7, LibriMela 4.10.28+; decisione
-- pagina per pagina nei capitoli dalla 4.10.29). Una sola impostazione per i due
-- plugin: Tascabile la legge e basta, senza regole sue.
M.COLOR_LEVELS = { off = true, light = true, medium = true, strong = true }

local function v17(name)
    local api = M.bricks_api()
    if not api or (tonumber(api.MINOR) or 0) < 7 or type(api[name]) ~= "function" then return nil end
    return api
end

--- Livello in vigore ("off" | "light" | "medium" | "strong"): "off" senza la MINOR 7,
-- su uno schermo grigio o se LibriMela dà un valore che non conosciamo.
function M.color_level()
    local api = v17("colorFix")
    if not api then return "off" end
    local ok, info = pcall(api.colorFix)
    local level = ok and type(info) == "table" and info.level
    if not M.COLOR_LEVELS[level] then
        if not ok then warn("colorFix", info) end
        return "off"
    end
    return level
end

--- Satura sul posto una copertina a colori (una copia di Tascabile, già alla sua misura)
-- col livello di LibriMela. Senza la MINOR 7 o se LibriMela fallisce: com'era.
function M.saturate(bb)
    local api = v17("saturate")
    if not (api and bb) then return bb end
    local ok, err = pcall(api.saturate, bb)
    if not ok then warn("saturate", err) end
    return bb
end

--- Refresh di una schermata intera secondo LibriMela (a Forte un cambio pagina con
-- copertine diventa "flashui"). Senza la MINOR 7: `mode` com'è.
function M.refresh_mode(mode, has_images, page_change)
    local api = v17("refreshMode")
    if not api then return mode end
    local ok, m = pcall(api.refreshMode, mode, has_images, page_change)
    if not ok then warn("refreshMode", m) return mode end
    if m == "ui" or m == "flashui" or m == mode then return m end
    return mode
end

--- Tendina dall'alto di LibriMela su una finestra a tutto schermo aperta senza
-- `attach` (cartelle, visori). Con LibriMela 4.1 o senza LibriMela non fa nulla.
function M.enable_top_drawer(window)
    local api = M.v14("enableTopDrawer")
    if not api or type(window) ~= "table" then return false end
    local ok, done = pcall(api.enableTopDrawer, window)
    return ok and done == true
end

--- Scheda di LibriMela in cui si trova l'utente ("home", "library", "explore",
-- "search", "more") oppure nil (LibriMela 4.1 o più vecchio).
--- S-13 (UI API MINOR 8, LibriMela 4.10.36): vero se il libro si è chiuso con la
-- casetta di LibriMela (menu in alto, «Home», gesto): l'utente vuole la Home, la scheda
-- della serie non si riapre. Si legge all'init del nuovo FileManager, quando LibriMela
-- non è ancora «attivo»: basta la sua UI API. Più vecchio, assente o in errore: falso.
function M.home_after_reader()
    local api = package.loaded[M.MODULE]
    if type(api) ~= "table" or api.API_VERSION ~= M.API_VERSION then return false end
    if (tonumber(api.MINOR) or 0) < 8 or type(api.homeAfterReader) ~= "function" then return false end
    local ok, home = pcall(api.homeAfterReader)
    return ok and home == true
end

--- S-05 (0.43.3, UI API MINOR 10, LibriMela 4.11.1): l'interruttore «Controllo automatico» di LibriMela
-- (Altro › Aggiornamenti), che vale anche per Tascabile: true o false. nil se LibriMela
-- non lo offre (più vecchio, assente, altra UI API, errore, valore non booleano).
function M.auto_update_check()
    local api = package.loaded[M.MODULE]
    if type(api) ~= "table" or api.API_VERSION ~= M.API_VERSION then return nil end
    if (tonumber(api.MINOR) or 0) < 10 or type(api.autoUpdateCheck) ~= "function" then return nil end
    local ok, on = pcall(api.autoUpdateCheck)
    if ok and type(on) == "boolean" then return on end
    return nil
end

function M.current_tab()
    local api = M.v14("currentTab")
    if not api then return nil end
    local ok, tab = pcall(api.currentTab)
    return ok and type(tab) == "string" and tab or nil
end

--- Scheda di LibriMela da tenere accesa: quella da cui si è arrivati.
-- Una ricerca nata da Cerca tiene accesa Cerca (UI API 1.4); le impostazioni aperte da
-- Altro tengono accesa Altro (S-11).
function M.tab_for(origin)
    if origin == "home" or origin == "library" or origin == "search" or origin == "more" then return origin end
    return "explore"
end

--- Palette di Tascabile (formato di `ui/theme.lua`) dai colori di LibriMela;
-- campi mancanti o non validi: quelli di `fallback`.
function M.palette(tokens, fallback)
    local c = type(tokens) == "table" and type(tokens.colors) == "table" and tokens.colors or {}
    local function pick(key, alt)
        local v = c[key]
        if type(v) == "string" and v:match("^#%x%x%x%x%x%x$") then return v end
        return alt
    end
    local f = fallback or {}
    return {
        name = "LibriMela",
        bg = pick("bg", f.bg), surface = pick("fill", f.surface), card = pick("bg", f.card),
        text = pick("text", f.text), text2 = pick("text2", f.text2),
        accent = pick("accent", f.accent), on_accent = pick("on_accent", f.on_accent),
        separator = pick("rule", f.separator), track = pick("track", f.track),
        border = pick("border", f.border),
    }
end

--- Raggio dei gruppi di LibriMela (`lengths.radius_card`, px già scalati), oppure nil.
function M.card_radius(tokens)
    local l = type(tokens) == "table" and type(tokens.lengths) == "table" and tokens.lengths or {}
    local r = tonumber(l.radius_card)
    if r and r > 0 and r < 200 then return math.floor(r) end
    return nil
end

--- Margine delle pagine di LibriMela (`lengths.margin`, px già scalati), oppure nil.
function M.margin(tokens)
    local l = type(tokens) == "table" and type(tokens.lengths) == "table" and tokens.lengths or {}
    local m = tonumber(l.margin)
    if m and m > 0 and m < 200 then return math.floor(m) end
    return nil
end

--- Carattere dei titoli di LibriMela (serif in grassetto), oppure nil.
function M.title_font(tokens)
    local f = type(tokens) == "table" and type(tokens.fonts) == "table" and tokens.fonts.serif_bold
    if type(f) == "string" and f ~= "" then return f end
    return nil
end

return M
