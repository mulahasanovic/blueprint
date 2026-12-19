-- Which spell a misspelled name means (#64, docs/spec/validator.md → Suggestions): an edit distance in which
-- the slips fingers make cost half. No language processing, and no game data: the names are passed in.
local _, ns = ...
ns.Macro = ns.Macro or {}
local Macro = ns.Macro

local Typos = {}
Macro.Typos = Typos

local SLIP, WRONG = 0.5, 1

-- Keys next to each other on any of these keyboards: the add-on doesn't know which one the player has.
local KEYBOARDS = {
    { "qwertyuiop", "asdfghjkl", "zxcvbnm" },
    { "qwertzuiopü", "asdfghjklöä", "yxcvbnm" },
    { "azertyuiop", "qsdfghjklm", "wxcvbn" },
}
local neighbours = {}
for _, rows in ipairs(KEYBOARDS) do
    local above
    for _, row in ipairs(rows) do
        local keys = Macro.Utf8.chars(row)
        for i, key in ipairs(keys) do
            -- Each row is shifted a little to the right of the one above.
            for _, other in ipairs({ keys[i + 1] or false, above and above[i] or false,
                above and above[i + 1] or false }) do
                if other then
                    neighbours[key .. other], neighbours[other .. key] = true, true
                end
            end
        end
        above = keys
    end
end

-- The characters of a name without capitals.
local function fold(name)
    local chars = Macro.Utf8.chars(name)
    for i, c in ipairs(chars) do
        chars[i] = Macro.Utf8.lower(c)
    end
    return chars
end

-- A name as a key to find it by, whatever its capitals.
function Typos.key(name)
    return table.concat(fold(name))
end

-- A letter too many or too few: half when it's next to the same one.
local function extra(chars, i)
    return (chars[i] == chars[i - 1] or chars[i] == chars[i + 1]) and SLIP or WRONG
end

local function distance(a, b, limit)
    if math.abs(#a - #b) * SLIP > limit then
        return limit + 1
    end
    local before, prev = nil, { [0] = 0 }
    for j = 1, #b do
        prev[j] = prev[j - 1] + extra(b, j)
    end
    local prevBest = 0
    for i = 1, #a do
        local cur = { [0] = prev[0] + extra(a, i) }
        local best = cur[0]
        for j = 1, #b do
            local x, y = a[i], b[j]
            local cost = x == y and 0 or neighbours[x .. y] and SLIP or WRONG
            local d = math.min(prev[j - 1] + cost, prev[j] + extra(a, i), cur[j - 1] + extra(b, j))
            if i > 1 and j > 1 and x == b[j - 1] and y == a[i - 1] and x ~= y then
                d = math.min(d, before[j - 2] + SLIP) -- swapped
            end
            cur[j] = d
            best = math.min(best, d)
        end
        if best > limit and prevBest > limit then -- a swap reaches back two rows
            return limit + 1
        end
        before, prev, prevBest = prev, cur, best
    end
    return prev[#b]
end

-- An entry's folded name, kept: the same few hundred come by each time.
local folded = setmetatable({}, { __mode = "k" })

-- What it costs to turn one name into the other, or more than limit as soon as that's certain.
function Typos.distance(a, b, limit)
    return distance(fold(a), fold(b), limit)
end

-- How much may be wrong in a name of this many characters.
local function allowed(length)
    return length <= 3 and 0.5 or length <= 7 and 1 or length <= 12 and 2 or 3
end

-- The entry of list that was meant by name, or nil when none is clearly the closest.
-- list: { name, classes = { class ID, ... }?, own? }, one entry per name. class: the class ID of the
-- macro's other spells, if there is one; its spells come first.
function Typos.closest(name, list, class)
    local chars = fold(name)
    local limit = allowed(#chars)

    local function nearest(wanted)
        local best, found, tied = limit, nil, false
        for _, entry in ipairs(list) do
            if wanted(entry) then
                folded[entry] = folded[entry] or fold(entry.name)
                local d = distance(chars, folded[entry], best)
                if d < best or d == best and not found or d == best and entry.own and not found.own then
                    best, found, tied = d, entry, false
                elseif d == best and (entry.own or false) == (found.own or false) then
                    tied = true
                end
            end
        end
        return found, tied
    end

    local found, tied
    if class then
        found, tied = nearest(function(entry)
            for _, c in ipairs(entry.classes or {}) do
                if c == class then
                    return true
                end
            end
            return false
        end)
    end
    if not found then
        found, tied = nearest(function() return true end)
    end
    return not tied and found or nil
end
