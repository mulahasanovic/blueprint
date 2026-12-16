-- The explanation follows the cursor (#45): which explanation rows, and which phrase in them, belong
-- to a caret position in the code. The reverse of ExplainText.span. Pure: no frames.
local _, ns = ...
ns.UI = ns.UI or {}

local Follow = {}
ns.UI.Follow = Follow

-- The smallest node the caret is in or touches; the one to its right when two are as small.
function Follow.nodeAt(doc, caret)
    local best, bestSize
    ns.Macro.Parser.walk(doc.result, function(n)
        if n.e >= n.s and caret >= n.s - 1 and caret <= n.e then
            local size = n.e - n.s
            if not best or size < bestSize or (size == bestSize and n.s >= best.s) then
                best, bestSize = n, size
            end
        end
    end)
    return best
end

local function says(row, id)
    for _, seg in ipairs(row.sentence.segments) do
        if seg.node == id then
            return true
        end
    end
    return false
end

local function belongsTo(row, id)
    return row.id == id or row.id:sub(1, #id + 1) == id .. "." or tostring(row.line) == id
end

local function pick(rows, id, test)
    local out
    for i, row in ipairs(rows) do
        if test(row, id) then
            out = out or { rows = {}, first = i }
            out.rows[i], out.last = true, i
        end
    end
    return out
end

-- rows: ExplainText.rows(doc). Returns { rows = { [index] = true }, first, last, id }, or nil when no
-- row belongs to the caret's place. id is the phrase's node, or nil when the whole rows are meant (the
-- caret is on the command, a bracket, ...). Looks at the node, then at its parents (path ids).
function Follow.at(doc, rows, caret)
    local node = Follow.nodeAt(doc, caret)
    return Follow.of(rows, node and node.id)
end

-- The same for a node id (a block in the graph was clicked, #60).
function Follow.of(rows, id)
    while id do
        local found = pick(rows, id, says)
        if found then
            found.id = id
            return found
        end
        found = pick(rows, id, belongsTo)
        if found then
            return found
        end
        id = id:match("^(.*)%.[^.]+$")
    end
    return nil
end

-- The scroll offset that brings top..bottom into view, moving as little as possible.
function Follow.scrollTo(current, viewHeight, contentHeight, top, bottom)
    local target = current
    if top < current or bottom - top > viewHeight then
        target = top
    elseif bottom > current + viewHeight then
        target = bottom - viewHeight
    end
    return math.max(0, math.min(target, contentHeight - viewHeight))
end
