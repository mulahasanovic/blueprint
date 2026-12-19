-- Spells and items from Blizzard's spellbook and bags (#50): dropped on one of our frames, or Shift-clicked.
-- What they are comes from Core/Lookups.lua. How the game reports them was tried in #80.
local _, ns = ...
ns.UI = ns.UI or {}

local Drops = {}
ns.UI.Drops = Drops

-- Why a spell or item can't be written (entry: as in onDrop below), or nil.
function Drops.problem(entry)
    if not entry then
        return ns.L.UI_DROP_UNKNOWN
    elseif entry.passive then
        return ns.L.UI_DROP_PASSIVE:format(entry.name)
    end
end

-- frame takes spells and items. onDrop(entry): see Lookups.held; nil when the game gave no name.
function Drops.attach(frame, onDrop)
    local function take()
        if ns.Lookups.isHolding() then
            local entry = ns.Lookups.held()
            ClearCursor()
            onDrop(entry)
        end
    end
    frame:HookScript("OnReceiveDrag", take)
    -- Picked up with one click and put down with another.
    frame:HookScript("OnMouseDown", take)
end

-- onLink(entry) for a Shift-clicked spell or item while wanted() is true. An open chat box comes first:
-- then the link belongs there.
function Drops.watchLinks(wanted, onLink)
    if not (ChatFrameUtil and ChatFrameUtil.InsertLink) then
        return
    end
    hooksecurefunc(ChatFrameUtil, "InsertLink", function(link)
        if not wanted() or (ChatFrameUtil.GetActiveWindow and ChatFrameUtil.GetActiveWindow()) then
            return
        end
        local entry, ours = ns.Lookups.linked(link)
        if ours then
            onLink(entry)
        end
    end)
end
