-- What a box of the graph says (#59): its title and its parts. A part is what can be lit, clicked and
-- hovered on its own: a bracket, a sequence step, or the whole block. No frames here.
local _, ns = ...
ns.UI = ns.UI or {}

local BlockText = {}
ns.UI.BlockText = BlockText

local UNKNOWN_ICON = 134400 -- the red question mark

local HEADS = {
    command = { "GRAPH_HEAD_START", "headCommand" },
    check = { "GRAPH_HEAD_IF", "headCheck" },
    action = { "GRAPH_HEAD_THEN", "headAction" },
    sequence = { "GRAPH_HEAD_THEN", "headAction" },
    note = { "GRAPH_HEAD_LINE", "headNote" },
}

local function coloured(name, text)
    return "|c" .. ns.UI.Theme.hex(name) .. text .. "|r"
end

-- Explainer segments as WoW text, in the explanation's colours. unknown: the spell wasn't found.
local function render(segments, unknown)
    local Theme, out = ns.UI.Theme, {}
    for i, s in ipairs(segments) do
        local text = ns.UI.ExplainText.escape(s.text)
        local name = s.kind ~= "text" and (Theme.COLOURS[s.kind] and s.kind or "code")
        if s.kind == "action" and unknown then
            name = "warning"
        end
        out[i] = name and coloured(name, text) or text
    end
    return table.concat(out)
end

local function checkPart(block)
    local lines, nodes = {}, {}
    if block.target then
        lines[1], nodes[1] = render(block.target.segments), block.target.node
    end
    local bullet = (block.target or #block.items > 1) and "• " or ""
    for _, item in ipairs(block.items) do
        lines[#lines + 1], nodes[#nodes + 1] = bullet .. render(item.segments), item.node
    end
    if block.reason then
        lines[#lines + 1] = coloured("reason", render(block.reason))
    end
    return { node = block.node, nodes = nodes, text = table.concat(lines, "\n"), faded = block.faded }
end

local function ignoredParts(parts, block)
    for _, text in ipairs(block.ignored or {}) do
        parts[#parts + 1] = { node = text.node, nodes = {}, text = render(text.segments) }
    end
end

-- more: with a "+ step" button.
local function sequenceParts(block, more)
    local parts = { { node = block.node, nodes = {}, text = render(block.segments) } }
    for i, step in ipairs(block.steps) do
        local icon = "|T" .. (step.unknown and UNKNOWN_ICON or step.icon or UNKNOWN_ICON) .. ":16:16|t "
        parts[#parts + 1] = { node = step.nodes[1], nodes = step.nodes,
            text = i .. "  " .. icon .. render(step.segments, step.unknown)
                .. (step.count > 1 and " ×" .. step.count or "") .. ns.UI.ExplainText.side(step.side) }
    end
    if more then
        parts[#parts + 1] = { node = block.node, nodes = {}, add = "step", text = coloured("add", ns.L.EDIT_STEP) }
    end
    if block.reset then
        parts[#parts + 1] = { node = block.node, nodes = {}, text = render(block.reset) }
    end
    ignoredParts(parts, block)
    return parts
end

-- box: from Model/Layout.lua. Returns { title, head, parts, stacked, icon, faded }.
--   parts[i] = { node, nodes, text, faded, add }: node is what a click selects; nodes are the ids inside
--             it; add marks a "+" button
--   head      the title bar's theme colour; nil for a label, which has no title
function BlockText.of(box)
    local L, block, head = ns.L, box.blocks[1], HEADS[box.kind]
    local out = { parts = {}, title = head and L[head[1]], head = head and head[2], faded = true }
    for _, b in ipairs(box.blocks) do
        out.faded = out.faded and b.faded == true
    end
    if box.kind == "label" then
        local lines = {}
        for i, segments in ipairs(block.lines) do
            lines[i] = render(segments)
        end
        out.parts[1] = { node = block.node, nodes = {}, text = coloured("label", table.concat(lines, "\n")) }
    elseif box.kind == "check" then
        for i, b in ipairs(box.blocks) do
            out.parts[i] = checkPart(b)
        end
        out.stacked = #box.blocks > 1
        if block.always and block.items[1] and not box.first then
            out.title = L.GRAPH_HEAD_ELSE
        end
        if box.grows then
            out.parts[#out.parts + 1] = { node = block.node, nodes = {}, add = "condition",
                text = coloured("add", L.EDIT_ADD_CONDITION) }
        end
        if box.ors then
            out.parts[#out.parts + 1] = { node = box.ors, nodes = {}, add = "or", text = coloured("add", L.EDIT_OR) }
        end
    elseif box.kind == "sequence" then
        out.parts = sequenceParts(block, box.step)
    else
        out.parts[1] = { node = block.node, nodes = {},
            text = render(block.segments, block.unknown) .. ns.UI.ExplainText.side(block.side) }
        ignoredParts(out.parts, block)
        if box.kind == "action" then
            out.icon = block.unknown and UNKNOWN_ICON or block.icon
        end
    end
    return out
end
