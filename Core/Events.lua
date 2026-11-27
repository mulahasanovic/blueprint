local _, ns = ...

local frame = CreateFrame("Frame")
local handlers = {}

-- ns.On(event, fn): fn(event, ...) runs for every firing of event.
function ns.On(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        frame:RegisterEvent(event)
    end
    table.insert(handlers[event], fn)
end

frame:SetScript("OnEvent", function(_, event, ...)
    for _, fn in ipairs(handlers[event]) do
        fn(event, ...)
    end
end)
