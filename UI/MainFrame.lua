-- The main window (map #25, layout D from #27): your macros along the top, Save / Save as new and
-- the counter, a row of toggleable panes (Code, What it does), and the Problems strip.
-- The macro row (#32), saving (#33), linked explanation (#30) and diagnostics (#31) fill in later;
-- this file builds the shell they plug into. Docs: docs/research/forever-ui.md.
local _, ns = ...
local L = ns.L
ns.UI = ns.UI or {}
local UI = ns.UI

local WIDTH, HEIGHT = 860, 700
local MACRO_ROW_HEIGHT = 104 -- tabs plus two rows of icons (#32)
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

local function button(parent, text, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetText(text)
    b:SetSize(math.max(90, b:GetTextWidth() + 30), 22)
    b:SetScript("OnClick", onClick)
    return b
end

-- A scroll frame whose child keeps the scroll frame's width (for wrapping text).
local function scrolling(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -28, 6)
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
        if userInput then -- typing and pasting; undo, redo and opening a macro use SetText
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
    -- Clicking anywhere in the pane focuses the box.
    pane:EnableMouse(true)
    pane:SetScript("OnMouseDown", function() edit:SetFocus() end)

    local hint = pane:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    hint:SetPoint("TOPLEFT", 10, -10)
    hint:SetText(L.UI_PASTE_HINT)
    widgets.hint, widgets.edit = hint, edit
end

-- Typing shortcuts WoW's EditBox lacks (found in game): Ctrl+Left/Right jump by word,
-- Ctrl+Shift+Left/Right select by word, Ctrl+Z undo, Ctrl+Y or Ctrl+Shift+Z redo.
-- The key arrives before WoW's own handling, so the cursor is set on the next frame.
function widgets.onCodeKey(edit, key)
    local ctrl, shift = IsControlKeyDown(), IsShiftKeyDown()
    local arrow = key == "LEFT" or key == "RIGHT"
    if not (ctrl and shift and arrow) then
        widgets.selectAnchor = nil
    end
    if not ctrl then
        return
    end
    if arrow then
        local text, pos = edit:GetText(), edit:GetCursorPosition()
        local target = key == "LEFT" and UI.TextNav.wordLeft(text, pos) or UI.TextNav.wordRight(text, pos)
        local anchor
        if shift then
            widgets.selectAnchor = widgets.selectAnchor or pos
            anchor = widgets.selectAnchor
        end
        C_Timer.After(0, function()
            edit:SetCursorPosition(target)
            if anchor then
                edit:HighlightText(math.min(anchor, target), math.max(anchor, target))
            end
        end)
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
            end)
        end
    end
end

-- Highlights bytes s..e of the code box (AST spans are 1-based inclusive; HighlightText takes
-- 0-based offsets with an exclusive end, #26).
local function highlightSpan(span, focus)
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
    -- Problems: plain messages for now; #31 adds severity, highlighting and fixes.
    local messages = {}
    for _, s in ipairs(d.explanation.diagnostics) do
        messages[#messages + 1] = s.text
    end
    widgets.problemsTitle:SetFormattedText(L.UI_PROBLEMS, #messages)
    widgets.problems:SetText(table.concat(messages, "\n"))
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
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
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
        UI.open = { tab = entry.tab, name = entry.name }
        setTitle(L.UI_TITLE_OPEN:format(entry.name))
        widgets.edit:SetText(entry.body or "")
        widgets.history = UI.History.new(entry.body or "") -- each macro starts a fresh history
    end)

    -- Save, Save as new (#33) and the counter.
    local save = button(frame, L.UI_SAVE, function() end)
    save:SetPoint("TOPLEFT", macroRow, "BOTTOMLEFT", 0, -6)
    save:Disable()
    local saveAs = button(frame, L.UI_SAVE_AS, function() end)
    saveAs:SetPoint("LEFT", save, "RIGHT", 6, 0)
    saveAs:Disable()
    widgets.save, widgets.saveAs = save, saveAs
    local counter = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    counter:SetPoint("RIGHT", macroRow, "BOTTOMRIGHT", 0, -17)
    widgets.counter = counter

    -- The code box, always visible.
    local codeBox = create("Frame", frame, "InsetFrameTemplate")
    codeBox:SetPoint("TOPLEFT", save, "BOTTOMLEFT", 0, -8)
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
    local problems = pChild:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    problems:SetPoint("TOPLEFT", 4, -2)
    problems:SetJustifyH("LEFT")
    pScroll:SetScrollChild(pChild)
    pScroll:SetScript("OnSizeChanged", function(_, w)
        pChild:SetWidth(w)
        problems:SetWidth(w - 8)
        pChild:SetHeight(math.max(problems:GetStringHeight() + 8, 1))
    end)
    widgets.problems, widgets.problemsTitle = problems, problemsTitle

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

    panes = UI.Panes.new(PANE_IDS)
    doc = UI.Document.new(ns.Lookups)
    doc:onChange(refresh)
    doc:setText("")
    layoutPanes()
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
