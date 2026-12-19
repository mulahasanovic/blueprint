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

-- The characters of text, in order. Each byte that isn't part of a valid sequence counts as one
-- character, so this never fails on invalid UTF-8.
function Utf8.chars(text)
    local out, i, n = {}, 1, #text
    while i <= n do
        local size = sequenceLength(byte(text, i)) or 1
        for j = i + 1, i + size - 1 do
            local c = byte(text, j)
            if not c or c < 0x80 or c > 0xBF then
                size = 1
                break
            end
        end
        out[#out + 1] = text:sub(i, i + size - 1)
        i = i + size
    end
    return out
end

-- Number of characters in text.
function Utf8.len(text)
    return #Utf8.chars(text)
end

-- A character without its capital: English, Western European and Cyrillic letters. Lua 5.1's lower()
-- only knows the first.
function Utf8.lower(char)
    local a, b = byte(char, 1, 2)
    if not b then
        return char:lower()
    elseif #char == 2 and a == 0xC3 and b >= 0x80 and b <= 0x9E and b ~= 0x97 then -- À to Þ, without ×
        return string.char(a, b + 0x20)
    elseif #char == 2 and a == 0xD0 and b >= 0x80 and b <= 0x8F then -- Ѐ to Џ
        return string.char(0xD1, b + 0x10)
    elseif #char == 2 and a == 0xD0 and b >= 0x90 and b <= 0x9F then -- А to П
        return string.char(a, b + 0x20)
    elseif #char == 2 and a == 0xD0 and b >= 0xA0 and b <= 0xAF then -- Р to Я
        return string.char(0xD1, b - 0x20)
    end
    return char
end
