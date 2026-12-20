-- The graph in its own window next to the main one (#58), to see all of it. Never bigger than the game
-- screen and never outside it. It belongs to the main window and opens and closes with it.
local _, ns = ...
ns.UI = ns.UI or {}
local UI = ns.UI

local GraphWindow = {}
UI.GraphWindow = GraphWindow

local TOP, SIDE, BOTTOM = 54, 10, 12 -- the title and button row above the graph, and the margins

-- How far it lies above the main window. They share a layer, and the border and title of Blizzard's window
-- template are some 500 levels above their own frame: less, and the two windows show through each other
-- (found in game). The edit panel is a layer higher.
local ABOVE = 1000

local Window = {}

local function screen()
    return { w = UIParent:GetWidth(), h = UIParent:GetHeight() }
end

-- A frame's place as a UI/Room.lua rectangle, and back.
function GraphWindow.rect(f)
    return { x = f:GetLeft() or 0, y = UIParent:GetHeight() - (f:GetTop() or 0), w = f:GetWidth(), h = f:GetHeight() }
end

function GraphWindow.place(f, rect)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", rect.x, -rect.y)
    f:SetSize(rect.w, rect.h)
end

-- saved: where it was last time, or nil to open next to the main window, as big as the graph (w, h).
function Window:open(saved, w, h)
    local size = screen()
    local f = self.frame
    if f.SetResizeBounds then
        f:SetResizeBounds(UI.Room.SIDE_MIN_W, UI.Room.SIDE_MIN_H, size.w, size.h)
    end
    if saved then
        GraphWindow.place(f, UI.Room.inside(size, saved))
    else
        local before = GraphWindow.rect(self.main)
        local main, side = UI.Room.dock(size, before, w + 2 * SIDE + 8, h + TOP + BOTTOM + 8)
        if main.x ~= before.x then
            GraphWindow.place(self.main, main)
            self.slid = { from = before, to = main }
        end
        GraphWindow.place(f, side)
    end
    f:SetFrameLevel(self.main:GetFrameLevel() + ABOVE)
    f:Show()
end

-- Puts the main window back after it made room, unless it has been moved since. slid: { from, to }, rectangles.
function GraphWindow.slideBack(main, slid)
    local now = GraphWindow.rect(main)
    if math.abs(now.x - slid.to.x) < 1 and math.abs(now.y - slid.to.y) < 1 then
        slid.from.w = now.w
        GraphWindow.place(main, UI.Room.inside(screen(), slid.from))
    end
end

-- Closes it. The main window goes back to where it was.
function Window:close()
    self.frame:Hide()
    local slid = self.slid
    self.slid = nil
    if slid then
        GraphWindow.slideBack(self.main, slid)
    end
end

-- A handle in the bottom right corner that resizes f; onDone runs when the mouse is let go.
function GraphWindow.grip(f, onDone)
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -1, 1)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then
            f:StartSizing("BOTTOMRIGHT")
        end
    end)
    grip:SetScript("OnMouseUp", function()
        f:StopMovingOrSizing()
        onDone()
    end)
    return grip
end

-- A window of Blizzard's look that belongs to the main one: it can be dragged and never leaves the screen. onMoved
-- runs after dragging. Not a top-level frame of its own: a click on it raises the main window, and this one with it.
function GraphWindow.shell(main, title, onMoved)
    local ok, f = pcall(CreateFrame, "Frame", nil, main, "ButtonFrameTemplate")
    if not ok then
        f = CreateFrame("Frame", nil, main, "BasicFrameTemplateWithInset")
    end
    f:Hide()
    if ButtonFrameTemplate_HidePortrait and f.PortraitContainer then
        ButtonFrameTemplate_HidePortrait(f)
    end
    if f.Inset then
        f.Inset:Hide()
    end
    if f.SetTitle then
        f:SetTitle(title)
    elseif f.TitleText then
        f.TitleText:SetText(title)
    end
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        onMoved()
    end)
    return f
end

-- main: the main window. opts: onClose() for its X, onMoved() after moving or resizing.
function GraphWindow.build(main, opts)
    local f = GraphWindow.shell(main, ns.L.UI_PANE_GRAPH, opts.onMoved)
    f:SetResizable(true)
    if f.CloseButton then
        f.CloseButton:SetScript("OnClick", opts.onClose)
    end
    GraphWindow.grip(f, opts.onMoved)
    local content = CreateFrame("Frame", nil, f) -- the graph pane goes in here
    content:SetPoint("TOPLEFT", SIDE, -TOP)
    content:SetPoint("BOTTOMRIGHT", -SIDE, BOTTOM)
    local window = { frame = f, main = main, content = content }
    for k, v in pairs(Window) do
        window[k] = v
    end
    return window
end
