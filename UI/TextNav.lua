-- Word jumps for the code box (Ctrl+Left / Ctrl+Right), like any text editor (user, after the
-- in-game pass): words are separated only by spaces, tabs and line breaks, with no macro rules, so
-- punctuation belongs to the word around it. WoW's multi-line EditBox has no word jumps of its own
-- (there it jumps much further). Positions are 0-based byte offsets, as the EditBox uses them, and
-- multi-byte letters are never split (their bytes are never spaces).
local _, ns = ...
ns.UI = ns.UI or {}

local TextNav = {}
ns.UI.TextNav = TextNav

local byte = string.byte

local function isSpace(text, i)
    local b = byte(text, i)
    return b == 32 or b == 9 or b == 10 or b == 13
end

-- The start of the next word after position p.
function TextNav.wordRight(text, p)
    local n, i = #text, p + 1
    while i <= n and not isSpace(text, i) do
        i = i + 1
    end
    while i <= n and isSpace(text, i) do
        i = i + 1
    end
    return math.min(i - 1, n)
end

-- The start of the word before position p (or of the word p is inside).
function TextNav.wordLeft(text, p)
    local i = p
    while i >= 1 and isSpace(text, i) do
        i = i - 1
    end
    while i >= 1 and not isSpace(text, i) do
        i = i - 1
    end
    return math.max(i, 0)
end
