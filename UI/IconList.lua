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
local SOURCES = { "GetLooseMacroIcons", "GetLooseMacroItemIcons", "GetMacroIcons", "GetMacroItemIcons" }

-- suggested: icons to show right after the question mark (the spells this macro casts).
-- Returns { icons = { ... }, suggestedEnd = n }: icons[1..suggestedEnd] are the question mark and
-- the suggestions; every icon appears once.
function IconList.build(suggested)
    local icons, seen = {}, {}
    local function add(icon)
        if icon ~= nil and not seen[icon] then
            seen[icon] = true
            icons[#icons + 1] = icon
        end
    end
    add(IconList.QUESTION_MARK)
    for _, icon in ipairs(suggested or {}) do
        add(icon)
    end
    local suggestedEnd = #icons
    for _, name in ipairs(SOURCES) do
        local fill = _G[name]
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
