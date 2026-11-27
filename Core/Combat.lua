local _, ns = ...
local L = ns.L

-- Macro edits and secure attribute changes are blocked in combat. Queue them instead.
local queue = {}

-- Runs fn now if allowed, otherwise when combat ends. Returns true if it ran now.
function ns.RunOutOfCombat(fn, label)
    if not InCombatLockdown() then
        fn()
        return true
    end
    queue[#queue + 1] = fn
    ns.Print(L.QUEUED_FOR_COMBAT, label)
    return false
end

ns.On("PLAYER_REGEN_ENABLED", function()
    local pending = queue
    queue = {}
    for _, fn in ipairs(pending) do
        fn()
    end
end)
