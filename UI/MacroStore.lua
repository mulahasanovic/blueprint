-- Saving, renaming, creating and deleting macros (#33). Every protected call checks combat right
-- before it runs, and in combat the change is queued with ns.RunOutOfCombat (latest wins).
-- Macros are always re-found by tab and name, never by a stored index (research #26).
local _, ns = ...
local L = ns.L
ns.UI = ns.UI or {}

local MacroStore = {}
ns.UI.MacroStore = MacroStore

MacroStore.QUESTION_MARK = 134400 -- the "?" icon; #showtooltip then shows the spell's icon
MacroStore.NAME_MAX = 16
local LIMIT = 255

local function trim(s)
    return (s or ""):match("^%s*(.-)%s*$")
end

local function limit()
    local p = ns.Macro and ns.Macro.Profiles and ns.Macro.Profiles.default
    return p and p.limit or LIMIT
end

-- nil when name is fine for tab, or an error code. original: the macro's current name when it is
-- being saved again (its own name doesn't count as taken).
function MacroStore.checkName(tab, name, original)
    name = trim(name)
    if name == "" then
        return "nameEmpty"
    elseif ns.Macro.Utf8.len(name) > MacroStore.NAME_MAX then
        return "nameTooLong"
    elseif name:find('"', 1, true) then
        return "nameQuote"
    elseif name ~= original and ns.UI.MacroList.find(tab, name) then
        return "nameTaken"
    end
    return nil
end

-- Runs fn now, or queues it under key when in combat. onDone(result), if given, hears how queued
-- work ended once combat is over, so the window can update (found in game: it kept showing *).
local function perform(key, label, fn, onDone)
    if InCombatLockdown() then
        ns.RunOutOfCombat(key, function()
            local result = fn()
            if result.status == "error" then
                ns.Print(L["UI_ERR_" .. result.code] or result.code)
            end
            if onDone then
                onDone(result)
            end
        end, label)
        return { status = "queued" }
    end
    return fn()
end

-- req: { tab, name, body, original? (the open macro's name), icon? }. Returns
-- { status = "saved", name } | { status = "queued" } | { status = "error", code }.
function MacroStore.save(req, onDone)
    local name, body = trim(req.name), req.body or ""
    local nameError = MacroStore.checkName(req.tab, name, req.original)
    if nameError then
        return { status = "error", code = nameError }
    elseif ns.Macro.Utf8.len(body) > limit() then
        return { status = "error", code = "overLimit" }
    end
    if req.original then
        if not ns.UI.MacroList.find(req.tab, req.original) then
            return { status = "error", code = "macroGone" }
        end
    else
        local slots = ns.UI.MacroList.slots(req.tab)
        if slots.used >= slots.max then
            return { status = "error", code = "tabFull" }
        end
    end
    local key = "macro:" .. req.tab .. ":" .. (req.original or name)
    return perform(key, L.UI_SAVING:format(name), function()
        if InCombatLockdown() then
            return { status = "error", code = "inCombat" }
        end
        if req.original then
            local entry = ns.UI.MacroList.find(req.tab, req.original) -- indexes may have shifted
            if not entry then
                return { status = "error", code = "macroGone" }
            end
            EditMacro(entry.index, name, req.icon, body)
        else
            CreateMacro(name, req.icon or MacroStore.QUESTION_MARK, body, req.tab == "character")
        end
        return { status = "saved", name = name }
    end, onDone)
end

-- Deletes the macro called name in tab.
function MacroStore.delete(tab, name, onDone)
    if not ns.UI.MacroList.find(tab, name) then
        return { status = "error", code = "macroGone" }
    end
    return perform("macro:" .. tab .. ":" .. name, L.UI_DELETING:format(name), function()
        if InCombatLockdown() then
            return { status = "error", code = "inCombat" }
        end
        local entry = ns.UI.MacroList.find(tab, name)
        if not entry then
            return { status = "error", code = "macroGone" }
        end
        DeleteMacro(entry.index)
        return { status = "deleted", name = name }
    end, onDone)
end
