-- The keyboard in a search box moves through the list under it (#101): arrows mark an entry, Enter takes it.
-- WoW gives the keyboard only to text boxes, so the box keeps it. Blizzard's search lists do the same
-- (SearchBoxListMixin). Nothing here is protected: it works in combat.
local _, ns = ...
ns.UI = ns.UI or {}

local ListKeys = {}
ns.UI.ListKeys = ListKeys

-- The entry a key goes to from entry at, of count in rows of columns. Down starts at the first one; nil: none.
function ListKeys.next(at, key, count, columns)
    if count == 0 then
        return nil
    elseif not at then
        return key == "DOWN" and 1 or nil
    elseif key == "DOWN" then
        local lastRow = math.ceil(at / columns) == math.ceil(count / columns)
        return lastRow and at or math.min(at + columns, count)
    elseif key == "UP" then
        return at > columns and at - columns or at
    elseif columns > 1 then
        return math.max(1, math.min(count, at + (key == "LEFT" and -1 or 1)))
    end
    return at
end

-- Scrolls just far enough to show what's at top, with this height.
function ListKeys.reveal(scroll, top, height)
    local y, room = scroll:GetVerticalScroll(), scroll:GetHeight()
    if top < y then
        scroll:SetVerticalScroll(top)
    elseif top + height > y + room then
        scroll:SetVerticalScroll(top + height - room)
    end
end

local ARROWS = { UP = true, DOWN = true, LEFT = true, RIGHT = true }

-- box: the search box. list:
--   count()    how many entries the keys go through
--   columns()  entries per row; without it, 1
--   show(at)   marks entry at and scrolls to it; nil takes the mark away
--   pick(at)   Enter on the marked entry
--   enter()    Enter when none is marked
-- Returns { at }: the marked entry. The list sets it to nil whenever it shows other entries.
function ListKeys.attach(box, list)
    local keys = {}
    box:HookScript("OnEditFocusLost", function()
        if keys.at then
            keys.at = nil
            list.show(nil)
        end
    end)
    box:HookScript("OnKeyDown", function(self, key)
        if not ARROWS[key] or IsControlKeyDown() or IsShiftKeyDown() then
            return
        end
        local was = keys.at
        keys.at = ListKeys.next(was, key, list.count(), list.columns and list.columns() or 1)
        if keys.at then
            list.show(keys.at)
        end
        if was and list.columns then -- Left and Right moved the caret too: typing goes on at the end
            C_Timer.After(0, function() self:SetCursorPosition(#self:GetText()) end)
        end
    end)
    box:SetScript("OnEnterPressed", function()
        if keys.at then
            list.pick(keys.at)
        else
            list.enter()
        end
    end)
    return keys
end
