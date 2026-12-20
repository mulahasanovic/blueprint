-- The code box (#43): a multi-line EditBox that colours the macro while you type. The box holds the
-- coloured text; everything outside this file gets and gives plain text and plain positions (0-based
-- byte offsets), so colour codes never reach the counter, drafts or saved macros.
-- How the game's EditBox treats colour codes was measured in #41. Shortcuts: Keys.lua.
local _, ns = ...
ns.UI = ns.UI or {}
local UI = ns.UI

local CodeView = {}
UI.CodeView = CodeView

local View = {}

-- Was this text read from a macro with colour codes of its own that strip() would remove? Very rare
-- (another add-on wrote it); it is shown uncoloured so its bytes stay exact.
local function hasOwnCodes(text)
    return text:find("|", 1, true) ~= nil and (UI.Highlight.strip(text)) ~= text
end

-- The plain text and caret, read from the box.
function View:read()
    local shown, at = self.edit:GetText(), self.edit:GetCursorPosition()
    if self.uncoloured then
        return shown, at
    end
    if shown ~= self.strippedFrom then -- asked for several times per letter
        self.strippedFrom, self.stripped, self.toPlain = shown, UI.Highlight.strip(shown)
    end
    local text, toPlain = self.stripped, self.toPlain
    return text, toPlain[at] or #text
end

function View:text()
    return (self:read())
end

function View:caret()
    local _, at = self:read()
    return at
end

-- A plain position as a position in the box.
function View:toShown(at)
    return self.toDisplay and self.toDisplay[at] or at
end

function View:setCaret(at)
    self.edit:SetCursorPosition(self:toShown(at))
    self.tracked = at
end

-- Reports the caret when it has moved, or that there is none (the box isn't in use).
function View:reportCaret()
    local at = self.edit:HasFocus() and self:caret() or nil
    if at ~= self.reported then
        self.reported = at
        self.onCaret(at)
    end
end

-- The same on the next frame, once per frame: WoW's own word jump comes just before ours (Keys.lua).
function View:caretMoved()
    if self.caretQueued then
        return
    end
    self.caretQueued = true
    C_Timer.After(0, function()
        self.caretQueued = false
        self:reportCaret()
    end)
end

-- Tells the owner about the text, then shows it coloured with the caret at `caret`.
-- placeCaret: move the caret even when the box already shows the right thing.
-- typing: the player is writing at the caret.
function View:update(text, caret, placeCaret, typing)
    self.lastText = text
    self.typedAt = typing and caret or nil
    self.hint:SetShown(text == "")
    self.tokens, self.diagnostics = self.onChange(text, typing and caret or nil)
    local edit = self.edit
    if edit.IsInIMECompositionMode and edit:IsInIMECompositionMode() then
        return -- rewriting the box would cancel the letter; the finished letter colours it
    end
    self:show(text, caret, placeCaret)
    if self.opening then -- a macro just opened reads from the top: follow only once the caret moves
        self.reported = self.edit:HasFocus() and self:caret() or nil
        return
    end
    self.reported = nil -- new text, new explanation: report even the same position
    self:reportCaret()
end

-- Puts the text in the box with its colours, unless it's there already.
function View:show(text, caret, placeCaret)
    local edit = self.edit
    local shown, toDisplay = text, nil
    self.uncoloured = hasOwnCodes(text)
    if not self.uncoloured then
        shown, toDisplay = UI.Highlight.display(text, UI.Highlight.spans(text, self.tokens, self.diagnostics))
    end
    self.toDisplay = toDisplay
    local rewrite = edit:GetText() ~= shown
    if rewrite then
        self.busy = true
        edit:SetText(shown)
        self.busy = false
    end
    if rewrite or placeCaret then
        self:setCaret(caret)
    end
end

-- The colours changed, not the text: the caret and what was selected for the player stay.
function View:recolour()
    local edit = self.edit
    if not self.tokens or edit.IsInIMECompositionMode and edit:IsInIMECompositionMode() then
        return
    end
    local text, caret = self:read()
    local from, to = self:selection()
    self:show(text, caret)
    if from then
        self:highlight(from, to)
    end
end

-- The player has stopped typing: says and colours what was left out.
function View:settle()
    local text, caret = self:read()
    if caret == self.typedAt then
        self:update(text, caret)
    else -- something else is selected by now, which new colours would undo: they come with the next change
        self.tokens, self.diagnostics = self.onChange(text)
    end
end

-- Shows another text, caret at the end unless given. Not an undo step.
function View:setText(text, caret)
    self:update(text, math.max(0, math.min(caret or #text, #text)), true)
end

-- Opens a macro: its text with a fresh undo history.
function View:load(text)
    self.opening = true
    self:setText(text)
    self.opening = false
    self.history = UI.History.new(text)
    self.onHistory()
end

-- Replaces the text as one undoable step (fixes, Shorten, word deletes).
function View:replace(text, caret)
    self:setText(text, caret)
    self.history:record(text, self.tracked, GetTime(), true)
    self.onHistory()
end

-- Goes a step back, or forward again. Does nothing when there is none.
function View:undo(redo)
    local state
    if redo then
        state = self.history:redo()
    else
        state = self.history:undo()
    end
    if state then
        self:setText(state.text, state.cursor)
        self.onHistory()
    end
end

-- Highlights plain offsets from (inclusive) to (exclusive).
function View:highlight(from, to)
    self.edit:HighlightText(self:toShown(from), self:toShown(to))
end

-- Highlights an AST span (1-based, inclusive), or nothing. focus: also put the caret at its start.
function View:select(span, focus)
    self.marked = nil
    if not span then
        self.edit:HighlightText(0, 0)
        return
    end
    if focus then
        self.edit:SetFocus()
        self:setCaret(span.s - 1)
        self.marked = { from = span.s - 1, to = span.e, text = self:text() }
    end
    self:highlight(span.s - 1, span.e)
end

-- What was selected for the player (a clicked block or sentence) and still is: plain offsets, to exclusive.
-- The game doesn't tell what the player selected.
function View:selection()
    local m = self.marked
    local text, caret = self:read()
    if m and m.text == text and m.from == caret then
        return m.from, m.to
    end
end

function View:focus()
    self.edit:SetFocus()
end

-- pane: the frame to fill; scroll: its scroll frame. opts:
--   onChange(text, typingAt) → tokens, diagnostics   the text changed; returns what to colour it by
--   onCaret(at)   the caret moved to a plain position; nil when the box isn't in use
--   onHistory()   there may be something else to undo or redo
--   onEscape() → true when it took the key; otherwise Escape leaves the box
--   onSave(), onShiftTab(), onFocusLost()
--   onDrop(entry)   a spell or item was dropped on the box, or Shift-clicked while typing in it
function CodeView.build(pane, scroll, opts)
    local edit = CreateFrame("EditBox", nil, scroll)
    local view = { edit = edit, history = UI.History.new(""), onChange = opts.onChange, onSave = opts.onSave,
        onCaret = opts.onCaret, onHistory = opts.onHistory or function() end }
    for k, v in pairs(View) do
        view[k] = v
    end
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject(ChatFontNormal)
    UI.Theme.words(edit, "text") -- what has no colour code of its own
    edit:SetMaxLetters(0) -- no limit: a long paste must arrive whole so Shorten can help (#26)
    edit:SetScript("OnEscapePressed", function()
        if not (opts.onEscape and opts.onEscape()) then
            edit:ClearFocus()
        end
    end)
    edit:SetScript("OnEditFocusGained", function() view:caretMoved() end)
    edit:SetScript("OnEditFocusLost", function()
        opts.onFocusLost()
        view:reportCaret()
    end)
    edit:SetScript("OnTextChanged", function(_, userInput)
        if view.busy then
            return
        end
        local text, caret = view:read()
        if not userInput and text == view.lastText then
            return -- our own SetText, in case the game reports it later
        end
        view.tracked = caret -- a paste with Ctrl held moves it too
        -- Typing and pasting. WoW's own word delete is left out: ours replaces it as one step (Keys.lua).
        if userInput and not view.wordDelete then
            view.history:record(text, caret, GetTime())
            view.onHistory()
        end
        view:update(text, caret, false, userInput)
    end)
    -- Our own copy of the caret for word jumps: clicks, typing and plain arrows update it; WoW's own
    -- Ctrl+arrow move (with Ctrl held) does not.
    edit:SetScript("OnCursorChanged", function()
        if view.busy then
            return
        end
        if not IsControlKeyDown() then
            view.tracked = view:caret()
        end
        view:caretMoved()
    end)
    -- Shift+Tab goes back to the name (Tab from the name comes here).
    edit:SetScript("OnTabPressed", function()
        if IsShiftKeyDown() then
            opts.onShiftTab()
        end
    end)
    UI.CodeKeys.attach(view)

    scroll:SetScrollChild(edit)
    scroll:SetScript("OnSizeChanged", function(_, w)
        edit:SetWidth(w)
    end)
    -- Clicking anywhere in the code area starts typing, at the end of the text (user: only the lines
    -- with text took clicks, because the box is only as tall as its text).
    local function typeAtEnd()
        if not edit:HasFocus() and not ns.Lookups.isHolding() then -- a drop goes where the caret was
            edit:SetFocus()
            view:setCaret(#view:text())
        end
    end
    pane:EnableMouse(true)
    pane:SetScript("OnMouseDown", typeAtEnd)
    scroll:EnableMouse(true)
    scroll:SetScript("OnMouseDown", typeAtEnd)
    for _, target in ipairs({ edit, scroll, pane }) do
        UI.Drops.attach(target, opts.onDrop)
    end
    UI.Drops.watchLinks(function() return edit:IsVisible() and edit:HasFocus() end, opts.onDrop)

    view.hint = pane:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    view.hint:SetPoint("TOPLEFT", 10, -10)
    view.hint:SetText(ns.L.UI_PASTE_HINT)
    return view
end
