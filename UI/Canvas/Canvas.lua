-- The graph pane (#59, #60): draws the macro as blocks and wires, and moves around in it. What to draw
-- comes from Model/ (blocks, layout), the words from BlockText, what to light from Link and the view
-- from Camera; this file only turns them into widgets. Widgets are reused, never thrown away.
--
-- Found in game (#55): text wraps differently at each zoom, so zooming measures and lays out again; and
-- everything sits on whole screen pixels, or thin borders vanish on one side while dragging.
local _, ns = ...
ns.UI = ns.UI or {}
local UI = ns.UI

local Canvas = {}
UI.Canvas = Canvas

local View = {}

local SCROLL_STEP, ZOOM_STEP = 40, 1.1
local DRAG_START = 4 -- the mouse moves this far before a click becomes a drag
local WIRE, PIN = 2, 9
local LANDING = 3 -- the line where a dragged block will go
local SCROLL_ZONE, SCROLL_SPEED = 24, 300 -- a block held this near the top or bottom scrolls the graph
local DASH, DASH_GAP = 4, 3
local FADED = 0.4
local WIRE_COLOUR = { start = "wireStart", yes = "wireYes", no = "wireNo" }

---------------------------------------------------------------- whole pixels

local function pixelsPerUnit(frame)
    local _, height = GetPhysicalScreenSize()
    return frame:GetEffectiveScale() * height / 768
end

---------------------------------------------------------------- reused widgets

-- The next widget of a kind ("blocks", "lines", "pins", "words"), made on first use.
function View:take(kind, make)
    local pool = self.pools[kind]
    pool.used = pool.used + 1
    local w = pool[pool.used]
    if not w then
        w = make()
        pool[pool.used] = w
    end
    w:Show()
    return w
end

function View:hideUnused()
    for _, pool in pairs(self.pools) do
        for i = pool.used + 1, #pool do
            pool[i]:Hide()
        end
    end
end

---------------------------------------------------------------- wires

function View:line(x1, y1, x2, y2, name, alpha)
    local world = self.world
    local l = self:take("lines", function() return world:CreateLine(nil, "ARTWORK") end)
    l:SetThickness(WIRE)
    l:SetColorTexture(UI.Theme.rgba(name))
    l:SetAlpha(alpha)
    l:SetStartPoint("TOPLEFT", world, x1, -y1)
    l:SetEndPoint("TOPLEFT", world, x2, -y2)
end

function View:pin(point, name, alpha)
    local world = self.world
    local p = self:take("pins", function() return world:CreateTexture(nil, "OVERLAY") end)
    p:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask") -- a white disc
    p:SetVertexColor(UI.Theme.rgba(name))
    p:SetAlpha(alpha)
    p:SetSize(PIN, PIN)
    p:ClearAllPoints()
    p:SetPoint("CENTER", world, "TOPLEFT", point[1], -point[2])
end

function View:wire(wire)
    local name, alpha, points = WIRE_COLOUR[wire.kind], wire.faded and FADED or 1, wire.points
    local first, last = points[1], points[#points]
    if wire.kind == "no" then -- dashed, with the word next to it
        local x, y = first[1], first[2]
        while y < last[2] do
            self:line(x, y, x, math.min(y + DASH, last[2]), name, alpha)
            y = y + DASH + DASH_GAP
        end
        local world = self.world
        local word = self:take("words", function()
            local fs = world:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            UI.Theme.words(fs, "muted")
            return fs
        end)
        word:SetText(ns.L.GRAPH_NO)
        word:SetAlpha(alpha)
        word:ClearAllPoints()
        word:SetPoint("LEFT", world, "TOPLEFT", x + 6, -(first[2] + last[2]) / 2)
        return
    end
    for i = 2, #points do
        self:line(points[i - 1][1], points[i - 1][2], points[i][1], points[i][2], name, alpha)
    end
    self:pin(first, name, alpha)
    self:pin(last, name, alpha)
end

---------------------------------------------------------------- drawing

-- Draws the document again: after a change, and at each zoom. Waits while the pane is hidden.
function View:draw()
    if not self.doc then
        return
    end
    if not self.frame:IsVisible() then
        self.stale = true
        return
    end
    self.stale = false
    local world, doc = self.world, self.doc
    world:SetScale(self.camera.z) -- before measuring
    local k = pixelsPerUnit(world)
    local function snap(v, min)
        return math.max(min or 0, math.floor(v * k + 0.5)) / k
    end

    for _, pool in pairs(self.pools) do
        pool.used = 0
    end
    if self.graphOf ~= doc.result then
        self.graph = ns.Model.Graph.build(doc.result, doc.report, doc.explanation, ns.L)
        self.graphOf = doc.result
    end
    local plan = ns.Model.Layout.plan(self.graph, #self.graph.groups + #self.graph.labels > 0
        and UI.EditContent.adds(doc, self.advanced()) or nil)
    self.cards = {}
    for i, box in ipairs(plan.boxes) do
        local content = UI.BlockText.of(box)
        content.moves = content.head and UI.EditContent.moves(doc, box.blocks[1].node) or nil
        for _, part in ipairs(box.kind == "sequence" and content.parts or {}) do
            part.moves = not part.add and part.nodes[1] and UI.EditContent.moves(doc, part.node) or nil
        end
        local widget = self:take("blocks", function() return UI.Blocks.new(world, self.events) end)
        UI.Blocks.fill(widget, box, content, snap)
        self.cards[i] = { box = box, content = content, widget = widget }
    end
    self.addWidgets = {}
    for _, add in ipairs(plan.adds) do
        local b = self:take("adds", function() return UI.Blocks.newAdd(world, self.events) end)
        UI.Blocks.fillAdd(b, add, snap)
        self.addWidgets["+" .. add.add .. (add.node ~= "" and "." .. add.node or "")] = { add = add, widget = b }
    end
    local placed = ns.Model.Layout.place(plan, snap)
    for _, a in pairs(self.addWidgets) do
        a.widget:ClearAllPoints()
        a.widget:SetPoint("TOPLEFT", world, "TOPLEFT", a.add.x, -a.add.y)
    end
    for _, card in ipairs(self.cards) do
        card.widget:ClearAllPoints()
        card.widget:SetPoint("TOPLEFT", world, "TOPLEFT", card.box.x, -card.box.y)
    end
    for _, wire in ipairs(placed.wires) do
        self:wire(wire)
    end
    self:hideUnused()
    world:SetSize(math.max(1, placed.w), math.max(1, placed.h))
    self.hint:SetShown(#plan.boxes == 0)
    self.start:SetShown(#plan.boxes == 0)
    self.problems = UI.Link.problems(doc, self.cards)
    self.camera:setGraph(placed.w, placed.h)
    if self.drag then
        self.drag.items = nil -- the blocks are somewhere else now
    end
    self:paint()
    self:look()
end

-- Where a part takes a spell or item: its node, or the id of a "+" button. No part: next to the blocks.
function View:placeOf(part)
    if part then
        return part.add and "+" .. part.add .. (part.node ~= "" and "." .. part.node or "") or part.node
    end
    return self.start:IsShown() and "+command" or nil -- an empty graph takes it anywhere
end

-- Borders and lit parts only; the blocks stay where they are.
function View:paint()
    local lit = self.litId and UI.Link.of(self.cards or {}, self.litId)
    for id, add in pairs(self.addWidgets or {}) do
        UI.Blocks.paintAdd(add.widget, id == self.over)
    end
    for c, card in ipairs(self.cards or {}) do
        UI.Blocks.paint(card.widget, function(p)
            return lit ~= nil and lit.parts[UI.Link.key(c, p)] == true
                or self.over ~= nil and self:placeOf(card.content.parts[p]) == self.over
        end, self.problems[c])
    end
    return lit
end

-- Lights the place a held spell or item would go to, or none (nil).
function View:hover(place)
    if place == self.over then
        return
    end
    self.over = place
    if place and self.start:IsShown() then
        self.start:LockHighlight()
    else
        self.start:UnlockHighlight()
    end
    if not self.stale then
        self:paint()
    end
end

-- Something is held over a part, or put down on it.
function View:holdOver(part)
    local place = self:placeOf(part)
    self:hover(place and self.canDrop(place) and place or nil)
end

function View:putDown(part)
    local place = self:placeOf(part)
    self:hover(nil)
    if place then
        self.onDrop(place)
    end
end

-- Moves the graph to where the camera is, landing on a whole pixel wherever the window is.
function View:look()
    local camera, frame, world = self.camera, self.frame, self.world
    local k = pixelsPerUnit(frame)
    local left, top = frame:GetLeft() or 0, frame:GetTop() or 0
    local x = math.floor((left + camera.x) * k + 0.5) / k - left
    local y = math.floor((top - camera.y) * k + 0.5) / k - top
    world:ClearAllPoints()
    world:SetPoint("TOPLEFT", frame, "TOPLEFT", x / camera.z, y / camera.z)
    self.onZoom(camera.z)
    self.onMove()
end

-- The widget of the block a node belongs to, or of a "+" button ("+command", "+option.2"), or nil.
function View:blockOf(id)
    id = id:match("^%+or%.(.+)$") or id:match("^%+step%.(.+)$") or id -- inside the block of its bracket or sequence
    if id:sub(1, 1) == "+" then
        local add = self.addWidgets and self.addWidgets[id]
        return add and add.widget or (self.start:IsShown() and self.start) or nil
    end
    local found = self.cards and UI.Link.of(self.cards, id)
    return found and self.cards[found.first].widget
end

---------------------------------------------------------------- what the window calls

-- doc: UI/Document.lua, already up to date.
function View:show(doc)
    self:hover(nil)
    if self.drag and self.drag.moves and self.drag.text ~= doc.text then
        self:cancelDrag() -- its places are another macro's
    end
    self.doc, self.litId = doc, nil
    self:draw()
end

-- Another macro was opened: back to the top. z: the zoom, or nil to keep it.
function View:home(z)
    self.camera:home(z)
    self:draw()
end

-- Lights the block for a node id, or none (nil), and brings it into view if it's out of sight.
function View:light(id)
    if id == self.litId then
        return
    end
    self.litId = id
    if self.stale or not self.cards then
        return
    end
    local lit = self:paint()
    local box = lit and self.cards[lit.first].box
    if box and not self.drag and self.camera:reveal(box.x, box.y, box.w, box.h) then
        self:look()
    end
end

-- The whole graph in view. The graph's size changes a little with the zoom, so it takes two rounds.
function View:fit()
    self.camera:home(1)
    self.camera:setPane(self.frame:GetWidth(), self.frame:GetHeight())
    self:draw()
    for _ = 1, 2 do
        self.camera.z = self.camera:fitZoom()
        self:draw()
    end
    self.camera:moveTo(0, 0)
    self:look()
end

---------------------------------------------------------------- the mouse

function View:cursor()
    local x, y = GetCursorPosition()
    local scale = self.frame:GetEffectiveScale()
    return x / scale, y / scale
end

-- A block is held by its title bar: shows where it would land.
function View:dragBlock(x, y, elapsed)
    local drag, camera, frame = self.drag, self.camera, self.frame
    local left, down = x - frame:GetLeft(), frame:GetTop() - y
    local hidden = camera.y + camera.h * camera.z - camera.paneH -- below the pane
    local inside = left >= 0 and left <= camera.paneW and down >= 0 and down <= camera.paneH
    if inside and down < SCROLL_ZONE and camera.y < 0 then
        camera:moveBy(0, math.min(SCROLL_SPEED * elapsed, -camera.y))
        self:look()
    elseif inside and down > camera.paneH - SCROLL_ZONE and hidden > 0 then
        camera:moveBy(0, -math.min(SCROLL_SPEED * elapsed, hidden))
        self:look()
    end
    if not drag.items then
        drag.items = UI.Reorder.items(self.cards, drag.moves)
        self:lift(true)
    end
    local to = inside and UI.Reorder.at(drag.items, drag.moves.place, (down - camera.y) / camera.z) or nil
    drag.to = to and to.place
    self.landing:SetShown(to ~= nil)
    if to then
        local k = pixelsPerUnit(self.world)
        self.landing:ClearAllPoints()
        self.landing:SetPoint("TOPLEFT", self.world, "TOPLEFT", to.left, -math.floor((to.y - LANDING / 2) * k) / k)
        self.landing:SetSize(to.right - to.left, math.ceil(LANDING * k) / k)
    end
end

-- Makes the dragged blocks pale, or puts them back.
function View:lift(lifted)
    for _, item in ipairs(self.drag.items or {}) do
        for _, card in ipairs(item.place == self.drag.moves.place and item.cards or {}) do
            UI.Blocks.lift(item.part and card.widget.parts[item.part] or card.widget, lifted)
        end
    end
end

local function onDrag(self, elapsed)
    local drag = self.drag
    if not drag or not IsMouseButtonDown("LeftButton") then -- let go where no frame saw it
        self:stopDrag()
        return
    end
    local x, y = self:cursor()
    if not drag.moved and math.abs(x - drag.fromX) + math.abs(y - drag.fromY) < DRAG_START then
        return
    end
    if not drag.moved then
        drag.moved = true
        GameTooltip:Hide()
        if drag.moves then
            self.onBackground() -- the edit panel would be in the way
        end
    end
    if drag.moves then
        self:dragBlock(x, y, elapsed or 0)
        return
    end
    self.camera:moveTo(drag.x + x - drag.fromX, drag.y - (y - drag.fromY))
    self:look()
end

-- part, moves: the block held by its title bar and what Content.moves says of it; none: the graph moves.
function View:startDrag(part, moves)
    local x, y = self:cursor()
    self.drag = { fromX = x, fromY = y, x = self.camera.x, y = self.camera.y, moves = moves, node = part and part.node,
        text = self.doc and self.doc.text }
    self.frame:SetScript("OnUpdate", function(_, elapsed) onDrag(self, elapsed) end)
end

-- Returns whether the mouse had moved far enough to be a drag.
function View:stopDrag()
    local moved = self.drag and self.drag.moved or false
    if self.drag then
        self:lift(false)
    end
    self.landing:Hide()
    self.drag = nil
    self.frame:SetScript("OnUpdate", nil)
    return moved
end

-- Ends a drag before the mouse button is up: letting go then does nothing, and isn't a click either.
function View:cancelDrag()
    self.cancelled = self.drag ~= nil
    self:stopDrag()
end

function View:wheel(delta)
    local camera = self.camera
    if IsControlKeyDown() then
        local x, y = self:cursor()
        camera:zoomAt(camera.z * (delta > 0 and ZOOM_STEP or 1 / ZOOM_STEP), x - self.frame:GetLeft(),
            self.frame:GetTop() - y)
        self:draw()
        self.onPickZoom(camera.z)
    elseif IsShiftKeyDown() then
        camera:moveBy(delta * SCROLL_STEP, 0)
        self:look()
    else
        camera:moveBy(0, delta * SCROLL_STEP)
        self:look()
    end
end

-- For the debug harness.
function View:state()
    local lit = self.litId and self.cards and UI.Link.of(self.cards, self.litId)
    return { blocks = self.pools.blocks.used, lines = self.pools.lines.used, zoom = self.camera.z,
        lit = lit and lit.first, stale = self.stale, landing = self.drag and self.drag.to }
end

-- The byte span of a node, or nil for one without text.
function View:spanOf(id)
    return UI.ExplainText.span(self.doc, UI.ExplainText.LINK .. ":" .. id)
end

-- pane: the frame to fill. opts:
--   onPick(id)         a block was clicked
--   onZoom(z)          the view changed
--   onPickZoom(z)      the player zoomed with the wheel
--   onAdd(add, node)   a "+" button: "condition" or "or" (node: the bracket), "step" (node: the sequence),
--                      "when" or "option" (node: the line),
--                      "command", or "start" on an empty graph
--   onBackground()     a click next to the blocks
--   onMove()           the blocks are somewhere else on the screen
--   onHide()           the pane is hidden
--   canDrop(place)     can the spell or item on the cursor go to this node or "+" button ("+command")?
--   onDrop(place)      it was dropped there
--   onReorder(id, action)  the block of a node was dragged to another place; action: as in EditPanel/Content.lua
function Canvas.build(pane, opts)
    local frame = CreateFrame("Frame", nil, pane)
    frame:SetPoint("TOPLEFT", 4, -4)
    frame:SetPoint("BOTTOMRIGHT", -4, 4)
    frame:SetClipsChildren(true)
    local view = { frame = frame, camera = UI.Camera.new(), onZoom = opts.onZoom, onMove = opts.onMove,
        advanced = opts.advanced, canDrop = opts.canDrop, onDrop = opts.onDrop,
        onBackground = opts.onBackground,
        onPickZoom = opts.onPickZoom, problems = {},
        pools = { blocks = { used = 0 }, lines = { used = 0 }, pins = { used = 0 }, words = { used = 0 },
            adds = { used = 0 } } }
    for k, v in pairs(View) do
        view[k] = v
    end
    local back = frame:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    UI.Theme.fill(back, "canvas")
    view.world = CreateFrame("Frame", nil, frame)
    view.world:SetSize(1, 1)
    view.landing = CreateFrame("Frame", nil, view.world)
    view.landing:SetFrameLevel(view.world:GetFrameLevel() + 20) -- over the blocks
    local line = view.landing:CreateTexture(nil, "OVERLAY")
    line:SetAllPoints()
    UI.Theme.fill(line, "blockLit")
    view.landing:Hide()
    view.hint = frame:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    view.hint:SetPoint("TOP", frame, "CENTER", 0, -8)
    view.hint:SetWidth(240)
    view.hint:SetText(ns.L.UI_GRAPH_HINT)
    UI.Theme.words(view.hint, "muted")
    view.start = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate") -- an empty macro starts here
    view.start:SetText(ns.L.EDIT_START)
    view.start:SetSize(math.max(140, view.start:GetTextWidth() + 40), 26)
    view.start:SetPoint("BOTTOM", frame, "CENTER", 0, 4)
    view.start:SetScript("OnClick", function()
        if not view.held then
            opts.onAdd("start", "")
        end
    end)

    -- Blocks take the mouse from the pane, so they pass a drag on.
    view.events = {
        onDown = function(button, part, moves)
            view.held = ns.Lookups.isHolding() -- then this click only puts it down
            view.cancelled = false
            if button == "LeftButton" and view.held then
                view:putDown(part)
            elseif button == "LeftButton" then
                view:startDrag(part, moves)
            end
        end,
        onUp = function(button, part)
            if view.held or view.cancelled or button ~= "LeftButton" then
                return
            end
            local drag = view.drag
            if view:stopDrag() then
                if drag.to then
                    opts.onReorder(drag.node, { edit = drag.moves.edit, id = drag.moves.id, value = drag.to })
                end
                return
            elseif not part then
                opts.onBackground()
                return
            elseif part.add then
                opts.onAdd(part.add, part.node)
                return
            end
            local span = view:spanOf(part.node)
            if span then
                opts.onPick(part.node)
            end
        end,
        onDrop = function(part)
            if ns.Lookups.isHolding() then
                view:putDown(part)
            end
        end,
        onEnter = function(owner, part, moves)
            if ns.Lookups.isHolding() then
                view:holdOver(part)
                return
            end
            local span = not view.drag and part and not part.add and view:spanOf(part.node)
            if span then -- the exact code
                local r, g, b, a = UI.Theme.rgba("text")
                GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
                GameTooltip:SetText(UI.ExplainText.escape(view.doc.text:sub(span.s, span.e)), r, g, b, a, true)
                if moves then
                    local L = ns.L
                    GameTooltip:AddLine(moves.edit == "moveOption" and L.GRAPH_DRAG_OPTION
                        or moves.edit == "moveStep" and L.GRAPH_DRAG_STEP or L.GRAPH_DRAG_COMMAND,
                        UI.Theme.rgba("add"))
                end
                GameTooltip:Show()
            end
        end,
        onLeave = function()
            view:hover(nil)
            GameTooltip:Hide()
        end,
    }
    for _, f in ipairs({ frame, view.start }) do -- an empty graph
        f:SetScript("OnEnter", function(self) view.events.onEnter(self) end)
        f:SetScript("OnLeave", view.events.onLeave)
        f:SetScript("OnReceiveDrag", function() view.events.onDrop() end)
    end
    view.start:HookScript("OnMouseDown", function(_, button)
        view.held = ns.Lookups.isHolding()
        if view.held and button == "LeftButton" then
            view:putDown()
        end
    end)
    ns.On("CURSOR_CHANGED", function() -- put back without moving the mouse
        if view.over and not ns.Lookups.isHolding() then
            view:hover(nil)
        end
    end)
    frame:EnableMouse(true)
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseDown", function(_, button) view.events.onDown(button) end)
    frame:SetScript("OnMouseUp", function(_, button) view.events.onUp(button) end)
    frame:SetScript("OnMouseWheel", function(_, delta) view:wheel(delta) end)
    frame:SetScript("OnHide", function()
        view:cancelDrag()
        opts.onHide()
    end)
    frame:SetScript("OnShow", function()
        if view.stale then
            view:draw()
        end
    end)
    frame:SetScript("OnSizeChanged", function(_, w, h)
        view.camera:setPane(w, h)
        view:look()
    end)
    return view
end
