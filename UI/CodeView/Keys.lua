-- Typing shortcuts WoW's EditBox lacks (found in game): Ctrl+Left/Right jump by word,
-- Ctrl+Shift+Left/Right select by word, Ctrl+Backspace/Delete delete a word, Ctrl+Z undo,
-- Ctrl+Y or Ctrl+Shift+Z redo, Ctrl+S save, Ctrl+F search your macros. All positions are plain ones (see CodeView.lua).
local _, ns = ...
ns.UI = ns.UI or {}
local UI = ns.UI

local Keys = {}
UI.CodeKeys = Keys

-- Runs apply on the next frame, and again after the key-up: WoW applies its own Ctrl+arrow move or
-- word delete around ours, sometimes as late as the key-up (found in game).
local function applyAround(view, key, apply)
    view.pendingApply, view.pendingKey = apply, key
    C_Timer.After(0, apply)
end

-- The caret before WoW's own handling of this key. WoW may have moved the real one already (found in
-- game: it snapped back to # and =), so this is the one we tracked.
local function caretBefore(view, text)
    return math.min(view.tracked or view:caret(), #text)
end

local function jump(view, key, extend)
    local text = view:text()
    local pos = caretBefore(view, text)
    local target = key == "LEFT" and UI.TextNav.wordLeft(text, pos) or UI.TextNav.wordRight(text, pos)
    local anchor
    if extend then
        view.selectAnchor = view.selectAnchor or pos
        anchor = view.selectAnchor
    end
    view.tracked = target
    applyAround(view, key, function()
        view:setCaret(target)
        if anchor then
            view:highlight(math.min(anchor, target), math.max(anchor, target))
        end
    end)
end

-- WoW's own word delete crosses line breaks (found in game), so ours replaces its result, computed
-- from the text as it was when the key went down. One undoable step.
-- selected: the other end of a word selection made with Ctrl+Shift+arrows, deleted as a whole.
local function deleteWord(view, key, selected)
    local text = view:text()
    local pos = caretBefore(view, text)
    local result, caret
    if selected and selected ~= pos then
        local from, to = math.min(selected, pos), math.max(selected, pos)
        result, caret = text:sub(1, from) .. text:sub(to + 1), from
    elseif key == "BACKSPACE" then
        result, caret = UI.TextNav.deleteWordLeft(text, pos)
    else
        result, caret = UI.TextNav.deleteWordRight(text, pos)
    end
    view.wordDelete = true
    applyAround(view, key, function()
        if view:text() ~= result then
            view:replace(result, caret)
        else
            view:setCaret(caret)
        end
    end)
end

local function onKeyDown(view, key)
    local ctrl, shift = IsControlKeyDown(), IsShiftKeyDown()
    local arrow = key == "LEFT" or key == "RIGHT"
    local selected = view.selectAnchor
    view.wordDelete = nil
    if not key:find("SHIFT") then -- that's for Shift-click
        view.marked = nil
    end
    if not (ctrl and shift and arrow) then
        view.selectAnchor = nil
    end
    if not ctrl then
        return
    end
    if key == "S" then -- as in editors (WoW buttons can't hold keyboard focus for Tab)
        view.onSave()
    elseif key == "F" then
        view.onFind()
    elseif arrow then
        jump(view, key, shift)
    elseif key == "BACKSPACE" or key == "DELETE" then
        deleteWord(view, key, selected)
    elseif key == "Z" or key == "Y" then
        local redo = key == "Y" or shift
        C_Timer.After(0, function() view:undo(redo) end)
    end
end

function Keys.attach(view)
    view.edit:SetScript("OnMouseDown", function()
        view.selectAnchor = nil -- a click ends a word selection
        if not ns.Lookups.isHolding() then -- putting a spell down isn't one
            view.marked = nil
        end
    end)
    view.edit:SetScript("OnKeyDown", function(_, key)
        onKeyDown(view, key)
    end)
    view.edit:SetScript("OnKeyUp", function(_, key)
        local apply = view.pendingApply
        if apply and key == view.pendingKey then
            view.pendingApply = nil
            apply()
            C_Timer.After(0, function()
                apply()
                view.wordDelete = nil
            end)
        end
    end)
end
