-- Typing shortcuts for the code box: word jumps and undo/redo (no frames).
local function loadUI()
    local ns = {}
    assert(loadfile("UI/TextNav.lua"))("BlueprintMacro", ns)
    assert(loadfile("UI/History.lua"))("BlueprintMacro", ns)
    return ns.UI
end

-- Cursor positions are 0-based byte offsets, as the EditBox uses them (#26).
local MACRO = "#showtooltip\n/castsequence reset=5,target Sinister Strike, Sinister Strike, Eviscerate"

describe("UI.TextNav", function()
    it("jumps right to the start of the next word, stopping at punctuation and line breaks", function()
        local N = loadUI().TextNav
        local stops, pos = {}, 0
        for _ = 1, 9 do
            pos = N.wordRight(MACRO, pos)
            stops[#stops + 1] = pos
        end
        -- #|showtooltip|\n|/|castsequence |reset|=|5|,
        assert.are.same({ 1, 12, 13, 14, 27, 32, 33, 34, 35 }, stops)
    end)

    it("jumps left to the start of the previous word, never past the line before in one step", function()
        local N = loadUI().TextNav
        local nl = MACRO:find("\n", 1, true)          -- byte 13
        assert.are.equal(nl, N.wordLeft(MACRO, nl + 1)) -- from just after "/" ... back to the line start
        assert.are.equal(nl - 1, N.wordLeft(MACRO, nl)) -- from the line start back to before the \n
        assert.are.equal(1, N.wordLeft(MACRO, nl - 1))  -- then to "showtooltip"
        assert.are.equal(0, N.wordLeft(MACRO, 1))
        assert.are.equal(0, N.wordLeft(MACRO, 0))
        assert.are.equal(#MACRO, N.wordRight(MACRO, #MACRO))
    end)

    it("treats multi-byte letters as part of words and never lands inside one", function()
        local N = loadUI().TextNav
        local text = "/cast Gebrüll Schleichen"
        assert.are.equal(6, N.wordRight(text, 1))
        assert.are.equal(15, N.wordRight(text, 6)) -- "Gebrüll " is 8 bytes (ü is two)
        assert.are.equal(6, N.wordLeft(text, 15))
    end)
end)

describe("UI.History", function()
    it("undoes and redoes, grouping consecutive typing into one step", function()
        local H = loadUI().History.new("")
        local t = 0
        local function type(text) t = t + 0.1; H:record(text, #text, t) end
        type("/"); type("/c"); type("/ca"); type("/cas"); type("/cast")
        t = t + 5 -- a pause ends the group
        type("/cast "); type("/cast X")
        assert.are.same({ text = "/cast", cursor = 5 }, H:undo())
        assert.are.same({ text = "", cursor = 0 }, H:undo())
        assert.is_nil(H:undo())
        assert.are.same({ text = "/cast", cursor = 5 }, H:redo())
        assert.are.same({ text = "/cast X", cursor = 7 }, H:redo())
        assert.is_nil(H:redo())
    end)

    it("starts a new group on a paste or a deletion, and drops the redo path after new typing", function()
        local H = loadUI().History.new("ab")
        H:record("ab pasted text", 14, 1)   -- a paste: many characters at once
        H:record("ab pasted tex", 13, 1.1)  -- a deletion after typing
        assert.are.same({ text = "ab pasted text", cursor = 14 }, H:undo())
        H:record("ab pasted textZ", 15, 2)
        assert.is_nil(H:redo())
        assert.are.same({ text = "ab pasted text", cursor = 14 }, H:undo())
        assert.are.same({ text = "ab", cursor = 2 }, H:undo())
    end)

    it("ignores a recording of the text it already has", function()
        local H = loadUI().History.new("x")
        H:record("x", 1, 1)
        assert.is_nil(H:undo())
    end)
end)
