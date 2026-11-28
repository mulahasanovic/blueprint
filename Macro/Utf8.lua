-- Pure UTF-8 helpers (stock Lua 5.1, no WoW globals). The 255 limit counts characters, not bytes.
local _, ns = ...
ns.Macro = ns.Macro or {}

local Utf8 = {}
ns.Macro.Utf8 = Utf8

local byte = string.byte

-- Length of the sequence a lead byte starts, or nil if it can't start one.
local function sequenceLength(b)
    if b < 0x80 then
        return 1
    elseif b >= 0xC2 and b <= 0xDF then
        return 2
    elseif b >= 0xE0 and b <= 0xEF then
        return 3
    elseif b >= 0xF0 and b <= 0xF4 then
        return 4
    end
    return nil
end

-- Number of characters in text. Each byte that isn't part of a valid sequence counts as one
-- character, so this never fails on invalid UTF-8.
function Utf8.len(text)
    local count, i, n = 0, 1, #text
    while i <= n do
        local size = sequenceLength(byte(text, i)) or 1
        for j = i + 1, i + size - 1 do
            local c = byte(text, j)
            if not c or c < 0x80 or c > 0xBF then
                size = 1
                break
            end
        end
        count = count + 1
        i = i + size
    end
    return count
end
