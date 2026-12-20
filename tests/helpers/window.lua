-- luacheck: ignore 212/self
-- A fake game screen for specs that open the real window: frames with working anchors, sizes, scale,
-- showing and hiding, and a mouse. It finds crashes and windows out of place, not how things look.
--
--   local env = require("tests.helpers.window").install({ width = 1366, height = 768 })
--   env.settle()   -- deliver OnShow, OnHide, OnSizeChanged and timers, as the game does
local editbox = require("tests.helpers.editbox")
local M = {}

local HORIZONTAL = { LEFT = "LEFT", RIGHT = "RIGHT", TOPLEFT = "LEFT", BOTTOMLEFT = "LEFT", TOPRIGHT = "RIGHT",
    BOTTOMRIGHT = "RIGHT", CENTER = "MIDDLE", TOP = "MIDDLE", BOTTOM = "MIDDLE" }
local VERTICAL = { TOP = "TOP", BOTTOM = "BOTTOM", TOPLEFT = "TOP", TOPRIGHT = "TOP", BOTTOMLEFT = "BOTTOM",
    BOTTOMRIGHT = "BOTTOM", CENTER = "MIDDLE", LEFT = "MIDDLE", RIGHT = "MIDDLE" }

local Region = {}

-- Methods the specs don't care about do nothing; fields the code looks for are nil.
local VERBS = { "^Set", "^Enable", "^Register", "^Unregister", "^Clear", "^Highlight", "^Start", "^Stop", "^Lock",
    "^Unlock", "^Raise" }
local function index(_, key)
    if Region[key] then
        return Region[key]
    end
    for _, verb in ipairs(VERBS) do
        if type(key) == "string" and key:match(verb) then
            return function() end
        end
    end
end

