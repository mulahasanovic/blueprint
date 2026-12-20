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

-- Where a w x h window goes next to the main one, clear of another one (or nil): right of main, left of it, or right
-- of the other. Without room for that, at the edge of the screen where it covers least. Also returns whether it's
-- clear of both.
function Room.next(screen, main, other, w, h)
    local function covered(x)
        local sum = 0
        for _, r in ipairs({ main, other }) do
            sum = sum + math.max(0, math.min(x + w, r.x + r.w) - math.max(x, r.x))
        end
        return sum
    end
    local best, least
    for _, x in ipairs({ main.x + main.w, main.x - w, other and other.x + other.w or main.x + main.w,
        screen.w - w, 0 }) do
        if x >= 0 and x + w <= screen.w and (not least or covered(x) < least) then
            best, least = x, covered(x)
        end
    end
    return Room.inside(screen, { x = best or 0, y = main.y, w = w, h = h }), least == 0
end

-- Where a w x h panel goes next to a block: right of it, else left, else below or above, else over it.
-- Always inside bounds. All rectangles are { x, y, w, h }, y down.
function Room.beside(bounds, block, w, h)
    local gap, right, bottom = 8, bounds.x + bounds.w, bounds.y + bounds.h
    local x, y = block.x + block.w + gap, block.y
    if x + w > right then
        x = block.x - gap - w
    end
    if x < bounds.x then
        x = block.x
        if block.y + block.h + gap + h <= bottom then
            y = block.y + block.h + gap
        elseif block.y - gap - h >= bounds.y then
            y = block.y - gap - h
        end
    end
    return math.max(bounds.x, math.min(x, right - w)), math.max(bounds.y, math.min(y, bottom - h))
end

-- The panes to show in the main window: without a graph that has its own window. That can leave none;
-- then the code box takes the room.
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
    return out
end
