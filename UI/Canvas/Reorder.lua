-- Where a dragged block lands (#75). Pure: no frames. Positions are in the graph's own units, y runs down.
local _, ns = ...
ns.UI = ns.UI or {}

local Reorder = {}
ns.UI.Reorder = Reorder

local GAP = 8 -- the line is at most this far from the block it lands next to

local function within(node, id)
    return node == id or node:sub(1, #id + 1) == id .. "."
end

-- The options or lines that can change places, from top to bottom: { place, top, bottom, left, right,
-- cards = { card, ... } }. cards: the graph's boxes, { box }, placed; moves: from EditContent.moves.
function Reorder.items(cards, moves)
    local items = {}
    for _, place in ipairs(moves.places) do
        local id = moves.edit == "moveOption" and moves.id:match("^%d+%.") .. place or tostring(place)
        local item = { place = place, top = math.huge, bottom = -math.huge, left = math.huge, right = -math.huge,
            cards = {} }
        for _, card in ipairs(cards) do
            local box = card.box
            if within(box.blocks[1].node, id) then
                item.top, item.bottom = math.min(item.top, box.y), math.max(item.bottom, box.y + box.h)
                item.left, item.right = math.min(item.left, box.x), math.max(item.right, box.x + box.w)
                item.cards[#item.cards + 1] = card
            end
        end
        if #item.cards > 0 then
            items[#items + 1] = item
        end
    end
    return items
end

-- Where the item at `place` goes when it's let go at height y: { place, y, left, right }, with a line to draw
-- there. nil: it stays where it is.
function Reorder.at(items, place, y)
    local above, from = 0, nil -- how many items have their middle above y
    for i, item in ipairs(items) do
        above = (item.top + item.bottom) / 2 < y and i or above
        from = item.place == place and i or from
    end
    if not from or above == from or above == from - 1 then
        return nil
    end
    local before, after = items[above], items[above + 1]
    local out = { place = items[above > from and above or above + 1].place, left = math.huge, right = -math.huge }
    -- Next to the one it changes places with: # lines between two commands stay where they are.
    local gap = before and after and math.max(0, math.min(GAP, (after.top - before.bottom) / 2)) or GAP
    out.y = above > from and before.bottom + gap or after.top - gap
    for _, item in ipairs(items) do
        out.left, out.right = math.min(out.left, item.left), math.max(out.right, item.right)
    end
    return out
end
