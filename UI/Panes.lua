-- Which panes of the main window are open (map #25 → Panes). Each pane can be switched off, but
-- one always stays open. A later pane (the M4 graph) is one more id. No frames here.
local _, ns = ...
ns.UI = ns.UI or {}

local Panes = {}
ns.UI.Panes = Panes

local Mixin = {}

-- ids: pane ids in display order. saved: optional { id = bool } from SavedVariables.
function Panes.new(ids, saved)
    local p = { ids = ids, open = {} }
    for k, v in pairs(Mixin) do
        p[k] = v
    end
    local any = false
    for _, id in ipairs(ids) do
        local isOpen = saved == nil or saved[id] ~= false
        p.open[id] = isOpen
        any = any or isOpen
    end
    if not any then
        p.open[ids[1]] = true
    end
    return p
end

function Mixin:isOpen(id)
    return self.open[id] == true
end

function Mixin:openIds()
    local out = {}
    for _, id in ipairs(self.ids) do
        if self.open[id] then
            out[#out + 1] = id
        end
    end
    return out
end

-- Switches a pane on or off. Returns false, changing nothing, when it is the last open one.
function Mixin:toggle(id)
    if self.open[id] and #self:openIds() == 1 then
        return false
    end
    self.open[id] = not self.open[id]
    return true
end

-- { id = bool } for SavedVariables.
function Mixin:state()
    local out = {}
    for _, id in ipairs(self.ids) do
        out[id] = self.open[id] == true
    end
    return out
end
