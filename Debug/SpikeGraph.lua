-- PROTOTYPE (#55), throwaway: can WoW draw the graph? Blocks, wires, panning, zooming, resizing.
-- Lives on the prototype/m4-spike branch only. The real graph pane (#59) is built from the answers.
--
-- /bpm spike opens it. The blocks come from the real Model/Graph.lua; the layout is a quick copy of the
-- mock-up's. World coordinates: x to the right, y down, before zooming.
-- luacheck: globals GetCursorPosition IsMouseButtonDown debugprofilestop CreateColor GetPhysicalScreenSize
local _, ns = ...

local Spike = { curved = true, clip = "clips", z = 1, x = 0, y = 0, sample = 1 }
ns.DebugSpikeGraph = Spike

local MIN_ZOOM, MAX_ZOOM = 0.5, 1.6 -- below 50% the game stops shrinking text (first run)
local CHECK_W, ACTION_W, SEQUENCE_W, NOTE_W = 150, 136, 156, 240
local HEAD, PAD = 18, 7

local HEADS = { -- title, colour left, colour right
    command = { "Start", { 0.42, 0.18, 0.54 }, { 0.17, 0.09, 0.22 } },
    check = { "If", { 0.18, 0.42, 0.21 }, { 0.09, 0.19, 0.10 } },
    action = { "Then", { 0.54, 0.42, 0.06 }, { 0.23, 0.17, 0.03 } },
    sequence = { "Then", { 0.54, 0.42, 0.06 }, { 0.23, 0.17, 0.03 } },
    note = { "Line", { 0.27, 0.27, 0.27 }, { 0.20, 0.20, 0.20 } },
}
local WIRE = { start = { 0.87, 0.87, 0.87 }, yes = { 0.5, 0.83, 0.42 }, no = { 0.6, 0.56, 0.5 } }

local SAMPLES = {
    { "Heal", "#showtooltip\n/cast [@mouseover,help,nodead][help,nodead] {self2}; [harm,nodead] {harm1}; {self1}" },
    { "Sequences", "#showtooltip\n/castsequence [@mouseover,help,nodead][help,nodead][dead][noexists] reset=target "
        .. "{self1}, {self1}, {self2}; reset=target {harm1}, {harm2}" },
    { "Odd cases", "/cast [mod:alt,@player] {self1}; {harm1}; [harm] {harm2}\n/cast [comabt] Flsh Heal\n"
        .. "/say On my way!\n/run print(1)" },
    { "Biggest", ("/use [mod:alt]1;2\n"):rep(14) },
}

---------------------------------------------------------------- text

local function segments(list)
    local Theme, out = ns.UI.Theme, {}
    for _, s in ipairs(list) do
        local text = ns.UI.ExplainText.escape(s.text)
        local name = s.kind ~= "text" and (Theme.COLOURS[s.kind] and s.kind or "code")
        out[#out + 1] = name and ("|c" .. Theme.hex(name) .. text .. "|r") or text
    end
    return table.concat(out)
end

local function checkText(block)
    local lines = {}
    if block.target then
        lines[1] = segments(block.target.segments)
    end
    local bullet = (block.target or #block.items > 1) and "• " or ""
    for _, item in ipairs(block.items) do
        lines[#lines + 1] = bullet .. segments(item.segments)
    end
    if block.reason then
        lines[#lines + 1] = "|cffdddddd" .. segments(block.reason) .. "|r"
    end
    return table.concat(lines, "\n")
end

local function sequenceText(block)
    local lines = { segments(block.segments) }
    for i, step in ipairs(block.steps) do
        lines[#lines + 1] = i .. "  |T" .. (step.icon or 134400) .. ":16:16|t " .. segments(step.segments)
            .. (step.count > 1 and " ×" .. step.count or "")
    end
    if block.reset then
        lines[#lines + 1] = segments(block.reset)
    end
    return table.concat(lines, "\n")
end

---------------------------------------------------------------- pooled widgets

local win, view, holders, world, status
local frames, lines, pins = {}, {}, {}
local used = { frames = 0, lines = 0, pins = 0 }
local draw, setView, drag

-- Borders vanished on one side while dragging (first run): a border thinner than one screen pixel can be
-- rounded away. So the graph is kept on whole screen pixels: pan, positions, sizes and borders.
local function pixelsPerUnit(frame)
    local _, height = GetPhysicalScreenSize()
    return frame:GetEffectiveScale() * height / 768
end

-- The length closest to v (in the graph's units) that is a whole number of pixels, at least min of them.
local function snap(v, min)
    local k = pixelsPerUnit(world)
    return math.max(min or 0, math.floor(v * k + 0.5)) / k
end

local function newBlock()
    local f = CreateFrame("Button", nil, world)
    f.edge = f:CreateTexture(nil, "BACKGROUND", nil, -2)
    f.edge:SetAllPoints()
    f.body = f:CreateTexture(nil, "BACKGROUND", nil, -1)
    f.body:SetColorTexture(0.1, 0.11, 0.125, 1)
    f.head = f:CreateTexture(nil, "BORDER")
    f.head:SetColorTexture(1, 1, 1, 1)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.title:SetPoint("TOPLEFT", PAD, -4)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(20, 20)
    f.icon:SetPoint("TOPLEFT", PAD, -HEAD - 5)
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.text:SetJustifyH("LEFT")
    f.text:SetJustifyV("TOP")
    f.text:SetWordWrap(true)
    f.text:SetSpacing(2)
    -- A press on a block can still be the start of a drag.
    f:SetScript("OnMouseDown", function(_, button) drag.start(button) end)
    f:SetScript("OnMouseUp", function(self)
        if not drag.stop() then
            Spike.lit = self.key
            Spike.clicks = (Spike.clicks or 0) + 1
            draw()
        end
    end)
    return f
end

local function block(key, kind, title, text, icon, width, faded, problem)
    used.frames = used.frames + 1
    local f = frames[used.frames] or newBlock()
    frames[used.frames] = f
    f.key = key
    local head = HEADS[kind]
    f.title:SetText(title or head[1])
    if f.head.SetGradient and CreateColor then
        f.head:SetGradient("HORIZONTAL", CreateColor(head[2][1], head[2][2], head[2][3], 1),
            CreateColor(head[3][1], head[3][2], head[3][3], 1))
    end
    f.icon:SetShown(icon ~= nil)
    if icon then
        f.icon:SetTexture(icon)
    end
    local left = icon and PAD + 26 or PAD
    f.text:ClearAllPoints()
    f.text:SetPoint("TOPLEFT", left, -HEAD - 6)
    f.text:SetWidth(width - left - PAD)
    f.text:SetText(text)
    f:SetSize(snap(width), snap(HEAD + 12 + math.max(f.text:GetStringHeight(), icon and 20 or 0)))
    local border = snap(1, 1)
    f.body:ClearAllPoints()
    f.body:SetPoint("TOPLEFT", border, -border)
    f.body:SetPoint("BOTTOMRIGHT", -border, border)
    f.head:ClearAllPoints()
    f.head:SetPoint("TOPLEFT", border, -border)
    f.head:SetPoint("TOPRIGHT", -border, -border)
    f.head:SetHeight(snap(HEAD))
    if key == Spike.lit then
        f.edge:SetColorTexture(0.56, 0.72, 1, 1)
    elseif problem then
        f.edge:SetColorTexture(1, 0.6, 0.2, 1)
    else
        f.edge:SetColorTexture(0, 0, 0, 1)
    end
    f:SetAlpha(faded and 0.42 or 1)
    f:Show()
    return f
end

local function line(x1, y1, x2, y2, colour, alpha)
    used.lines = used.lines + 1
    local l = lines[used.lines] or world:CreateLine(nil, "ARTWORK")
    lines[used.lines] = l
    l:SetThickness(2)
    l:SetColorTexture(colour[1], colour[2], colour[3], alpha)
    l:SetStartPoint("TOPLEFT", world, x1, -y1)
    l:SetEndPoint("TOPLEFT", world, x2, -y2)
    l:Show()
end

local function pin(x, y, colour, alpha)
    used.pins = used.pins + 1
    local p = pins[used.pins] or world:CreateTexture(nil, "OVERLAY")
    pins[used.pins] = p
    p:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask") -- a white disc
    p:SetVertexColor(colour[1], colour[2], colour[3], alpha)
    p:SetSize(9, 9)
    p:ClearAllPoints()
    p:SetPoint("CENTER", world, "TOPLEFT", x, -y)
    p:Show()
end

local function wire(a, b, kind, faded)
    local c, alpha = WIRE[kind], faded and 0.4 or 1
    if kind == "no" then -- dashes straight down
        local x, y, last = a.x + 20, a.y + a.h, b.y
        while y < last do
            line(x, y, x, math.min(y + 4, last), c, alpha)
            y = y + 7
        end
        return
    end
    local ay = kind == "start" and 24 or a.h / 2
    local by = kind == "start" and 24 or b.h / 2
    local x1, y1, x2, y2 = a.x + a.w, a.y + math.min(ay, a.h / 2), b.x, b.y + math.min(by, b.h / 2)
    if Spike.curved and math.abs(y1 - y2) > 1 then
        local mid, px, py = (x2 - x1) / 2, x1, y1
        for i = 1, 12 do
            local t = i / 12
            local u = 1 - t
            local x = u ^ 3 * x1 + 3 * u * u * t * (x1 + mid) + 3 * u * t * t * (x2 - mid) + t ^ 3 * x2
            local y = u ^ 3 * y1 + 3 * u * u * t * y1 + 3 * u * t * t * y2 + t ^ 3 * y2
            line(px, py, x, y, c, alpha)
            px, py = x, y
        end
    else
        local mid = (x1 + x2) / 2
        line(x1, y1, mid, y1, c, alpha)
        line(mid, y1, mid, y2, c, alpha)
        line(mid, y2, x2, y2, c, alpha)
    end
    pin(x1, y1, c, alpha)
    pin(x2, y2, c, alpha)
end

---------------------------------------------------------------- drawing one macro

-- The options of a command: { action, checks }, brackets of one action together.
local function optionsOf(group)
    local byKey, out, byAction = {}, {}, {}
    for _, b in ipairs(group.blocks) do
        byKey[b.key] = b
    end
    for _, w in ipairs(group.wires) do
        if w.kind == "yes" then
            local o = byAction[w.to]
            if not o then
                o = { action = byKey[w.to], checks = {} }
                byAction[w.to], out[#out + 1] = o, o
            end
            o.checks[#o.checks + 1] = byKey[w.from]
        end
    end
    if #out == 0 and group.wires[1] then
        out[1] = { action = byKey[group.wires[1].to], checks = {} }
    end
    return out
end

local function place(f, x, y, size)
    x, y = snap(x), snap(y)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", world, "TOPLEFT", x, -y)
    local p = { x = x, y = y, w = f:GetWidth(), h = f:GetHeight() }
    size.w = math.max(size.w, x + p.w + 12)
    size.h = math.max(size.h, y + p.h + 12)
    return p
end

local function drawGroup(group, y, size)
    local first = group.blocks[1]
    if first.kind == "note" then
        local f = block(first.key, "note", nil, segments(first.segments), nil, NOTE_W)
        return y + place(f, 10, y, size).h + 18
    end
    local start = place(block(first.key, "command", nil, segments(first.segments), nil,
        first.segments[1].text:len() > 8 and 100 or 62), 10, y, size)
    local x, checkY, actionY, bottom, previous = start.x + start.w + 26, y, y, y + start.h, nil
    for i, o in ipairs(optionsOf(group)) do
        local a = o.action
        local text = a.kind == "sequence" and sequenceText(a) or segments(a.segments)
        local af = block(a.key, a.kind, nil, text, a.kind == "action" and (a.icon or 134400) or nil,
            a.kind == "sequence" and SEQUENCE_W or ACTION_W, a.faded, a.unknown)
        if #o.checks == 0 then
            local p = place(af, x, y, size)
            wire(start, p, "start")
            bottom = math.max(bottom, p.y + p.h)
        else
            local texts = {}
            for j, c in ipairs(o.checks) do
                texts[j] = checkText(c)
            end
            local c = o.checks[1]
            local cf = block(c.key, "check", c.always and i > 1 and "Else" or nil,
                table.concat(texts, "\n|cff999999— or —|r\n"), nil, CHECK_W, c.faded)
            local top = math.max(checkY, actionY + (af:GetHeight() - cf:GetHeight()) / 2)
            local cp = place(cf, x, top, size)
            local ap = place(af, x + CHECK_W + 34, math.max(actionY, top + (cp.h - af:GetHeight()) / 2), size)
            wire(previous or start, cp, previous and "no" or "start", c.unreachable)
            wire(cp, ap, "yes", a.faded)
            previous, checkY, actionY = cp, top + cp.h + 20, ap.y + ap.h + 12
            bottom = math.max(bottom, cp.y + cp.h, ap.y + ap.h)
        end
    end
    return bottom + 18
end

local function hideUnused(list, count)
    for i = count + 1, #list do
        list[i]:Hide()
    end
end

function draw()
    local began = debugprofilestop and debugprofilestop() or 0
    used.frames, used.lines, used.pins = 0, 0, 0
    world:SetScale(Spike.z) -- before measuring: text wraps differently at each zoom (first run)
    local doc = ns.UI.Document.new(ns.Lookups)
    doc:setText(ns.DebugSpells.Fill(SAMPLES[Spike.sample][2]))
    local graph = ns.Model.Graph.build(doc.result, doc.report, doc.explanation, ns.L)
    local y, size = 10, { w = 0, h = 0 }
    for _, group in ipairs(graph.groups) do
        y = drawGroup(group, y, size)
    end
    hideUnused(frames, used.frames)
    hideUnused(lines, used.lines)
    hideUnused(pins, used.pins)
    world:SetSize(size.w, size.h)
    Spike.size = size
    Spike.ms = (debugprofilestop and debugprofilestop() or 0) - began
    setView()
end

---------------------------------------------------------------- moving around

local function summary()
    local pan = Spike.pan
    return ("%s  zoom=%d%%  blocks=%d lines=%d  draw=%.1fms  wires=%s cut=%s  clicks=%d  %s"):format(
        SAMPLES[Spike.sample][1], Spike.z * 100 + 0.5, used.frames, used.lines, Spike.ms or 0,
        Spike.curved and "curved" or "straight", Spike.clip, Spike.clicks or 0,
        pan and ("drag: %d frames, average %.1fms, worst %.1fms"):format(pan.n, pan.sum / pan.n * 1000, pan.max * 1000)
            or "not dragged yet")
end

function setView()
    local holder = holders[Spike.clip]
    if world:GetParent() ~= holder then
        world:SetParent(holder)
    end
    world:SetScale(Spike.z)
    world:ClearAllPoints()
    -- Land on a whole pixel of the screen, wherever the window is.
    local k = pixelsPerUnit(holder)
    local left, top = holder:GetLeft() or 0, holder:GetTop() or 0
    local x = math.floor((left + Spike.x) * k + 0.5) / k - left
    local y = math.floor((top - Spike.y) * k + 0.5) / k - top
    world:SetPoint("TOPLEFT", holder, "TOPLEFT", x / Spike.z, y / Spike.z)
    status:SetText(summary())
end

local function cursor()
    local x, y = GetCursorPosition()
    local scale = view:GetEffectiveScale()
    return x / scale, y / scale
end

local function zoomAt(z, cx, cy)
    z = math.max(MIN_ZOOM, math.min(MAX_ZOOM, z))
    Spike.x = cx - (cx - Spike.x) * z / Spike.z
    Spike.y = cy - (cy - Spike.y) * z / Spike.z
    Spike.z = z
    draw()
end

drag = {}

local function onDrag(_, elapsed)
    if not IsMouseButtonDown("LeftButton") then -- released where no frame saw it
        drag.stop()
        return
    end
    local x, y = cursor()
    if not drag.moved and math.abs(x - drag.cx) + math.abs(y - drag.cy) < 4 then
        return
    end
    if not drag.moved then
        drag.moved, Spike.pan = true, { n = 0, sum = 0, max = 0 }
    else
        local pan = Spike.pan
        pan.n, pan.sum, pan.max = pan.n + 1, pan.sum + elapsed, math.max(pan.max, elapsed)
    end
    Spike.x, Spike.y = drag.x + (x - drag.cx), drag.y - (y - drag.cy)
    if Spike.pan.n > 0 then
        setView()
    end
end

function drag.start(button)
    if button == "LeftButton" then
        drag.cx, drag.cy = cursor()
        drag.x, drag.y, drag.moved = Spike.x, Spike.y, false
        view:SetScript("OnUpdate", onDrag)
    end
end

-- Returns whether the mouse moved far enough to be a drag.
function drag.stop()
    view:SetScript("OnUpdate", nil)
    return drag.moved
end

local function onWheel(_, delta)
    if IsControlKeyDown() then
        local x, y = cursor()
        Spike.wheelZooms = (Spike.wheelZooms or 0) + 1
        zoomAt(Spike.z * (delta > 0 and 1.1 or 1 / 1.1), x - view:GetLeft(), view:GetTop() - y)
    else
        Spike.y = Spike.y + delta * 40
        setView()
    end
end

local function home()
    Spike.z, Spike.x, Spike.y = 1, 0, 0
end

local function fit()
    home()
    draw()
    for _ = 1, 2 do -- the size changes a little with the zoom
        Spike.z = math.max(MIN_ZOOM, math.min(1, view:GetWidth() / Spike.size.w, view:GetHeight() / Spike.size.h))
        draw()
    end
end

---------------------------------------------------------------- the test window

local function button(parent, width, text, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

-- How far the window sticks out of the game screen, in pixels of the UI (0 is right).
local function overshoot()
    return math.max(0, -(win:GetLeft() or 0), -(win:GetBottom() or 0),
        (win:GetRight() or 0) - UIParent:GetWidth(), (win:GetTop() or 0) - UIParent:GetHeight())
end

local function build()
    win = CreateFrame("Frame", "BlueprintMacroSpikeGraph", UIParent, "ButtonFrameTemplate")
    win:Hide()
    win:SetSize(700, 480)
    win:SetPoint("CENTER", 0, 40)
    win:SetFrameStrata("DIALOG")
    win:SetToplevel(true)
    win:SetMovable(true)
    win:SetResizable(true)
    win:SetClampedToScreen(true)
    if win.SetResizeBounds then
        win:SetResizeBounds(620, 260, UIParent:GetWidth(), UIParent:GetHeight())
    end
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self)
        Spike.windowDrags = (Spike.windowDrags or 0) + 1
        self:StartMoving()
    end)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    if ButtonFrameTemplate_HidePortrait then
        ButtonFrameTemplate_HidePortrait(win)
    end
    if win.Inset then
        win.Inset:Hide()
    end
    if win.SetTitle then
        win:SetTitle("PROTOTYPE #55: graph")
    end
    if win.CloseButton then
        win.CloseButton:SetScript("OnClick", function() win:Hide() end)
    end

    view = CreateFrame("Frame", nil, win)
    view:SetPoint("TOPLEFT", 60, -60) -- wide margins: anything drawn outside the pane is easy to see
    view:SetPoint("BOTTOMRIGHT", -60, 50)
    view:EnableMouse(true)
    view:EnableMouseWheel(true)
    view:SetScript("OnMouseDown", function(_, b) drag.start(b) end)
    view:SetScript("OnMouseUp", function()
        if not drag.stop() then
            Spike.lit = nil
            draw()
        end
    end)
    view:SetScript("OnMouseWheel", onWheel)
    local bg = view:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.04, 0.035, 0.03, 1)

    local clips = CreateFrame("Frame", nil, view)
    clips:SetAllPoints()
    clips:SetClipsChildren(true)
    local scroll = CreateFrame("ScrollFrame", nil, view)
    scroll:SetAllPoints()
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(10, 10)
    scroll:SetScrollChild(child)
    holders = { clips = clips, scroll = child }
    world = CreateFrame("Frame", nil, clips)

    status = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("BOTTOMLEFT", 12, 10)
    status:SetPoint("BOTTOMRIGHT", -30, 10)
    status:SetJustifyH("LEFT")

    local macro, wires, cut
    macro = button(win, 150, "Macro: " .. SAMPLES[1][1], function()
        Spike.sample = Spike.sample % #SAMPLES + 1
        Spike.lit = nil
        macro:SetText("Macro: " .. SAMPLES[Spike.sample][1])
        home()
        draw()
    end)
    macro:SetPoint("TOPLEFT", 14, -30)
    wires = button(win, 120, "Wires: curved", function()
        Spike.curved = not Spike.curved
        wires:SetText(Spike.curved and "Wires: curved" or "Wires: straight")
        draw()
    end)
    wires:SetPoint("LEFT", macro, "RIGHT", 6, 0)
    cut = button(win, 110, "Cut off: A", function()
        Spike.clip = Spike.clip == "clips" and "scroll" or "clips"
        cut:SetText(Spike.clip == "clips" and "Cut off: A" or "Cut off: B")
        setView()
    end)
    cut:SetPoint("LEFT", wires, "RIGHT", 6, 0)
    local zoomIn = button(win, 30, "+", function() zoomAt(Spike.z * 1.1, 0, 0) end)
    zoomIn:SetPoint("LEFT", cut, "RIGHT", 6, 0)
    local zoomOut = button(win, 30, "-", function() zoomAt(Spike.z / 1.1, 0, 0) end)
    zoomOut:SetPoint("LEFT", zoomIn, "RIGHT", 2, 0)
    local fitButton = button(win, 50, "Fit", fit)
    fitButton:SetPoint("LEFT", zoomOut, "RIGHT", 6, 0)
    local reset = button(win, 60, "100%", function()
        home()
        draw()
    end)
    reset:SetPoint("LEFT", fitButton, "RIGHT", 2, 0)

    local grip = CreateFrame("Button", nil, win)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -4, 4)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetScript("OnMouseDown", function() win:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function() win:StopMovingOrSizing() end)
    win:SetScript("OnSizeChanged", function()
        Spike.overshoot = math.max(Spike.overshoot or 0, overshoot())
    end)
    UISpecialFrames[#UISpecialFrames + 1] = "BlueprintMacroSpikeGraph"
    draw()
end

function Spike.Toggle()
    if not win then
        build()
    end
    win:SetShown(not win:IsShown())
end

---------------------------------------------------------------- cases

local cases = ns.DebugCases

local function result()
    if not win then
        return "window never opened"
    end
    return summary() .. (" // ctrl+wheel=%d windowDrags=%d // window %dx%d on screen %dx%d, outside now=%.1f "
        .. "worst while resizing=%.1f // combat=%s"):format(Spike.wheelZooms or 0, Spike.windowDrags or 0,
        win:GetWidth(), win:GetHeight(), UIParent:GetWidth(), UIParent:GetHeight(), overshoot(),
        Spike.overshoot or 0, tostring(InCombatLockdown()))
end

cases[#cases + 1] = {
    id = "spike.graph_wrap", ticket = "#55", kind = "auto",
    question = "Does every text fit inside its block at every zoom, and is every border at least one pixel?",
    run = function()
        if not win then
            build()
        end
        local before, out = { Spike.z, Spike.x, Spike.y, Spike.sample }, {}
        for s = 1, #SAMPLES do
            Spike.sample = s
            for _, z in ipairs({ 0.5, 0.6, 0.75, 0.9, 1, 1.1, 1.3, 1.6 }) do
                home()
                Spike.z = z
                draw()
                local spills, wide = 0, 0
                for i = 1, used.frames do
                    local f = frames[i]
                    spills = spills + (f.text:GetStringHeight() > f:GetHeight() - HEAD - 6 and 1 or 0)
                    wide = wide + (f.text:GetStringWidth() > f.text:GetWidth() + 1 and 1 or 0)
                end
                if spills + wide > 0 then
                    out[#out + 1] = ("%s@%d%%: %d too tall, %d too wide"):format(SAMPLES[s][1], z * 100, spills, wide)
                end
            end
        end
        Spike.z, Spike.x, Spike.y, Spike.sample = unpack(before)
        draw()
        return (#out == 0 and "all fit" or table.concat(out, " // "))
            .. (" // 1 unit = %.2f pixels at 100%%"):format(pixelsPerUnit(holders[Spike.clip]))
    end,
}

cases[#cases + 1] = {
    id = "spike.graph_border", ticket = "#55", kind = "guided",
    question = "Are all four edges of every block always there, also the orange and blue ones, while you drag "
        .. "and zoom?",
    steps = "Type /bpm spike to open the test window. Choose Odd cases and click a block so it turns blue. Drag "
        .. "slowly in all directions at 100%, then at about 80%, 60% and 130%. Move the window and try again. "
        .. "While zooming with Ctrl+wheel, text stays inside its block and the graph doesn't jump. Click Run.",
    run = function() return Spike.result() end,
}

cases[#cases + 1] = {
    id = "spike.graph_speed", ticket = "#55", kind = "auto",
    question = "How long does drawing take? (The graph is redrawn while you type.)",
    run = function()
        if not win then
            build()
        end
        local before, out = Spike.sample, {}
        for s = 1, #SAMPLES do
            Spike.sample = s
            draw() -- the first one makes the widgets
            local first, sum = Spike.ms, 0
            for _ = 1, 10 do
                draw()
                sum = sum + Spike.ms
            end
            out[s] = ("%s: first %.1fms, then %.1fms (%d blocks, %d lines)"):format(SAMPLES[s][1], first, sum / 10,
                used.frames, used.lines)
        end
        Spike.sample = before
        draw()
        return table.concat(out, " // ")
    end,
}

Spike.result = result

local OPEN = "Type /bpm spike to open the test window. "

cases[#cases + 1] = {
    id = "spike.graph_look", ticket = "#55", kind = "guided",
    question = "Are blocks, text, icons and wires sharp and in place at every zoom, and cut off cleanly at the "
        .. "dark pane's edge?",
    steps = OPEN .. "Click Macro to go through the four macros. Zoom in and out with + and -: wires stay "
        .. "attached to their blocks, and text stays inside them. Drag the graph half out of the dark pane on "
        .. "every side: nothing may show on the window around it. Click Cut off to switch to B and look again. "
        .. "Click Wires and compare curved with straight. In the notes, write which Cut off and which wires you "
        .. "prefer, and from which zoom the text is too small to read. Click Run.",
    run = result,
}

cases[#cases + 1] = {
    id = "spike.graph_move", ticket = "#55", kind = "guided",
    question = "Do dragging, the wheel, Ctrl+wheel and clicking blocks work smoothly, without moving the window?",
    steps = OPEN .. "Choose the macro Biggest. Drag the background, then start a drag on a block: the graph "
        .. "moves, the window doesn't. Let go of the mouse outside the window: the graph stops following. Wheel "
        .. "scrolls; Ctrl+wheel zooms towards the mouse; the game camera doesn't zoom. Click a block: blue edge. "
        .. "Drag the graph so a block is half outside the pane and click where its hidden half would be: nothing "
        .. "may happen. Drag for a few seconds, then click Run: it notes how smooth it was.",
    run = result,
}

cases[#cases + 1] = {
    id = "spike.graph_combat", ticket = "#55", kind = "guided",
    question = "Does all of it also work in combat, without an error or a blocked action?",
    steps = OPEN .. "Attack something. While in combat: close and open the window with /bpm spike, change the "
        .. "macro, drag, zoom, click a block and resize. Click Run while still in combat.",
    run = result,
}

cases[#cases + 1] = {
    id = "spike.graph_size", ticket = "#55", kind = "guided",
    question = "Does the window always stay inside the game screen, and can it never get bigger than it?",
    steps = OPEN .. "Drag the window by its title into each corner of the screen. Resize it with the bottom right "
        .. "corner, as big as it goes, also from the middle of the screen. Close it with Escape. Click Run.",
    run = result,
}

ns.RegisterSlash("spike", Spike.Toggle)
