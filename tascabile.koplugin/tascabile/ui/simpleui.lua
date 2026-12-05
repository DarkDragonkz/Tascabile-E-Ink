--[[--
Integrazione con SimpleUI (simpleui.koplugin, dalla 3.x), solo attraverso le sue
API pubbliche per i plugin esterni:

- **Bar Injection** (`infra/sui_core`, `BarInjection.register`): SimpleUI avvolge
  la finestra di Tascabile con la sua barra di stato in alto e la sua barra delle
  schede in basso, e accende la scheda dell'azione rapida che apre Tascabile.
- **Moduli della Home** (`modules/moduleregistry`, `Registry.register`): i moduli
  di Tascabile compaiono in "Aggiungi modulo" della Home di SimpleUI (vedi
  `ui/simpleui_modules.lua`).

Se SimpleUI non è attivo, o la sua versione non ha queste API, nulla viene
registrato e Tascabile funziona come prima (finestra propria, stili A/B/C).
Tascabile non scrive mai le impostazioni di SimpleUI.
]]

local logger = require("logger")

local M = {}

M.WIDGET_NAME = "tascabile"
M.INJECTION_ID = "tascabile"

--- Modulo di SimpleUI già caricato (nil se SimpleUI non è attivo): si legge solo
-- `package.loaded`, così non si carica nulla di SimpleUI quando è spento.
local function loaded(name)
    return package.loaded[name]
end

function M.core()
    local core = loaded("infra/sui_core")
    if type(core) == "table" and type(core.BarInjection) == "table"
        and type(core.BarInjection.register) == "function" then
        return core
    end
    return nil
end

--- SimpleUI è attivo e offre l'integrazione delle barre?
function M.available()
    return M.core() ~= nil
end

--- Id dell'azione rapida di SimpleUI che apre Tascabile (es. "custom_qa_1"):
-- quella con plugin_key "tascabile". nil se l'utente non l'ha creata.
function M.tab_action()
    local store = loaded("infra/sui_store")
    if type(store) ~= "table" or type(store.readSetting) ~= "function" then return nil end
    local ok, list = pcall(store.readSetting, store, "simpleui_qa_list")
    if not ok or type(list) ~= "table" then return nil end
    for _, id in ipairs(list) do
        local okq, qa = pcall(store.readSetting, store, "simpleui_qa_" .. tostring(id))
        if okq and type(qa) == "table" and qa.plugin_key == "tascabile" then return id end
    end
    return nil
end

--- Da dove è stata aperta la finestra di Tascabile: "library" quando si arriva
-- dalla Library di SimpleUI (una serie, Esplora fonti…), altrimenti nil.
M.origin = nil

--- Id della scheda di SimpleUI da tenere accesa: la Library ("home" nella barra di
-- SimpleUI) se si arriva da lì, altrimenti la scheda di Tascabile, se c'è.
function M.active_tab()
    -- the tab of the place Tascabile was opened from: "home" is SimpleUI's
    -- Library tab, "homescreen" its Home
    if M.origin == "library" then return "home" end
    if M.origin == "home" then return "homescreen" end
    return M.tab_action()
end

local registered = false

--- Registra la finestra di Tascabile presso SimpleUI (una volta per sessione).
-- `on_inject(widget)` viene chiamata quando SimpleUI ha messo le sue barre.
function M.register(on_inject)
    if registered then return true end
    local core = M.core()
    if not core then return false end
    local ok, err = pcall(core.BarInjection.register, {
        id = M.INJECTION_ID,
        widget_name = M.WIDGET_NAME,
        is_pageable = false, -- Tascabile has its own pager: no page arrows in the bar
        get_active_action = function() return M.active_tab() end,
        on_inject = function(widget, info)
            -- SimpleUI builds the bar around a third-party window before asking for
            -- its tab, then lights the tab only in its file manager's bar: light it
            -- in Tascabile's own bar too (seen in the emulator on 05/12/2026)
            local action = M.active_tab()
            local bar = loaded("screens/sui_bottombar")
            if action and type(bar) == "table" and type(bar.setActiveTab) == "function" then
                pcall(bar.setActiveTab, widget, action, info and info.tabs)
            end
            if on_inject then on_inject(widget) end
        end,
    })
    if not ok then
        logger.warn("Tascabile: integrazione con SimpleUI non riuscita:", err)
        return false
    end
    registered = true
    return true
end

function M.unregister()
    local core = M.core()
    if core and registered then pcall(core.BarInjection.unregister, M.INJECTION_ID) end
    registered = false
end

--- Colore d'accento scelto in SimpleUI (Blitbuffer), oppure nil.
function M.accent()
    local accent = loaded("infra/sui_accent")
    if type(accent) == "table" and type(accent.color) == "function" then
        local ok, c = pcall(accent.color)
        if ok then return c end
    end
    return nil
end

--- Registro dei moduli della Home di SimpleUI, oppure nil.
function M.module_registry()
    local reg = loaded("modules/moduleregistry")
    if type(reg) == "table" and type(reg.register) == "function" then return reg end
    local ok, r = pcall(require, "modules/moduleregistry")
    if ok and type(r) == "table" and type(r.register) == "function" and M.available() then return r end
    return nil
end

-- tests
function M._reset() registered = false end

return M
