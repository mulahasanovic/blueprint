-- A fake multi-line EditBox for specs of UI/CodeView/, behaving as measured in game (#41): cursor
-- positions are byte offsets that count colour codes, a cursor set inside a code snaps past it,
-- GetText returns the codes, and a typed | arrives as ||.
local M = {}

local function snap(text, p)
    local i = 1
    while i <= #text do
        local pair, length = text:sub(i, i + 1), 1
        if pair == "|c" then
            length = 10
        elseif pair == "|r" or pair == "||" then
            length = 2
        end
        if p > i - 1 and p < i - 1 + length then
            return i - 1 + length
        end
        i = i + length
    end
    return math.max(0, math.min(p, #text))
end

-- Any other frame method (SetPoint, SetWidth, ...) does nothing.
local frame
function frame()
    local f = { scripts = {} }
    function f:SetScript(name, fn) self.scripts[name] = fn end
    function f:HookScript(name, fn) -- after what's there
        local before = self.scripts[name]
        self.scripts[name] = before and function(...)
            before(...)
            fn(...)
        end or fn
    end
    f.CreateFontString = function() return frame() end
    return setmetatable(f, { __index = function() return function() end end })
end
M.frame = frame

-- deferred: report SetText's OnTextChanged on env.tick() instead of at once.
function M.install(deferred)
    local env = { ctrl = false, shift = false, timers = {}, now = 0, setTexts = 0 }

    local function fire(box, name, ...)
        if box.scripts[name] then
            box.scripts[name](box, ...)
        end
        local hooks = rawget(box, "hooks")
        if hooks and hooks[name] then
            hooks[name](box, ...)
        end
    end

    local function editBox()
        local b = frame()
        b.text, b.pos = "", 0
        function b:GetText() return self.text end
        function b:GetCursorPosition() return self.pos end
        function b:SetCursorPosition(p)
            self.pos = snap(self.text, p)
            fire(self, "OnCursorChanged")
        end
        function b:HighlightText(s, e) self.marked = self.text:sub((s or 0) + 1, e) end
        function b:HasFocus() return self.focus == true end
        function b:ClearFocus()
            if self.focus then
                self.focus = false
                fire(self, "OnEditFocusLost")
            end
        end
        function b:SetFocus() -- only one box has the keyboard
            if env.box ~= self then
                env.box:ClearFocus()
                env.box = self
            end
            self.focus = true
            fire(self, "OnEditFocusGained")
        end
        b.IsInIMECompositionMode = function() return env.composing == true end
        function b:SetText(text)
            env.setTexts = env.setTexts + 1
            self.text, self.pos = text, #text
            if deferred then
                env.timers[#env.timers + 1] = function() fire(self, "OnTextChanged", false) end
            else
                fire(self, "OnTextChanged", false)
            end
        end
        return b
    end

    _G.CreateFrame = function(kind)
        if kind == "EditBox" then
            env.box = editBox()
            return env.box
        end
        return frame()
    end
    _G.IsControlKeyDown = function() return env.ctrl end
    _G.IsShiftKeyDown = function() return env.shift end
    _G.GetTime = function() return env.now end
    _G.C_Timer = { After = function(_, fn) env.timers[#env.timers + 1] = fn end }

    function env.tick()
        local due = env.timers
        env.timers = {}
        for _, fn in ipairs(due) do
            fn()
        end
    end

    -- Player input. type() and cut() edit the raw text, codes included, as the game does.
    function env.type(text)
        local b = env.box
        text = text:gsub("|", "||")
        b.text = b.text:sub(1, b.pos) .. text .. b.text:sub(b.pos + 1)
        b.pos = b.pos + #text
        env.now = env.now + 0.1
        fire(b, "OnTextChanged", true)
    end
    function env.cut(from, to) -- raw offsets
        local b = env.box
        b.text, b.pos = b.text:sub(1, from) .. b.text:sub(to + 1), from
        env.now = env.now + 0.1
        fire(b, "OnTextChanged", true)
    end
    function env.click(at) -- raw offset
        fire(env.box, "OnMouseDown", "LeftButton")
        env.box:SetCursorPosition(at)
    end
    function env.blur()
        env.box.focus = false
        fire(env.box, "OnEditFocusLost")
    end
    function env.key(key)
        fire(env.box, "OnKeyDown", key)
        env.tick()
        fire(env.box, "OnKeyUp", key)
        env.tick()
    end
    return env
end

return M
