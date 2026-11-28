-- Word jumps for the code box (Ctrl+Left / Ctrl+Right). WoW's multi-line EditBox has none: there it
-- jumps much further (found in game). Positions are 0-based byte offsets, as the EditBox uses them.
-- Words, punctuation runs and line breaks are separate stops; multi-byte letters are never split.
local _, ns = ...
ns.UI = ns.UI or {}

local TextNav = {}
ns.UI.TextNav = TextNav

local byte = string.byte

-- "space", "nl", "word" or "punct" for the byte at i (1-based). UTF-8 bytes count as word bytes.
local function class(text, i)
    local b = byte(text, i)
    if b == 32 or b == 9 then
        return "space"
    elseif b == 10 or b == 13 then
        return "nl"
    elseif b >= 128 or (b >= 48 and b <= 57) or (b >= 65 and b <= 90) or (b >= 97 and b <= 122) or b == 95 then
        return "word"
    end
    return "punct"
end

-- The start of the next word after position p.
function TextNav.wordRight(text, p)
    local n = #text
    if p >= n then
        return n
    end
    local i = p + 1
    local c = class(text, i)
    if c == "nl" then
        return p + 1
    end
    if c ~= "space" then
        while i <= n and class(text, i) == c do
            i = i + 1
        end
    end
    while i <= n and class(text, i) == "space" do
        i = i + 1
    end
    return i - 1
end

-- The start of the word before position p.
function TextNav.wordLeft(text, p)
    if p <= 0 then
        return 0
    end
    local i = p
    if class(text, i) == "nl" then
        return p - 1
    end
    while i >= 1 and class(text, i) == "space" do
        i = i - 1
    end
    if i < 1 then
        return 0
    end
    if class(text, i) == "nl" then
        return i
    end
    local c = class(text, i)
    while i >= 1 and class(text, i) == c do
        i = i - 1
    end
    return i
end
