-- Where the windows go (#58): next to each other when there's room, and always inside the game screen.
-- Rectangles are { x, y, w, h } from the screen's top left corner, y down. Pure: no frames.
local _, ns = ...
ns.UI = ns.UI or {}

local Room = {}
ns.UI.Room = Room

Room.SIDE_MIN_W, Room.SIDE_MIN_H = 320, 240

-- rect, made small enough for the screen and moved fully into it.
function Room.inside(screen, rect)
    local w, h = math.min(rect.w, screen.w), math.min(rect.h, screen.h)
    return { x = math.max(0, math.min(rect.x, screen.w - w)), y = math.max(0, math.min(rect.y, screen.h - h)),
        w = w, h = h }
end

-- Puts a side window right of the main one, as big as wanted if it fits. The main window slides left
-- to make room; if that isn't enough, the side window covers part of it.
-- Returns the main and the side rectangle.
function Room.dock(screen, main, wantW, wantH)
    main = Room.inside(screen, main)
    local w = math.max(Room.SIDE_MIN_W, math.min(wantW, screen.w))
    local h = math.max(Room.SIDE_MIN_H, math.min(wantH, screen.h))
    if screen.w - main.x - main.w < w then
        main.x = math.max(0, screen.w - main.w - w)
    end
    local free = screen.w - main.x - main.w
    if free >= Room.SIDE_MIN_W then
        return main, Room.inside(screen, { x = main.x + main.w, y = main.y, w = math.min(w, free), h = h })
    end
    return main, Room.inside(screen, { x = screen.w - w, y = main.y, w = w, h = h })
end

-- The panes to show in the main window. A graph in its own window leaves its place to the
-- explanation, so there is always something to see.
function Room.panes(openIds, graphOut)
    if not graphOut then
        return openIds
    end
    local out = {}
    for _, id in ipairs(openIds) do
        if id ~= "graph" then
            out[#out + 1] = id
        end
    end
    return #out > 0 and out or { "explain" }
end
