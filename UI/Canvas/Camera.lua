-- Where the graph is looked at from: how far it's moved and zoomed (#59). Pure: no frames.
-- x and y are the graph's top left corner in the pane, in the pane's own units (right and down).
local _, ns = ...
ns.UI = ns.UI or {}

local Camera = {}
ns.UI.Camera = Camera

Camera.MIN, Camera.MAX = 0.5, 1.6 -- below 50% the game stops shrinking text (#55)
local KEEP = 40 -- this much of the graph always stays in the pane
local EDGE = 8  -- space left around a block that is brought into view

local Mixin = {}

function Camera.new()
    local c = { x = 0, y = 0, z = 1, paneW = 0, paneH = 0, w = 0, h = 0 }
    for k, v in pairs(Mixin) do
        c[k] = v
    end
    return c
end

-- The graph can't be lost: part of it always stays in the pane.
function Mixin:clamp()
    local w, h = self.w * self.z, self.h * self.z
    local keepX, keepY = math.min(KEEP, w), math.min(KEEP, h)
    self.x = math.max(keepX - w, math.min(self.paneW - keepX, self.x))
    self.y = math.max(keepY - h, math.min(self.paneH - keepY, self.y))
end

function Mixin:setPane(w, h)
    self.paneW, self.paneH = w, h
    self:clamp()
end

-- The graph's size in its own units (before zooming).
function Mixin:setGraph(w, h)
    self.w, self.h = w, h
    self:clamp()
end

-- Back to the top left, at zoom z, or the zoom it has.
function Mixin:home(z)
    self.x, self.y = 0, 0
    self.z = math.max(Camera.MIN, math.min(Camera.MAX, z or self.z))
end

function Mixin:moveTo(x, y)
    self.x, self.y = x, y
    self:clamp()
end

function Mixin:moveBy(dx, dy)
    self:moveTo(self.x + dx, self.y + dy)
end

-- Zooms so that the point (px, py) of the pane stays where it is.
function Mixin:zoomAt(z, px, py)
    z = math.max(Camera.MIN, math.min(Camera.MAX, z))
    local ratio = z / self.z
    self.z = z
    self:moveTo(px - (px - self.x) * ratio, py - (py - self.y) * ratio)
end

-- The zoom at which the whole graph fits; never bigger than normal size.
function Mixin:fitZoom()
    if self.w <= 0 or self.h <= 0 then
        return 1
    end
    return math.max(Camera.MIN, math.min(1, self.paneW / self.w, self.paneH / self.h))
end

local function shift(from, to, size)
    if from < EDGE or to - from > size - 2 * EDGE then
        return EDGE - from
    elseif to > size - EDGE then
        return size - EDGE - to
    end
    return 0
end

-- Moves as little as possible to show the rectangle (graph units). Does nothing when any of it can be
-- seen well enough: all of it, or, if it's bigger than the pane, its top left corner.
function Mixin:reveal(x, y, w, h)
    local left, top = self.x + x * self.z, self.y + y * self.z
    local right, bottom = left + w * self.z, top + h * self.z
    if left >= 0 and top >= 0 and right <= self.paneW and bottom <= self.paneH then
        return false
    end
    self:moveBy(shift(left, right, self.paneW), shift(top, bottom, self.paneH))
    return true
end
