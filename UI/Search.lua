-- One search rule for every list of names: the icon picker and the spell list (#68). Ignores capitals
-- (of plain letters; Lua 5.1 can't fold é or Я) and spaces around it, and finds any part of a name.
-- Pure: no frames.
local _, ns = ...
ns.UI = ns.UI or {}

local Search = {}
ns.UI.Search = Search

local function clean(query)
    return (query or ""):match("^%s*(.-)%s*$"):lower()
end

-- Returns function(name) → boolean, or nil for a blank query.
function Search.matcher(query)
    query = clean(query)
    if query == "" then
        return nil
    end
    return function(name)
        return name:lower():find(query, 1, true) ~= nil
    end
end

-- The entries ({ name, ... }) that match, by name, those starting with the query first. A blank query
-- matches all. rank, optional: entry → number, and lower ones come before the rest of their kind. Returns a new list.
function Search.filter(list, query, rank)
    local found, matches, start = {}, Search.matcher(query), clean(query)
    for _, entry in ipairs(list) do
        if not matches or matches(entry.name) then
            found[#found + 1] = entry
        end
    end
    local function startsWith(entry)
        return entry.name:sub(1, #start):lower() == start
    end
    table.sort(found, function(a, b)
        local x, y = startsWith(a), startsWith(b)
        if x ~= y then
            return x
        end
        local m, n = rank and rank(a) or 0, rank and rank(b) or 0
        if m ~= n then
            return m < n
        end
        return a.name < b.name
    end)
    return found
end
