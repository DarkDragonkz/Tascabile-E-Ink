--[[--
Manga dell'ultima importazione da AniList non aggiunti (richiesta dell'utente
dell'08/12/2026: «quelli che non trova che fine fanno?»). Si apre da Altro ›
AniList › Non aggiunti (prima dal riepilogo nella Libreria di Tascabile, tolta nella
0.40.0).
- «Non trovati»: nessuna fonte con il link ad AniList dello stesso manga;
- «Da riprovare»: le fonti non hanno risposto.
Il tocco su un titolo apre la ricerca nelle fonti con quel titolo, da cambiare se il
nome è diverso; chi viene aggiunto e collegato dopo sparisce dalla lista.
]]

local C = require("tascabile/ui/components")
local Import = require("tascabile/core/anilist_import")
local text = require("tascabile/util/text")

local ImportMissing = {}
ImportMissing.__index = ImportMissing

local CHUNK = 3

function ImportMissing.new(app)
    return setmetatable({ app = app, title = "Non aggiunti da AniList", page = 1 }, ImportMissing)
end

function ImportMissing:top_bar()
    return { title = self.title }
end

function ImportMissing:on_page(delta)
    local target = self.page + delta
    if target >= 1 and target <= (self.pages or 1) then
        self.page = target
        self.app:refresh("page")
    end
end

--- Ricerca nelle fonti con il titolo (modificabile prima di cercare).
function ImportMissing:search(title)
    local app = self.app
    app:prompt("Cerca manga e comics", title, "Titolo", "Cerca", function(query)
        query = text.trim(query or "")
        if query == "" then return end
        local Search = require("tascabile/ui/screens/search")
        if app.tab ~= "explore" then app:switch("explore") end
        app:push(Search.new(app, query, "all"))
    end)
end

function ImportMissing:build(w, h)
    local app, theme = self.app, self.app.theme
    local tracker = app.ctx.tracker
    local last = tracker and tracker.data.last_import
    local left = Import.skipped(last, app.ctx.library)
    local inner = C.group_inner_w(w)
    local blocks = {}
    blocks[#blocks + 1] = C.note(theme, w,
        "Tocca un titolo per cercarlo nelle fonti, anche con un altro nome. Aggiunto alla Libreria, "
        .. "collegalo ad AniList da «+ Tracking» nella sua scheda. «Importa dalla lista» li cerca di nuovo.")
    local function section(label, titles, subtitle)
        if #titles == 0 then return end
        -- groups of a few rows: a long list flows over more pages
        for first = 1, #titles, CHUNK do
            local rows = {}
            for i = first, math.min(first + CHUNK - 1, #titles) do
                local title = titles[i]
                rows[#rows + 1] = C.row(theme, inner, { title = title, subtitle = subtitle,
                    callback = function() self:search(title) end })
            end
            local parts = {}
            if first == 1 then parts[1] = C.group_header(theme, w, label .. " · " .. #titles) else parts[1] = C.vspace(C.px(8)) end
            parts[#parts + 1] = C.group(theme, w, rows)
            blocks[#blocks + 1] = C.vgroup(parts)
        end
    end
    section("Non trovati", left.missing, "Nessuna fonte con il link ad AniList")
    section("Da riprovare", left.unreachable, "Le fonti non hanno risposto")
    if #left.missing + #left.unreachable == 0 then
        blocks[#blocks + 1] = C.note(theme, w, "Nessun manga da aggiungere: sono tutti in Tascabile.")
    end
    return C.block_pages(theme, w, h, blocks, self, function(pg) self.page = pg app:refresh("page") end)
end

return ImportMissing
