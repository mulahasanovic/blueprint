-- Macro text → coloured spans → the text the code box shows, and back (#42). Pure: no frames and no
-- WoW calls. Our colour codes use alpha "fe" (|cfeRRGGBB…|r), so strip() can tell them from the
-- codes inside a pasted item link, which belong to the macro and stay.
--
-- The box doubles a typed | to ||. A single | only comes with a chat link (or odd pasted text); a
-- colour code next to one would merge with it, so that text stays uncoloured.
local _, ns = ...
ns.UI = ns.UI or {}

local Highlight = {}
ns.UI.Highlight = Highlight

local byte, sub, find = string.byte, string.sub, string.find

local OURS = "^|cfe%x%x%x%x%x%x"
local OPEN_LENGTH = 10 -- |cfeRRGGBB

-- Token kind → colour class. Kinds not listed (whitespace, chat lines, links) keep the box's colour.
local CLASS = {
    command = "command", meta = "command",
    cond = "condition", colon = "condition", arg = "condition", argSep = "condition",
    at = "unit", targetEq = "unit", unit = "unit",
    action = "action", bang = "action",
    resetValue = "number",
    lbracket = "code", rbracket = "code", comma = "code", semicolon = "code", stepSep = "code",
    resetKey = "code", raw = "code",
}

local RANK = { warning = 1, error = 2 } -- info is a tip, not a problem: not marked

-- How many | directly precede position i (exclusive).
local function pipesBefore(text, i)
    local n = 0
    while byte(text, i - 1 - n) == 124 do
        n = n + 1
    end
    return n
end

-- Is there a character boundary between bytes i - 1 and i? Not inside a UTF-8 letter or a ||.
local function isBoundary(text, i)
    local b = byte(text, i)
    if not b then
        return true
    end
    if b >= 128 and b < 192 then
        return false
    end
    return not (b == 124 and pipesBefore(text, i) % 2 == 1)
end

-- A problem on nothing but spaces, or on no text at all (an indented line, an empty step), can't be
-- seen in colour, so it grows over the next word on its line, or the word before it at the line's end.
local function widenToWord(text, tokens, s, e)
    if find(sub(text, s, e), "%S") then
        return s, e
    end
    local before
    for _, t in ipairs(tokens) do
        if find(sub(text, t.s, t.e), "%S") then
            if t.s > e then
                if not find(sub(text, e + 1, t.s - 1), "\n", 1, true) then
                    return s, t.e
                end
                break
            elseif t.e < s then
                before = t
            end
        end
    end
    if before and not find(sub(text, before.e + 1, s - 1), "\n", 1, true) then
        return before.s, e
    end
    return s, e
end

-- Severity per byte for the errors and warnings, widened to whole characters.
local function marks(text, tokens, diagnostics)
    local out = {}
    for _, d in ipairs(diagnostics or {}) do
        local rank = RANK[d.severity]
        if rank then
            local s, e = widenToWord(text, tokens, math.max(d.s, 1), math.min(d.e, #text))
            while s > 1 and not isBoundary(text, s) do
                s = s - 1
            end
            while e < #text and not isBoundary(text, e + 1) do
                e = e + 1
            end
            for i = s, e do
                if not out[i] or RANK[out[i]] < rank then
                    out[i] = d.severity
                end
            end
        end
    end
    return out
end

-- The spans covering the whole text, in order: { s, e, class, severity }. class and severity are nil
-- for plain text; neighbours that look the same are one span.
function Highlight.spans(text, tokens, diagnostics)
    local out, mark = {}, marks(text, tokens, diagnostics)
    local last
    for _, t in ipairs(tokens) do
        local class = CLASS[t.kind]
        for i = t.s, t.e do
            local severity = t.kind ~= "link" and mark[i] or nil -- a link keeps its own colours
            if last and last.class == class and last.severity == severity then
                last.e = i
            else
                last = { s = i, e = i, class = class, severity = severity }
                out[#out + 1] = last
            end
        end
    end
    return out
end

local function colourOf(span)
    local colours = ns.UI.ExplainText.COLOURS
    if span.severity == "error" then
        return colours.error
    elseif span.severity == "warning" then
        return colours.unknown
    end
    return span.class and colours[span.class]
end

-- The text to show, and toDisplay[offset in text] = offset in the shown text. Offsets are 0-based
-- caret positions in bytes. After a coloured span's last letter, the caret sits before its |r.
function Highlight.display(text, spans)
    local parts, toDisplay, at = {}, { [0] = 0 }, 0
    for _, span in ipairs(spans) do
        local piece = sub(text, span.s, span.e)
        local colour = colourOf(span)
        if colour and (find((piece:gsub("||", "")), "|", 1, true) or pipesBefore(text, span.s) % 2 == 1) then
            colour = nil
        end
        if colour then
            parts[#parts + 1] = "|cfe" .. sub(colour, 3)
            at = at + OPEN_LENGTH
        end
        for i = span.s, span.e do
            at = at + 1
            toDisplay[i] = at
        end
        parts[#parts + 1] = piece
        if colour then
            parts[#parts + 1] = "|r"
            at = at + 2
        end
    end
    return table.concat(parts), toDisplay
end

-- The shown text without our colour codes, and toPlain[offset in shown] = offset in the result.
-- A |r that closes nothing is ours too: deleting a selection can take the opening code and leave it.
function Highlight.strip(shown)
    local parts, toPlain = {}, { [0] = 0 }
    local open = {} -- one entry per unclosed colour: true for ours
    local i, at = 1, 0
    local function take(length, keep)
        for k = i, i + length - 1 do
            at = at + (keep and 1 or 0)
            toPlain[k] = at
        end
        if keep then
            parts[#parts + 1] = sub(shown, i, i + length - 1)
        end
        i = i + length
    end
    while i <= #shown do
        local nextByte = byte(shown, i) == 124 and byte(shown, i + 1)
        if nextByte == 124 then -- ||
            take(2, true)
        elseif nextByte == 99 and find(shown, OURS, i) then -- |c, ours
            open[#open + 1] = true
            take(OPEN_LENGTH, false)
        elseif nextByte == 99 then -- |c, a link's
            open[#open + 1] = false
            take(2, true)
        elseif nextByte == 114 then -- |r
            take(2, table.remove(open) == false)
        else
            take(1, true)
        end
    end
    return table.concat(parts), toPlain
end
