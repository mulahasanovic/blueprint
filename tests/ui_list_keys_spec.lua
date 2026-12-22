-- Arrow keys in a search box move through the list under it (#101).
local wow = require("tests.helpers.wow")

describe("UI.ListKeys", function()
    insulate("", function()
        local env = wow.install()
        local files = { unpack(wow.CORE) }
        files[#files + 1] = "UI/ListKeys.lua"
        local ListKeys = env.load(files).UI.ListKeys

        it("starts at the first entry with Down, and with no other key", function()
            assert.are.equal(1, ListKeys.next(nil, "DOWN", 5, 1))
            assert.is_nil(ListKeys.next(nil, "UP", 5, 1))
            assert.is_nil(ListKeys.next(nil, "RIGHT", 5, 3))
            assert.is_nil(ListKeys.next(nil, "DOWN", 0, 1))
        end)

        it("moves up and down a list, and stops at its ends", function()
            assert.are.equal(3, ListKeys.next(2, "DOWN", 3, 1))
            assert.are.equal(3, ListKeys.next(3, "DOWN", 3, 1))
            assert.are.equal(1, ListKeys.next(2, "UP", 3, 1))
            assert.are.equal(1, ListKeys.next(1, "UP", 3, 1))
            assert.are.equal(2, ListKeys.next(2, "RIGHT", 3, 1)) -- one column: nowhere to go
        end)

        it("moves by rows and columns in a grid", function() -- 8 entries in rows of 3
            assert.are.equal(5, ListKeys.next(2, "DOWN", 8, 3))
            assert.are.equal(2, ListKeys.next(5, "UP", 8, 3))
            assert.are.equal(4, ListKeys.next(3, "RIGHT", 8, 3)) -- on to the next row
            assert.are.equal(3, ListKeys.next(4, "LEFT", 8, 3))
            assert.are.equal(1, ListKeys.next(1, "LEFT", 8, 3))
            assert.are.equal(8, ListKeys.next(8, "RIGHT", 8, 3))
            assert.are.equal(8, ListKeys.next(6, "DOWN", 8, 3)) -- the last row is shorter
            assert.are.equal(7, ListKeys.next(7, "DOWN", 8, 3)) -- it's in the last row already
            assert.are.equal(2, ListKeys.next(2, "UP", 8, 3))
        end)

        it("scrolls only as far as it takes to show an entry", function()
            local scroll = { y = 100, GetVerticalScroll = function(s) return s.y end,
                GetHeight = function() return 90 end, SetVerticalScroll = function(s, y) s.y = y end }
            ListKeys.reveal(scroll, 120, 40)
            assert.are.equal(100, scroll.y)
            ListKeys.reveal(scroll, 200, 40)
            assert.are.equal(150, scroll.y)
            ListKeys.reveal(scroll, 30, 40)
            assert.are.equal(30, scroll.y)
        end)
    end)
end)
