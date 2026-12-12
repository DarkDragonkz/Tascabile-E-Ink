-- How LibriMela reads an item action of the Content API (`normAction` in
-- librimela/content/registry.lua, identical in v4.10.13 and v4.10.17): an action is
-- destructive when it says so or, if it says nothing, when LibriMela's table of known
-- ids says so; a destructive action without its own `confirm` gets a generic one.
-- Tests use it to check what LibriMela will really do with Tascabile's actions.
local M = {}

-- ids that LibriMela treats as destructive when the action does not say otherwise
M.DESTRUCTIVE_BY_DEFAULT = { library_remove = true }

--- The `confirm` LibriMela will show for `a` (a table), or nil when it runs at once.
function M.confirm_of(a)
    local confirm = a.confirm
    if confirm == true then confirm = {} end
    if type(confirm) ~= "table" then confirm = nil end
    local destructive = a.destructive
    if destructive == nil then destructive = M.DESTRUCTIVE_BY_DEFAULT[a.id] or false end
    if destructive and not confirm then confirm = {} end
    return confirm
end

return M
