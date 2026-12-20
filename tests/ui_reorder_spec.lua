-- Where a dragged block lands (UI/Canvas/Reorder.lua), and that it's where Up and Down would take it (#75).
local M = require("tests.helpers.macro").load()
local ns = {}
assert(loadfile("UI/Canvas/Reorder.lua"))("BlueprintMacro", ns)
local Reorder = ns.UI.Reorder

local function card(node, x, y, w, h)
    return { box = { x = x, y = y, w = w, h = h, blocks = { { node = node } } } }
end

-- Three options of line 2: checks left, spells right.
local CARDS = { card("2.cmd", 10, 10, 60, 40), card("2.1.g1", 100, 10, 150, 40), card("2.1.a", 280, 15, 130, 30),
    card("2.2.g1", 100, 70, 150, 40), card("2.2.a", 280, 60, 130, 60), card("2.3", 100, 140, 150, 40),
    card("2.3.a", 280, 145, 130, 30), card("12.cmd", 10, 220, 60, 40) }

describe("Reorder", function()
    it("takes an option's checks and spell together", function()
        local items = Reorder.items(CARDS, { edit = "moveOption", id = "2.1", place = 1, places = { 1, 2, 3 } })
        assert.are.equal(3, #items)
        assert.are.same({ 60, 120, 100, 410, 2 },
            { items[2].top, items[2].bottom, items[2].left, items[2].right, #items[2].cards })
    end)

    it("takes everything of a line, and not line 12 for line 1", function()
        local items = Reorder.items(CARDS, { edit = "moveLine", id = "2", place = 2, places = { 1, 2, 12 } })
        assert.are.equal(2, #items) -- nothing is drawn for line 1
        assert.are.equal(7, #items[1].cards)
        assert.are.equal(12, items[2].place)
    end)

    it("lands between the blocks around the mouse, with a line there", function()
        local items = Reorder.items(CARDS, { edit = "moveOption", id = "2.1", place = 1, places = { 1, 2, 3 } })
        assert.are.same({ place = 2, y = 128, left = 100, right = 410 }, Reorder.at(items, 1, 125))
        assert.are.same({ place = 3, y = 188, left = 100, right = 410 }, Reorder.at(items, 1, 500))
        assert.are.same({ place = 1, y = 2, left = 100, right = 410 }, Reorder.at(items, 3, -50))
        assert.are.same({ place = 2, y = 55, left = 100, right = 410 }, Reorder.at(items, 3, 60))
    end)

    it("draws the line next to what it changes places with, past the notes between them", function()
        local cards = { card("1.cmd", 10, 10, 60, 40), card("2", 10, 70, 240, 30), card("3.cmd", 10, 120, 60, 40) }
        local items = Reorder.items(cards, { edit = "moveLine", id = "1", place = 1, places = { 1, 3, 4 } })
        items[3] = { place = 4, top = 180, bottom = 220, left = 10, right = 70, cards = {} }
        assert.are.equal(112, Reorder.at(items, 4, 100).y) -- up: above line 3
        items[1], items[2] = items[2], items[1]
        items[1].top, items[1].bottom, items[2].top, items[2].bottom = 10, 50, 120, 160
        assert.are.equal(168, Reorder.at(items, items[1].place, 170).y) -- down: below it
    end)

    it("takes a sequence's steps apart, with the line right at their edges", function()
        local box = card("1.1.seq", 100, 10, 150, 100)
        local function part(node, top, place) return { node = node, top = top, height = 15,
            moves = place and { place = place } or nil } end
        box.content = { parts = { part("1.1.seq", 20), part("1.1.seq.1", 35, 1), part("1.1.seq.3", 50, 2) } }
        local items = Reorder.items({ card("1.cmd", 10, 10, 60, 40), box },
            { edit = "moveStep", id = "1.1.seq.3", place = 2, places = { 1, 2 } })
        assert.are.equal(2, #items)
        assert.are.same({ 60, 75, 3 }, { items[2].top, items[2].bottom, items[2].part })
        assert.are.same({ place = 1, y = 45, left = 100, right = 250 }, Reorder.at(items, 2, 20))
        assert.are.equal(75, Reorder.at(items, 1, 90).y)
    end)

    it("stays on both sides of its own place", function()
        local items = Reorder.items(CARDS, { edit = "moveOption", id = "2.2", place = 2, places = { 1, 2, 3 } })
        assert.is_nil(Reorder.at(items, 2, 40))
        assert.is_nil(Reorder.at(items, 2, 100))
        assert.is_nil(Reorder.at(items, 7, 100)) -- not there
    end)

    it("gives the same text as pressing Up or Down again and again", function()
        local function move(text, edit, id, to)
            return M.Compiler.apply(text, assert(M.Edits[edit](M.Parser.parse(text), id, to)))
        end
        local options = "/cast [help]A ;[harm]  B; [combat] C;D"
        local lines = "#showtooltip\n/cast A\n\n/use 13 \n/say hi\n/stopcasting"
        local places = { 2, 4, 5, 6 }
        for from = 1, 4 do
            for to = 1, 4 do
                local step = to > from and 1 or -1
                local text, all = options, lines
                for at = from, to - step, step do
                    text = move(text, "moveOption", "1." .. at, at + step)
                    all = move(all, "moveLine", tostring(places[at]), places[at + step])
                end
                if from ~= to then
                    assert.are.equal(text, move(options, "moveOption", "1." .. from, to))
                    assert.are.equal(all, move(lines, "moveLine", tostring(places[from]), places[to]))
                end
            end
        end
    end)
end)
