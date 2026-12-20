-- Windows stay inside the game screen, and the side window docks next to the main one (#58).
local ns = {}
assert(loadfile("UI/Room.lua"))("BlueprintMacro", ns)
assert(loadfile("UI/Panes.lua"))("BlueprintMacro", ns)
local Room = ns.UI.Room

local function isInside(screen, r)
    return r.x >= 0 and r.y >= 0 and r.x + r.w <= screen.w and r.y + r.h <= screen.h
end

describe("UI.Room", function()
    it("moves and shrinks a window into the screen", function()
        local screen = { w = 1000, h = 800 }
        assert.are.same({ x = 0, y = 700, w = 300, h = 100 },
            Room.inside(screen, { x = -50, y = 900, w = 300, h = 100 }))
        assert.are.same({ x = 0, y = 0, w = 1000, h = 800 }, Room.inside(screen, { x = 5, y = 5, w = 5000, h = 5000 }))
    end)

    it("opens the side window right next to the main one when there is room", function()
        local main, side = Room.dock({ w = 2133, h = 1200 }, { x = 100, y = 50, w = 860, h = 756 }, 500, 400)
        assert.are.same({ x = 100, y = 50, w = 860, h = 756 }, main)
        assert.are.same({ x = 960, y = 50, w = 500, h = 400 }, side)
    end)

    it("slides the main window over when there isn't", function()
        local main, side = Room.dock({ w = 1366, h = 768 }, { x = 253, y = 6, w = 860, h = 756 }, 450, 400)
        assert.are.equal(56, main.x)
        assert.are.equal(main.x + main.w, side.x)
        assert.are.equal(450, side.w)
    end)

    it("covers part of the main window when the screen is too narrow for both", function()
        local main, side = Room.dock({ w = 1366, h = 768 }, { x = 0, y = 6, w = 1200, h = 756 }, 450, 400)
        assert.are.equal(1366, side.x + side.w)
        assert.is_true(side.x < main.x + main.w)
    end)

    it("never leaves the screen, whatever the sizes", function()
        for _, w in ipairs({ 1024, 1366, 1600, 1820, 2133, 3440 }) do
            local screen = { w = w, h = 768 }
            for _, mw in ipairs({ 860, 1024, 4000 }) do
                for _, x in ipairs({ -200, 0, 300, 5000 }) do
                    for _, want in ipairs({ 10, 400, 9000 }) do
                        local main, side = Room.dock(screen, { x = x, y = x, w = mw, h = 756 }, want, want)
                        assert.is_true(isInside(screen, main) and isInside(screen, side))
                        assert.is_true(side.w >= 320 and side.h >= 240)
                    end
                end
            end
        end
    end)

    it("keeps the explanation in the main window while the graph is in its own", function()
        assert.are.same({ "explain", "graph" }, Room.panes({ "explain", "graph" }, false))
        assert.are.same({ "explain" }, Room.panes({ "explain", "graph" }, true))
        assert.are.same({}, Room.panes({ "graph" }, true)) -- the code box takes the room
    end)

    it("puts a panel right of a block, else left, else below or above it, else over it", function()
        local bounds = { x = 6, y = 26, w = 848, h = 700 }
        local function at(x, y, w, h) return { Room.beside(bounds, { x = x, y = y, w = 150, h = 60 }, w, h) } end
        assert.are.same({ 258, 300 }, at(100, 300, 268, 200))
        assert.are.same({ 324, 300 }, at(600, 300, 268, 200))
        assert.are.same({ 258, 526 }, at(100, 650, 268, 200)) -- moved up to fit
        assert.are.same({ 100, 368 }, at(100, 300, 700, 200))
        assert.are.same({ 100, 392 }, at(100, 600, 700, 200))
        assert.are.same({ 100, 126 }, at(100, 300, 700, 600))
        assert.are.same({ 258, 26 }, at(100, -500, 268, 200)) -- its block is out of sight
    end)

    it("puts a small window next to the main one, clear of the graph's (#94)", function()
        local function at(screenW, mainX, other)
            local r = Room.next({ w = screenW, h = 1000 }, { x = mainX, y = 50, w = 800, h = 700 }, other, 300, 400)
            assert.are.same({ 50, 300, 400 }, { r.y, r.w, r.h })
            return r.x
        end
        local function graph(x) return { x = x, y = 50, w = 400, h = 600 } end
        assert.are.equal(900, at(2000, 100))
        assert.are.equal(500, at(1650, 800)) -- no room on the right
        assert.are.equal(100, at(2000, 400, graph(1200)))
        assert.are.equal(1300, at(2000, 100, graph(900))) -- right of the graph
        assert.are.equal(700, at(1000, 100)) -- no room at all: over the main window
        assert.are.equal(0, at(1300, 100, graph(900))) -- covers less there
    end)

    it("opens both panes for players coming from alpha.2", function()
        local ids = { "explain", "graph" }
        assert.are.same(ids, ns.UI.Panes.new(ids, nil):openIds())
        assert.are.same(ids, ns.UI.Panes.new(ids, { explain = true }):openIds())
        assert.are.same({ "explain" }, ns.UI.Panes.new(ids, { explain = true, graph = false }):openIds())
    end)
end)
