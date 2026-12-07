--[[--
Testo lungo (licenza, componenti di terze parti) in una schermata di Tascabile
(§30) al posto del TextViewer di KOReader: titolo e indietro come le altre
pagine, testo a pagine con il pager comune, nessun pulsante in più.
]]

local C = require("tascabile/ui/components")

local TextPage = {}
TextPage.__index = TextPage

function TextPage.new(app, title, text)
    return setmetatable({ app = app, title = title, text = text or "", page = 1, pages = 1 }, TextPage)
end

function TextPage:top_bar()
    return { title = self.title }
end

function TextPage:on_page(delta)
    local target = self.page + delta
    if target < 1 or target > (self.pages or 1) then return end
    self.page = target
    self.app:refresh("flip")
end

function TextPage:build(w, h)
    local theme = self.app.theme
    local TextBoxWidget = require("ui/widget/textboxwidget")
    local pad = C.px(24)
    local pager_h = C.px(48)
    local function box(height)
        return TextBoxWidget:new({
            text = self.text, face = C.face(15), width = w - pad * 2, height = height,
            fgcolor = theme.text, bgcolor = theme.bg, alignment = "left", line_height = 0.2,
        })
    end
    local text_h = h - C.px(16)
    local tb = box(text_h)
    local all = tb.getAllLineCount and tb:getAllLineCount() or 1
    local per = tb.getVisLineCount and tb:getVisLineCount() or all
    local pages = (per > 0 and all > per) and math.ceil(all / per) or 1
    if pages > 1 then
        -- leave room for the pager, then page with the widget's own scrolling
        tb:free()
        text_h = h - pager_h - C.px(16)
        tb = box(text_h)
        all, per = tb:getAllLineCount(), tb:getVisLineCount()
        pages = math.max(1, math.ceil(all / per))
    end
    self.pages = pages
    if self.page > pages then self.page = pages end
    for _ = 2, self.page do tb:scrollDown() end
    local body = C.vgroup({ C.vspace(C.px(8)), C.hgroup({ C.hspace(pad), tb }) })
    if pages <= 1 then return C.top(w, h, body) end
    return C.vgroup({
        C.top(w, h - pager_h, body),
        C.pager(theme, w, self.page, pages, function(p) self:on_page(p - self.page) end),
    })
end

return TextPage
