-- Your stored macros by tab (#32). Account ("General") macros sit at indexes 1..n, character macros
-- after the account maximum (MAX_ACCOUNT + 1 ..). Indexes shift whenever a macro is created, renamed
-- or deleted (research #26), so callers keep a tab and a name, never an index. No frames here.
local _, ns = ...
ns.UI = ns.UI or {}

local MacroList = {}
ns.UI.MacroList = MacroList

MacroList.TABS = { "account", "character" }

local function limits()
    local c = Constants and Constants.MacroConsts or {} -- Classic Era has the older globals instead
    return c.MAX_ACCOUNT_MACROS or MAX_ACCOUNT_MACROS or 0, c.MAX_CHARACTER_MACROS or MAX_CHARACTER_MACROS or 0
end

local function counts()
    if not GetNumMacros then
        return 0, 0
    end
    local account, character = GetNumMacros()
    return account or 0, character or 0
end

-- { used, max } for a tab.
function MacroList.slots(tab)
    local maxAccount, maxCharacter = limits()
    local account, character = counts()
    if tab == "character" then
        return { used = character, max = maxCharacter }
    end
    return { used = account, max = maxAccount }
end

-- The tab's macros in index order: { index, name, icon, body, tab }.
function MacroList.entries(tab)
    local out = {}
    if not GetMacroInfo then
        return out
    end
    local maxAccount = limits()
    local account, character = counts()
    local first, count = 1, account
    if tab == "character" then
        first, count = maxAccount + 1, character
    end
    for index = first, first + count - 1 do
        local name, icon, body = GetMacroInfo(index)
        if name then
            out[#out + 1] = { index = index, name = name, icon = icon, body = body, tab = tab }
        end
    end
    return out
end

-- The macro with this name in this tab, or nil. Scans only that tab: names can repeat across tabs,
-- and GetMacroIndexByName returns only the first match in either (research #26).
function MacroList.find(tab, name)
    for _, entry in ipairs(MacroList.entries(tab)) do
        if entry.name == name then
            return entry
        end
    end
    return nil
end
