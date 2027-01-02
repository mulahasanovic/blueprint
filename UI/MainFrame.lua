-- The main window (map #25, layout D from #27): your macros along the top, the name and its actions,
-- the code box with the counter in its corner, a row of panes (What it does, Graph), and Problems.
-- The macro row (#32), saving (#33), linked explanation (#30) and diagnostics (#31) fill in later;
-- this file builds the shell they plug into. Docs: docs/research/forever-ui.md.
local _, ns = ...
local L = ns.L
ns.UI = ns.UI or {}
local UI = ns.UI

local WIDTH, HEIGHT = 860, 756
local MACRO_ROW_HEIGHT = 32 + 10 + (8 + 2 * 46) + 10 -- tabs, inset, exactly two rows of 15 slots (#32)
local PROBLEMS_HEIGHT = 110
-- Layout v2 (map #25): the code box is always on top; below it, a row of panes with a checkbox each.
local CODE_HEIGHT = 152 -- about 8 lines of ChatFontNormal (a full 255-character macro) and the counter
local COUNTER_HEIGHT = 12
local TOGGLES_HEIGHT = 34 -- from the code box to the panes
local PANES_BOTTOM = 20 -- from the panes to the Problems box: its title
local NEAR_LIMIT = 20 -- the counter turns orange with fewer characters left than this
local PANE_IDS = { "explain", "graph" }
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
-- yield (optional): whether another panel, on a lower layer, should get this Escape.
-- keys (optional): more keys the panel takes while shown, e.g. { ENTER = fn } (the Delete popup).
function UI.EscapeFirst(panel, keys, yield)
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
        if key == "ESCAPE" and not (yield and yield()) then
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

local function tell(text)
    widgets.status:SetText(text or "")
end

-- The same, also in chat while the graph has its own window: this one may be out of sight.
local function refuse(text)
    tell(text)
    if widgets.graphOut then
        ns.Print(text)
    end
end

-- Writes a changed macro as one undo step, unless it's over the limit. Returns whether it did. say: tells why
-- not.
local function write(text, caret, say)
    local count = ns.Macro.Compiler.charCount(text)
    if count > doc.limit and count > doc.count then
        say(L.UI_DROP_TOO_LONG:format(count, doc.limit))
        return false
    end
    tell("")
    widgets.code:replace(text, caret)
    return true
end

-- Writes a dropped or Shift-clicked spell or item at the caret (#50), or says why not.
local function insertEntry(entry)
    local problem = UI.Drops.problem(entry)
    if problem then
        tell(problem)
        return
    end
    local code, text, caret = widgets.code, nil, nil
    local from, to = code:selection()
    if from then
        text, caret = UI.Insert.swap(code:text(), doc.result.tokens, from, to, entry)
    end
    if not text then
        text, caret = UI.Insert.at(code:text(), code:caret(), entry)
    end
    if caret == #text and text:sub(-1) == "\n" and ns.Macro.Compiler.charCount(text) == doc.limit + 1 then
        text, caret = text:sub(1, -2), caret - 1 -- it fits without the new line
    end
    write(text, caret, tell)
end

-- Names being typed are judged after a short rest (#64).
local SETTLE = 1
local typed = 0

function widgets.settleSoon()
    typed = typed + 1
    local now = typed
    if doc.pending then
        C_Timer.After(SETTLE, function()
            if now == typed and doc.pending and frame:IsShown() then -- hidden: when it opens again
                widgets.code:settle()
            end
        end)
    end
end

-- The code box itself is UI/CodeView/; here it meets the document and the rest of the window.
local function buildCodePane(pane)
    local scroll = scrolling(pane)
    scroll:SetPoint("BOTTOMRIGHT", -28, 6 + COUNTER_HEIGHT) -- text never runs under the counter
    local counter = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    counter:SetPoint("BOTTOMRIGHT", -8, 6)
    widgets.counter = counter
    widgets.code = UI.CodeView.build(pane, scroll, {
        onChange = function(text, typingAt)
            doc:setText(text, typingAt)
            widgets.settleSoon()
            return doc.result.tokens, doc.report.diagnostics
        end,
        onSave = function() widgets.saveMacro() end,
        onHistory = function() widgets.updateHistory() end,
        onEscape = function() return widgets.editPanel:close() end,
        onFind = function() widgets.goTo("search") end,
        onTab = function(back) widgets.goTo(back and "name" or "search") end,
        onFocusLost = function() widgets.pinned = false end,
        onCaret = function(at) widgets.followCaret(at) end,
        onDrop = insertEntry,
    })
end

-- Puts the keyboard into one of the window's boxes (#101). Tab goes round them: search, name, code. WoW can't give
-- it to a button. As in other programs, what's in a one-line box is selected, so typing replaces it.
function widgets.goTo(box)
    if box == "code" then
        widgets.code:focus()
        return
    end
    local edit = box == "name" and widgets.nameBox or widgets.macroBar.search
    edit:SetFocus()
    edit:HighlightText()
end

---------------------------------------------------------------- macro actions (#33)

-- Counts the macros put into the window, so a save that waited for combat to end knows if its own is still there.
local opened = 0

-- What was open before you looked at a ready-made macro is in widgets.mine (see yours). With unsaved changes it's
-- kept until you go back to it, whatever you open, save or delete meanwhile, and it's part of the draft.
local function isKeeping()
    return widgets.mine ~= nil and widgets.mine.unsaved
end

-- Another macro comes into the window.
local function anotherMacro()
    opened = opened + 1
    for _, panel in ipairs({ widgets.iconPicker, widgets.confirm, widgets.shortenPreview }) do
        panel.hide() -- its icon, question or text was meant for the macro before
    end
    widgets.example = nil
    if not isKeeping() then
        widgets.mine = nil
    end
    widgets.examples:pick(nil, widgets.mine ~= nil)
end

-- Puts a stored macro into the window (from the grid, after Save, or for Revert).
function widgets.load(entry)
    anotherMacro()
    UI.open = { tab = entry.tab, name = entry.name, body = entry.body or "", icon = entry.icon }
    UI.pendingIcon = nil
    widgets.macroBar.selected = entry.name
    widgets.nameBox:SetText(entry.name)
    widgets.graph:home()
    widgets.code:load(entry.body or "")
    widgets.explainScroll:SetVerticalScroll(0)
    tell("")
    widgets.updateActions()
end

function widgets.newMacro()
    anotherMacro()
    UI.open = nil
    UI.pendingIcon = nil
    widgets.macroBar.selected = nil
    widgets.macroBar:refresh()
    widgets.nameBox:SetText("")
    widgets.graph:home()
    widgets.explainScroll:SetVerticalScroll(0)
    widgets.code:load("")
    tell("")
    widgets.nameBox:SetFocus()
    widgets.updateActions()
end

-- Has the open macro, or a new one, anything that isn't saved?
local function isDirty()
    local open = UI.open
    if not open then
        return doc.text ~= ""
    end
    return doc.text ~= open.body or widgets.nameBox:GetText() ~= open.name or UI.pendingIcon ~= nil
end

-- Would opening something else lose work? Not for a ready-made macro that's still as it was.
local function isAtRisk()
    local name, example = widgets.nameBox:GetText(), widgets.example
    if not UI.open and not UI.pendingIcon and example and doc.text == example.text and name == example.name then
        return false
    end
    return isDirty() or not UI.open and (name ~= "" or UI.pendingIcon ~= nil)
end

-- Shows what a draft holds: a stored macro or a new one, with its unsaved changes (UI.Drafts.resolve).
local function putBack(r)
    if r.open then
        widgets.load(r.open)
    end
    widgets.code:load(r.text)
    if r.name then
        widgets.nameBox:SetText(r.name)
    end
    UI.pendingIcon = r.icon
end

-- Runs go, after a question if that loses unsaved work; go(true) then.
local function leave(question, go)
    if isAtRisk() then
        widgets.confirm.ask(question, function() go(true) end)
    else
        go()
    end
end

-- Opens a stored macro the player picked, then runs after. The one that's open already stays as it is, changes
-- included: Revert is there to drop those.
function widgets.openMacro(entry, after)
    local open = UI.open
    local function go()
        widgets.load(entry)
        widgets.macroBar:refresh()
        if after then
            after()
        end
    end
    if open and open.tab == entry.tab and open.name == entry.name and open.body == (entry.body or "") and isDirty() then
        if after then
            after()
        end
    else
        leave(L.UI_UNSAVED, go)
    end
end

-- The New button.
function widgets.startNew()
    leave(L.UI_UNSAVED, function(asked)
        widgets.newMacro()
        if asked then -- the Enter that said yes would leave the name again
            widgets.nameBox:ClearFocus()
            C_Timer.After(0, function() widgets.goTo("name") end)
        end
    end)
end

-- Is a ready-made macro in the window that hasn't been saved?
local function isBrowsing()
    return widgets.example ~= nil and not UI.open
end

-- What's in the window, to come back to; nil when it's empty.
local function yours()
    local name = widgets.nameBox:GetText()
    if not UI.open and not UI.pendingIcon and name == "" and doc.text == "" then
        return nil
    end
    return { open = UI.open and { tab = UI.open.tab, name = UI.open.name } or nil, text = doc.text, name = name,
        icon = UI.pendingIcon, unsaved = isAtRisk(), opened = opened }
end

-- Shows a ready-made macro as a new one (#76): it's only added with Save. Yours is kept while you look through them.
function widgets.openExample(row)
    local function keeps() return isBrowsing() or isKeeping() end
    leave(keeps() and L.UI_UNSAVED or L.EXAMPLES_UNSAVED, function()
        local mine = widgets.mine
        if not keeps() then
            mine = yours()
        end
        widgets.newMacro()
        widgets.nameBox:ClearFocus()
        widgets.nameBox:SetText(row.name)
        widgets.code:load(row.text)
        widgets.example, widgets.mine = row, mine
        widgets.examples:pick(row, mine ~= nil)
        tell(L.EXAMPLES_OPENED)
        widgets.updateActions()
    end)
end

-- Brings back what was open before the first ready-made macro.
function widgets.backToMine()
    leave(L.UI_UNSAVED, function()
        local mine = widgets.mine
        if not mine then
            return
        end
        local r = UI.Drafts.resolve(mine, UI.MacroList.find)
        widgets.mine = nil
        if r.open and not mine.unsaved then -- as it's stored now
            widgets.load(r.open)
        else
            widgets.newMacro()
            widgets.nameBox:ClearFocus()
            putBack(r)
            opened = mine.opened or opened -- a save of it may still wait for combat to end
        end
        widgets.macroBar:refresh()
        widgets.updateActions()
    end)
end

function widgets.saveMacro()
    UI.Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
    local open = UI.open
    local tab = open and open.tab or widgets.macroBar.tab
    local body, icon = widgets.code:text(), UI.pendingIcon or (open and open.icon) or UI.MacroStore.QUESTION_MARK
    local pendingIcon, was = UI.pendingIcon, opened
    -- Marks the window as saved: now, or after combat for a queued save.
    local function saved(result)
        if was ~= opened then -- another macro is open by now: the next Save must not write over this one
            local mine = widgets.mine
            if mine and mine.opened == was then -- it's the one you can go back to
                mine.open = { tab = tab, name = result.name }
                mine.icon = mine.icon ~= pendingIcon and mine.icon or nil
                mine.unsaved = mine.text ~= body or mine.name ~= result.name or mine.icon ~= nil
            end
            widgets.macroBar:refresh()
            widgets.updateActions()
            return
        end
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

function widgets.shorten()
    widgets.iconPicker.hide()
    widgets.shortenPreview:open(doc)
end

function widgets.chooseIcon()
    if widgets.iconPicker.isShown() then -- a second click closes it
        widgets.iconPicker.hide()
        return
    end
    local current = UI.pendingIcon or (UI.open and UI.open.icon) or UI.MacroStore.QUESTION_MARK
    widgets.iconPicker:open(current, macroIcons(), widgets.iconButton)
end

-- Title, unsaved marker and which buttons are available.
function widgets.updateActions()
    if not (widgets.nameBox and doc and doc.text) then
        return
    end
    local open = UI.open
    local name = widgets.nameBox:GetText()
    local dirty = isDirty()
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
    local mine = isKeeping() and widgets.mine or nil
    if mine and (not dirty or isBrowsing() and not isAtRisk()) then -- your work, not what you only look at
        UI.Drafts.save(ns.db, draftKey(), mine)
        return
    end
    if not dirty then
        ns.db.drafts[draftKey()] = nil
        return
    end
    local open = UI.open
    UI.Drafts.save(ns.db, draftKey(), { text = doc.text, icon = UI.pendingIcon, mine = mine,
        open = open and { tab = open.tab, name = open.name } or nil, name = widgets.nameBox:GetText() })
end

-- Brings back this character's draft when the window is first built after /reload or login.
local function restoreDraft()
    local r = ns.db and UI.Drafts.resolve(UI.Drafts.load(ns.db, draftKey()), UI.MacroList.find)
    if not r then
        widgets.restoring = false
        return
    end
    putBack(r)
    if r.mine then
        widgets.mine = r.mine
        widgets.mine.unsaved = true
        widgets.examples:pick(nil, true)
    end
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
    w.width = frame:GetWidth()
    if widgets.graphWindow.frame:IsShown() then
        w.graphRect = UI.GraphWindow.rect(widgets.graphWindow.frame)
    end
end

-- Where a small window was last time, by its key in ns.db.window.
local function placeOf(key)
    return {
        load = function() return ns.db and ns.db.window[key] end,
        save = function(at)
            if ns.db then
                ns.db.window[key] = at
            end
        end,
    }
end

local function restoreWindow()
    local w = ns.db and ns.db.window
    if w and w.point then
        frame:ClearAllPoints()
        frame:SetPoint(w.point, UIParent, w.relPoint or w.point, w.x or 0, w.y or 0)
    end
    if w and w.width then
        frame:SetWidth(math.max(WIDTH, math.min(w.width, UIParent:GetWidth())))
    end
end

---------------------------------------------------------------- problems (#31)

local function problemRow(i)
    local row = CreateFrame("Button", nil, widgets.problemsChild)
    row.mark = row:CreateTexture(nil, "ARTWORK")
    row.mark:SetSize(8, 8)
    row.mark:SetPoint("TOPLEFT", 4, -5)
    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.text:SetPoint("TOPLEFT", 18, -2)
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(true)
    UI.Theme.words(row.text, "text")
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
        row.mark:SetColorTexture(UI.Theme.rgba(data.severity or "info"))
        row.text:SetText(data.text)
        if data.shorten then
            row.fix:SetText(L.UI_SHORTEN)
            row.fix:SetScript("OnClick", function() widgets.shorten() end)
        elseif data.fix then
            row.fix:SetText(data.fixText)
            row.fix:SetScript("OnClick", function()
                local fix = row.data.fix
                local text = UI.ProblemText.applyFix(widgets.code:text(), fix)
                if text then
                    widgets.code:replace(text, fix.s - 1 + #fix.replacement)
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

-- Highlights an AST span in the code box, or nothing.
local function highlightSpan(span, focus)
    widgets.lastSpan = span
    widgets.code:select(span, focus)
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
            fs.band = child:CreateTexture(nil, "BACKGROUND") -- behind the sentence the cursor is in
            UI.Theme.fill(fs.band, "band")
            fs.band:SetPoint("TOPLEFT", fs, "TOPLEFT", -4, 2)
            fs.band:SetPoint("BOTTOMRIGHT", fs, "BOTTOMRIGHT", 4, -2)
            rows[i] = fs
        end
        widgets.showRow(fs, row)
        fs.line = row.line
        fs:Show()
    end
    for i = #list + 1, #rows do
        rows[i]:Hide()
        rows[i].band:Hide()
    end
    widgets.rowList, widgets.rowCount, widgets.followed = list, #list, nil
    widgets.layoutRows()
end

-- One row's text: plain, or with the cursor in its code (follow, from UI.Follow.at).
function widgets.showRow(fs, row, follow)
    local colour = (follow and follow.id and "textFollowed") or (row.kind == "summary" and "textSummary") or "text"
    fs:SetText(follow and follow.id and UI.ExplainText.render(doc, row.sentence, follow.id) or row.text)
    fs:SetTextColor(UI.Theme.rgba(colour))
    fs.band:SetShown(follow ~= nil)
end

-- Marks the sentences and the phrase for the cursor's place in the code, and scrolls them into view
-- (#45). at: a caret position, or nil for none.
function widgets.followCaret(at)
    local list, rows = widgets.rowList, widgets.rows
    if not list or (at == nil and widgets.editPanel.id) then
        return -- typing in the edit panel: its block stays marked
    end
    -- A block clicked in the graph says which node is meant, until the cursor moves on.
    local picked = widgets.picked
    if picked and picked.at ~= at then
        picked, widgets.picked = nil, nil
    end
    local node = at and not picked and UI.Follow.nodeAt(doc, at)
    local id = picked and picked.id or node and node.id
    widgets.graph:light(id or nil)
    local now, before = id and UI.Follow.of(list, id), widgets.followed
    widgets.followed = now
    for i, row in ipairs(list) do
        local was, is = before and before.rows[i], now and now.rows[i]
        if is or was then
            widgets.showRow(rows[i], row, is and now or nil)
        end
    end
    if now then
        local scroll = widgets.explainScroll
        local last = rows[now.last]
        scroll:SetVerticalScroll(UI.Follow.scrollTo(scroll:GetVerticalScroll(), scroll:GetHeight(),
            widgets.explainChild:GetHeight(), rows[now.first].top - 2, last.top + last:GetStringHeight() + 2))
    end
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
        fs.top = -y
        y = y - fs:GetStringHeight() - 3
        prevLine = fs.line
    end
    child:SetHeight(-y + 4)
end

---------------------------------------------------------------- the graph (#58, #59, #60)

-- The zoom the player picked, kept apart for the pane and the graph's own window: they differ in size.
local function savedZoom()
    local zoom = ns.db and ns.db.window.graphZoom
    return zoom and zoom[widgets.graphOut and "window" or "pane"]
end

local function saveZoom(z)
    if ns.db then
        local w = ns.db.window
        w.graphZoom = w.graphZoom or {}
        w.graphZoom[widgets.graphOut and "window" or "pane"] = z
    end
end

-- Selects a node's code, marks its sentence and lights its block.
local function pick(id)
    local span = widgets.graph:spanOf(id)
    if span then
        widgets.pinned = true
        highlightSpan(span, true)
        widgets.picked = { at = span.s - 1, id = id }
        widgets.followCaret(span.s - 1)
    end
end

-- Before the panel opens for something new: that's about no block yet, so none is marked.
local function unmark()
    widgets.editPanel:close()
    widgets.code.edit:ClearFocus()
    highlightSpan(nil)
    widgets.followCaret(nil)
end

-- What the spell or item on the cursor would do at a place of the graph (#83), or nil. One that can't be
-- written counts as a spell: dropping it says why.
local function dropAction(place, entry)
    local usable = not UI.Drops.problem(entry)
    return UI.EditContent.dropped(doc, place, usable and entry or { name = "?", command = "/cast" }), usable
end

-- Does an edit made in the graph itself, as one undo step, and marks the block it's about. id: that block's node.
local function editGraph(id, action)
    local edits, reason = ns.Macro.Edits[action.edit](doc.result, action.id, action.value)
    local text = edits and ns.Macro.Compiler.apply(doc.text, edits)
    if not text then
        ns.Error(("Couldn't change %s in the graph (%s): %s"):format(id, action.edit, tostring(reason)))
    elseif text ~= doc.text and write(text, edits[1].s - 1 + #edits[1].replacement, refuse) then
        pick(UI.EditContent.next(doc, id, action, edits))
    end
end

local function dropInGraph(place)
    local entry = ns.Lookups.held()
    local action, usable = dropAction(place, entry)
    if not action then
        return -- it stays on the cursor
    end
    ClearCursor()
    if not usable then
        refuse(UI.Drops.problem(entry))
        return
    elseif action.draft then
        unmark()
        widgets.editPanel:open(place, action)
        return
    end
    editGraph(action.id, action)
end

local function buildGraphPane(pane)
    widgets.graph = UI.Canvas.build(pane, {
        canDrop = function(place)
            local action, usable = dropAction(place, ns.Lookups.held())
            return action ~= nil and usable
        end,
        onDrop = dropInGraph,
        onReorder = editGraph,
        onPick = function(id)
            pick(id)
            widgets.editPanel:open(id)
        end,
        onAdd = function(add, node)
            local panel = widgets.editPanel
            if add == "condition" then
                pick(node)
                panel:open(node, { picking = true })
            elseif add == "when" then
                pick(node .. ".cmd")
                panel:open(node .. ".cmd", { picking = true, conditions = true })
            elseif add == "or" or add == "step" then
                pick(node)
                panel:open("+" .. add .. "." .. node)
            else
                unmark()
            end
            if add == "start" then
                panel:open("+command", { command = "/cast" })
            elseif add == "option" or add == "command" then
                panel:open("+" .. add .. (node ~= "" and "." .. node or ""))
            end
        end,
        onBackground = function() widgets.editPanel:close() end,
        onMove = function() widgets.editPanel:place() end,
        onHide = function() widgets.editPanel:close() end,
        onZoom = function(z)
            if widgets.zoomLabel then
                widgets.zoomLabel:SetFormattedText(L.UI_GRAPH_ZOOM, z * 100 + 0.5)
            end
        end,
        onPickZoom = saveZoom,
        advanced = function() return widgets.advanced end,
    })
end

local PANE_BUILDERS = { explain = buildExplainPane, graph = buildGraphPane }

-- Is the graph in its own window?
local function graphOut()
    return widgets.graphOut == true and panes:isOpen("graph")
end

-- The code box: its normal height, or down to the Problems when no pane is open below it.
local function layoutCode(alone)
    local box = widgets.codeBox
    if widgets.codeAlone == alone then
        return
    end
    widgets.codeAlone = alone
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", widgets.nameLabel, "BOTTOMLEFT", -2, -12)
    box:SetPoint("RIGHT", frame, "RIGHT", -12, 0)
    if alone then
        box:SetPoint("BOTTOM", widgets.problemsBox, "TOP", 0, PANES_BOTTOM + TOGGLES_HEIGHT + 1)
    else
        box:SetHeight(CODE_HEIGHT)
    end
end

-- Lays the open panes side by side, sharing the width. A graph in its own window isn't one of them.
local function layoutPanes()
    local host = widgets.paneHost
    local out = graphOut()
    local open = UI.Room.panes(panes:openIds(), out)
    local home = out and widgets.graphWindow.content or host
    if widgets.panes.graph:GetParent() ~= home then
        widgets.panes.graph:SetParent(home)
    end
    layoutCode(#open == 0)
    local gap = 6
    local width = (host:GetWidth() - gap * (#open - 1)) / math.max(1, #open)
    for _, id in ipairs(PANE_IDS) do -- only those that close: hiding the graph closes its edit panel
        if not panes:isOpen(id) then
            widgets.panes[id]:Hide()
        end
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
    if out then
        local pane = widgets.panes.graph
        pane:ClearAllPoints()
        pane:SetAllPoints(home)
        pane:Show()
    end
    -- Zoom and Fit stay with the graph.
    local fitButton = widgets.fitButton
    fitButton:SetParent(out and widgets.graphWindow.frame or frame)
    fitButton:ClearAllPoints()
    if out then
        fitButton:SetPoint("BOTTOMRIGHT", home, "TOPRIGHT", 0, 3)
    else
        fitButton:SetPoint("RIGHT", widgets.outButton, "LEFT", -4, 0)
    end
    fitButton:SetShown(panes:isOpen("graph"))
    widgets.outButton:SetShown(panes:isOpen("graph"))
    widgets.outButton:SetText(out and L.UI_GRAPH_BACK or L.UI_GRAPH_OUT)
    fit(widgets.outButton)
end

-- Opens the graph in its own window, or puts it back. saved: where that window was, or nil for next to
-- this one.
local function setGraphOut(on, saved)
    local window = widgets.graphWindow
    widgets.graphOut = on
    widgets.editPanel:close()
    if graphOut() then
        local camera = widgets.graph.camera
        local w, h = camera.w, camera.h
        window:open(saved, w, h)
        widgets.examples.makeRoom()
        layoutPanes()
        if savedZoom() then
            widgets.graph:home(savedZoom())
        else
            widgets.graph:fit()
        end
    else
        window:close()
        layoutPanes()
        widgets.graph:home(savedZoom() or 1)
    end
    if ns.db then
        ns.db.window.graphOut = on
    end
    saveWindow()
end

-- Hides the macro icons and gives their room to the panes. The tabs and the button stay where they are.
local function setExpanded(on)
    widgets.macroBar.showIcons(not on)
    widgets.macroRow:SetHeight(on and UI.MacroBar.TABS_HEIGHT or MACRO_ROW_HEIGHT)
    widgets.expanded = on
    widgets.expandButton:SetText(on and L.UI_SHOW_MACROS or L.UI_HIDE_MACROS)
    fit(widgets.expandButton)
    if ns.db then
        ns.db.window.expanded = on
    end
end

-- A checkbox of the row below the code. Returns it and its label.
local function checkbox(text, onClick)
    local t = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    t:SetSize(24, 24)
    local label = t.Text or t.text -- the field name differs between client versions
    if not label then
        label = t:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("LEFT", t, "RIGHT", 2, 1)
    end
    label:SetFontObject("GameFontHighlight")
    label:SetText(text)
    -- Clicking the label toggles too (found in game: only the box did).
    t:SetHitRectInsets(0, -(label:GetStringWidth() + 4), 0, 0)
    t:SetScript("OnClick", onClick)
    return t, label
end

-- Fit and Own window at the right end of the checkbox row; Hide macros next to the macro tabs.
local function buildRoomButtons(codeBox)
    local function tip(b, text)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(text, nil, nil, nil, nil, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local expand = button(widgets.macroRow, L.UI_HIDE_MACROS, function() setExpanded(not widgets.expanded) end)
    expand:SetPoint("TOPRIGHT", widgets.macroRow, "TOPRIGHT", 0, -5)
    tip(expand, L.UI_HIDE_MACROS_TIP)
    local colours = button(widgets.macroRow, L.UI_COLOURS, function(self) UI.Settings.menu(self) end)
    colours:SetPoint("RIGHT", expand, "LEFT", -4, 0)
    tip(colours, L.UI_COLOURS_TIP)
    widgets.macroBar.search:SetPoint("RIGHT", colours, "LEFT", -14, 0)
    local out = button(frame, L.UI_GRAPH_OUT, function() setGraphOut(not widgets.graphOut) end)
    out:SetPoint("TOPRIGHT", codeBox, "BOTTOMRIGHT", 0, -5)
    local fitButton = button(frame, L.UI_GRAPH_FIT, function()
        widgets.graph:fit()
        saveZoom(widgets.graph.camera.z)
    end)
    fitButton:SetWidth(50)
    tip(fitButton, L.UI_GRAPH_FIT_TIP)
    local zoom = fitButton:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    zoom:SetPoint("RIGHT", fitButton, "LEFT", -6, 0)
    UI.Theme.words(zoom, "muted")
    -- Right of the checkboxes.
    widgets.undo = button(frame, L.EDIT_UNDO, function() widgets.code:undo() end)
    widgets.redo = button(frame, L.EDIT_REDO, function() widgets.code:undo(true) end)
    for _, b in ipairs({ widgets.undo, widgets.redo }) do
        b:SetWidth(math.max(60, b:GetTextWidth() + 24))
    end
    local lastLabel = widgets.paneLabels[#widgets.paneLabels]
    widgets.undo:SetPoint("LEFT", widgets.paneToggles[PANE_IDS[#PANE_IDS]], "RIGHT", lastLabel:GetStringWidth() + 20, 0)
    widgets.redo:SetPoint("LEFT", widgets.undo, "RIGHT", 4, 0)
    local advanced, label = checkbox(L.UI_ADVANCED, function() widgets.setAdvanced(not widgets.advanced) end)
    advanced:SetPoint("LEFT", widgets.redo, "RIGHT", 8, 0)
    advanced.isAdvanced, widgets.advancedLabel = true, label
    tip(advanced, L.UI_ADVANCED_TIP)
    widgets.advancedToggle = advanced
    widgets.expandButton, widgets.outButton, widgets.fitButton, widgets.zoomLabel = expand, out, fitButton, zoom
end

-- Simple or Advanced: what the graph offers, never what it shows (#72).
function widgets.setAdvanced(on)
    widgets.advanced = on
    widgets.advancedToggle:SetChecked(on)
    if ns.db then
        ns.db.window.advanced = on
    end
    widgets.graph:draw()
    widgets.editPanel:refresh()
end

-- Undo and Redo, next to the code they share their steps with (#69).
function widgets.updateHistory()
    if widgets.undo then
        local history = widgets.code.history
        widgets.undo:SetEnabled(history:canUndo())
        widgets.redo:SetEnabled(history:canRedo())
    end
end

local function buildEditing()
    widgets.editPanel = UI.EditPanel.build(frame, {
        doc = function() return doc end,
        code = function() return widgets.code end,
        window = function() return graphOut() and widgets.graphWindow.frame or frame end,
        block = function(id) return widgets.graph:blockOf(id) end,
        pick = pick,
        spells = function() return ns.Lookups.spells() end,
        advanced = function() return widgets.advanced end,
        setAdvanced = widgets.setAdvanced,
        onClose = function()
            if not widgets.code.edit:HasFocus() then
                widgets.followCaret(nil) -- it kept its block lit
            end
        end,
        shorten = function() widgets.shorten() end,
        refuse = refuse,
    })
end

---------------------------------------------------------------- showing the document

local function paintCounter(d)
    local near = d.limit - d.count < NEAR_LIMIT
    widgets.counter:SetTextColor(UI.Theme.rgba(d.over and "error" or near and "warning" or "counter"))
end

local function refresh(d, settled)
    widgets.counter:SetFormattedText(L.UI_COUNTER, d.count, d.limit)
    paintCounter(d)
    local picked = settled and widgets.picked
    if not settled then
        widgets.pinned, widgets.picked = false, nil
    end
    showRows(UI.ExplainText.rows(d))
    if not settled then
        widgets.editPanel:changed()
    end
    widgets.graph:show(d)
    if picked then
        widgets.followCaret(picked.at) -- the clicked block stays lit
    end
    widgets.updateActions()
    local rows = UI.ProblemText.rows(d)
    widgets.problemsTitle:SetFormattedText(L.UI_PROBLEMS, #rows)
    widgets.showProblems(rows)
end

-- Another colour preset was picked (#62): the same macro in the same place, drawn again.
UI.Theme.onChange(function()
    if not frame then
        return
    end
    paintCounter(doc)
    local followed, scroll = widgets.followed, widgets.explainScroll:GetVerticalScroll()
    showRows(UI.ExplainText.rows(doc))
    widgets.followed = followed
    for i, row in ipairs(widgets.rowList) do
        if followed and followed.rows[i] then
            widgets.showRow(widgets.rows[i], row, followed)
        end
    end
    widgets.explainScroll:SetVerticalScroll(scroll)
    widgets.graph:draw()
    widgets.showProblems(UI.ProblemText.rows(doc))
    widgets.code:recolour()
    widgets.editPanel:refresh()
end)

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
    frame:SetResizable(true) -- wider only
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
        widgets.openMacro(entry)
    end, function()
        if widgets.expanded then
            setExpanded(false) -- a tab shows its macros
        end
    end, function(entry)
        -- Both steps wait until the key press is over, or the same Enter could answer the question, or add a line to
        -- the code.
        widgets.macroBar.search:ClearFocus()
        C_Timer.After(0, function()
            widgets.openMacro(entry, function()
                C_Timer.After(0, function() widgets.goTo("code") end)
            end)
        end)
    end)
    widgets.macroBar.search:SetScript("OnTabPressed", function()
        widgets.goTo(IsShiftKeyDown() and "code" or "name")
    end)

    -- The macro's name and its actions (#33), with what came of them on the right.
    local nameLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    nameLabel:SetPoint("TOPLEFT", macroRow, "BOTTOMLEFT", 2, -12)
    nameLabel:SetText(L.UI_NAME)
    widgets.nameLabel = nameLabel
    local nameBox = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    nameBox:SetSize(150, 22)
    nameBox:SetPoint("LEFT", nameLabel, "RIGHT", 10, 0)
    nameBox:SetAutoFocus(false)
    nameBox:SetMaxLetters(UI.MacroStore.NAME_MAX)
    nameBox:SetScript("OnEnterPressed", nameBox.ClearFocus)
    nameBox:SetScript("OnEscapePressed", nameBox.ClearFocus)
    nameBox:SetScript("OnTextChanged", function() widgets.updateActions() end)
    nameBox:SetScript("OnTabPressed", function()
        widgets.goTo(IsShiftKeyDown() and "search" or "code")
    end)
    nameBox:SetScript("OnKeyDown", function(_, key)
        if key == "S" and IsControlKeyDown() then
            widgets.saveMacro()
        elseif key == "F" and IsControlKeyDown() then
            widgets.goTo("search")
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
    local new = button(frame, L.UI_NEW, function() widgets.startNew() end)
    new:SetPoint("LEFT", iconButton, "RIGHT", 10, 0)
    local examples = button(frame, L.UI_EXAMPLES, function()
        widgets.iconPicker.hide()
        widgets.examples:open()
    end)
    examples:SetPoint("LEFT", new, "RIGHT", 4, 0)
    local save = button(frame, L.UI_SAVE, function() widgets.saveMacro() end)
    save:SetPoint("LEFT", examples, "RIGHT", 4, 0)
    local revert = button(frame, L.UI_REVERT, function() widgets.revertMacro() end)
    revert:SetPoint("LEFT", save, "RIGHT", 4, 0)
    local delete = button(frame, L.UI_DELETE, function() widgets.deleteMacro() end)
    delete:SetPoint("LEFT", revert, "RIGHT", 4, 0)
    widgets.save, widgets.revert, widgets.delete = save, revert, delete
    for _, b in ipairs({ new, examples, save, revert, delete }) do -- leaves room for what came of them
        b:SetWidth(math.max(60, b:GetTextWidth() + 24))
    end
    local status = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    status:SetPoint("LEFT", delete, "RIGHT", 10, 0)
    status:SetPoint("RIGHT", frame, "RIGHT", -16, 0)
    status:SetJustifyH("LEFT")
    widgets.status = status

    -- The code box, always visible.
    local codeBox = create("Frame", frame, "InsetFrameTemplate")
    widgets.codeBox = codeBox
    UI.Theme.pane(codeBox)
    layoutCode(false)
    buildCodePane(codeBox)
    buildEditing()

    -- Pane toggles: native checkboxes, side by side. A ticked box shows its pane; the last ticked one
    -- won't untick.
    widgets.paneToggles = {}
    local prev
    for _, id in ipairs(PANE_IDS) do
        local t, label = checkbox(L[PANE_TITLES[id]], function(self)
            if panes:toggle(id) then
                if ns.db then
                    ns.db.window.panes = panes:state()
                end
                if id == "graph" and widgets.graphOut then
                    setGraphOut(true, ns.db and ns.db.window.graphRect)
                else
                    layoutPanes()
                end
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
    UI.Theme.pane(problemsBox)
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
    widgets.problemsBox = problemsBox

    -- The pane row fills the space between the toggles and the Problems strip.
    local host = CreateFrame("Frame", nil, frame)
    host:SetPoint("TOPLEFT", widgets.paneToggles[PANE_IDS[1]], "BOTTOMLEFT", 4, -6)
    host:SetPoint("BOTTOMRIGHT", problemsBox, "TOPRIGHT", 0, PANES_BOTTOM)
    widgets.paneHost, widgets.panes = host, {}
    buildRoomButtons(codeBox)
    widgets.graphWindow = UI.GraphWindow.build(frame, {
        onClose = function() setGraphOut(false) end,
        onMoved = function() saveWindow() end,
    })
    UI.GraphWindow.grip(frame, function() saveWindow() end)
    for _, id in ipairs(PANE_IDS) do
        local pane = create("Frame", host, "InsetFrameTemplate")
        UI.Theme.pane(pane)
        PANE_BUILDERS[id](pane)
        widgets.panes[id] = pane
    end

    -- Escape closes the window: Blizzard hides UISpecialFrames entries from its own secure Escape
    -- path. The game menu's Escape-handler registry looked cleaner, but an add-on handler there
    -- taints Blizzard's chain: in game it raised "blocked from an action only available to the
    -- Blizzard UI".
    table.insert(UISpecialFrames, FRAME_NAME)

    -- Native sounds on open and close; overlay panels never outlive the window.
    frame:HookScript("OnShow", function()
        UI.Sound("IG_CHARACTER_INFO_OPEN")
        widgets.settleSoon()
    end)
    frame:HookScript("OnHide", function()
        UI.Sound("IG_CHARACTER_INFO_CLOSE")
        widgets.iconPicker.hide()
        widgets.examples.hide()
        widgets.shortenPreview.hide()
        widgets.confirm.hide()
        widgets.macroBar.clearSearch() -- the window opens with every macro in its slot
        ns.SpellNames.forget()
    end)

    widgets.confirm = UI.Confirm.build(frame)
    widgets.shortenPreview = UI.ShortenPreview.build(frame, function(text)
        widgets.code:replace(text, #text)
    end)
    widgets.examples = UI.ExamplePicker.build(frame, {
        onPick = function(row) widgets.openExample(row) end,
        onBack = function() widgets.backToMine() end,
        place = placeOf("examplesAt"),
        yields = function() return widgets.editPanel.id ~= nil or widgets.shortenPreview.isShown() end,
        avoid = function() return graphOut() and UI.GraphWindow.rect(widgets.graphWindow.frame) or nil end,
    })
    widgets.iconPicker = UI.IconPicker.build(frame, function(icon)
        UI.pendingIcon = icon
        widgets.updateActions()
    end, placeOf("iconAt"))

    -- Until the draft is restored, the empty start-up text must not count as "nothing unsaved":
    -- that wiped every draft on the first /bpm after a reload (found in game).
    widgets.restoring = true
    panes = UI.Panes.new(PANE_IDS, ns.db and ns.db.window.panes)
    doc = UI.Document.new(ns.Lookups)
    doc:onChange(refresh)
    doc:setText("")
    restoreWindow()
    layoutPanes()
    host:SetScript("OnSizeChanged", layoutPanes)
    setExpanded(ns.db ~= nil and ns.db.window.expanded == true)
    widgets.setAdvanced(ns.db ~= nil and ns.db.window.advanced == true)
    widgets.graph:home(savedZoom())
    restoreDraft()
    widgets.updateHistory()
    widgets.wantsGraphOut = ns.db ~= nil and ns.db.window.graphOut == true -- once the window is open
    frame:Hide()
end

function UI.Toggle()
    if not frame then
        build()
    end
    frame:SetShown(not frame:IsShown())
    if frame:IsShown() then
        -- The screen may have changed size since last time (UI scale, resolution).
        local width = UIParent:GetWidth()
        if frame.SetResizeBounds then
            frame:SetResizeBounds(WIDTH, HEIGHT, math.max(WIDTH, width), HEIGHT)
        end
        frame:SetWidth(math.max(WIDTH, math.min(frame:GetWidth(), width)))
        widgets.macroBar:refresh()
        if widgets.wantsGraphOut or graphOut() then
            widgets.wantsGraphOut = nil
            setGraphOut(true, ns.db and ns.db.window.graphRect)
        end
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
        graph = widgets.graph:state(),
        graphOut = graphOut(),
        expanded = widgets.expanded,
        width = frame:GetWidth(),
        screen = { UIParent:GetWidth(), UIParent:GetHeight() },
        editing = widgets.editPanel.id,
        advanced = widgets.advanced,
        undo = widgets.code.history:canUndo(),
        redo = widgets.code.history:canRedo(),
        text = doc.text,
        same = widgets.code:text() == doc.text, -- the box without its colours
        followed = widgets.followed and ((widgets.followed.id or "row") .. "@" .. widgets.followed.first) or nil,
        colours = select(2, widgets.code.edit:GetText():gsub("|cfe", "")),
        count = doc.count,
        problems = #doc.report.diagnostics,
        open = UI.open and (UI.open.tab .. ":" .. UI.open.name) or nil,
        tab = widgets.macroBar.tab,
        search = widgets.macroBar.query,
        icons = #ns.UI.MacroList.entries(widgets.macroBar.tab),
    }
end
