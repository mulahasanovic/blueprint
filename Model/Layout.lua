-- Where the graph's boxes go (#57, docs/spec/graph.md → Layout). Pure Lua: plan() says which boxes
-- there are, the caller measures them (box.w, box.h), and place() gives positions and wire routes.
-- x runs right and y runs down. The same macro always gives the same layout.
local _, ns = ...
ns.Model = ns.Model or {}

local Layout = {}
ns.Model.Layout = Layout

local MARGIN = 10
local LABEL_GAP, GROUP_GAP, CHECK_GAP, ACTION_GAP = 6, 18, 20, 12
local START_COLUMN, ACTION_COLUMN = 26, 34 -- room for the wires between columns
local START_PIN = 24    -- the start wire joins near the top of a tall box
local NO_PIN = 20       -- the "no" wire runs down near the left edge
local ADD_GAP = 6        -- around a "+" button
local CURVE_STEPS = 12  -- straight pieces per curve

---------------------------------------------------------------- which boxes

-- One group: the command (or note), then for each option its checks and its action. Neighbouring
-- checks that lead to the same action share a box. Returns { start, runs = { { check, action } } }.
local function planGroup(plan, group, index)
    local function box(block)
        local b = { key = block.key, kind = block.kind, blocks = { block }, group = index }
        plan.boxes[#plan.boxes + 1] = b
        return b
    end
    local byKey, yes = {}, {}
    for _, block in ipairs(group.blocks) do
        byKey[block.key] = block
    end
    local out = { start = box(group.blocks[1]), runs = {} }
    local first
    for _, wire in ipairs(group.wires) do
        if wire.kind == "yes" then
            yes[wire.from] = wire.to
        elseif wire.kind == "start" then
            first = byKey[wire.to]
        end
    end
    if first and first.kind ~= "check" then
        out.action = box(first)
        return out
    end
    local actions, run = {}, nil
    for _, block in ipairs(group.blocks) do
        local target = block.kind == "check" and yes[block.key]
        if target and run and run.target == target then
            run.check.blocks[#run.check.blocks + 1] = block
        elseif target then
            run = { target = target, check = box(block) }
            run.check.first = #out.runs == 0
            out.runs[#out.runs + 1] = run
        elseif block.kind == "action" or block.kind == "sequence" then
            actions[block.key] = box(block)
        end
    end
    for _, r in ipairs(out.runs) do
        r.action = actions[r.target]
    end
    return out
end

-- graph: Model/Graph.lua. Returns { boxes, groups, labels }; every box has key, kind ("label" or a
-- block kind), blocks (more than one for stacked brackets) and group; first marks a command's first
-- check, and grows a check with room for "+ condition"; ors is the bracket "+ or" goes after; step
-- gives a sequence its "+ step".
-- adds, optional: the "+" buttons wanted, { command = bool, [line id] = { condition, when, option, step,
-- ors = { [bracket id] = true } } }.
-- They come back as plan.adds, each { add = "when" | "option" | "command", node = line id or "" }.
-- Set w and h on each box and each add, then place.
function Layout.plan(graph, adds)
    local plan = { boxes = {}, labels = {}, groups = {}, adds = {} }
    local function add(kind, node)
        plan.adds[#plan.adds + 1] = { add = kind, node = node }
        return plan.adds[#plan.adds]
    end
    for i, label in ipairs(graph.labels) do
        local box = { key = "label" .. label.node, kind = "label", group = 0,
            blocks = { { key = "label" .. label.node, kind = "label", node = label.node, lines = label.lines } } }
        plan.labels[i], plan.boxes[#plan.boxes + 1] = box, box
    end
    for i, group in ipairs(graph.groups) do
        local planned, wanted = planGroup(plan, group, i), adds and adds[group.node] or {}
        plan.groups[i], planned.adds = planned, {}
        for _, run in ipairs(planned.runs) do
            local brackets = run.check.blocks
            run.check.grows = wanted.condition and #brackets == 1 or nil
            if run.action.kind == "sequence" then
                run.action.step = wanted.step
            end
            run.check.ors = wanted.ors and wanted.ors[brackets[#brackets].node] and brackets[#brackets].node or nil
        end
        if planned.action and planned.action.kind == "sequence" then
            planned.action.step = wanted.step
        end
        for _, kind in ipairs({ "when", "option" }) do
            if wanted[kind] then
                planned.adds[#planned.adds + 1] = add(kind, group.node)
            end
        end
    end
    if adds and adds.command then
        plan.command = add("command", "")
    end
    return plan
end

---------------------------------------------------------------- where they go

local function allFaded(box)
    for _, block in ipairs(box.blocks) do
        if not block.faded then
            return false
        end
    end
    return true
end

-- A curve that leaves and arrives level, as a list of points { x, y }.
local function curve(x1, y1, x2, y2)
    if math.abs(y1 - y2) < 1 then
        return { { x1, y1 }, { x2, y1 } }
    end
    local middle, points = (x2 - x1) / 2, {}
    for i = 0, CURVE_STEPS do
        local t = i / CURVE_STEPS
        local u = 1 - t
        points[i + 1] = { u ^ 3 * x1 + 3 * u * u * t * (x1 + middle) + 3 * u * t * t * (x2 - middle) + t ^ 3 * x2,
            (u ^ 3 + 3 * u * u * t) * y1 + (3 * u * t * t + t ^ 3) * y2 }
    end
    return points
end

-- plan: from Layout.plan, with w and h on every box and add. round: optional, moves a position onto the caller's
-- grid (whole screen pixels). Sets x and y on them. Returns { w, h, wires }, each wire
-- { from, to, kind, faded?, points } by box key.
function Layout.place(plan, round)
    round = round or function(v) return v end
    local out = { w = 0, h = 0, wires = {} }
    local function put(box, x, y)
        box.x, box.y = round(x), round(y)
        out.w = math.max(out.w, box.x + box.w + MARGIN)
        out.h = math.max(out.h, box.y + box.h + MARGIN)
        return box.y + box.h
    end
    local function wire(a, b, kind, faded)
        local points
        if kind == "no" then
            points = { { a.x + NO_PIN, a.y + a.h }, { a.x + NO_PIN, b.y } }
        else
            local pin = kind == "start" and START_PIN or math.huge
            points = curve(a.x + a.w, a.y + math.min(pin, a.h / 2), b.x, b.y + math.min(pin, b.h / 2))
        end
        out.wires[#out.wires + 1] = { from = a.key, to = b.key, kind = kind, faded = faded or nil, points = points }
    end

    local y = MARGIN
    for i, label in ipairs(plan.labels) do
        y = put(label, MARGIN, y) + (i == #plan.labels and ACTION_GAP or LABEL_GAP)
    end
    for _, group in ipairs(plan.groups) do
        local start = group.start
        local bottom = put(start, MARGIN, y)
        local checkX = start.x + start.w + START_COLUMN
        if group.action then
            bottom = math.max(bottom, put(group.action, checkX, y))
            wire(start, group.action, "start")
        end
        local actionX = 0
        for _, run in ipairs(group.runs) do
            actionX = math.max(actionX, checkX + run.check.w + ACTION_COLUMN)
        end
        -- checkY and actionY: the first free place in each column.
        local checkY, actionY, previous, placed = y, y, nil, {}
        for _, run in ipairs(group.runs) do
            local check, action = run.check, run.action
            if placed[action] then -- an earlier option's spell: only another wire to it
                checkY = put(check, checkX, checkY)
            else
                local top = math.max(checkY, actionY + (action.h - check.h) / 2)
                checkY = put(check, checkX, top)
                actionY = put(action, actionX, math.max(actionY, top + (check.h - action.h) / 2))
                bottom, actionY, placed[action] = math.max(bottom, actionY), actionY + ACTION_GAP, true
            end
            bottom, checkY = math.max(bottom, checkY), checkY + CHECK_GAP
            wire(previous or start, check, previous and "no" or "start", previous and check.blocks[1].unreachable)
            wire(check, action, "yes", allFaded(check))
            previous = check
        end
        local addX = checkX
        for i, add in ipairs(group.adds) do -- in a row below everything else of the command
            local below = put(add, addX, bottom + ADD_GAP)
            addX = add.x + add.w + ADD_GAP
            if i == #group.adds then
                bottom = below
            end
        end
        y = bottom + GROUP_GAP
    end
    if plan.command then
        put(plan.command, MARGIN, y)
    end
    return out
end
