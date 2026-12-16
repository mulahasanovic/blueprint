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
    -- Like any text editor, with no macro rules (user, after the in-game pass): words are separated
    -- only by spaces and tabs; punctuation belongs to the word around it. A line break is a stop of
    -- its own (user: Ctrl+Backspace deleted the word on the line above).
    it("jumps right to the start of the next word, stopping at the end of a line", function()
        local N = loadUI().TextNav
        local stops, pos = {}, 0
        for _ = 1, 6 do
            pos = N.wordRight(MACRO, pos)
            stops[#stops + 1] = pos
        end
        -- #showtooltip| \n|/castsequence |reset=5,target |Sinister |Strike, ...
        assert.are.same({ 12, 13, 27, 42, 51, 59 }, stops)
        assert.are.equal(#MACRO, N.wordRight(MACRO, #MACRO - 2))
        assert.are.equal(5, N.wordRight("abc  \ndef", 0)) -- spaces before the break, then stop
    end)

    it("jumps left to the start of the word, stopping at the start of a line", function()
        local N = loadUI().TextNav
        assert.are.equal(27, N.wordLeft(MACRO, 42))  -- back to "reset=5,target"
        assert.are.equal(27, N.wordLeft(MACRO, 35))  -- from inside it, to its start
        assert.are.equal(13, N.wordLeft(MACRO, 27))  -- "/castsequence", the start of line 2
        assert.are.equal(12, N.wordLeft(MACRO, 13))  -- over the line break only
        assert.are.equal(0, N.wordLeft(MACRO, 12))   -- "#showtooltip"
        assert.are.equal(0, N.wordLeft(MACRO, 0))
    end)

    it("deletes the word before the caret, and only the line break at the start of a line", function()
        local N = loadUI().TextNav
        local text = "#showtooltip\n/cast Gouge"
        assert.are.same({ "#showtooltip\n/cast ", 19 }, { N.deleteWordLeft(text, 24) })
        assert.are.same({ "#showtooltip\nGouge", 13 }, { N.deleteWordLeft(text, 19) })
        assert.are.same({ "#showtooltip/cast Gouge", 12 }, { N.deleteWordLeft(text, 13) })
        assert.are.same({ text, 0 }, { N.deleteWordLeft(text, 0) })
    end)

    it("deletes the word after the caret, and only the line break at the end of a line", function()
        local N = loadUI().TextNav
        local text = "#showtooltip\n/cast Gouge"
        assert.are.same({ "\n/cast Gouge", 0 }, { N.deleteWordRight(text, 0) })
        assert.are.same({ "#showtooltip/cast Gouge", 12 }, { N.deleteWordRight(text, 12) })
        assert.are.same({ "#showtooltip\nGouge", 13 }, { N.deleteWordRight(text, 13) })
        assert.are.same({ text, #text }, { N.deleteWordRight(text, #text) })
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

    it("keeps a change made with a button apart from quick typing before and after it", function()
        local H = loadUI().History.new("")
        H:record("a", 1, 1)
        H:record("ab", 2, 1.1, true)
        H:record("abc", 3, 1.2, true)
        H:record("abcd", 4, 1.3)
        assert.are.same({ "abc", "ab", "a", "" }, { H:undo().text, H:undo().text, H:undo().text, H:undo().text })
        assert.is_false(H:canUndo())
        assert.is_true(H:canRedo())
    end)

    it("ignores a recording of the text it already has", function()
        local H = loadUI().History.new("x")
        H:record("x", 1, 1)
        assert.is_nil(H:undo())
    end)
end)
