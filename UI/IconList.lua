-- The icon picker's list (#38). Blizzard's picker builds it from the four Get*MacroIcons functions,
-- each filling a table with file IDs or icon file names, with the question mark first
-- (Blizzard_FrameXMLBase/IconDataProvider.lua, Forever source). We call those functions ourselves
-- rather than sharing Blizzard's provider object, and put this macro's own spell icons first.
local _, ns = ...
ns.UI = ns.UI or {}

local IconList = {}
ns.UI.IconList = IconList

IconList.QUESTION_MARK = 134400
local ICON_PATH = "Interface\\Icons\\"
-- In Blizzard's order, each tagged with the native filter it belongs to (Spells / Items).
local SOURCES = {
    { fn = "GetLooseMacroIcons", kind = "spell" },
    { fn = "GetLooseMacroItemIcons", kind = "item" },
    { fn = "GetMacroIcons", kind = "spell" },
    { fn = "GetMacroItemIcons", kind = "item" },
}

-- suggested: icons to show right after the question mark (the spells this macro casts).
-- kind: "all" (default), "spell" or "item", like the native picker's filter; suggestions only
-- show under "all". Returns { icons = { ... }, suggestedEnd = n }: icons[1..suggestedEnd] are the
-- question mark and the suggestions; every icon appears once.
function IconList.build(suggested, kind)
    kind = kind or "all"
    local icons, seen = {}, {}
    local function add(icon)
        if icon ~= nil and not seen[icon] then
            seen[icon] = true
            icons[#icons + 1] = icon
        end
    end
    add(IconList.QUESTION_MARK)
    if kind == "all" then
        for _, icon in ipairs(suggested or {}) do
            add(icon)
        end
    end
    local suggestedEnd = #icons
    for _, source in ipairs(SOURCES) do
        local fill = (kind == "all" or kind == source.kind) and _G[source.fn]
        if fill then
            local t = {}
            fill(t)
            for _, icon in ipairs(t) do
                add(tonumber(icon) or icon)
            end
        end
    end
    return { icons = icons, suggestedEnd = suggestedEnd }
end

-- The icons of a list whose file name, or the name in names[icon] (your spells' names, from
-- Lookups.spellbookIcons), contains the query, ignoring case; the list itself for a blank one. Most icons are
-- bare file IDs with no name, so a search finds named icons and your own spells' icons (search option a, #38).
function IconList.search(list, query, names)
    local matches = ns.UI.Search.matcher(query)
    if not matches then
        return list
    end
    local found = {}
    for _, icon in ipairs(list.icons) do
        local name = (type(icon) == "string" and icon) or (names and names[icon])
        if name and matches(name) then
            found[#found + 1] = icon
        end
    end
    return { icons = found, suggestedEnd = 0 }
end

-- What to give a texture: a file ID as is, a name as a path.
function IconList.texture(icon)
    if type(icon) == "number" then
        return icon
    end
    return ICON_PATH .. icon
end

-- What CreateMacro / EditMacro take: the file ID, or the bare name.
function IconList.forSaving(icon)
    if type(icon) == "string" then
        return (icon:gsub("^[Ii][Nn][Tt][Ee][Rr][Ff][Aa][Cc][Ee]\\[Ii][Cc][Oo][Nn][Ss]\\", ""))
    end
    return icon
end
