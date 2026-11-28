-- The main window (map #25, layout D from #27): your macros along the top, Save / Save as new and
-- the counter, a row of toggleable panes (Code, What it does), and the Problems strip.
-- The macro row (#32), saving (#33), linked explanation (#30) and diagnostics (#31) fill in later;
-- this file builds the shell they plug into. Docs: docs/research/forever-ui.md.
local _, ns = ...
local L = ns.L
ns.UI = ns.UI or {}
local UI = ns.UI

local WIDTH, HEIGHT = 860, 756
local MACRO_ROW_HEIGHT = 32 + 10 + (8 + 2 * 46) + 10 -- tabs, inset, exactly two rows of 15 slots (#32)
local PROBLEMS_HEIGHT = 110
-- Layout v2 (map #25): the code box is always on top; below it, a row of panes. In M2 the row has
-- one pane, so there are no checkboxes; the M4 graph becomes one more id and brings them back.
local CODE_HEIGHT = 140 -- about 8 lines of ChatFontNormal: a full 255-character macro
local PANE_IDS = { "explain" }
local PANE_TITLES = { explain = "UI_PANE_EXPLAIN", graph = "UI_PANE_GRAPH" }

local frame, doc, panes
local setTitle -- defined with the window
local widgets = {}

---------------------------------------------------------------- small helpers

-- A scroll frame with the modern thin bar Blizzard's macro window uses (ScrollFrameTemplate), or
-- the older template where it is missing (found in game: ours looked different from native).
function UI.ScrollFrame(parent)
    local ok, scroll = pcall(CreateFrame, "ScrollFrame", nil, parent, "ScrollFrameTemplate")
    if not ok then
        scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    end
    return scroll
end

-- Plays one of Blizzard's interface sounds, as the native macro window does (Blizzard_MacroUI).
function UI.Sound(name)
    if PlaySound and SOUNDKIT and SOUNDKIT[name] then
        PlaySound(SOUNDKIT[name])
    end
end

-- Escape closes an overlay panel (icon picker, Shorten preview) before the window behind it. That
-- needs the panel to take keyboard input, which WoW only allows out of combat; in combat Escape
-- closes the window and the panel together. Every other key passes through, so movement keys are
-- never swallowed.
-- keys (optional): more keys the panel takes while shown, e.g. { ENTER = fn } (the Delete popup).
function UI.EscapeFirst(panel, keys)
    panel:HookScript("OnShow", function(self)
        if not InCombatLockdown() then
            self:EnableKeyboard(true)
            self:SetPropagateKeyboardInput(true)
        end
    end)
    panel:HookScript("OnHide", function(self)
        if not InCombatLockdown() then
            self:EnableKeyboard(false)
        end
    end)
    panel:SetScript("OnKeyDown", function(self, key)
        if InCombatLockdown() then
            return
        end
        if key == "ESCAPE" then
            self:SetPropagateKeyboardInput(false)
            self:Hide()
        elseif keys and keys[key] then
            self:SetPropagateKeyboardInput(false)
            keys[key]()
        else
            self:SetPropagateKeyboardInput(true)
        end
    end)
end

-- Shows a scroll frame's bar only when its content is taller than the frame (found in game: empty
-- bars on every box looked broken).
function UI.AutoHideScrollBar(scroll)
    local bar = scroll.ScrollBar
    if not bar then
        return
    end
    bar:Hide()
    scroll:HookScript("OnScrollRangeChanged", function(_, _, yRange)
        bar:SetShown((yRange or 0) > 0.5)
    end)
end

-- The one named frame (CLAUDE.md → Conventions): Escape closes it through UISpecialFrames.
local FRAME_NAME = "BlueprintMacroFrame"

local function create(kind, parent, template, fallback, name)
    if template then
        local ok, f = pcall(CreateFrame, kind, name, parent, template)
        if ok then
            return f
        end
    end
    return CreateFrame(kind, name, parent, fallback)
end

-- Sizes a button to its text (at least 90 wide).
local function fit(b)
    b:SetWidth(math.max(90, b:GetTextWidth() + 30))
end

local function button(parent, text, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetText(text)
    b:SetHeight(22)
    fit(b)
    b:SetScript("OnClick", onClick)
    return b
end

-- A scroll frame whose child keeps the scroll frame's width (for wrapping text).
local function scrolling(parent)
    local scroll = UI.ScrollFrame(parent)
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -28, 6)
    UI.AutoHideScrollBar(scroll)
    return scroll
end

---------------------------------------------------------------- panes

local function buildCodePane(pane)
    local scroll = scrolling(pane)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject(ChatFontNormal)
    edit:SetMaxLetters(0) -- no limit: a long paste must arrive whole so Shorten can help (#26)
    edit:SetScript("OnEscapePressed", edit.ClearFocus)
    edit:SetScript("OnEditFocusLost", function()
        widgets.pinned = false
    end)
    edit:SetScript("OnTextChanged", function(self, userInput)
        widgets.caret = self:GetCursorPosition() -- a paste with Ctrl held moves it too
        -- Typing and pasting; undo, redo and opening a macro use SetText. WoW's own word delete is
        -- left out: ours replaces it as one step (onCodeKey).
        if userInput and not widgets.wordDelete then
            widgets.history:record(self:GetText(), self:GetCursorPosition(), GetTime())
        end
        doc:setText(self:GetText())
        widgets.hint:SetShown(self:GetText() == "")
    end)
    scroll:SetScrollChild(edit)
    scroll:SetScript("OnSizeChanged", function(_, w)
        edit:SetWidth(w)
    end)
    widgets.history = UI.History.new("")
    edit:SetScript("OnKeyDown", function(self, key)
        widgets.onCodeKey(self, key)
    end)
    edit:SetScript("OnKeyUp", function(_, key)
        local apply = widgets.pendingCaret
        if apply and key == widgets.pendingKey then
            widgets.pendingCaret = nil
            apply()
            C_Timer.After(0, function()
                apply()
                widgets.wordDelete = nil
            end)
        end
    end)
    -- Our own copy of the caret for word jumps: clicks, typing and plain arrows update it; WoW's own
    -- Ctrl+arrow move (with Ctrl held) does not.
    edit:SetScript("OnCursorChanged", function(self)
        if not IsControlKeyDown() then
            widgets.caret = self:GetCursorPosition()
        end
    end)
    -- Clicking anywhere in the code area starts typing, at the end of the text (user: only the lines
    -- with text took clicks, because the box is only as tall as its text).
    local function typeAtEnd()
        if not edit:HasFocus() then
            edit:SetFocus()
            edit:SetCursorPosition(#edit:GetText())
        end
    end
    pane:EnableMouse(true)
    pane:SetScript("OnMouseDown", typeAtEnd)
    scroll:EnableMouse(true)
    scroll:SetScript("OnMouseDown", typeAtEnd)
    -- Shift+Tab goes back to the name (Tab from the name comes here).
    edit:SetScript("OnTabPressed", function()
        if IsShiftKeyDown() then
            widgets.nameBox:SetFocus()
            widgets.nameBox:HighlightText()
        end
    end)

    local hint = pane:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    hint:SetPoint("TOPLEFT", 10, -10)
    hint:SetText(L.UI_PASTE_HINT)
    widgets.hint, widgets.edit = hint, edit
end

-- Typing shortcuts WoW's EditBox lacks (found in game): Ctrl+Left/Right jump by word,
-- Ctrl+Shift+Left/Right select by word, Ctrl+Backspace/Delete delete a word, Ctrl+Z undo,
-- Ctrl+Y or Ctrl+Shift+Z redo.
-- The key arrives before WoW's own handling, so the cursor is set on the next frame.
function widgets.onCodeKey(edit, key)
    local ctrl, shift = IsControlKeyDown(), IsShiftKeyDown()
    local arrow = key == "LEFT" or key == "RIGHT"
    local selected = widgets.selectAnchor -- a word selection made with Ctrl+Shift+arrows
    widgets.wordDelete = nil
    if not (ctrl and shift and arrow) then
        widgets.selectAnchor = nil
    end
    if not ctrl then
        return
    end
    if key == "S" then -- Ctrl+S saves, as in editors (WoW buttons can't hold keyboard focus for Tab)
        widgets.saveMacro()
        return
    end
    if arrow then
        -- WoW moves the caret itself before this runs (found in game: it snapped back to # and =),
        -- so use the position we tracked, not GetCursorPosition().
        local text = edit:GetText()
        local pos = math.min(widgets.caret or edit:GetCursorPosition(), #text)
        local target = key == "LEFT" and UI.TextNav.wordLeft(text, pos) or UI.TextNav.wordRight(text, pos)
        local anchor
        if shift then
            widgets.selectAnchor = widgets.selectAnchor or pos
            anchor = widgets.selectAnchor
        end
        widgets.caret = target
        local function apply()
            edit:SetCursorPosition(target)
            widgets.caret = target
            if anchor then
                edit:HighlightText(math.min(anchor, target), math.max(anchor, target))
            end
        end
        -- WoW may apply its own Ctrl+arrow move late, on key-up (found in game: the caret still
        -- stuck on some characters), so our position is applied now and again after the key-up.
        widgets.pendingCaret, widgets.pendingKey = apply, key
        C_Timer.After(0, apply)
    elseif key == "BACKSPACE" or key == "DELETE" then
        -- WoW's own word delete crosses line breaks (found in game), so ours replaces its result,
        -- computed from the text as it was when the key went down; again after the key-up, like the
        -- jumps above. One undoable step, through replaceText.
        local text = edit:GetText()
        local pos = math.min(widgets.caret or edit:GetCursorPosition(), #text)
        local N = UI.TextNav
        local result, cursor
        if selected and selected ~= pos then -- a selection goes as a whole
            local from, to = math.min(selected, pos), math.max(selected, pos)
            result, cursor = text:sub(1, from) .. text:sub(to + 1), from
        elseif key == "BACKSPACE" then
            result, cursor = N.deleteWordLeft(text, pos)
        else
            result, cursor = N.deleteWordRight(text, pos)
        end
        local function apply()
            if edit:GetText() ~= result then
                widgets.replaceText(result, cursor)
            else
                edit:SetCursorPosition(cursor)
                widgets.caret = cursor
            end
        end
        widgets.wordDelete = true
        widgets.pendingCaret, widgets.pendingKey = apply, key
        C_Timer.After(0, apply)
    elseif key == "Z" or key == "Y" then
        local state
        if key == "Y" or shift then
            state = widgets.history:redo()
        else
            state = widgets.history:undo()
        end
        if state then
            C_Timer.After(0, function()
                edit:SetText(state.text)
                edit:SetCursorPosition(state.cursor)
                widgets.caret = state.cursor
            end)
        end
    end
end

---------------------------------------------------------------- macro actions (#33)

local function tell(text)
    widgets.status:SetText(text or "")
end

-- Puts a stored macro into the window (from the grid, after Save, or for Revert).
function widgets.load(entry)
    UI.open = { tab = entry.tab, name = entry.name, body = entry.body or "", icon = entry.icon }
    UI.pendingIcon = nil
    widgets.macroBar.selected = entry.name
    widgets.nameBox:SetText(entry.name)
    widgets.edit:SetText(entry.body or "")
    widgets.history = UI.History.new(entry.body or "") -- each macro starts a fresh history
    tell("")
    widgets.updateActions()
end

function widgets.newMacro()
    UI.open = nil
    UI.pendingIcon = nil
    widgets.macroBar.selected = nil
    widgets.macroBar:refresh()
    widgets.nameBox:SetText("")
    widgets.edit:SetText("")
    widgets.history = UI.History.new("")
    tell("")
    widgets.nameBox:SetFocus()
    widgets.updateActions()
end

function widgets.saveMacro()
    UI.Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
    local open = UI.open
    local tab = open and open.tab or widgets.macroBar.tab
    local body, icon = widgets.edit:GetText(), UI.pendingIcon or (open and open.icon) or UI.MacroStore.QUESTION_MARK
    local pendingIcon = UI.pendingIcon
    -- Marks the window as saved: now, or after combat for a queued save.
    local function saved(result)
        UI.open = { tab = tab, name = result.name, body = body, icon = icon }
        if UI.pendingIcon == pendingIcon then
            UI.pendingIcon = nil
        end
        widgets.macroBar.tab, widgets.macroBar.selected = tab, result.name
        widgets.macroBar:refresh()
        tell(L.UI_SAVED:format(result.name))
        widgets.updateActions()
    end
    local result = UI.MacroStore.save({ tab = tab, original = open and open.name,
        name = widgets.nameBox:GetText(), body = body, icon = pendingIcon }, function(later)
        if later.status == "saved" then
            ns.Print(L.UI_SAVED:format(later.name))
            saved(later)
        end
    end)
    if result.status == "saved" then
        saved(result)
    elseif result.status == "queued" then
        tell(L.UI_QUEUED)
    else
        tell(L["UI_ERR_" .. result.code])
    end
    widgets.updateActions()
end

function widgets.revertMacro()
    UI.Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
    local open = UI.open
    local entry = open and UI.MacroList.find(open.tab, open.name)
    if entry then
        widgets.load(entry)
    elseif open then
        tell(L.UI_ERR_macroGone)
    end
end

-- Delete needs a second click within a few seconds (no shared Blizzard popup, research #26).
function widgets.deleteMacro()
    local open = UI.open
    if not open then
        return
    end
    widgets.confirm.ask(L.UI_DELETE_ASK:format(open.name), function()
        widgets.doDelete(open)
    end)
end

function widgets.doDelete(open)
    local result = UI.MacroStore.delete(open.tab, open.name, function(later)
        if later.status == "deleted" then -- queued in combat, done now
            ns.Print(L.UI_DELETED:format(later.name))
            if UI.open and UI.open.tab == open.tab and UI.open.name == later.name then
                widgets.newMacro()
            end
        end
    end)
    if result.status == "deleted" then
        widgets.newMacro()
        tell(L.UI_DELETED:format(result.name))
    elseif result.status == "queued" then
        tell(L.UI_QUEUED)
    else
        tell(L["UI_ERR_" .. result.code])
    end
end

-- The icons of the spells and items this macro uses, in order, for the picker's suggestions.
local function macroIcons()
    local out = {}
    ns.Macro.Parser.walk(doc.result, function(n)
        local found = n.type == "action" and doc.report.resolved[n]
        if found and found.icon then
            out[#out + 1] = found.icon
        end
    end)
    return out
end

function widgets.chooseIcon()
    local current = UI.pendingIcon or (UI.open and UI.open.icon) or UI.MacroStore.QUESTION_MARK
    widgets.iconPicker:open(current, macroIcons())
end

-- Title, unsaved marker and which buttons are available.
function widgets.updateActions()
    if not (widgets.nameBox and doc and doc.text) then
        return
    end
    local open = UI.open
    local name = widgets.nameBox:GetText()
    local dirty = (open and (doc.text ~= open.body or name ~= open.name or UI.pendingIcon ~= nil))
        or (not open and doc.text ~= "")
    local icon = UI.pendingIcon or (open and open.icon) or UI.MacroStore.QUESTION_MARK
    widgets.iconButton.tex:SetTexture(UI.IconList.texture(icon))
    local shown = (name ~= "" and name) or (open and open.name) or L.ADDON_TITLE
    local title = (name ~= "" or open) and L.UI_TITLE_OPEN:format(shown) or L.ADDON_TITLE
    setTitle((dirty and "* " or "") .. title)
    widgets.save:SetEnabled(not doc.over and (dirty or not open))
    widgets.revert:SetEnabled(open ~= nil and dirty)
    widgets.delete:SetEnabled(open ~= nil)
    widgets.saveDraft(dirty)
end

---------------------------------------------------------------- drafts and window settings (#34)

local function draftKey()
    return UI.Drafts.key(UnitName("player"), GetRealmName())
end

-- Unsaved work is kept per character; a clean macro leaves no draft.
function widgets.saveDraft(dirty)
    if not ns.db or widgets.restoring then
        return
    end
    if not dirty then
        ns.db.drafts[draftKey()] = nil
        return
    end
    local open = UI.open
    UI.Drafts.save(ns.db, draftKey(), { text = doc.text, icon = UI.pendingIcon,
        open = open and { tab = open.tab, name = open.name } or nil, name = widgets.nameBox:GetText() })
end

-- Brings back this character's draft when the window is first built after /reload or login.
local function restoreDraft()
    local r = ns.db and UI.Drafts.resolve(UI.Drafts.load(ns.db, draftKey()), UI.MacroList.find)
    if not r then
        widgets.restoring = false
        return
    end
    if r.open then
        widgets.load(r.open)
    end
    widgets.edit:SetText(r.text)
    if r.name then
        widgets.nameBox:SetText(r.name)
    end
    widgets.history = UI.History.new(r.text)
    UI.pendingIcon = r.icon
    widgets.restoring = false
    widgets.updateActions()
end

local function saveWindow()
    if not ns.db then
        return
    end
    local point, _, relPoint, x, y = frame:GetPoint()
    local w = ns.db.window
    w.point, w.relPoint, w.x, w.y = point, relPoint, x, y
end

local function restoreWindow()
    local w = ns.db and ns.db.window
    if w and w.point then
        frame:ClearAllPoints()
        frame:SetPoint(w.point, UIParent, w.relPoint or w.point, w.x or 0, w.y or 0)
    end
end

---------------------------------------------------------------- problems (#31)

local SEVERITY_COLOURS = { error = { 1, 0.25, 0.25 }, warning = { 1, 0.6, 0.2 }, info = { 0.65, 0.65, 0.65 } }

-- Replaces the code box's text as one undoable step (fixes and Shorten), cursor at `cursor`.
function widgets.replaceText(text, cursor)
    local edit = widgets.edit
    edit:SetText(text)
    cursor = math.max(0, math.min(cursor or #text, #text))
    edit:SetCursorPosition(cursor)
    widgets.caret = cursor
    widgets.history:record(text, cursor, GetTime())
end

local function problemRow(i)
    local row = CreateFrame("Button", nil, widgets.problemsChild)
    row.mark = row:CreateTexture(nil, "ARTWORK")
    row.mark:SetSize(8, 8)
    row.mark:SetPoint("TOPLEFT", 4, -5)
    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.text:SetPoint("TOPLEFT", 18, -2)
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(true)
    row.fix = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.fix:SetSize(60, 20)
    row.fix:SetPoint("TOPRIGHT", -2, 0)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row:SetScript("OnClick", function(self)
        widgets.pinned = true
        widgets.highlightSpan(self.data.span, true)
    end)
    widgets.problemRows[i] = row
    return row
end

function widgets.showProblems(rows)
    for i, data in ipairs(rows) do
        local row = widgets.problemRows[i] or problemRow(i)
        row.data = data
        row.mark:SetColorTexture(unpack(SEVERITY_COLOURS[data.severity] or SEVERITY_COLOURS.info))
        row.text:SetText(data.text)
        if data.shorten then
            row.fix:SetText(L.UI_SHORTEN)
            row.fix:SetScript("OnClick", function() widgets.shortenPreview:open(doc) end)
        elseif data.fix then
            row.fix:SetText(L.UI_FIX)
            row.fix:SetScript("OnClick", function()
                local fix = row.data.fix
                local text = UI.ProblemText.applyFix(widgets.edit:GetText(), fix)
                if text then
                    widgets.replaceText(text, fix.s - 1 + #fix.replacement)
                end
            end)
        end
        row.fix:SetWidth(math.max(60, row.fix:GetTextWidth() + 24))
        row.fix:SetShown(data.fix ~= nil or data.shorten == true)
        row:Show()
    end
    for i = #rows + 1, #widgets.problemRows do
        widgets.problemRows[i]:Hide()
    end
    widgets.problemCount = #rows
    widgets.layoutProblems()
end

function widgets.layoutProblems()
    local child = widgets.problemsChild
    if not child then
        return
    end
    local width, y = child:GetWidth(), -2
    for i = 1, widgets.problemCount or 0 do
        local row = widgets.problemRows[i]
        local textWidth = width - 26 - (row.fix:IsShown() and (row.fix:GetWidth() + 8) or 0)
        row.text:SetWidth(textWidth)
        local h = math.max(20, row.text:GetStringHeight() + 6)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, y)
        row:SetSize(width, h)
        y = y - h - 2
    end
    child:SetHeight(math.max(1, -y))
end

-- Highlights bytes s..e of the code box (AST spans are 1-based inclusive; HighlightText takes
-- 0-based offsets with an exclusive end, #26).
local function highlightSpan(span, focus)
    widgets.lastSpan = span
    local edit = widgets.edit
    if not span then
        edit:HighlightText(0, 0)
        return
    end
    if focus then
        edit:SetFocus()
        edit:SetCursorPosition(span.s - 1)
    end
    edit:HighlightText(span.s - 1, span.e)
end
widgets.highlightSpan = highlightSpan

local function buildExplainPane(pane)
    local scroll = scrolling(pane)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    child:SetHyperlinksEnabled(true)
    child:SetScript("OnHyperlinkEnter", function(_, link)
        if not widgets.pinned then
            highlightSpan(UI.ExplainText.span(doc, link))
        end
    end)
    child:SetScript("OnHyperlinkLeave", function()
        if not widgets.pinned then
            highlightSpan(nil)
        end
    end)
    child:SetScript("OnHyperlinkClick", function(_, link)
        local span = UI.ExplainText.span(doc, link)
        widgets.pinned = span ~= nil
        highlightSpan(span, true)
    end)
    scroll:SetScrollChild(child)
    scroll:SetScript("OnSizeChanged", function(_, w)
        child:SetWidth(w)
        widgets.layoutRows()
    end)
    widgets.explainScroll, widgets.explainChild, widgets.rows = scroll, child, {}
end

-- Puts the explanation rows in the pane, reusing FontStrings.
local function showRows(list)
    local child, rows = widgets.explainChild, widgets.rows
    for i, row in ipairs(list) do
        local fs = rows[i]
        if not fs then
            fs = child:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            fs:SetJustifyH("LEFT")
            fs:SetWordWrap(true)
            rows[i] = fs
        end
        fs:SetText(row.text)
        if row.kind == "summary" then
            fs:SetTextColor(0.8, 0.8, 0.8)
        else
            fs:SetTextColor(1, 1, 1)
        end
        fs.line = row.line
        fs:Show()
    end
    for i = #list + 1, #rows do
        rows[i]:Hide()
    end
    widgets.rowCount = #list
    widgets.layoutRows()
end

-- Stacks the visible rows, with a little extra space between macro lines.
function widgets.layoutRows()
    local child, rows = widgets.explainChild, widgets.rows
    if not child then
        return
    end
    local width = child:GetWidth() - 8
    local y, prevLine = -2, nil
    for i = 1, widgets.rowCount or 0 do
        local fs = rows[i]
        if prevLine and fs.line ~= prevLine then
            y = y - 6
        end
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", child, "TOPLEFT", 4, y)
        fs:SetWidth(width)
        y = y - fs:GetStringHeight() - 3
        prevLine = fs.line
    end
    child:SetHeight(-y + 4)
end

local PANE_BUILDERS = { explain = buildExplainPane }

-- Lays the open panes side by side, sharing the width.
local function layoutPanes()
    local host = widgets.paneHost
    local open = panes:openIds()
    local gap = 6
    local width = (host:GetWidth() - gap * (#open - 1)) / #open
    for _, id in ipairs(PANE_IDS) do
        widgets.panes[id]:Hide()
    end
    for i, id in ipairs(open) do
        local pane = widgets.panes[id]
        pane:ClearAllPoints()
        pane:SetPoint("TOPLEFT", host, "TOPLEFT", (i - 1) * (width + gap), 0)
        pane:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", (i - 1) * (width + gap), 0)
        pane:SetWidth(width)
        pane:Show()
    end
    for _, id in ipairs(PANE_IDS) do
        if widgets.paneToggles[id] then
            widgets.paneToggles[id]:SetChecked(panes:isOpen(id))
        end
    end
end

---------------------------------------------------------------- showing the document

local function refresh(d)
    widgets.counter:SetFormattedText(d.over and L.UI_COUNTER_OVER or L.UI_COUNTER, d.count, d.limit)
    if d.over then
        widgets.counter:SetTextColor(1, 0.25, 0.25)
    else
        widgets.counter:SetTextColor(0.7, 0.7, 0.7)
    end
    widgets.pinned = false
    showRows(UI.ExplainText.rows(d))
    widgets.updateActions()
    local rows = UI.ProblemText.rows(d)
    widgets.problemsTitle:SetFormattedText(L.UI_PROBLEMS, #rows)
    widgets.showProblems(rows)
end

---------------------------------------------------------------- the window

setTitle = function(text)
    if frame.SetTitle then
        frame:SetTitle(text)
    elseif frame.TitleText then
        frame.TitleText:SetText(text)
    end
end

-- Stored macros change (ours or Blizzard's window): redraw the grid once, on the next frame.
local refreshQueued = false
ns.On("UPDATE_MACROS", function()
    if not (frame and frame:IsShown()) or refreshQueued then
        return
    end
    refreshQueued = true
    C_Timer.After(0, function()
        refreshQueued = false
        widgets.macroBar:refresh()
    end)
end)

local function build()
    frame = create("Frame", UIParent, "ButtonFrameTemplate", "BasicFrameTemplateWithInset", FRAME_NAME)
    frame:Hide() -- hidden before any OnShow/OnHide hooks, so building it plays no sound
    if ButtonFrameTemplate_HidePortrait and frame.PortraitContainer then
        ButtonFrameTemplate_HidePortrait(frame)
    end
    if frame.Inset then
        frame.Inset:Hide() -- our own regions take the space
    end
    setTitle(L.ADDON_TITLE)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetToplevel(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        saveWindow()
    end)
    if frame.CloseButton then
        -- The template's handler goes through HideUIPanel, which can refuse in combat (#26).
        frame.CloseButton:SetScript("OnClick", function() frame:Hide() end)
    end

    -- Your macros: General and Character tabs over an icon grid (#32).
    local macroRow = CreateFrame("Frame", nil, frame)
    macroRow:SetPoint("TOPLEFT", 12, -28)
    macroRow:SetPoint("TOPRIGHT", -12, -28)
    macroRow:SetHeight(MACRO_ROW_HEIGHT)
    widgets.macroRow = macroRow
    widgets.macroBar = UI.MacroBar.build(macroRow, function(entry)
        widgets.load(entry)
    end)

    -- The macro's name and its actions (#33), with the counter on the right.
    local nameLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    nameLabel:SetPoint("TOPLEFT", macroRow, "BOTTOMLEFT", 2, -12)
    nameLabel:SetText(L.UI_NAME)
    local nameBox = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    nameBox:SetSize(150, 22)
    nameBox:SetPoint("LEFT", nameLabel, "RIGHT", 10, 0)
    nameBox:SetAutoFocus(false)
    nameBox:SetMaxLetters(UI.MacroStore.NAME_MAX)
    nameBox:SetScript("OnEnterPressed", nameBox.ClearFocus)
    nameBox:SetScript("OnEscapePressed", nameBox.ClearFocus)
    nameBox:SetScript("OnTextChanged", function() widgets.updateActions() end)
    nameBox:SetScript("OnTabPressed", function() -- Tab: on to the code
        widgets.edit:SetFocus()
    end)
    nameBox:SetScript("OnKeyDown", function(_, key)
        if key == "S" and IsControlKeyDown() then
            widgets.saveMacro()
        end
    end)
    widgets.nameBox = nameBox
    -- The macro's icon: click to choose another (#38).
    local iconButton = CreateFrame("Button", nil, frame)
    iconButton:SetSize(26, 26)
    iconButton:SetPoint("LEFT", nameBox, "RIGHT", 8, 0)
    iconButton.tex = iconButton:CreateTexture(nil, "ARTWORK")
    iconButton.tex:SetAllPoints()
    iconButton:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    iconButton:SetScript("OnClick", function() widgets.chooseIcon() end)
    iconButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.UI_ICON_BUTTON)
        GameTooltip:Show()
    end)
    iconButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    widgets.iconButton = iconButton
    local new = button(frame, L.UI_NEW, function() widgets.newMacro() end)
    new:SetPoint("LEFT", iconButton, "RIGHT", 10, 0)
    local save = button(frame, L.UI_SAVE, function() widgets.saveMacro() end)
    save:SetPoint("LEFT", new, "RIGHT", 4, 0)
    local revert = button(frame, L.UI_REVERT, function() widgets.revertMacro() end)
    revert:SetPoint("LEFT", save, "RIGHT", 4, 0)
    local delete = button(frame, L.UI_DELETE, function() widgets.deleteMacro() end)
    delete:SetPoint("LEFT", revert, "RIGHT", 4, 0)
    widgets.save, widgets.revert, widgets.delete = save, revert, delete
    local counter = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    counter:SetPoint("RIGHT", frame, "RIGHT", -16, 0)
    counter:SetPoint("TOP", nameBox, "TOP", 0, -5)
    widgets.counter = counter
    local status = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    status:SetPoint("LEFT", delete, "RIGHT", 10, 0)
    status:SetPoint("RIGHT", counter, "LEFT", -10, 0)
    status:SetJustifyH("LEFT")
    widgets.status = status

    -- The code box, always visible.
    local codeBox = create("Frame", frame, "InsetFrameTemplate")
    codeBox:SetPoint("TOPLEFT", nameLabel, "BOTTOMLEFT", -2, -12)
    codeBox:SetPoint("RIGHT", frame, "RIGHT", -12, 0)
    codeBox:SetHeight(CODE_HEIGHT)
    buildCodePane(codeBox)

    -- Pane toggles: native checkboxes, side by side, only when there is more than one pane. A ticked
    -- box shows its pane; the last ticked one won't untick.
    widgets.paneToggles = {}
    local prev
    for _, id in ipairs(#PANE_IDS > 1 and PANE_IDS or {}) do
        local t = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
        t:SetSize(24, 24)
        local label = t.Text or t.text -- the field name differs between client versions
        if not label then
            label = t:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            label:SetPoint("LEFT", t, "RIGHT", 2, 1)
        end
        label:SetFontObject("GameFontHighlight")
        label:SetText(L[PANE_TITLES[id]])
        -- Clicking the label toggles too (found in game: only the box did).
        t:SetHitRectInsets(0, -(label:GetStringWidth() + 4), 0, 0)
        t:SetScript("OnClick", function(self)
            if panes:toggle(id) then
                if ns.db then
                    ns.db.window.panes = panes:state()
                end
                layoutPanes()
            else
                self:SetChecked(true)
                ns.Print(L.UI_LAST_PANE)
            end
        end)
        if prev then
            t:SetPoint("LEFT", prev, "RIGHT", widgets.paneLabels[#widgets.paneLabels]:GetStringWidth() + 16, 0)
        else
            t:SetPoint("TOPLEFT", codeBox, "BOTTOMLEFT", -4, -4)
        end
        widgets.paneLabels = widgets.paneLabels or {}
        widgets.paneLabels[#widgets.paneLabels + 1] = label
        widgets.paneToggles[id], prev = t, t
    end

    -- Problems strip along the bottom (#31 adds severity, highlighting and fixes).
    local problemsBox = create("Frame", frame, "InsetFrameTemplate")
    problemsBox:SetPoint("BOTTOMLEFT", 12, 12)
    problemsBox:SetPoint("BOTTOMRIGHT", -12, 12)
    problemsBox:SetHeight(PROBLEMS_HEIGHT)
    local problemsTitle = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    problemsTitle:SetPoint("BOTTOMLEFT", problemsBox, "TOPLEFT", 2, 3)
    local pScroll = scrolling(problemsBox)
    local pChild = CreateFrame("Frame", nil, pScroll)
    pChild:SetSize(1, 1)
    pScroll:SetScrollChild(pChild)
    pScroll:SetScript("OnSizeChanged", function(_, w)
        pChild:SetWidth(w)
        widgets.layoutProblems()
    end)
    widgets.problemsChild, widgets.problemRows, widgets.problemsTitle = pChild, {}, problemsTitle

    -- The pane row fills the space between the toggles and the Problems strip.
    local host = CreateFrame("Frame", nil, frame)
    local above = widgets.paneToggles[PANE_IDS[1]] or codeBox
    host:SetPoint("TOPLEFT", above, "BOTTOMLEFT", above == codeBox and 0 or 4, -6)
    host:SetPoint("BOTTOMRIGHT", problemsBox, "TOPRIGHT", 0, 20)
    widgets.paneHost, widgets.panes = host, {}
    for _, id in ipairs(PANE_IDS) do
        local pane = create("Frame", host, "InsetFrameTemplate")
        PANE_BUILDERS[id](pane)
        widgets.panes[id] = pane
    end
    host:SetScript("OnSizeChanged", layoutPanes)

    -- Escape closes the window: Blizzard hides UISpecialFrames entries from its own secure Escape
    -- path. The game menu's Escape-handler registry looked cleaner, but an add-on handler there
    -- taints Blizzard's chain: in game it raised "blocked from an action only available to the
    -- Blizzard UI".
    table.insert(UISpecialFrames, FRAME_NAME)

    -- Native sounds on open and close; overlay panels never outlive the window.
    frame:HookScript("OnShow", function() UI.Sound("IG_CHARACTER_INFO_OPEN") end)
    frame:HookScript("OnHide", function()
        UI.Sound("IG_CHARACTER_INFO_CLOSE")
        widgets.iconPicker.hide()
        widgets.shortenPreview.hide()
        widgets.confirm.hide()
    end)

    widgets.confirm = UI.Confirm.build(frame)
    widgets.shortenPreview = UI.ShortenPreview.build(frame, function(text)
        widgets.replaceText(text, #text)
    end)
    widgets.iconPicker = UI.IconPicker.build(frame, function(icon)
        UI.pendingIcon = icon
        widgets.updateActions()
    end)

    -- Until the draft is restored, the empty start-up text must not count as "nothing unsaved":
    -- that wiped every draft on the first /bpm after a reload (found in game).
    widgets.restoring = true
    panes = UI.Panes.new(PANE_IDS, ns.db and ns.db.window.panes)
    doc = UI.Document.new(ns.Lookups)
    doc:onChange(refresh)
    doc:setText("")
    layoutPanes()
    restoreWindow()
    restoreDraft()
    frame:Hide()
end

function UI.Toggle()
    if not frame then
        build()
    end
    frame:SetShown(not frame:IsShown())
    if frame:IsShown() then
        widgets.macroBar:refresh()
    end
end

-- For the debug harness: what the window holds right now.
function UI.DebugState()
    if not frame then
        return nil
    end
    return {
        shown = frame:IsShown(),
        panes = panes:openIds(),
        text = widgets.edit:GetText(),
        count = doc.count,
        problems = #doc.report.diagnostics,
        open = UI.open and (UI.open.tab .. ":" .. UI.open.name) or nil,
        tab = widgets.macroBar.tab,
        icons = #ns.UI.MacroList.entries(widgets.macroBar.tab),
    }
end
