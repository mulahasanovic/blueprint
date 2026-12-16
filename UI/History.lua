-- Undo and redo for the code box (Ctrl+Z, Ctrl+Y / Ctrl+Shift+Z): WoW's EditBox has none.
-- Consecutive typing (or deleting) within a short pause is one step; a paste is always its own.
local _, ns = ...
ns.UI = ns.UI or {}

local History = {}
ns.UI.History = History

local GROUP_SECONDS = 2
local MAX_STEPS = 200

local Mixin = {}

function History.new(text)
    local h = { states = { { text = text or "", cursor = #(text or "") } }, i = 1 }
    for k, v in pairs(Mixin) do
        h[k] = v
    end
    return h
end

-- Records the box's text after a change. now is a time in seconds (GetTime() in game). single: always a
-- step of its own, also for the typing after it (a change made with a button).
function Mixin:record(text, cursor, now, single)
    local current = self.states[self.i]
    if text == current.text then
        return
    end
    local delta = #text - #current.text
    local kind = (single and "single") or (delta < 0 and "delete") or (delta <= 4 and "type") or "paste"
    local atTop = self.i == #self.states
    local groups = kind ~= "paste" and kind ~= "single"
    if atTop and groups and kind == self.lastKind and self.lastTime and now - self.lastTime < GROUP_SECONDS
        and self.i > 1 then
        self.states[self.i] = { text = text, cursor = cursor } -- same group: replace the top
    else
        for j = #self.states, self.i + 1, -1 do -- new typing drops the redo path
            self.states[j] = nil
        end
        self.states[#self.states + 1] = { text = text, cursor = cursor }
        if #self.states > MAX_STEPS then
            table.remove(self.states, 1)
        end
        self.i = #self.states
    end
    self.lastKind, self.lastTime = kind, now
end

function Mixin:canUndo()
    return self.i > 1
end

function Mixin:canRedo()
    return self.i < #self.states
end

-- The state to show, or nil when there is nothing to undo / redo.
function Mixin:undo()
    if self.i <= 1 then
        return nil
    end
    self.i, self.lastKind = self.i - 1, nil
    return { text = self.states[self.i].text, cursor = self.states[self.i].cursor }
end

function Mixin:redo()
    if self.i >= #self.states then
        return nil
    end
    self.i, self.lastKind = self.i + 1, nil
    return { text = self.states[self.i].text, cursor = self.states[self.i].cursor }
end
