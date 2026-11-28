-- Word jumps and word deletes for the code box (Ctrl+Left / Ctrl+Right, Ctrl+Backspace /
-- Ctrl+Delete), like any text editor (user, after the in-game pass): words are separated only by
-- spaces and tabs, with no macro rules, so punctuation belongs to the word around it. A line break is
-- a stop of its own, so a jump or delete never crosses into the next line (user: WoW's own
-- Ctrl+Backspace deleted the word on the line above). Positions are 0-based byte offsets, as the EditBox uses them, and
-- multi-byte letters are never split (their bytes are never spaces).
local _, ns = ...
ns.UI = ns.UI or {}

local TextNav = {}
ns.UI.TextNav = TextNav

local byte = string.byte

local function isBlank(text, i)
    local b = byte(text, i)
    return b == 32 or b == 9
end

local function isBreak(text, i)
    local b = byte(text, i)
    return b == 10 or b == 13
end

-- The start of the next word after position p, or the end of the line.
function TextNav.wordRight(text, p)
    local n, i = #text, p + 1
    if i <= n and isBreak(text, i) then
        return p + 1 -- just over the line break
    end
    while i <= n and not isBlank(text, i) and not isBreak(text, i) do
        i = i + 1
    end
    while i <= n and isBlank(text, i) do
        i = i + 1
    end
    return math.min(i - 1, n)
end

-- The start of the word before position p (or of the word p is inside), or the start of the line.
function TextNav.wordLeft(text, p)
    local i = p
    if i >= 1 and isBreak(text, i) then
        return p - 1 -- just over the line break
    end
    while i >= 1 and isBlank(text, i) do
        i = i - 1
    end
    while i >= 1 and not isBlank(text, i) and not isBreak(text, i) do
        i = i - 1
    end
    return math.max(i, 0)
end

-- Ctrl+Backspace: the text without the word before p, and the new caret.
function TextNav.deleteWordLeft(text, p)
    local from = TextNav.wordLeft(text, p)
    return text:sub(1, from) .. text:sub(p + 1), from
end

-- Ctrl+Delete: the text without the word after p, and the caret (which stays).
function TextNav.deleteWordRight(text, p)
    local to = TextNav.wordRight(text, p)
    return text:sub(1, p) .. text:sub(to + 1), p
end
