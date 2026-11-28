-- The main window (map #25, layout D from #27): your macros along the top, Save / Save as new and
-- the counter, a row of toggleable panes (Code, What it does), and the Problems strip.
-- The macro row (#32), saving (#33), linked explanation (#30) and diagnostics (#31) fill in later;
-- this file builds the shell they plug into. Docs: docs/research/forever-ui.md.
local _, ns = ...
local L = ns.L
ns.UI = ns.UI or {}
local UI = ns.UI

local WIDTH, HEIGHT = 860, 640
local MACRO_ROW_HEIGHT = 70
local PROBLEMS_HEIGHT = 110
local PANE_IDS = { "code", "explain" } -- the M4 graph becomes one more id
local PANE_TITLES = { code = "UI_PANE_CODE", explain = "UI_PANE_EXPLAIN" }

local frame, doc, panes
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
    edit:SetScript("OnTextChanged", function(self)
        doc:setText(self:GetText())
        widgets.hint:SetShown(self:GetText() == "")
    end)
    scroll:SetScrollChild(edit)
    scroll:SetScript("OnSizeChanged", function(_, w)
        edit:SetWidth(w)
    end)
    -- Clicking anywhere in the pane focuses the box.
    pane:EnableMouse(true)
    pane:SetScript("OnMouseDown", function() edit:SetFocus() end)

    local hint = pane:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    hint:SetPoint("TOPLEFT", 10, -10)
    hint:SetText(L.UI_PASTE_HINT)
    widgets.hint, widgets.edit = hint, edit
end

local function buildExplainPane(pane)
    local scroll = scrolling(pane)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    local text = child:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", 4, -2)
    text:SetJustifyH("LEFT")
    text:SetJustifyV("TOP")
    text:SetWordWrap(true)
    scroll:SetScrollChild(child)
    scroll:SetScript("OnSizeChanged", function(_, w)
        child:SetWidth(w)
        text:SetWidth(w - 8)
        child:SetHeight(text:GetStringHeight() + 8)
    end)
    widgets.explain, widgets.explainChild = text, child
end

local PANE_BUILDERS = { code = buildCodePane, explain = buildExplainPane }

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
        widgets.paneToggles[id]:SetChecked(panes:isOpen(id))
    end
end

---------------------------------------------------------------- showing the document

-- Plain text for now; #30 turns this into coloured, linked segments.
local function explanationText(ex)
    local out = {}
    for _, line in ipairs(ex.lines) do
        if line.summary then
            out[#out + 1] = line.summary.text
        end
        for _, s in ipairs(line.clauses) do
            out[#out + 1] = s.text
        end
    end
    return table.concat(out, "\n")
end

local function refresh(d)
    widgets.counter:SetFormattedText(d.over and L.UI_COUNTER_OVER or L.UI_COUNTER, d.count, d.limit)
    if d.over then
        widgets.counter:SetTextColor(1, 0.25, 0.25)
    else
        widgets.counter:SetTextColor(0.7, 0.7, 0.7)
    end
    widgets.explain:SetText(explanationText(d.explanation))
    widgets.explainChild:SetHeight(widgets.explain:GetStringHeight() + 8)
    -- Problems: plain messages for now; #31 adds severity, highlighting and fixes.
    local messages = {}
    for _, s in ipairs(d.explanation.diagnostics) do
        messages[#messages + 1] = s.text
    end
    widgets.problemsTitle:SetFormattedText(L.UI_PROBLEMS, #messages)
    widgets.problems:SetText(table.concat(messages, "\n"))
end

---------------------------------------------------------------- the window

local function build()
    frame = create("Frame", UIParent, "ButtonFrameTemplate", "BasicFrameTemplateWithInset", FRAME_NAME)
    if ButtonFrameTemplate_HidePortrait and frame.PortraitContainer then
        ButtonFrameTemplate_HidePortrait(frame)
    end
    if frame.Inset then
        frame.Inset:Hide() -- our own regions take the space
    end
    if frame.SetTitle then
        frame:SetTitle(L.ADDON_TITLE)
    elseif frame.TitleText then
        frame.TitleText:SetText(L.ADDON_TITLE)
    end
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

    -- Your macros (#32 fills this row).
    local macroRow = CreateFrame("Frame", nil, frame)
    macroRow:SetPoint("TOPLEFT", 12, -28)
    macroRow:SetPoint("TOPRIGHT", -12, -28)
    macroRow:SetHeight(MACRO_ROW_HEIGHT)
    widgets.macroRow = macroRow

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

    -- Pane toggles: native checkboxes, side by side. A ticked box shows its pane; the last ticked
    -- one won't untick.
    widgets.paneToggles = {}
    local prev
    for _, id in ipairs(PANE_IDS) do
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
            t:SetPoint("TOPLEFT", save, "BOTTOMLEFT", -4, -6)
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
    host:SetPoint("TOPLEFT", widgets.paneToggles[PANE_IDS[1]], "BOTTOMLEFT", 0, -4)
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
    }
end
