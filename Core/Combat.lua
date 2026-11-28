local addonName, ns = ...
local L = ns.L

-- Macro edits and secure attribute changes are blocked in combat. Queue them instead.
-- One entry per key: a new request for the same key replaces the old one and keeps its place.
local order, entries = {}, {}

-- The single place that decides whether protected work must wait. If Midnight's non-combat
-- restrictions turn out to block EditMacro too (#5), add that check here.
local function blocked()
    return InCombatLockdown()
end

-- Runs fn now if allowed, otherwise when combat ends. Returns true if it ran now.
function ns.RunOutOfCombat(key, fn, label)
    if not blocked() then
        fn()
        return true
    end
    if not entries[key] then
        order[#order + 1] = key
        ns.Print(L.QUEUED_FOR_COMBAT, label or key)
    end
    entries[key] = fn
    return false
end

-- Number of queued entries, for tests and the UI.
function ns.PendingOutOfCombat()
    return #order
end

local function drain()
    while order[1] do
        if blocked() then
            return -- combat started again: keep the rest for the next PLAYER_REGEN_ENABLED
        end
        local key = table.remove(order, 1)
        local fn = entries[key]
        entries[key] = nil
        securecallfunction(fn)
    end
end

ns.On("PLAYER_REGEN_ENABLED", drain)

--@debug@
local function reportBlocked(event, blamed, fnName)
    if blamed == addonName then
        ns.Error(("%s: %s"):format(event, tostring(fnName)))
    end
end
ns.On("ADDON_ACTION_BLOCKED", reportBlocked)
ns.On("ADDON_ACTION_FORBIDDEN", reportBlocked)
--@end-debug@
