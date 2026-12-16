-- The whole window on a fake screen (tests/helpers/window.lua): the graph follows the macro, and the
-- windows keep inside the game screen (#58, #59, #60).
local wow = require("tests.helpers.wow")
local window = require("tests.helpers.window")

local MACRO = "#showtooltip\n/cast [@mouseover,help][help] Flash Heal; [harm] Smite; Renew"

-- The TOC's files, without Debug/.
local function files()
    local out = {}
    for line in io.lines("BlueprintMacro.toc") do
        local path = line:gsub("\r", ""):match("^(%u.-%.lua)$")
        if path and not path:match("^Debug") then
            out[#out + 1] = (path:gsub("\\", "/"))
        end
    end
    return out
end

insulate("the window", function()
    local env, ns

    local function start(screen, saved)
        local core = wow.install()
        _G.BlueprintMacroDB = saved
        local events = _G.CreateFrame -- Core's event frames come from the Core stub
        env = window.install(screen or { width = 2133, height = 1200 })
        local windows = _G.CreateFrame
        _G.CreateFrame = function(kind, name, parent, ...)
            return (parent or name or kind == "EditBox") and windows(kind, name, parent, ...) or events(kind, name)
        end
        ns = core.load(files())
        core.fire("ADDON_LOADED", "BlueprintMacro")
        ns.UI.Toggle()
        env.settle()
        assert.are.same({}, core.errors)
    end

    local function type(text)
        env.edit.box = env.edit.box
        for _, f in ipairs(env.frames) do
            if f.kind == "EditBox" and f.scripts.OnEditFocusGained then env.edit.box = f end
        end
        env.edit.box:SetFocus()
        env.edit.box.text, env.edit.box.pos = "", 0
        env.edit.type(text)
        env.settle()
    end

    local function state() return ns.UI.DebugState() end

    local function find(kind, test)
        for _, f in ipairs(env.frames) do
            if f.kind == kind and f:IsVisible() and test(f) then return f end
        end
    end
    local function press(label)
        env.click(assert(find("Button", function(f) return f.text == label end), "no button " .. label))
    end
    local function part(text)
        return assert(find("Button", function(f)
            return f.part and f.part.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):find(text, 1, true)
        end), "no block with " .. text)
    end

    local function inside(f)
        local l, b, r, t = env.rect(f)
        local _, _, w, h = env.rect(UIParent)
        assert.is_true(l >= -0.01 and b >= -0.01 and r <= w + 0.01 and t <= h + 0.01,
            ("outside: %.1f %.1f %.1f %.1f of %.1f x %.1f"):format(l, b, r, t, w, h))
    end
    -- The side window is the main window's only child with a part of the graph in it.
    local function sideWindow()
        local f = find("Button", function(b) return b.part end)
        while f.parent ~= BlueprintMacroFrame do f = f.parent end
        return f
    end

    it("draws the macro next to the explanation the first time", function()
        start()
        type(MACRO)
        assert.are.same({ "explain", "graph" }, state().panes)
        assert.are.equal(8, state().graph.blocks) -- label, command, 3 checks, 3 spells
        part("Casts Flash Heal")
    end)

    it("uses the same widgets again while you type", function()
        start()
        type(MACRO)
        type("/cast A")
        assert.are.equal(2, state().graph.blocks)
        local made = #env.frames
        type(MACRO)
        type("")
        assert.are.equal(0, state().graph.blocks)
        assert.are.equal(made, #env.frames)
        assert.truthy(find("FontString", function(f) return f.text == ns.L.UI_GRAPH_HINT end))
    end)

    it("selects a clicked block's code, marks its sentence and lights it", function()
        start()
        type(MACRO)
        env.click(part("Your target is friendly"))
        assert.are.equal("[help]", (env.edit.box.marked:gsub("|cfe%x%x%x%x%x%x", ""):gsub("|r", "")))
        assert.truthy(state().followed)
        assert.are.equal(3, state().graph.lit)
        env.click(part("Casts Smite"))
        assert.are.equal("Smite", (env.edit.box.marked:gsub("|cfe%x%x%x%x%x%x", ""):gsub("|r", "")))
        assert.are.equal(6, state().graph.lit)
    end)

    it("lights the clicked bracket, not a shorter one that ends where it starts", function()
        start()
        type("/cast [pet][@mouseover,help] Smite")
        env.click(part("It is friendly"))
        local lit = 0
        for _, f in ipairs(env.frames) do
            if f.lit and f:IsVisible() and f.lit:IsShown() then
                lit = lit + 1
                assert.truthy(f.part.text:find("It", 1, true))
            end
        end
        assert.are.equal(1, lit)
    end)

    it("lights the block the cursor is in, and none after leaving the code", function()
        start()
        type(MACRO) -- the cursor is at the end, on Renew
        assert.are.equal(8, state().graph.lit)
        env.edit.blur()
        env.settle()
        assert.is_nil(state().graph.lit)
    end)

    it("shows the exact code on hover", function()
        start()
        type(MACRO)
        part("It is friendly"):fire("OnEnter")
        assert.are.equal("[@mouseover,help]", env.tooltip)
    end)

    it("drags the graph, not the window, and a drag is not a click", function()
        start()
        type(MACRO)
        env.edit.blur()
        env.settle()
        local block = part("Casts Smite")
        local l = env.rect(block)
        local windowL = env.rect(BlueprintMacroFrame)
        local view = block
        while not view.scripts.OnMouseWheel do view = view.parent end
        env.press(block)
        env.mouse.x = env.mouse.x - 30
        view:fire("OnUpdate")
        env.release(block)
        env.settle()
        assert.is_near(l - 30, (env.rect(block)), 1)
        assert.are.equal(windowL, (env.rect(BlueprintMacroFrame)))
        assert.is_nil(state().graph.lit)
        assert.is_nil(view.scripts.OnUpdate)
    end)

    it("keeps every block on whole screen pixels with a border of at least one", function()
        start()
        type(MACRO)
        local view = part("Casts Smite")
        while not view.scripts.OnMouseWheel do view = view.parent end
        env.edit.ctrl = true
        for _ = 1, 8 do
            env.mouse.x, env.mouse.y = 900, 300
            view:fire("OnMouseWheel", -1)
            env.settle()
            for _, f in ipairs(env.frames) do
                if f.body and f:IsVisible() then
                    for _, v in ipairs({ env.rect(f) }) do
                        local pixels = v * 1440 / 768
                        assert.is_near(math.floor(pixels + 0.5), pixels, 1e-4)
                    end
                    local l, bl = env.rect(f), env.rect(f.body)
                    assert.is_true((bl - l) * 1440 / 768 > 0.999)
                end
            end
        end
        env.edit.ctrl = false
        assert.are.equal(0.5, state().graph.zoom)
    end)

    local function zoomBy(steps)
        local view = part("Casts Smite")
        while not view.scripts.OnMouseWheel do view = view.parent end
        env.edit.ctrl = true
        for _ = 1, math.abs(steps) do view:fire("OnMouseWheel", steps > 0 and 1 or -1) end
        env.edit.ctrl = false
        env.settle()
        return state().graph.zoom
    end

    it("keeps your zoom for the next macro and after /reload", function()
        start()
        type(MACRO)
        local zoom = zoomBy(-3)
        assert.is_true(zoom < 0.9)
        press("New")
        assert.are.equal(zoom, state().graph.zoom)
        start(nil, BlueprintMacroDB)
        type(MACRO)
        assert.are.equal(zoom, state().graph.zoom)
    end)

    it("keeps a zoom of its own for the side window, which fits the graph until you pick one", function()
        start()
        type(MACRO)
        local docked = zoomBy(-2)
        press("Own window")
        local fitted = state().graph.zoom
        assert.are_not.equal(docked, fitted)
        ns.UI.Toggle()
        ns.UI.Toggle()
        env.settle()
        assert.are.equal(fitted, state().graph.zoom)
        local side = zoomBy(2)
        press("Bring back")
        assert.are.equal(docked, state().graph.zoom)
        press("Own window")
        assert.are.equal(side, state().graph.zoom)
        start(nil, BlueprintMacroDB)
        assert.are.equal(side, state().graph.zoom)
    end)

    it("remembers the zoom Fit picked, and survives a broken saved zoom", function()
        start()
        type(MACRO)
        zoomBy(4)
        press("Fit")
        local fitted = state().graph.zoom
        start(nil, BlueprintMacroDB)
        assert.are.equal(fitted, state().graph.zoom)
        BlueprintMacroDB.window.graphZoom = { pane = 99 }
        start(nil, BlueprintMacroDB)
        assert.are.equal(1.6, state().graph.zoom)
    end)

    it("hides the macros from the top right, and shows them again there or with a tab", function()
        start()
        type(MACRO)
        local pane = part("Casts Smite")
        while not pane.scripts.OnMouseWheel do pane = pane.parent end
        local before = pane:GetHeight()
        local top = select(4, env.rect(BlueprintMacroFrame))
        local button = find("Button", function(f) return f.text == "Hide macros" end)
        assert.is_true(top - select(4, env.rect(button)) < 30) -- next to the tabs
        press("Hide macros")
        assert.is_true(pane:GetHeight() > before + 100)
        assert.is_true(BlueprintMacroDB.window.expanded)
        press("Show macros")
        assert.are.equal(before, pane:GetHeight())
        press("Hide macros")
        env.click(find("Button", function(f) return f.text and f.text:find("General", 1, true) end))
        assert.is_false(state().expanded)
        assert.are.equal(before, pane:GetHeight())
    end)

    for _, screen in ipairs({ { 1366, 768 }, { 1600, 900 }, { 1820, 1024 }, { 2133, 1200 }, { 1024, 768 } }) do
        it(("opens the graph in its own window inside a %d x %d screen, and brings it back"):format(
            screen[1], screen[2]), function()
            start({ width = screen[1], height = screen[2] })
            type(MACRO)
            local l = env.rect(BlueprintMacroFrame)
            press("Own window")
            local side = sideWindow()
            inside(side)
            inside(BlueprintMacroFrame)
            assert.is_true(state().graphOut)
            press("Bring back")
            assert.is_false(state().graphOut)
            assert.is_false(side:IsShown())
            assert.is_near(l, (env.rect(BlueprintMacroFrame)), 0.01)
            part("Casts Smite")
        end)
    end

    it("remembers its room, and fits it into a screen that became smaller", function()
        start(nil, { schemaVersion = 2, window = { width = 1800, expanded = true, graphOut = true,
            graphRect = { x = 1500, y = 700, w = 600, h = 500 }, panes = { explain = true, graph = true } } })
        assert.is_true(state().graphOut and state().expanded)
        assert.are.equal(1800, state().width)
        start({ width = 1366, height = 768 }, BlueprintMacroDB)
        type(MACRO)
        assert.are.equal(1366, state().width)
        inside(sideWindow())
    end)

    it("lets go of the explanation while the graph has its own window, and gives the room to the code", function()
        start()
        type(MACRO)
        local boxes = {}
        for _, f in ipairs(env.frames) do
            if f.kind == "CheckButton" then boxes[#boxes + 1] = f end
        end
        local code = env.edit.box.parent
        local before = code:GetHeight()
        press("Own window")
        env.click(boxes[1])
        assert.are.same({ "graph" }, state().panes)
        assert.is_true(code:GetHeight() > before + 100)
        env.click(boxes[2]) -- now the graph is the last one
        assert.are.same({ "graph" }, state().panes)
        start(nil, BlueprintMacroDB) -- and after /reload
        type(MACRO)
        code = env.edit.box.parent
        assert.is_true(code:GetHeight() > before + 100)
        press("Bring back")
        assert.are.equal(before, code:GetHeight())
        part("Casts Smite")
    end)

    it("counts in the corner of the code box: grey, orange near the limit, red over it", function()
        start()
        local function counter(n)
            type("/cast " .. ("a"):rep(n - 6))
            local f = assert(find("FontString", function(c) return c.text == n .. " / 255" end), "no count " .. n)
            return f, f.colour[1], f.colour[2]
        end
        local rgba = ns.UI.Theme.rgba
        for n, name in pairs({ [100] = "counter", [235] = "counter", [236] = "warning", [255] = "warning",
            [256] = "error" }) do
            local f, r, g = counter(n)
            local wantR, wantG = rgba(name)
            assert.are.same({ wantR, wantG }, { r, g }, name)
            local l, b, right = env.rect(f)
            local codeL, codeB, codeR = env.rect(env.edit.box.parent.parent)
            assert.is_true(l > codeL and b > codeB and right < codeR)
            assert.is_true(select(4, env.rect(f)) <= select(2, env.rect(env.edit.box.parent)) + 0.01) -- below text
        end
    end)

    it("closes and reopens the side window with its checkbox and with the main window", function()
        start()
        type(MACRO)
        press("Own window")
        local side = sideWindow()
        ns.UI.Toggle()
        assert.is_false(side:IsVisible())
        ns.UI.Toggle()
        env.settle()
        assert.is_true(side:IsVisible())
        local boxes = {}
        for _, f in ipairs(env.frames) do
            if f.kind == "CheckButton" then boxes[#boxes + 1] = f end
        end
        env.click(boxes[2])
        assert.is_false(side:IsVisible())
        env.click(boxes[1]) -- the last pane stays open
        assert.is_true(boxes[1].checked)
        assert.are.same({ "explain" }, state().panes)
        env.click(boxes[2])
        assert.is_true(side:IsVisible())
        part("Casts Smite")
    end)
end)
