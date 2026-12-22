-- The edit panel (#69): opens next to a block of the graph and changes the macro with every click. What
-- it offers comes from Content.lua; every change goes through Macro/Edits.lua as one undo step of the code
-- box, and never past the character limit. It stays inside the window the graph is in.
local _, ns = ...
ns.UI = ns.UI or {}
local UI = ns.UI

local EditPanel = {}
UI.EditPanel = EditPanel

local WIDTH, PAD, TOP = 268, 10, 30
local INNER = WIDTH - 2 * PAD - 14 -- room for the scroll bar
local MARGIN, TITLE_BAR = 6, 26 -- what stays free of the window around it
local CHOICE_HEIGHT, GAP = 20, 4
local SEARCH_HEIGHT, LIST_MAX = 28, 400 -- the search box above the spells, and how tall the panel gets with it

local Panel = {}

---------------------------------------------------------------- reused widgets

local function choiceButton(parent)
    local b = CreateFrame("Button", nil, parent)
    b.edge = b:CreateTexture(nil, "BACKGROUND", nil, -2)
    b.edge:SetAllPoints()
    b.body = b:CreateTexture(nil, "BACKGROUND", nil, -1)
    b.body:SetPoint("TOPLEFT", 1, -1)
    b.body:SetPoint("BOTTOMRIGHT", -1, 1)
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.label:SetPoint("CENTER")
    UI.Theme.words(b.label, "text")
    b.label:SetWordWrap(false)
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    return b
end

-- A line of the spell list: icon and name.
local function spellButton(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(INNER, CHOICE_HEIGHT)
    b.lit = b:CreateTexture(nil, "BACKGROUND")
    b.lit:SetAllPoints()
    UI.Theme.fill(b.lit, "choiceOn")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(16, 16)
    b.icon:SetPoint("LEFT", 2, 0)
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.label:SetPoint("LEFT", 24, 0)
    UI.Theme.words(b.label, "text")
    b.label:SetWidth(INNER - 26)
    b.label:SetJustifyH("LEFT")
    b.label:SetWordWrap(false)
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    return b
end

local MAKE = {
    texts = function(parent)
        local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(true)
        return fs
    end,
    choices = choiceButton,
    spells = spellButton,
    buttons = function(parent)
        local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        b:SetHeight(20)
        return b
    end,
    crosses = function(parent)
        local b = CreateFrame("Button", nil, parent, "UIPanelCloseButton")
        b:SetSize(20, 20)
        return b
    end,
}

function Panel:take(kind)
    local pool = self.pools[kind]
    pool.used = pool.used + 1
    if not pool[pool.used] then
        pool[pool.used] = MAKE[kind](self.child)
    end
    local w = pool[pool.used]
    w:ClearAllPoints()
    w:Show()
    return w
end

---------------------------------------------------------------- drawing

function Panel:at(widget, x, y)
    widget:SetPoint("TOPLEFT", self.child, "TOPLEFT", x, -y)
end

function Panel:text(text, y, colour, width)
    local fs = self:take("texts")
    self:at(fs, 0, y)
    fs:SetWidth(width or INNER)
    fs:SetText(text)
    fs:SetTextColor(UI.Theme.rgba(colour))
    return y + fs:GetStringHeight()
end

function Panel:choice(data)
    local b = self:take("choices")
    b.label:SetWidth(0) -- as wide as its text
    b.label:SetText(data.text)
    b.edge:SetColorTexture(UI.Theme.rgba(data.on and "choiceOnEdge" or "choiceEdge"))
    b.body:SetColorTexture(UI.Theme.rgba(data.on and "choiceOn" or "choice"))
    b:SetScript("OnClick", function() self:act(data.action) end)
    return b, b.label:GetStringWidth() + 14
end

-- One way to draw each kind of item. Each returns the y below it.
local DRAW = {}

function DRAW.heading(self, item, y)
    return self:text(item.text, y + 6, "label") + 3
end

function DRAW.text(self, item, y)
    return self:text(item.text, y, item.colour or "text") + 6
end

function DRAW.row(self, item, y)
    local cross = self:take("crosses")
    cross:SetScript("OnClick", function() self:act(item.remove) end)
    if item.text then
        local below = self:text(item.text, y + 3, "text", INNER - 24)
        self:at(cross, INNER - 20, y)
        y = math.max(below + 3, y + CHOICE_HEIGHT + 2)
        if #item.buttons == 0 then
            return y
        end
    else
        self:at(cross, INNER - 20, y)
    end
    local width = (INNER - 22) / #item.buttons
    for i, data in ipairs(item.buttons) do
        local b = self:choice(data)
        self:at(b, (i - 1) * width, y)
        b:SetSize(width, CHOICE_HEIGHT)
        b.label:SetWidth(width - 6) -- a longer translation is cut off rather than covering its neighbour
    end
    return y + CHOICE_HEIGHT + GAP
end

function DRAW.choices(self, item, y)
    local x = 0
    for _, data in ipairs(item.buttons) do
        local b, width = self:choice(data)
        width = math.min(width, INNER)
        if x > 0 and x + width > INNER then
            x, y = 0, y + CHOICE_HEIGHT + GAP
        end
        self:at(b, x, y)
        b:SetSize(width, CHOICE_HEIGHT)
        x = x + width + GAP
    end
    return y + CHOICE_HEIGHT + GAP
end

function DRAW.buttons(self, item, y)
    local x = 0
    for _, data in ipairs(item.buttons) do
        local b = self:take("buttons")
        b:SetText(data.text)
        b:SetWidth(math.min(INNER, b:GetTextWidth() + 24))
        b:SetEnabled(not data.disabled)
        if x > 0 and x + b:GetWidth() > INNER then
            x, y = 0, y + 24
        end
        b:SetScript("OnClick", function() self:act(data.action) end)
        self:at(b, x, y)
        x = x + b:GetWidth() + GAP
    end
    return y + 24
end

function DRAW.spell(self, item, y)
    local b = self:take("spells")
    b.label:SetText(item.text)
    b.icon:SetShown(item.icon ~= nil)
    b.icon:SetTexture(item.icon)
    b.lit:SetShown(item.on)
    b:UnlockHighlight()
    b:SetScript("OnClick", function() self:act(item.action) end)
    self:at(b, 0, y)
    self.lines[#self.lines + 1] = { button = b, action = item.action, y = y }
    return y + CHOICE_HEIGHT
end

-- The search box is above the scrolling part, so it stays in sight.
function Panel:showSearch(hint)
    local search = self.search
    self.top = TOP + (hint and SEARCH_HEIGHT or 0)
    self.scroll:SetPoint("TOPLEFT", PAD, -self.top)
    if not hint then
        search:ClearFocus()
    end
    search:SetShown(hint ~= nil)
    if hint and search.Instructions then
        search.Instructions:SetText(hint)
    end
end

function Panel:draw()
    self.state.spells, self.state.advanced = self.spells, self.opts.advanced()
    local content = UI.EditContent.of(self.opts.doc(), self.id, self.state)
    if not content then
        self:close()
        return
    end
    for _, pool in pairs(self.pools) do
        pool.used = 0
    end
    self.title:SetText(content.title)
    self:showSearch(content.search)
    self.enter, self.content, self.lines, self.keys.at = content.enter, content, {}, nil
    local y = 0
    for _, item in ipairs(content.items) do
        y = DRAW[item.kind](self, item, y)
    end
    for _, pool in pairs(self.pools) do
        for i = pool.used + 1, #pool do
            pool[i]:Hide()
        end
    end
    self.height = y
    self.child:SetSize(INNER, math.max(1, y))
    self:place()
    local scroll = self.scroll -- shorter than before: don't stay below its end
    scroll:SetVerticalScroll(math.min(scroll:GetVerticalScroll(), math.max(0, y - scroll:GetHeight())))
end

-- The line of the list the arrow keys are at looks as if you point at it.
function Panel:mark(at)
    for i, line in ipairs(self.lines) do
        if i == at then
            line.button:LockHighlight()
            UI.ListKeys.reveal(self.scroll, line.y, CHOICE_HEIGHT)
        else
            line.button:UnlockHighlight()
        end
    end
end

-- Next to its block, inside the window the graph is in now. Also called when the graph moves.
function Panel:place()
    local frame = self.frame
    if not self.id then
        return
    end
    local window, block = self.opts.window(), self.opts.block(self.id)
    if not block then
        return
    end
    if frame:GetParent() ~= window then
        frame:SetParent(window)
        frame:SetFrameStrata("HIGH") -- above both windows, below questions and previews
    end
    local scale = block:GetEffectiveScale() / window:GetEffectiveScale()
    local bounds = { x = MARGIN, y = TITLE_BAR, w = window:GetWidth() - 2 * MARGIN,
        h = window:GetHeight() - TITLE_BAR - MARGIN }
    local height = math.min(self.height + self.top + PAD, bounds.h, self.search:IsShown() and LIST_MAX or bounds.h)
    local x, y = UI.Room.beside(bounds, { x = (block:GetLeft() or 0) * scale - (window:GetLeft() or 0),
        y = (window:GetTop() or 0) - (block:GetTop() or 0) * scale, w = block:GetWidth() * scale,
        h = block:GetHeight() * scale }, WIDTH, height)
    frame:SetSize(WIDTH, height)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", window, "TOPLEFT", x, -y)
end

---------------------------------------------------------------- what its buttons do

-- Makes an edit as one undo step, or says why not.
function Panel:edit(action)
    local doc, code = self.opts.doc(), self.opts.code()
    local edits, reason = ns.Macro.Edits[action.edit](doc.result, action.id, action.value)
    local text = edits and ns.Macro.Compiler.apply(doc.text, edits)
    if not text then
        ns.Error(("The edit panel couldn't do %s on %s: %s"):format(action.edit, action.id, tostring(reason)))
        return
    end
    local before = self.state
    local same = action.edit:match("^move") or action.edit == "repeatStep" or action.edit == "setReset"
    self.state = { conditions = not same or before.conditions } -- an edited option stays on its conditions
    local count = ns.Macro.Compiler.charCount(text)
    if count > doc.limit and count > doc.count then
        self.state = before -- still there to try something else
        self.state.refused, self.state.picking = count, nil
        self.scroll:SetVerticalScroll(0) -- where it says so
    elseif text ~= doc.text then
        local id = self.id
        self.editing = true
        securecallfunction(code.replace, code, text, edits[1].s - 1 + #edits[1].replacement)
        self.editing = false
        if before.picking then
            self.scroll:SetVerticalScroll(0) -- the list is gone: show the new condition
        end
        local stays
        self.id, stays = UI.EditContent.next(doc, id, action, edits)
        if self.id then
            self.opts.pick(self.id)
        end
        if stays and action.edit == "addStep" then -- and the next one
            self:step({})
            return
        end
        if not stays then
            self:close()
            return
        end
    elseif action.edit == "setAction" or action.edit == "setStep" then -- the same spell again
        self:close()
        return
    end
    if self.id then
        self:draw()
    else
        self:close()
    end
end

function Panel:act(action)
    UI.Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
    if action.edit then
        self:edit(action)
    elseif action.pick then
        self.state = { picking = true, conditions = true }
        self.scroll:SetVerticalScroll(0)
        self:draw()
    elseif action.ask then
        self:step({ asking = action.ask, draft = action.draft, conditions = true })
    elseif action.open then
        self.id = action.open
        self:step({})
    elseif action.seconds then
        self:step({ seconds = true })
    elseif action.advanced then
        self.opts.setAdvanced(true)
    elseif action.draft or action.command then
        self:step({ draft = action.draft, naming = action.naming, command = action.command })
    elseif action.conditions then
        self.state = { conditions = true }
        self:draw()
    elseif action.code then
        self:close()
        self.opts.code():focus()
        self.opts.code():setCaret(action.code)
    elseif action.shorten then
        self:close()
        self.opts.shorten()
    end
end

---------------------------------------------------------------- what the window calls

-- Shows the panel in another state, with an empty search box that's ready to type in.
function Panel:step(state)
    self.state = state
    self.scroll:SetVerticalScroll(0)
    self.search:SetText("")
    self:draw()
    if self.search:IsShown() then
        self.search:SetFocus()
    end
end

-- id: the node of the block that was clicked, or a "+" button's. state: what to start with, as in
-- Content.lua, e.g. { picking = true }.
function Panel:open(id, state)
    self.id, self.state, self.spells, self.isOpen = id, {}, self.opts.spells(), true
    self.frame:Show()
    self:step(state or {})
end

-- What's offered changed (Simple or Advanced).
function Panel:refresh()
    if self.id then
        self:draw()
    end
end

-- Something was typed in the search box.
function Panel:find(query)
    if self.id and query ~= (self.state.query or "") then
        self.state.query, self.state.refused = query, nil
        self.scroll:SetVerticalScroll(0)
        self:draw()
    end
end

-- A spell or item was Shift-clicked while typing in the search box: picks it, as from the list.
function Panel:link(entry)
    local content = self.content
    if not content.pick and not content.asksSpell then
        return
    end
    local isSpell = entry and (entry.passive or entry.command == "/cast")
    if content.asksSpell and isSpell then -- [known:Renew]: the name is enough, and passives count
        self.search:SetText((entry.name:gsub("%b()$", "")))
        return
    end
    local problem = UI.Drops.problem(entry)
    local action = not problem and content.pick and content.pick(entry)
    if action then
        self:act(action)
    else
        self.opts.refuse(problem or ns.L.UI_DROP_NOT_HERE:format(entry.name))
    end
end

-- Returns whether it was open.
function Panel:close()
    local open = self.isOpen == true
    self.isOpen = false
    self.id = nil
    self.search:ClearFocus()
    self.frame:Hide()
    if open then
        self.opts.onClose()
    end
    return open
end

-- The macro changed. Not by the panel: it may be about something that's gone.
function Panel:changed()
    if not self.editing then
        self:close()
    end
end

-- opts: doc() and code() return the document and the code view; window() the window the graph is in;
-- block(id) the widget of a node's block; pick(id) selects a node in the code and the graph; spells() the
-- player's spells; shorten() opens the Shorten preview; onClose() runs after it closed; refuse(text) says why a
-- Shift-clicked spell can't be used.
function EditPanel.build(parent, opts)
    local frame = CreateFrame("Frame", nil, parent)
    frame:Hide()
    frame:SetFrameStrata("HIGH")
    frame:EnableMouse(true)
    frame:EnableMouseWheel(true) -- or the wheel would move the graph behind it
    frame:SetSize(WIDTH, 100)
    local edge = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    edge:SetAllPoints()
    UI.Theme.fill(edge, "edge")
    local body = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
    body:SetPoint("TOPLEFT", 1, -1)
    body:SetPoint("BOTTOMRIGHT", -1, 1)
    UI.Theme.fill(body, "panel")
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", PAD, -9)
    title:SetPoint("RIGHT", frame, "TOPRIGHT", -26, -9 - 6) -- clear of the X
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false) -- a long spell name ends in ...
    local scroll = UI.ScrollFrame(frame)
    scroll:SetPoint("TOPLEFT", PAD, -TOP)
    scroll:SetPoint("BOTTOMRIGHT", -PAD - 14, PAD)
    UI.AutoHideScrollBar(scroll)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(INNER, 1)
    scroll:SetScrollChild(child)

    local panel = { frame = frame, scroll = scroll, child = child, title = title, opts = opts, state = {}, lines = {},
        pools = { texts = { used = 0 }, choices = { used = 0 }, buttons = { used = 0 }, crosses = { used = 0 },
            spells = { used = 0 } } }
    for k, v in pairs(Panel) do
        panel[k] = v
    end
    local ok, search = pcall(CreateFrame, "EditBox", nil, frame, "SearchBoxTemplate")
    if not ok then
        search = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    end
    search:SetSize(INNER, 20)
    search:SetPoint("TOPLEFT", PAD + 6, -TOP)
    search:SetAutoFocus(false)
    panel.keys = UI.ListKeys.attach(search, {
        count = function() return #panel.lines end,
        show = function(at) panel:mark(at) end,
        pick = function(at) panel:act(panel.lines[at].action) end,
        enter = function()
            if panel.enter then
                panel:act(panel.enter)
            end
        end,
    })
    search:HookScript("OnTextChanged", function(self) panel:find(self:GetText()) end)
    search:SetScript("OnEscapePressed", function(self) -- first the search, then the panel
        if self:GetText() ~= "" then
            self:SetText("")
        else
            panel:close()
        end
    end)
    UI.Drops.watchLinks(function() return search:IsVisible() and search:HasFocus() end,
        function(entry) panel:link(entry) end)
    search:Hide()
    panel.search, panel.top = search, TOP
    local x = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    x:SetSize(22, 22)
    x:SetPoint("TOPRIGHT", -2, -2)
    x:SetScript("OnClick", function() panel:close() end)
    frame:SetScript("OnHide", function() panel:close() end) -- Escape, or the window around it closed
    UI.EscapeFirst(frame)
    return panel
end
