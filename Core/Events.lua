local _, ns = ...

local frame = CreateFrame("Frame")
local handlers = {}

-- ns.On(event, fn): fn(event, ...) runs for every firing of event, isolated through
-- securecallfunction so an error in one handler reaches the error handler and the rest still run.
function ns.On(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        frame:RegisterEvent(event)
    end
    table.insert(handlers[event], fn)
end

-- ns.Off(event, fn): removes fn. The event is unregistered once no handler is left.
function ns.Off(event, fn)
    local list = handlers[event]
    if not list then
        return
    end
    for i = #list, 1, -1 do
        if list[i] == fn then
            table.remove(list, i)
        end
    end
    if #list == 0 then
        handlers[event] = nil
        frame:UnregisterEvent(event)
    end
end

frame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then
        return
    end
    -- Copy first, so a handler that calls ns.Off doesn't make the loop skip the next one.
    local snapshot = { unpack(list) }
    for _, fn in ipairs(snapshot) do
        securecallfunction(fn, event, ...)
    end
end)
