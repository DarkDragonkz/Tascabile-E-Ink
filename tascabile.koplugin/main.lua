--[[--
Tascabile E-Ink — lettore di manga e comics per KOReader.

Punto di ingresso del plugin. Il PluginLoader di KOReader aggiunge la cartella
del plugin a `package.path` solo durante il caricamento di questo file: i
moduli di Tascabile vengono caricati anche dopo (in modo pigro), quindi la
cartella viene aggiunta in modo permanente. Tutti i moduli stanno sotto il
prefisso `tascabile/`, così non entrano in conflitto con KOReader o altri plugin.

@module koplugin.Tascabile
]]

local plugin_dir = (debug.getinfo(1, "S").source or ""):match("^@(.*)/main%.lua$")
if plugin_dir and not package.path:find(plugin_dir .. "/?.lua", 1, true) then
    package.path = plugin_dir .. "/?.lua;" .. package.path
end

local Dispatcher = require("dispatcher")
local Event = require("ui/event")
local InfoMessage = require("ui/widget/infomessage")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local logger = require("logger")

local Tascabile = WidgetContainer:extend({
    name = "tascabile",
    is_doc_only = false,
})

-- shared between the FileManager instance and the ReaderUI instance of the plugin
local shared = {}
Tascabile._shared = shared -- tests inject their context here

local function context()
    if not shared.ctx then
        local Context = require("tascabile/core/context")
        shared.ctx = Context.new()
        logger.info("Tascabile: dati in", shared.ctx.data_dir, "download in", shared.ctx:download_dir())
    end
    return shared.ctx
end

local function bridge()
    return require("tascabile/reader/bridge")
end

function Tascabile:init()
    self:onDispatcherRegisterActions()
    self.ui.menu:registerToMainMenu(self)
    if not self.ui.document then
        local state = bridge().state
        if state.reopen then
            state.reopen = false
            local key = state.reopen_series
            UIManager:nextTick(function() self:open(key) end)
        end
    end
end

function Tascabile:onDispatcherRegisterActions()
    Dispatcher:registerAction("tascabile_open", { category = "none", event = "TascabileOpen", title = "Tascabile: apri", general = true })
    Dispatcher:registerAction("tascabile_next_chapter", { category = "none", event = "TascabileNextChapter", title = "Tascabile: capitolo successivo", reader = true })
    Dispatcher:registerAction("tascabile_prev_chapter", { category = "none", event = "TascabilePrevChapter", title = "Tascabile: capitolo precedente", reader = true })
end

--- Apre l'interfaccia di Tascabile (facoltativamente sulla scheda di una serie).
function Tascabile:open(series_key)
    local ok, err = pcall(function()
        local ctx = context()
        local C = require("tascabile/ui/components")
        C.ICON_DIR = (plugin_dir or "plugins/tascabile.koplugin") .. "/icons"
        local App = require("tascabile/ui/app")
        local app = App:new({ ctx = ctx })
        shared.app = app
        app.on_close = function() if shared.app == app then shared.app = nil end end
        if series_key and ctx.library:get(series_key) then
            app.tab = "library"
            app:open_series(ctx.library:get(series_key))
        end
        app:show()
        -- downloads left in the queue resume when the user comes back
        if #ctx.queue:jobs() > 0 and not ctx.queue.paused then ctx.queue:start() end
    end)
    if not ok then
        logger.err("Tascabile: apertura non riuscita:", err)
        UIManager:show(InfoMessage:new({ text = "Tascabile non si è aperto:\n" .. tostring(err) }))
    end
end

function Tascabile:onTascabileOpen()
    self:open()
    return true
end

-- --------------------------------------------------------------- lettore --

function Tascabile:tracking()
    if not self.ui.document then return nil end
    if self._tracking == nil then
        local file = self.ui.document.file
        local ctx = context()
        local key, chapter = ctx.library:find_by_path(file)
        self._tracking = key and { key = key, chapter = chapter } or false
    end
    return self._tracking or nil
end

function Tascabile:onReaderReady()
    self._tracking = nil
    local t = self:tracking()
    if t and self.ui.getCurrentPage then
        t.page = self.ui:getCurrentPage()
    end
end

function Tascabile:onPageUpdate(pageno)
    local t = self._tracking
    if t and pageno then t.page = pageno end
end

function Tascabile:save_progress()
    local t = self:tracking()
    if not t then return end
    local ctx = context()
    local pages = self.ui.document and self.ui.document:getPageCount()
    local page = t.page or (self.ui.getCurrentPage and self.ui:getCurrentPage()) or 1
    ctx.library:set_progress(t.key, t.chapter, page, pages)
    ctx.library:save()
end

function Tascabile:onCloseDocument()
    local t = self:tracking()
    if not t then return end
    local ok, err = pcall(function() self:save_progress() end)
    if not ok then logger.warn("Tascabile: salvataggio dei progressi non riuscito:", err) end
    local state = bridge().state
    if state.switching then
        state.switching = false
    elseif context().settings:get("return_after_reading") then
        state.reopen = true
        state.reopen_series = t.key
    end
end

function Tascabile:onSuspend()
    if self.ui.document and self:tracking() then pcall(function() self:save_progress() end) end
end

function Tascabile:adjacent(step)
    local t = self:tracking()
    if not t then
        UIManager:show(InfoMessage:new({ text = "Questo file non fa parte della libreria di Tascabile.", timeout = 3 }))
        return
    end
    self:save_progress()
    local ok, err = bridge().read_adjacent(context(), t.key, t.chapter, step, { from_reader = true })
    if not ok and err then UIManager:show(InfoMessage:new({ text = err, timeout = 3 })) end
end

function Tascabile:onTascabileNextChapter()
    self:adjacent(1)
    return true
end

function Tascabile:onTascabilePrevChapter()
    self:adjacent(-1)
    return true
end

-- ------------------------------------------------------------------ menu --

function Tascabile:addToMainMenu(menu_items)
    if not self.ui.document then
        menu_items.tascabile = {
            text = "Tascabile",
            sorting_hint = "main",
            callback = function() self:open() end,
        }
        return
    end
    menu_items.tascabile = {
        text = "Tascabile",
        sorting_hint = "main",
        sub_item_table_func = function()
            local tracked = self:tracking() ~= nil
            return {
                {
                    text = "Apri Tascabile",
                    callback = function()
                        local t = self:tracking()
                        if t then self:save_progress() end
                        self:open(t and t.key)
                    end,
                },
                { text = "Capitolo successivo", enabled = tracked, callback = function() self:adjacent(1) end },
                { text = "Capitolo precedente", enabled = tracked, callback = function() self:adjacent(-1) end },
                {
                    text = "Conserva questo capitolo nei download",
                    enabled_func = function()
                        local t = self:tracking()
                        local info = t and context().library:download(t.key, t.chapter)
                        return info and info.temporary or false
                    end,
                    callback = function()
                        local t = self:tracking()
                        if t then
                            context().queue:enqueue(t.key, { t.chapter })
                            UIManager:show(InfoMessage:new({ text = "Il capitolo viene conservato nella cartella dei download.", timeout = 3 }))
                        end
                    end,
                },
                {
                    text = "Inverti la direzione di lettura",
                    callback = function() self.ui:handleEvent(Event:new("ToggleReadingOrder")) end,
                },
            }
        end,
    }
end

return Tascabile