function M.install(screen)
    local edit = editbox.install(false)
    local makeEdit, all = _G.CreateFrame, {}
    local env = { frames = all, mouse = { x = 0, y = 0, down = false }, edit = edit, tooltip = nil }

    local function region(kind, parent, w, h)
        local f = setmetatable({ kind = kind, parent = parent, scripts = {}, hooks = {}, points = {}, w = w or 0,
            h = h or 0, scale = 1, shown = true }, { __index = index })
        all[#all + 1] = f
        return f
    end

    local ui = region("Screen", nil, screen.width, screen.height)
    ui.scale = 768 / screen.height
    _G.UIParent = ui

    function Region:GetParent() return self.parent end
    function Region:SetParent(p) self.parent = p end
    function Region:SetScale(z) self.scale = z end
    function Region:GetEffectiveScale() return self.scale * (self.parent and self.parent:GetEffectiveScale() or 1) end
    function Region:ClearAllPoints() self.points = {} end
    function Region:SetAllPoints(to)
        self.points = { { "TOPLEFT", to or self.parent, "TOPLEFT", 0, 0 },
            { "BOTTOMRIGHT", to or self.parent, "BOTTOMRIGHT", 0, 0 } }
    end
    function Region:SetPoint(point, a, b, c, d)
        local to, toPoint, x, y
        if type(a) == "number" then
            to, toPoint, x, y = self.parent, point, a, b
        elseif a == nil then
            to, toPoint, x, y = self.parent, point, 0, 0
        elseif type(b) == "number" then
            to, toPoint, x, y = a, point, b, c
        else
            to, toPoint, x, y = a, b or point, c or 0, d or 0
        end
        for i, p in ipairs(self.points) do
            if p[1] == point then
                table.remove(self.points, i)
                break
            end
        end
        self.points[#self.points + 1] = { point, to, toPoint, x, y }
    end
    function Region:GetPoint()
        local p = self.points[1]
        return p[1], p[2], p[3], p[4], p[5]
    end
    function Region:SetSize(w, h) self.w, self.h = w, h end
    function Region:SetWidth(w) self.w = w end
    function Region:SetHeight(h) self.h = h end

    -- left, bottom, right, top in real pixels of a 768-high screen.
    local function rect(f, depth)
        depth = depth or 0
        assert(depth < 60, "anchors go round in circles")
        local s = f:GetEffectiveScale()
        if f == ui then
            return 0, 0, f.w * s, f.h * s
        end
        local at = {}
        for _, p in ipairs(f.points) do
            local l, b, r, t = rect(p[2], depth + 1)
            local x = ({ LEFT = l, RIGHT = r, MIDDLE = (l + r) / 2 })[HORIZONTAL[p[3]]] + p[4] * s
            local y = ({ TOP = t, BOTTOM = b, MIDDLE = (t + b) / 2 })[VERTICAL[p[3]]] + p[5] * s
            -- TOP or BOTTOM alone gives only a height; the side middles give both.
            at[HORIZONTAL[p[1]]] = at[HORIZONTAL[p[1]]] or x
            at["v" .. VERTICAL[p[1]]] = at["v" .. VERTICAL[p[1]]] or y
        end
        local function span(low, high, middle, size)
            if low and high then return low, high end
            if low then return low, low + size end
            if high then return high - size, high end
            middle = middle or 0
            return middle - size / 2, middle + size / 2
        end
        local l, r = span(at.LEFT, at.RIGHT, at.MIDDLE, f.w * s)
        local b, t = span(at.vBOTTOM, at.vTOP, at.vMIDDLE, f.h * s)
        return l, b, r, t
    end
    env.rect = rect
    local function side(i) return function(f) return (select(i, rect(f))) / f:GetEffectiveScale() end end
    Region.GetLeft, Region.GetBottom, Region.GetRight, Region.GetTop = side(1), side(2), side(3), side(4)
    function Region:GetWidth() local l, _, r = rect(self) return (r - l) / self:GetEffectiveScale() end
    function Region:GetHeight() local _, b, _, t = rect(self) return (t - b) / self:GetEffectiveScale() end

    function Region:SetScript(name, fn) self.scripts[name] = fn end
    function Region:HookScript(name, fn) -- after the hooks that are there
        local before = self.hooks[name]
        self.hooks[name] = before and function(...)
            before(...)
            fn(...)
        end or fn
    end
    function Region:fire(name, ...)
        if self.scripts[name] then self.scripts[name](self, ...) end
        if self.hooks[name] then self.hooks[name](self, ...) end
    end
    function Region:IsShown() return self.shown end
    function Region:IsVisible() return self.shown and (self.parent == nil or self.parent:IsVisible()) end
    function Region:Show() self.shown = true env.showing() end
    function Region:Hide() self.shown = false env.showing() end
    function Region:SetShown(v) self.shown = v and true or false env.showing() end

    -- Text wraps by a rough letter width, per line of text.
    local function letters(line)
        return #(line:gsub("|T.-|t", "xx"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[\128-\191]", ""))
    end
    function Region:SetAlpha(v) self.alpha = v end
    function Region:SetText(t) self.text = t end
    function Region:SetColorTexture(...) self.filled = { ... } end
    function Region:SetVertexColor(...) self.tint = { ... } end
    function Region:SetGradient(_, from, to) self.gradient = { from, to } end
    function Region:SetTextColor(...) self.colour = { ... } end
    function Region:SetFormattedText(...) self.text = string.format(...) end
    function Region:GetText() return self.text end
    function Region:GetStringWidth()
        local widest = 0
        for line in ((self.text or "") .. "\n"):gmatch("(.-)\n") do widest = math.max(widest, letters(line) * 6) end
        return widest
    end
    Region.GetTextWidth = Region.GetStringWidth
    function Region:GetStringHeight()
        local n, width = 0, self:GetWidth()
        for line in ((self.text or "") .. "\n"):gmatch("(.-)\n") do
            n = n + math.max(1, width > 0 and math.ceil(letters(line) * 6 / width) or 1)
        end
        return n * 13
    end
    function Region:GetFrameLevel() return self.level or (self.parent and self.parent:GetFrameLevel() + 1 or 0) end
    function Region:SetFrameLevel(level) self.level = level end
    function Region:SetChecked(v) self.checked = v end
    function Region:GetChecked() return self.checked end
    function Region:SetEnabled(v) self.disabled = not v end
    function Region:IsEnabled() return not self.disabled end
    function Region:SetScrollChild(child)
        child:ClearAllPoints()
        child:SetPoint("TOPLEFT", self, "TOPLEFT", 0, 0)
    end
    function Region:GetVerticalScroll() return self.scroll or 0 end
    function Region:SetVerticalScroll(v) self.scroll = v end
    function Region:GetVerticalScrollRange() return 0 end
    function Region:CreateTexture() return region("Texture", self) end
    function Region:CreateFontString() return region("FontString", self) end
    function Region:CreateLine() return region("Line", self) end
    function Region:SetStartPoint(_, _, x, y) self.from = { x, y } end
    function Region:SetEndPoint(_, _, x, y) self.to = { x, y } end

    _G.CreateFrame = function(kind, name, parent, template)
        local f
        if kind == "EditBox" then
            f = makeEdit(kind)
            local raw = getmetatable(f)
            raw.__index = index
            for key, value in pairs(region(kind, parent)) do
                if f[key] == nil or key == "parent" then rawset(f, key, value) end
            end
            f.scripts, f.hooks, f.HookScript, f.SetScript = f.scripts or {}, {}, nil, nil
            all[#all] = f
        else
            f = region(kind, parent)
        end
        if name then _G[name] = f end
        rawset(f, "template", template)
        return f
    end

    -- OnShow and OnHide come at once, OnSizeChanged and timers with settle().
    function env.showing()
        for _, f in ipairs(all) do
            local visible = f:IsVisible()
            if f.wasVisible == nil then f.wasVisible = true end
            if visible ~= f.wasVisible then
                f.wasVisible = visible
                f:fire(visible and "OnShow" or "OnHide")
            end
        end
    end
    function env.settle()
        for _ = 1, 20 do
            local changed = false
            for _, f in ipairs(all) do
                if f.scripts.OnSizeChanged and #f.points > 0 then
                    local w, h = f:GetWidth(), f:GetHeight()
                    if w ~= f.lastW or h ~= f.lastH then
                        f.lastW, f.lastH, changed = w, h, true
                        f:fire("OnSizeChanged", w, h)
                    end
                end
            end
            edit.tick()
            if not changed then return end
        end
        error("sizes never settle")
    end

    -- The mouse, at a point of a frame (in real pixels).
    _G.GetCursorPosition = function() return env.mouse.x, env.mouse.y end
    _G.IsMouseButtonDown = function() return env.mouse.down end
    function env.press(f, x, y)
        local l, b, r, t = rect(f)
        env.mouse = { x = x or (l + r) / 2, y = y or (b + t) / 2, down = true }
        f:fire("OnMouseDown", "LeftButton")
    end
    function env.release(f)
        env.mouse.down = false
        f:fire("OnMouseUp", "LeftButton")
    end
    function env.click(f)
        assert(not f.disabled, "that button is disabled")
        if f.scripts.OnMouseDown or f.hooks.OnMouseDown then
            env.press(f)
            env.release(f)
        end
        f:fire("OnClick", "LeftButton")
        env.settle()
    end

    _G.GetCursorInfo = function() end -- nothing on the cursor
    _G.ClearCursor = function() end
    _G.UISpecialFrames = {}
    _G.GetPhysicalScreenSize = function() return screen.pixelsWide or 2560, screen.pixelsHigh or 1440 end
    _G.CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
    _G.UnitName = function() return "Tester" end
    _G.GetRealmName = function() return "Realm" end
    _G.ChatFontNormal = {}
    _G.GameTooltip = { SetOwner = function() end, Show = function() end, Hide = function() env.tooltip = nil end,
        SetText = function(_, text) env.tooltip = text end,
        AddLine = function(_, text) env.tooltip = env.tooltip .. "\n" .. text end }
    return env
end

return M
