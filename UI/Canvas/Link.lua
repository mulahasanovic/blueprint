-- Which parts of the graph belong to a place in the macro, and which have a problem (#60). Pure: no
-- frames. cards: the graph's boxes with what they say, { { box, content = BlockText.of(box) }, ... }.
-- Results are sets of "card.part" keys; see Link.key.
local _, ns = ...
ns.UI = ns.UI or {}

local Link = {}
ns.UI.Link = Link

function Link.key(card, part)
    return card .. "." .. part
end

-- Calls fn(card index, part index, part).
local function eachPart(cards, fn)
    for c, card in ipairs(cards) do
        for p, part in ipairs(card.content.parts) do
            if not part.add then
                fn(c, p, part)
            end
        end
    end
end

local function has(part, id)
    if part.node == id then
        return true
    end
    for _, node in ipairs(part.nodes) do
        if node == id then
            return true
        end
    end
    return false
end

local function under(part, id)
    return part.node:sub(1, #id + 1) == id .. "."
end

local function collect(cards, id, test)
    local out
    eachPart(cards, function(c, p, part)
        if test(part, id) then
            out = out or { parts = {}, first = c }
            out.parts[Link.key(c, p)] = true
            out.last = c
        end
    end)
    return out
end

-- The parts for a node id: those that stand for it, or else the ones inside it, or else the same for
-- its parent. Returns { parts = { [key] = true }, first, last } (card indexes), or nil.
function Link.of(cards, id)
    while id do
        local found = collect(cards, id, has) or collect(cards, id, under)
        if found then
            return found
        end
        id = id:match("^(.*)%.[^.]+$")
    end
    return nil
end

-- The smallest node that holds s..e.
local function nodeAround(doc, s, e)
    local best
    ns.Macro.Parser.walk(doc.result, function(n)
        if n.s <= s and n.e >= e and n.id and (not best or n.e - n.s <= best.e - best.s) then
            best = n
        end
    end)
    return best
end

-- The text over the limit can run through several blocks: every part that starts in it.
local function partsFrom(doc, cards, s)
    local at = {}
    ns.Macro.Parser.walk(doc.result, function(n)
        at[n.id] = n.s
    end)
    return collect(cards, "", function(part)
        return (at[part.node] or 0) >= s
    end)
end

-- { [card index] = "error" | "warning" } for the blocks with a problem in them.
function Link.problems(doc, cards)
    local out = {}
    for _, d in ipairs(doc.report.diagnostics) do
        if d.severity == "error" or d.severity == "warning" then
            local node = nodeAround(doc, d.s, math.max(d.s, d.e))
            local found = d.code == "overLimit" and partsFrom(doc, cards, d.s)
                or node and Link.of(cards, node.id)
            for key in pairs(found and found.parts or {}) do
                local card = tonumber(key:match("^%d+"))
                if out[card] ~= "error" then
                    out[card] = d.severity
                end
            end
        end
    end
    return out
end
