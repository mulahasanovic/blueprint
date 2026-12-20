-- The graph's block widgets (#59): a title bar, and a part per bracket or sequence step. A block is
-- filled from its box (Model/Layout.lua) and its words (BlockText.lua), and reused for the next graph.
-- Everything is sized in whole screen pixels: thinner borders vanish while the graph moves (#55).
local _, ns = ...
ns.UI = ns.UI or {}
local UI = ns.UI

local Blocks = {}
UI.Blocks = Blocks

local WIDTH = { check = 150, action = 136, sequence = 156, note = 240 }
local COMMAND_MIN, LABEL_MAX = 62, 300
local HEAD, PAD, ICON = 18, 7, 20
local OR_HEIGHT = 13
local FADED = 0.42
local GRIP, GRIP_GAP = 9, 3 -- the lines that say a title bar can be dragged

-- events: onDown(button, part, moves), onUp(button, part or nil), onEnter(frame, part, moves), onLeave(),
-- onDrop(part), shared by all blocks. movesOf: only for a title bar, what dragging it moves.
local function listen(f, events, partOf, movesOf)
    f:SetScript("OnMouseDown", function(_, button) events.onDown(button, partOf(), movesOf and movesOf()) end)
    f:SetScript("OnMouseUp", function(_, button) events.onUp(button, partOf()) end)
    f:SetScript("OnEnter", function(self) events.onEnter(self, partOf(), movesOf and movesOf()) end)
    f:SetScript("OnLeave", events.onLeave)
    f:SetScript("OnReceiveDrag", function() events.onDrop(partOf()) end)
end

-- A handle to drag something to another place by: three short lines on its right. movesOf: what it moves.
local function newGrip(parent, events, partOf, movesOf)
    local grip = CreateFrame("Button", nil, parent)
    grip:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    grip.lines = {}
    for i = 1, 3 do
        grip.lines[i] = grip:CreateTexture(nil, "OVERLAY")
        UI.Theme.fill(grip.lines[i], "grip")
    end
    listen(grip, events, partOf, movesOf)
    return grip
end

-- right: how far the lines are from its right edge.
local function fillGrip(grip, moves, height, right, snap)
    grip:SetShown(moves ~= nil)
    grip:SetHeight(snap(height))
    for i, line in ipairs(grip.lines) do
        line:SetSize(snap(GRIP), snap(1, 1))
        line:ClearAllPoints()
        line:SetPoint("TOPRIGHT", -right, -snap(height / 2 + (i - 2) * GRIP_GAP))
    end
end

local function newPart(block)
    local p = CreateFrame("Button", nil, block)
    p.lit = p:CreateTexture(nil, "BACKGROUND")
    p.lit:SetAllPoints()
    p.text = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.text:SetJustifyH("LEFT")
    p.text:SetJustifyV("TOP")
    p.text:SetWordWrap(true)
    p.text:SetSpacing(2)
    UI.Theme.words(p.text, "text")
    p.word = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall") -- "or", above a stacked bracket
    p.word:SetPoint("BOTTOM", p, "TOP", 0, 1)
    UI.Theme.words(p.word, "muted")
    local function part() return p.part end
    listen(p, block.events, part)
    p.grip = newGrip(p, block.events, part, function() return p.part.moves end) -- a step of a sequence
    p.grip:SetPoint("TOPRIGHT")
    p.grip:SetWidth(GRIP + 8)
    return p
end

function Blocks.new(world, events)
    local f = CreateFrame("Button", nil, world)
    f.events, f.parts = events, {}
    f.edge = f:CreateTexture(nil, "BACKGROUND", nil, -2)
    f.edge:SetAllPoints()
    f.body = f:CreateTexture(nil, "BACKGROUND", nil, -1)
    f.head = f:CreateTexture(nil, "BORDER")
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.title:SetPoint("TOPLEFT", PAD, -4)
    UI.Theme.words(f.title, "text")
    f.icon = f:CreateTexture(nil, "ARTWORK")
    local function first() return f.parts[1].part end
    listen(f, events, first)
    f.grip = newGrip(f, events, first, function() return f.moves end) -- the whole title bar
    f.grip:SetPoint("TOPLEFT")
    f.grip:SetPoint("TOPRIGHT")
    return f
end

local function widthOf(f, box, content)
    if WIDTH[box.kind] then
        return WIDTH[box.kind]
    end
    -- A command or a label is as wide as its text.
    local text = f.parts[1].text
    text:SetWidth(0)
    text:SetText(content.parts[1].text)
    local width = math.max(text:GetStringWidth() + 1,
        box.kind == "command" and f.title:GetStringWidth() + (content.moves and GRIP + PAD or 0) or 0) + 2 * PAD
    return math.max(COMMAND_MIN, math.min(LABEL_MAX, width))
end

local function paintHead(f, name)
    f.head:SetShown(name ~= nil)
    if name then
        f.head:SetTexture("Interface\\Buttons\\WHITE8X8") -- the gradient gives it its colour
        f.head:SetGradient("HORIZONTAL", CreateColor(UI.Theme.rgba(name)), CreateColor(UI.Theme.rgba(name .. "End")))
    end
end

-- Shows a box's words and sets box.w and box.h. content: from BlockText.of; its moves (EditContent.moves) makes
-- the title bar a handle, and a part's moves gives that one its own. snap(length, min pixels): to whole pixels.
function Blocks.fill(f, box, content, snap)
    for i = #f.parts + 1, #content.parts do
        f.parts[i] = newPart(f)
    end
    local head = content.head and HEAD or 0
    f.title:SetText(content.title or "")
    paintHead(f, content.head)
    f.icon:SetShown(content.icon ~= nil)
    if content.icon then
        f.icon:SetTexture(content.icon)
        f.icon:SetSize(ICON, ICON)
        f.icon:SetPoint("TOPLEFT", PAD, -head - 5)
    end

    local width = snap(widthOf(f, box, content))
    local border = snap(1, 1)
    local left = content.icon and PAD + ICON + 6 or PAD
    local y = head + 3
    for i, part in ipairs(content.parts) do
        local p = f.parts[i]
        local stacked = content.stacked and i > 1 and not part.add
        y = y + (stacked and OR_HEIGHT or 0)
        p.part = part
        p.word:SetText(stacked and ns.L.GRAPH_OR or "")
        p.text:ClearAllPoints()
        p.text:SetPoint("TOPLEFT", left - 3, -3)
        p.text:SetWidth(width - left - PAD - (part.moves and GRIP or 0))
        p.text:SetText(part.text)
        p.faded = part.faded and not content.faded
        Blocks.lift(p, false)
        local height = p.text:GetStringHeight() + 5
        p:ClearAllPoints()
        p:SetPoint("TOPLEFT", 3, -y)
        p:SetSize(width - 6, height)
        fillGrip(p.grip, part.moves, height, 4, snap)
        part.top, part.height = y, height -- for dragging steps
        p:Show()
        y = y + height
    end
    for i = #content.parts + 1, #f.parts do
        f.parts[i]:Hide()
    end
    box.w = width
    box.h = snap(math.max(y, content.icon and head + ICON + 8 or 0) + 4)
    f:SetSize(box.w, box.h)
    f.faded = content.faded
    Blocks.lift(f, false)
    f.moves = content.moves
    fillGrip(f.grip, f.moves, HEAD, PAD, snap)
    f.body:ClearAllPoints()
    f.body:SetPoint("TOPLEFT", border, -border)
    f.body:SetPoint("BOTTOMRIGHT", -border, border)
    f.body:SetColorTexture(UI.Theme.rgba("block"))
    f.head:ClearAllPoints()
    f.head:SetPoint("TOPLEFT", border, -border)
    f.head:SetPoint("TOPRIGHT", -border, -border)
    f.head:SetHeight(snap(HEAD))
    f.isLabel = box.kind == "label"
    f.count = #content.parts
end

-- A block or one of its parts, pale while it's being dragged.
function Blocks.lift(f, lifted)
    f:SetAlpha((lifted or f.faded) and FADED or 1)
end

-- The border and the lit part. isLit(part index) → bool; problem: "error", "warning" or nil.
function Blocks.paint(f, isLit, problem)
    local any = false
    for i = 1, f.count do
        local lit = isLit(i)
        any = any or lit
        f.parts[i].lit:SetShown(lit and f.count > 1)
        f.parts[i].lit:SetColorTexture(UI.Theme.rgba("partLit"))
    end
    f.edge:SetColorTexture(UI.Theme.rgba(any and "blockLit" or problem or (f.isLabel and "labelEdge" or "blockEdge")))
end

-- A "+" button next to the blocks. add: from Model/Layout.lua; gets its size here.
local ADD_TEXT = { when = "EDIT_WHEN", option = "EDIT_OPTION", command = "EDIT_NEW" }

function Blocks.newAdd(world, events)
    local b = CreateFrame("Button", nil, world)
    b.edge = b:CreateTexture(nil, "BACKGROUND", nil, -2)
    b.edge:SetAllPoints()
    b.body = b:CreateTexture(nil, "BACKGROUND", nil, -1)
    UI.Theme.fill(b.body, "choice")
    b.words = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.words:SetPoint("CENTER")
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    listen(b, events, function() return b.part end)
    return b
end

-- lit: a spell held over it can be dropped here.
function Blocks.paintAdd(b, lit)
    b.edge:SetColorTexture(UI.Theme.rgba(lit and "blockLit" or "choiceEdge"))
    b.words:SetTextColor(UI.Theme.rgba("add"))
end

function Blocks.fillAdd(b, add, snap)
    b.words:SetText(ns.L[ADD_TEXT[add.add]])
    b.part = { add = add.add, node = add.node, text = b.words:GetText() }
    add.w, add.h = snap(b.words:GetStringWidth() + 14), snap(18)
    b:SetSize(add.w, add.h)
    local border = snap(1, 1)
    b.body:ClearAllPoints()
    b.body:SetPoint("TOPLEFT", border, -border)
    b.body:SetPoint("BOTTOMRIGHT", -border, border)
end
