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
    local env, ns, core

    local function start(screen, saved)
        core = wow.install()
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
            if f.kind == "EditBox" and f.scripts.OnEditFocusGained and f:IsVisible() then env.edit.box = f end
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
        local code = env.edit.box
        env.click(part("Your target is friendly"))
        assert.are.equal("[help]", (code.marked:gsub("|cfe%x%x%x%x%x%x", ""):gsub("|r", "")))
        assert.truthy(state().followed)
        assert.are.equal(3, state().graph.lit)
        env.click(part("Casts Smite"))
        assert.are.equal("Smite", (code.marked:gsub("|cfe%x%x%x%x%x%x", ""):gsub("|r", "")))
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

    describe("dragging a block by its title bar", function()
        local function grip(text)
            local block = part(text)
            while not block.head do block = block.parent end
            return block.grip
        end
        local function viewOf(f)
            while not f.scripts.OnMouseWheel do f = f.parent end
            return f
        end
        -- Holds a block's title bar with the mouse at the top ("above") or bottom ("below") of another block.
        local function hold(text, where, other)
            local g = grip(text)
            env.press(g)
            local block = grip(other).parent
            local _, b, _, t = env.rect(block)
            env.mouse.y = where == "above" and t + 1 or b - 1
            viewOf(g):fire("OnUpdate", 0.01)
            return g
        end

        it("moves an option, as Up and Down do, in one undo step", function()
            start()
            type("/cast [help] Heal; [harm] Smite; [combat] Fade; Renew")
            local g = hold("Casts Heal", "below", "Casts Fade")
            assert.are.equal(3, state().graph.landing)
            env.release(g)
            env.settle()
            assert.are.equal("/cast [harm] Smite; [combat] Fade; [help] Heal; Renew", state().text)
            assert.is_nil(state().graph.landing)
            assert.is_nil(state().editing)
            assert.are.equal(7, state().graph.lit) -- Heal's block, at its new place
            press("Undo")
            assert.are.equal("/cast [help] Heal; [harm] Smite; [combat] Fade; Renew", state().text)
        end)

        it("moves a whole command, and its only option moves with it", function()
            start()
            type("#showtooltip\n/cast Smite\n/use 13\n/stopcasting")
            env.release(hold("Casts Smite", "below", "/use"))
            env.settle()
            assert.are.equal("#showtooltip\n/use 13\n/cast Smite\n/stopcasting", state().text)
            env.release(hold("/stopcasting", "above", "/use"))
            env.settle()
            assert.are.equal("#showtooltip\n/stopcasting\n/use 13\n/cast Smite", state().text)
        end)

        it("changes nothing at its own place, or outside the graph", function()
            start()
            type("/cast [help] Heal; [harm] Smite; Renew")
            local g = hold("Casts Heal", "above", "Casts Smite")
            assert.is_nil(state().graph.landing)
            env.release(g)
            g = hold("Casts Heal", "below", "Casts Renew")
            assert.are.equal(3, state().graph.landing)
            env.mouse.x = 0
            viewOf(g):fire("OnUpdate", 0.01)
            assert.is_nil(state().graph.landing)
            env.release(g)
            env.settle()
            assert.are.equal("/cast [help] Heal; [harm] Smite; Renew", state().text)
            assert.are.equal(1, g.parent.alpha)
        end)

        it("scrolls a tall graph while the block is held at the edge, and not past its end", function()
            start()
            type("/cast Smite" .. ("\n/use 13"):rep(14) .. "\n/stopcasting")
            local g = grip("Casts Smite")
            local view, last = viewOf(g), part("/stopcasting")
            for _ = 1, 60 do -- up to the first block
                if select(4, env.rect(g)) > select(4, env.rect(view)) then view:fire("OnMouseWheel", 1) end
            end
            env.press(g)
            local _, bottom = env.rect(view)
            assert.is_true((select(2, env.rect(last))) < bottom) -- out of sight
            env.mouse.y = bottom + 2
            for _ = 1, 200 do view:fire("OnUpdate", 0.1) end
            local _, b = env.rect(last)
            assert.is_true(b >= bottom)
            assert.is_true(b < bottom + 60)
            assert.are.equal(16, state().graph.landing)
            env.release(g)
            env.settle()
            assert.are.equal(("/use 13\n"):rep(14) .. "/stopcasting\n/cast Smite", state().text)
        end)

        it("keeps its places when the graph is zoomed meanwhile", function()
            start()
            type("/cast [help] Heal; [harm] Smite; Renew")
            local g = hold("Casts Heal", "below", "Casts Smite")
            env.edit.ctrl = true
            for _ = 1, 6 do viewOf(g):fire("OnMouseWheel", -1) end
            env.edit.ctrl = false
            local block = grip("Casts Smite").parent
            env.mouse.y = select(2, env.rect(block)) - 1
            viewOf(g):fire("OnUpdate", 0.01)
            assert.is_true(grip("Casts Heal").parent.alpha < 1) -- still pale
            assert.are.equal(1, block.alpha)
            assert.are.equal(2, state().graph.landing)
            env.mouse.y = select(4, env.rect(block)) + 1
            viewOf(g):fire("OnUpdate", 0.01)
            assert.is_nil(state().graph.landing)
            env.mouse.y = select(2, env.rect(block)) - 1
            viewOf(g):fire("OnUpdate", 0.01)
            env.release(g)
            env.settle()
            assert.are.equal("/cast [harm] Smite; [help] Heal; Renew", state().text)
        end)

        it("leaves a graph that fits where it is", function()
            start()
            type("/cast [help] Heal; Renew")
            press(ns.L.UI_GRAPH_FIT)
            env.edit.ctrl = true
            local view = viewOf(part("Casts Heal"))
            env.mouse.x, env.mouse.y = env.rect(view), select(4, env.rect(view))
            view:fire("OnMouseWheel", -1) -- smaller than the pane
            env.edit.ctrl = false
            local g = hold("Casts Heal", "below", "Casts Renew")
            local top = select(4, env.rect(g))
            env.mouse.y = select(2, env.rect(viewOf(g))) + 2
            for _ = 1, 5 do viewOf(g):fire("OnUpdate", 0.1) end
            assert.are.equal(top, (select(4, env.rect(g))))
            assert.are.equal(2, state().graph.landing)
            env.release(g)
        end)

        describe("in a sequence", function()
            local TEXT = "/castsequence reset=5 Aaa, Bbb, Bbb, Ccc"
            local function holdStep(text, where, other)
                local g, block = part(text).grip, part(other)
                env.press(g)
                local _, b, _, t = env.rect(block)
                env.mouse.y = where == "above" and t - 1 or b + 1
                viewOf(g):fire("OnUpdate", 0.01)
                return g
            end

            it("moves a step by its own handle, with its equal neighbours", function()
                start()
                type(TEXT)
                local block = grip("Aaa").parent
                local g = holdStep("Bbb", "above", "Aaa")
                assert.are.equal(1, state().graph.landing)
                assert.is_true(part("Bbb").alpha < 1)
                assert.are.equal(1, part("Aaa").alpha)
                assert.are.equal(1, block.alpha) -- the rest of the block isn't moving
                env.release(g)
                env.settle()
                assert.are.equal("/castsequence reset=5 Bbb, Bbb, Aaa, Ccc", state().text)
                assert.are.equal(1, part("Bbb").alpha)
                env.release(holdStep("Bbb", "below", "Ccc"))
                env.settle()
                assert.are.equal("/castsequence reset=5 Aaa, Ccc, Bbb, Bbb", state().text)
                press("Undo")
                press("Undo")
                assert.are.equal(TEXT, state().text)
            end)

            it("has no handle on the heading, the reset and + step, or on the only step", function()
                start()
                type(TEXT)
                for _, text in ipairs({ "Casts the next one", "Starts over", "+ step" }) do
                    assert.is_false(part(text).grip:IsShown(), text)
                end
                assert.is_true(part("Aaa").grip:IsShown())
                part("Aaa").grip:fire("OnEnter")
                assert.are.equal("Aaa\n" .. ns.L.GRAPH_DRAG_STEP, env.tooltip)
                type("/castsequence Aaa, Aaa")
                assert.is_false(part("Aaa").grip:IsShown())
            end)
        end)

        it("is a click when the mouse stays, and says it can be dragged", function()
            start()
            type("/cast [help] Heal; Smite")
            local g = grip("Casts Heal")
            g:fire("OnEnter")
            assert.are.equal("Heal\n" .. ns.L.GRAPH_DRAG_OPTION, env.tooltip)
            env.click(g)
            assert.truthy(state().editing)
        end)

        it("has no handle when there's nowhere to go", function()
            start()
            type("#showtooltip\n/cast Smite")
            assert.is_false(grip("Casts Smite"):IsShown())
        end)

        it("stops when the macro changes meanwhile", function()
            start()
            type("/cast [help] Heal; Smite")
            local g = hold("Casts Heal", "below", "Casts Smite")
            type("/cast [help] Heal; Renew")
            env.release(g)
            env.settle()
            assert.are.equal("/cast [help] Heal; Renew", state().text)
            assert.is_nil(state().editing) -- letting go isn't a click
            env.click(g) -- the next one is
            assert.truthy(state().editing)
        end)

        it("forgets the drag when the window is hidden", function()
            start()
            type("/cast [help] Heal; Smite")
            local g = hold("Casts Heal", "below", "Casts Smite")
            BlueprintMacroFrame:Hide()
            env.release(g)
            BlueprintMacroFrame:Show()
            env.settle()
            assert.is_nil(state().editing)
            assert.are.equal("/cast [help] Heal; Smite", state().text)
        end)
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

    ---------------------------------------------------------------- the edit panel (#69)

    -- A small button of the panel, with its opposite or its list around it.
    local function choose(label)
        env.click(assert(find("Button", function(f) return f.label and f.label.text == label end),
            "no choice " .. label))
    end
    local function offered(label)
        return find("Button", function(f) return f.label and f.label.text == label end) ~= nil
    end
    local function says(text)
        return find("FontString", function(f) return f.text and f.text:find(text, 1, true) end) ~= nil
    end
    local function panel()
        return (assert(find("Frame", function(f) return f.w == 268 end), "no panel"))
    end
    local function within(inner, outer)
        local l, b, r, t = env.rect(inner)
        local L, B, R, T = env.rect(outer)
        assert.is_true(l >= L and b >= B and r <= R and t <= T,
            ("%.0f %.0f %.0f %.0f not in %.0f %.0f %.0f %.0f"):format(l, b, r, t, L, B, R, T))
    end

    it("opens the panel next to a clicked block, without covering it", function()
        start()
        type(MACRO)
        assert.is_nil(state().editing)
        local block = part("Your target is friendly")
        env.click(block)
        assert.truthy(state().editing)
        local p = panel()
        within(p, BlueprintMacroFrame)
        local l, _, r = env.rect(p)
        local blockL, _, blockR = env.rect(block)
        assert.is_true(l >= blockR or r <= blockL)
    end)

    it("changes the macro with each click, one undo step at a time", function()
        start()
        type("/cast [help] Heal; Smite")
        env.click(part("Your target is friendly"))
        choose("Isn't friendly")
        assert.are.equal("/cast [nohelp] Heal; Smite", state().text)
        choose("Your focus")
        press("+ condition")
        choose("In combat")
        assert.are.equal("/cast [@focus,nohelp,combat] Heal; Smite", state().text)
        assert.is_true(state().same)
        assert.are.equal("1.1.g1", state().editing)
        press("Undo")
        assert.are.equal("/cast [@focus,nohelp] Heal; Smite", state().text)
        assert.is_nil(state().editing)
        press("Undo")
        press("Undo")
        assert.are.equal("/cast [help] Heal; Smite", state().text)
        press("Redo")
        assert.are.equal("/cast [nohelp] Heal; Smite", state().text)
        env.edit.ctrl = true
        env.edit.key("Z") -- the same steps
        env.edit.ctrl = false
        assert.are.equal("/cast [help] Heal; Smite", state().text)
    end)

    it("keeps every button inside the panel, none over another", function()
        start()
        type("/cast [@raid7,nomod:lshift,comabt,harm] Heal; Smite")
        env.click(part("can be attacked"))
        for _ = 1, 2 do
            local p, seen = panel(), {}
            local pl, _, pr = env.rect(p)
            for _, f in ipairs(env.frames) do
                if f.kind == "Button" and f.parent.parent and f.parent.parent.parent == p and f:IsVisible() then
                    local l, b, r, t = env.rect(f)
                    assert.is_true(l > pl and r < pr)
                    for _, o in ipairs(seen) do
                        assert.is_true(l >= o[3] - 0.01 or r <= o[1] + 0.01 or b >= o[4] - 0.01 or t <= o[2] + 0.01)
                    end
                    seen[#seen + 1] = { l, b, r, t }
                end
            end
            assert.is_true(#seen > 9)
            if find("Button", function(f) return f.text == "+ condition" end) then press("+ condition") end
        end
    end)

    it("keeps a long condition clear of its x, and shows the top again when the panel gets shorter", function()
        start(nil, { schemaVersion = 2, window = { graphOut = true, advanced = true,
            graphRect = { x = 10, y = 10, w = 320, h = 240 } } })
        type("/cast [noactionbar:1/2/3] Heal; Smite")
        env.click(part("page 1"))
        local p = panel()
        local function inPanel(f)
            while f do
                if f == p then return true end
                f = f.parent
            end
        end
        local text = assert(find("FontString", function(f)
            return inPanel(f) and f.text and f.text:lower():find("action bar page", 1, true)
        end))
        local cross = find("Button", function(f) return f.template == "UIPanelCloseButton" and f.w == 20 end)
        assert.is_true(select(3, env.rect(text)) <= (env.rect(cross)))
        press("+ condition")
        local scroll = cross.parent.points[1][2]
        scroll:SetVerticalScroll(300)
        choose("Form or stance")
        assert.is_true(scroll:GetVerticalScroll() == 0)
    end)

    it("stays open when the window gets other room, and follows its block", function()
        start()
        type(MACRO)
        env.click(part("Your target is friendly"))
        press("Hide macros")
        assert.truthy(state().editing)
        within(panel(), BlueprintMacroFrame)
        press("Show macros")
        assert.truthy(state().editing)
    end)

    it("works on after an error while changing the text", function()
        start()
        type(MACRO)
        env.click(part("Your target is friendly"))
        local rows = ns.UI.ProblemText.rows
        ns.UI.ProblemText.rows = function() error("broken") end
        pcall(choose, "Isn't friendly")
        ns.UI.ProblemText.rows = rows
        type(MACRO)
        env.click(part("Your target is friendly"))
        env.edit.type("x")
        assert.is_nil(state().editing)
    end)

    it("undoes two quick clicks one by one", function()
        start()
        type("/cast [help,combat] Heal; Smite")
        env.click(part("Your target is friendly"))
        choose("Isn't friendly")
        choose("Not in combat")
        press("Undo")
        assert.are.equal("/cast [nohelp,combat] Heal; Smite", state().text)
    end)

    it("opens right next to the block at every zoom", function()
        start()
        type(MACRO)
        for _, steps in ipairs({ -5, 9 }) do
            zoomBy(steps)
            local block = part("Your target is friendly")
            env.click(block)
            local l, _, r = env.rect(panel())
            local blockL, _, blockR = env.rect(block)
            assert.is_true(math.min(math.abs(l - blockR), math.abs(blockL - r)) < 12)
        end
    end)

    it("stays with the option when its block changes kind", function()
        start()
        type("/cast Heal")
        env.click(part("/cast"))
        choose("Your mouseover target")
        assert.are.equal("/cast [@mouseover] Heal", state().text)
        assert.are.equal("1.1.g1", state().editing)
        choose("Your target")
        assert.are.equal("/cast Heal", state().text)
        assert.are.equal("1.1", state().editing)
        press("+ condition")
        choose("Shift is held")
        assert.are.equal("/cast [mod:shift] Heal", state().text)
        env.click(assert(find("Button", function(f)
            return f.template == "UIPanelCloseButton" and f.w == 20
        end)))
        assert.are.equal("/cast Heal", state().text)
    end)

    it("has Undo and Redo only when there is something to undo or redo", function()
        start()
        local function enabled(label)
            return find("Button", function(f) return f.text == label end):IsEnabled()
        end
        assert.are.same({ false, false }, { enabled("Undo"), enabled("Redo") })
        type("/cast A")
        assert.are.same({ true, false }, { enabled("Undo"), enabled("Redo") })
        press("Undo")
        assert.are.same({ false, true }, { enabled("Undo"), enabled("Redo") })
        press("New")
        assert.are.same({ false, false }, { enabled("Undo"), enabled("Redo") })
    end)

    it("refuses a change past 255 characters and offers Shorten", function()
        start()
        local text = "/cast [modifier:shift] " .. ("a"):rep(225) .. "; Smite"
        type(text)
        env.click(part("holding Shift"))
        press("+ condition")
        choose("In combat")
        assert.are.equal(text, state().text)
        assert.is_true(says("262 characters"))
        local message = find("FontString", function(f) return f.text and f.text:find("262", 1, true) end)
        local top = select(4, env.rect(message))
        for _, f in ipairs(env.frames) do -- on top, so a small window shows it too
            assert.is_true(not (f.label and f:IsVisible()) or select(4, env.rect(f)) < top)
        end
        press(ns.L.UI_SHORTEN)
        assert.is_nil(state().editing)
        press(ns.L.UI_SHORTEN_USE)
        env.click(part("holding Shift"))
        press("+ condition")
        choose("In combat")
        assert.is_true(state().text:find("[mod:shift,combat]", 1, true) ~= nil)
    end)

    it("still lets you make a macro that's too long shorter", function()
        start()
        type("/cast [help,combat] " .. ("a"):rep(250) .. "; Smite")
        env.click(part("Your target is friendly"))
        choose("Isn't friendly") -- longer
        assert.is_true(says("Not changed"))
        env.click(find("Button", function(f) return f.template == "UIPanelCloseButton" and f.w == 20 end))
        assert.is_nil(state().text:find("help", 1, true))
    end)

    -- The spell picker (#70).
    local function book()
        ns.Lookups.spells = function()
            return { { name = "Smite", icon = 1 }, { name = "Flash Heal", icon = 2 }, { name = "Renew", icon = 3 } }
        end
    end
    local function search(text)
        env.edit.box.text, env.edit.box.pos = "", 0
        env.edit.type(text)
        env.settle()
    end

    it("picks a spell from your spellbook", function()
        start()
        book()
        type("/cast [help] Heal; Smite")
        env.click(part("Casts Heal"))
        within(panel(), BlueprintMacroFrame)
        assert.is_true(offered("Renew"))
        search("fla")
        assert.is_false(offered("Renew"))
        choose("Flash Heal")
        assert.are.equal("/cast [help] Flash Heal; Smite", state().text)
        assert.is_nil(state().editing)
        press("Undo")
        assert.are.equal("/cast [help] Heal; Smite", state().text)
        env.click(part("Casts Heal"))
        assert.are.equal("", env.edit.box.text) -- a fresh search each time
        assert.is_true(offered("Renew"))
    end)

    it("takes the first match or the typed name with Enter", function()
        start()
        book()
        type("/cast [help] Heal; Smite")
        env.click(part("Casts Heal"))
        search("ren")
        env.edit.box.scripts.OnEnterPressed(env.edit.box)
        assert.are.equal("/cast [help] Renew; Smite", state().text)
        env.click(part("Casts Renew"))
        env.edit.box.scripts.OnEnterPressed(env.edit.box) -- nothing typed: nothing happens
        assert.truthy(state().editing)
        search("Frostbolt")
        env.edit.box.scripts.OnEnterPressed(env.edit.box)
        assert.are.equal("/cast [help] Frostbolt; Smite", state().text)
    end)

    it("keeps the block lit while you search, and lets go when you leave with Escape", function()
        start()
        book()
        type("/cast [help] Heal; Smite")
        env.click(part("Casts Heal"))
        assert.truthy(state().graph.lit)
        search("x")
        assert.truthy(state().graph.lit)
        env.edit.box.scripts.OnEscapePressed(env.edit.box) -- the search first (#101)
        env.settle()
        assert.truthy(state().graph.lit)
        env.edit.box.scripts.OnEscapePressed(env.edit.box)
        env.settle()
        assert.is_nil(state().editing)
        assert.is_nil(state().graph.lit)
        assert.is_true(state().shown)
    end)

    it("keeps searching after a name that makes the macro too long", function()
        start()
        book()
        local text = "/cast [help] " .. ("a"):rep(230) .. "; Smite"
        type(text)
        env.click(part("Casts Smite"))
        search("A very long name indeed")
        env.edit.box.scripts.OnEnterPressed(env.edit.box)
        assert.are.equal(text, state().text)
        assert.is_true(says("Not changed"))
        assert.is_true(offered(ns.L.EDIT_USE_TYPED:format("A very long name indeed"))) -- as the box still says
        search("Renew")
        assert.is_false(says("Not changed"))
        env.edit.box.scripts.OnEnterPressed(env.edit.box)
        assert.truthy(state().text:find("; Renew", 1, true))
    end)

    it("goes from the spell of a simple macro to its conditions", function()
        start()
        book()
        type("/cast Heal")
        env.click(part("Casts Heal"))
        press(ns.L.EDIT_CONDITIONS)
        choose("Your focus")
        choose("Your target")
        assert.are.equal("/cast Heal", state().text)
        assert.is_true(offered("Your focus")) -- still the conditions, not the spells
        env.click(part("Casts Heal"))
        press(ns.L.EDIT_CONDITIONS)
        press("+ condition") -- before any change
        choose("In combat")
        assert.are.equal("/cast [combat] Heal", state().text)
        type("/cast")
        env.click(part("/cast"))
        press(ns.L.EDIT_CONDITIONS)
        choose("Your focus")
        choose("Your target")
        assert.are.equal("/cast", state().text)
        assert.is_true(offered("Your focus"))
    end)

    -- "+" buttons, moving and deleting (#71).
    local function plus(text) env.click(part(text)) end

    it("builds a macro with several options from nothing, without the code box", function()
        start()
        book()
        press(ns.L.EDIT_START)
        within(panel(), BlueprintMacroFrame)
        choose("Renew")
        assert.are.equal("#showtooltip\n/cast Renew", state().text)
        plus("+ when")
        choose("In combat")
        assert.are.equal("#showtooltip\n/cast [combat] Renew", state().text)
        plus("+ option")
        choose("Shift is held")
        choose("Yourself")
        press(ns.L.EDIT_NEXT_SPELL)
        assert.are.equal("#showtooltip\n/cast [combat] Renew", state().text) -- nothing half done
        search("fla")
        env.edit.box.scripts.OnEnterPressed(env.edit.box)
        assert.are.equal("#showtooltip\n/cast [combat] Renew; [@player,mod:shift] Flash Heal", state().text)
        assert.is_nil(state().editing)
        plus("+ command")
        choose("Stop casting")
        assert.are.equal("#showtooltip\n/cast [combat] Renew; [@player,mod:shift] Flash Heal\n/stopcasting",
            state().text)
        env.click(part("/stopcasting"))
        press("Up")
        assert.are.equal("#showtooltip\n/stopcasting\n/cast [combat] Renew; [@player,mod:shift] Flash Heal",
            state().text)
        for _ = 1, 5 do press("Undo") end
        assert.are.equal("", state().text)
        assert.is_true(find("Button", function(f) return f.text == ns.L.EDIT_START end) ~= nil)
    end)

    it("builds the user guide's macro and sequence with its steps (#96)", function()
        start()
        book()
        press(ns.L.EDIT_START)
        choose("Flash Heal")
        plus("+ when")
        choose("Is friendly")
        press(ns.L.EDIT_ADD_CONDITION)
        choose("Is alive")
        choose("Your mouseover target")
        plus("+ option")
        choose("Can be attacked")
        press(ns.L.EDIT_NEXT_SPELL)
        choose("Smite")
        assert.are.equal("#showtooltip\n/cast [@mouseover,help,nodead] Flash Heal; [harm] Smite", state().text)
        start()
        book()
        env.click(find("CheckButton", function(f) return f.isAdvanced end))
        press(ns.L.EDIT_START)
        choose("Smite")
        plus("+ command")
        choose(ns.L.EDIT_CMD_castsequence)
        choose("Renew")
        plus("+ step")
        choose("Flash Heal")
        env.click(part("/cast"))
        press(ns.L.EDIT_DELETE_COMMAND)
        assert.are.equal("#showtooltip\n/castsequence Renew, Flash Heal", state().text)
    end)

    it("marks the option it just added, also when another one casts the same spell", function()
        start()
        book()
        type("/cast [help] Renew; [harm] Renew; Smite")
        plus("+ option")
        choose("In combat")
        press(ns.L.EDIT_NEXT_SPELL)
        choose("Renew")
        assert.are.equal("/cast [help] Renew; [harm] Renew; [combat] Renew; Smite", state().text)
        assert.are.equal(7, state().graph.lit) -- Start, then If and Then for each option
    end)

    it("takes the start button away once there is a macro, and leaves Escape to the code box", function()
        start()
        local function button() return find("Button", function(f) return f.text == ns.L.EDIT_START end) end
        assert.is_true(button():IsVisible())
        type("/cast Heal")
        local left = button()
        assert.is_false(left ~= nil and left:IsVisible())
        env.click(part("/cast"))
        panel():fire("OnKeyDown", "ESCAPE")
        env.edit.box:SetFocus()
        env.edit.box.scripts.OnEscapePressed(env.edit.box) -- nothing left to close: it leaves the box
        assert.is_false(env.edit.box:HasFocus())
    end)

    it("adds an option that only has a unit, and marks it", function()
        start()
        type("/target Bob")
        plus("+ option")
        choose("In combat")
        choose("Your focus")
        press(ns.L.EDIT_ADD_OPTION)
        assert.are.equal("/target [@focus,combat]; Bob", state().text)
        assert.is_nil(state().editing)
        assert.are.equal(2, state().graph.lit)
    end)

    it("marks no block while something new is being made", function()
        start()
        type("/cast [help] Heal; Smite")
        for _, label in ipairs({ "+ option", "+ command" }) do
            env.click(part("Casts Heal"))
            assert.truthy(state().graph.lit)
            plus(label)
            assert.is_nil(state().graph.lit)
            assert.truthy(state().editing)
        end
    end)

    -- Simple and Advanced (#72).
    local function advanced() return find("CheckButton", function(f) return f.isAdvanced end) end
    local function hasOr()
        return find("Button", function(f) return f.part and f.part.add == "or" end) ~= nil
    end

    it("switches what's offered, never the text or the blocks, and remembers it", function()
        local db = { schemaVersion = 2, window = {} }
        start(nil, db)
        type("/cast [help,stealth] Heal; [@boss1] Smite\n/cleartarget")
        local text, boxes = state().text, state().graph.blocks
        assert.is_false(state().advanced)
        assert.is_false(hasOr())
        env.click(advanced())
        assert.is_true(state().advanced)
        assert.are.equal(text, state().text)
        assert.are.equal(boxes, state().graph.blocks)
        assert.is_true(db.window.advanced)
        assert.truthy(part("+ or"))
        env.click(advanced())
        assert.are.equal(text, state().text)
        assert.are.equal(boxes, state().graph.blocks)
        assert.is_false(hasOr())
    end)

    it("opens as it was left", function()
        start(nil, { schemaVersion = 2, window = { advanced = true } })
        assert.is_true(state().advanced)
        assert.is_true(advanced():GetChecked())
    end)

    it("shows the rest from the panel, which stays open", function()
        start()
        type("/cast [help] Heal; Smite")
        plus("+ condition")
        assert.is_false(offered("Stealthed"))
        press(ns.L.EDIT_MORE)
        assert.is_true(state().advanced)
        assert.is_true(offered("Stealthed"))
        choose(ns.L.EDIT_ASK_equipped)
        search("Shield")
        env.edit.box.scripts.OnEnterPressed(env.edit.box)
        assert.are.equal("/cast [help,equipped:Shield] Heal; Smite", state().text)
        assert.are.equal("1.1.g1", state().editing)
    end)

    it("asks for a value for a lone spell and in a new option, and keeps the rest of it", function()
        start(nil, { schemaVersion = 2, window = { advanced = true } })
        type("/cast Heal")
        plus("+ when")
        choose(ns.L.EDIT_ASK_form)
        search("2")
        env.edit.box.scripts.OnEnterPressed(env.edit.box)
        assert.are.equal("/cast [form:2] Heal", state().text)
        plus("+ option")
        choose("In combat")
        choose(ns.L.EDIT_ASK_equipped)
        press(ns.L.EDIT_BACK)
        choose(ns.L.EDIT_ASK_equipped)
        search("Shield")
        env.edit.box.scripts.OnEnterPressed(env.edit.box)
        press(ns.L.EDIT_NEXT_SPELL)
        search("Renew")
        env.edit.box.scripts.OnEnterPressed(env.edit.box)
        assert.are.equal("/cast [form:2] Heal; [combat,equipped:Shield] Renew", state().text)
    end)

    it("asks for a value from a Then block without going to its spells", function()
        start(nil, { schemaVersion = 2, window = { advanced = true } })
        type("/cast Heal")
        env.click(part("Casts Heal"))
        press(ns.L.EDIT_CONDITIONS)
        press(ns.L.EDIT_ADD_CONDITION)
        choose(ns.L.EDIT_ASK_form)
        search("2")
        env.edit.box.scripts.OnEnterPressed(env.edit.box)
        assert.are.equal("/cast [form:2] Heal", state().text)
    end)

    it("writes \"or\" between brackets, not above the + buttons", function()
        start(nil, { schemaVersion = 2, window = { advanced = true } })
        type("/cast [help][combat] Heal; Smite")
        local words = {}
        find("Button", function(f)
            if f.part and f.word then words[#words + 1] = f.part.add and "+" or f.word.text end
        end)
        local ors = 0
        for _, w in ipairs(words) do ors = ors + (w == ns.L.GRAPH_OR and 1 or 0) end
        assert.are.equal(1, ors)
        assert.are.equal("", part("+ or").word.text)
    end)

    it("shows the whole list again when a command search is open and Advanced goes off", function()
        start(nil, { schemaVersion = 2, window = { advanced = true } })
        type("/cast Heal")
        plus("+ command")
        search("petf")
        assert.is_false(offered("Cast a spell"))
        env.click(advanced())
        assert.is_true(offered("Cast a spell"))
        assert.is_false(offered("Pet: follow you"))
    end)

    it("adds an \"or\" next to its block", function()
        start(nil, { schemaVersion = 2, window = { advanced = true } })
        type("/cast [@mouseover,help] Heal; Smite")
        plus("+ or")
        within(panel(), BlueprintMacroFrame)
        choose("Shift is held")
        press(ns.L.EDIT_ADD_OR)
        assert.are.equal("/cast [@mouseover,help][mod:shift] Heal; Smite", state().text)
        assert.is_nil(state().editing)
        assert.truthy(part("+ or"))
        press("Undo")
        assert.are.equal("/cast [@mouseover,help] Heal; Smite", state().text)
    end)

    it("adds a condition from the block itself", function()
        start()
        type("/cast [help] Heal; Smite")
        plus("+ condition")
        assert.is_true(offered("In combat"))
        choose("In combat")
        assert.are.equal("/cast [help,combat] Heal; Smite", state().text)
    end)

    it("keeps the panel on an option while it moves, and closes when it's deleted", function()
        start()
        type("/cast [help] A; [harm] B; C")
        env.click(part("can be attacked"))
        press("Up")
        assert.are.equal("/cast [harm] B; [help] A; C", state().text)
        assert.are.equal("1.1.g1", state().editing)
        assert.is_false(find("Button", function(f) return f.text == "Up" end):IsEnabled())
        press("Down")
        press("Down")
        assert.are.equal("/cast [help] A; C; [harm] B", state().text)
        press(ns.L.EDIT_DELETE_OPTION)
        assert.are.equal("/cast [help] A; C", state().text)
        assert.is_nil(state().editing)
        press("Undo")
        assert.are.equal("/cast [help] A; C; [harm] B", state().text)
    end)

    it("keeps a new option when it doesn't fit, so you can pick something shorter", function()
        start()
        book()
        local text = "/cast [help] " .. ("a"):rep(222) .. "; Smite"
        type(text)
        plus("+ option")
        choose("In combat")
        press(ns.L.EDIT_NEXT_SPELL)
        choose("Flash Heal")
        assert.are.equal(text, state().text)
        assert.is_true(says("Not changed"))
        search("B")
        env.edit.box.scripts.OnEnterPressed(env.edit.box)
        assert.are.equal("/cast [help] " .. ("a"):rep(222) .. "; [combat] B; Smite", state().text)
    end)

    it("builds a sequence, step by step", function()
        start()
        book()
        type("/castsequence Smite")
        plus("+ step")
        choose("Renew")
        assert.are.equal("/castsequence Smite, Renew", state().text)
        assert.are.equal("+step.1.1.seq", state().editing) -- still open for the next
        within(panel(), BlueprintMacroFrame)
        search("Flash")
        env.edit.box.scripts.OnEnterPressed(env.edit.box)
        assert.are.equal("/castsequence Smite, Renew, Flash Heal", state().text)
        assert.are.equal("", env.edit.box.text) -- ready to type the next
        env.edit.box.scripts.OnEscapePressed(env.edit.box)
        assert.is_nil(state().editing)

        env.click(part("Renew"))
        choose("3")
        assert.are.equal("/castsequence Smite, Renew, Renew, Renew, Flash Heal", state().text)
        assert.truthy(state().editing)
        press("Up")
        assert.are.equal("/castsequence Renew, Renew, Renew, Smite, Flash Heal", state().text)
        press(ns.L.EDIT_DELETE_STEP)
        assert.are.equal("/castsequence Smite, Flash Heal", state().text)
        assert.is_nil(state().editing)
        env.click(part("Smite"))
        choose("Renew")
        assert.are.equal("/castsequence Renew, Flash Heal", state().text)
        press("Undo")
        assert.are.equal("/castsequence Smite, Flash Heal", state().text)
    end)

    it("stays with the same step when moving it puts it next to an equal one", function()
        start()
        type("/castsequence Smite, Renew, Smite, Heal")
        env.click(part("3  "))
        press("Up")
        assert.are.equal("/castsequence Smite, Smite, Renew, Heal", state().text)
        choose("1")
        assert.are.equal("/castsequence Smite, Renew, Heal", state().text)
        press(ns.L.EDIT_DELETE_STEP)
        assert.are.equal("/castsequence Renew, Heal", state().text)
    end)

    it("asks for the icons once per filter, and lets go of them with the picker (#88)", function()
        start()
        local calls = 0
        _G.GetMacroIcons = function(t)
            calls = calls + 1
            t[1], t[2] = "Spell_Holy_Heal", "Spell_Fire_Fire"
        end
        local picker = ns.UI.IconPicker.build(_G.UIParent, function() end)
        picker:open(nil, {})
        assert.are.equal(1, calls)
        for _, query in ipairs({ "f", "fi", "fire" }) do
            picker.query = query
            picker:fill()
        end
        assert.are.same({ "Spell_Fire_Fire" }, picker.list.icons)
        assert.are.equal(1, calls)
        picker.kind = "spell"
        picker:fill()
        picker.kind = "all"
        picker:fill()
        assert.are.equal(2, calls)
        picker.hide()
        assert.are.same({}, picker.list.icons)
        assert.are.same({}, picker.full)
        picker:open(nil, { 7 })
        assert.are.equal(3, calls)
        assert.are.same({ ns.UI.IconList.QUESTION_MARK, 7, "Spell_Holy_Heal", "Spell_Fire_Fire" }, picker.list.icons)
        _G.GetMacroIcons = nil
    end)

    describe("choosing an icon (#91)", function()
        before_each(function()
            _G.GetMacroIcons = function(t) t[1], t[2], t[3] = "A", "B", "C" end
        end)
        after_each(function() _G.GetMacroIcons, _G.UnitClass, _G.C_CreatureInfo = nil, nil, nil end)

        local function iconButton()
            return assert(find("Button", function(f) return f.scripts.OnEnter and f.tex and not f.mark end))
        end
        local function iconWindow()
            local ok = find("Button", function(f) return f.text == ns.L.UI_ICON_OK end)
            return ok and ok.parent.parent
        end
        local function onScreen(f)
            local l, b, r, t = env.rect(f)
            local _, _, w, h = env.rect(_G.UIParent)
            return l >= -0.5 and b >= -0.5 and r <= w + 0.5 and t <= h + 0.5
        end

        it("opens a small window under the icon, and a second click closes it", function()
            start()
            local button = iconButton()
            env.click(button)
            local f = assert(iconWindow())
            assert.is_true(f:GetWidth() < 500 and f:GetHeight() < 500)
            assert.is_near(button:GetLeft(), f:GetLeft(), 1)
            assert.is_near(button:GetBottom() - 4, f:GetTop(), 1)
            for _, g in ipairs(env.frames) do -- nothing in it sticks out at the side
                if g.parent == f or g.parent and g.parent.parent == f and g:IsVisible() and g.kind ~= "Texture" then
                    assert.is_true(g:GetLeft() >= f:GetLeft() - 1 and g:GetRight() <= f:GetRight() + 1, g.text)
                end
            end
            env.click(button)
            assert.is_nil(iconWindow())
        end)

        it("stays where it's dragged, also after a reload, but always on the screen", function()
            start()
            env.click(iconButton())
            local f = iconWindow()
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", _G.UIParent, "TOPLEFT", 33, -44)
            f.scripts.OnDragStop(f)
            assert.are.same({ x = 33, y = 44 }, ns.db.window.iconAt)
            env.click(iconButton())
            env.click(iconButton())
            assert.is_near(33, iconWindow():GetLeft(), 0.1)
            start(nil, { schemaVersion = 3, window = { iconAt = { x = 5000, y = 5000 } } })
            env.click(iconButton())
            assert.is_true(onScreen(iconWindow()))
            start({ width = 1024, height = 768 })
            env.click(iconButton())
            assert.is_true(onScreen(iconWindow()))
        end)

        it("closes with Escape, with another macro and under a list or preview; the main window stays", function()
            start()
            _G.UnitClass = function() return "Priest", "PRIEST", 5 end
            _G.C_CreatureInfo = { GetClassInfo = function(id) return { className = "Class " .. id } end }
            env.click(iconButton())
            local f = iconWindow()
            f.scripts.OnKeyDown(f, "ESCAPE")
            assert.is_nil(iconWindow())
            assert.is_true(state().shown)
            for _, label in ipairs({ ns.L.UI_NEW, ns.L.UI_EXAMPLES }) do
                env.click(iconButton())
                assert.is_truthy(iconWindow())
                press(label)
                assert.is_nil(iconWindow(), label)
            end
            _G.Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = 120, MAX_CHARACTER_MACROS = 30 } }
            _G.GetNumMacros = function() return 1, 0 end
            _G.GetMacroInfo = function(i) if i == 1 then return "Mine", 1, "/cast Smite" end end
            press(ns.L.UI_NEW) -- reads the macros again
            env.click(iconButton())
            env.click(assert(find("Button", function(b) return b.entry and b.entry.name == "Mine" end)))
            assert.are.equal("account:Mine", state().open)
            assert.is_nil(iconWindow())
            _G.Constants, _G.GetNumMacros, _G.GetMacroInfo = nil, nil, nil
        end)

        it("hands over the chosen icon", function()
            start()
            type("/cast Smite")
            env.click(iconButton())
            env.click(assert(find("Button", function(f) return f.icon == "B" end)))
            press(ns.L.UI_ICON_OK)
            assert.is_nil(iconWindow())
            assert.are.equal("B", ns.UI.pendingIcon)
        end)
    end)

    it("lets go of the other classes' spell names when it closes (#88)", function()
        start()
        _G.UnitClass = function() return "Priest", "PRIEST", 5 end
        _G.C_Spell = { GetSpellName = function(id) return "Spell " .. id end,
            GetSpellTexture = function() return 1 end }
        local names, again = ns.Lookups.names(), ns.Lookups.names()
        ns.UI.Toggle()
        local after = ns.Lookups.names()
        _G.C_Spell, _G.UnitClass = nil, nil
        assert.are.equal(names, again)
        assert.are_not.equal(names, after)
    end)

    it("judges a name that was being typed when it opens again, not while it's closed (#88)", function()
        start()
        local asked, resting = 0, nil
        ns.Lookups.spell = function() return nil end
        ns.Lookups.names = function()
            asked = asked + 1
            return { list = {}, index = {}, classNames = {}, meant = {} }
        end
        local after = C_Timer.After
        C_Timer.After = function(delay, fn)
            if delay == 1 then resting = fn else after(delay, fn) end
        end
        type("/cast Flash Haal")
        ns.UI.Toggle()
        local before = asked
        resting()
        assert.are.equal(before, asked)
        resting = nil
        ns.UI.Toggle()
        env.settle()
        assert(resting, "nothing judges the name")()
        C_Timer.After = after
        assert.is_true(asked > before)
    end)

    it("warns about an enemy spell on a friend, and changes the condition with one click (#77)", function()
        start()
        ns.Lookups.spell = function(name)
            return { id = 1, known = true, icon = 1, side = name == "Smite" and "enemy" or nil }
        end
        type("/cast [help] Smite; Renew")
        press(ns.L.UI_FIX_SIDE)
        assert.are.equal("/cast [harm] Smite; Renew", state().text)
        assert.is_nil(find("Button", function(f) return f.text == ns.L.UI_FIX_SIDE end))
        press("Undo")
        assert.are.equal("/cast [help] Smite; Renew", state().text)
    end)

    describe("colour presets (#62)", function()
        local COLOURED = "#showtooltip\n/cast [@mouseover,help][comabt] Flash Heal; [harm] Smite; Renew\n"
            .. "/castsequence reset=3 Smite, Renew\n/cast Nothing"

        -- Every visible thing with its colours.
        local function look()
            local out = {}
            for i, f in ipairs(env.frames) do
                if f:IsVisible() then
                    local c = { f.kind, _G.type(f.text) == "string" and f.text or "" }
                    for _, set in ipairs({ f.filled or {}, f.colour or {}, f.tint or {}, f.gradient or {} }) do
                        for _, v in ipairs(set) do
                            c[#c + 1] = _G.type(v) == "table" and table.concat(v, ",") or tostring(v)
                        end
                        c[#c + 1] = "/"
                    end
                    out[#out + 1] = i .. " " .. table.concat(c, " ")
                end
            end
            return out
        end
        local function open(theme, block)
            start(nil, { schemaVersion = 3, theme = theme })
            _G.CreateColor = function(...) return { ... } end
            type(COLOURED)
            env.click(part(block or "Smite"))
            env.settle()
        end

        it("look the same switched in an open window as when it opens with them", function()
            for _, preset in ipairs({ "distinct", "contrast", "soft" }) do
                for _, block in ipairs({ "Smite", "can be attacked" }) do -- its panel lists spells, or conditions
                    open(preset, block)
                    local want = look()
                    open("blizzard", block)
                    local before = look()
                    ns.UI.Settings.setColours(preset)
                    env.settle()
                    assert.are.same(want, look())
                    assert.are_not.same(before, want)
                    assert.are.equal(preset, ns.db.theme)
                    local add = find("Button", function(f) return f.words and f.part and f.part.add end)
                    assert.are.same({ ns.UI.Theme.rgba("add") }, add.words.colour)
                end
            end
        end)

        it("keep the text, the caret, what's selected and the undo steps", function()
            open("blizzard")
            local box = find("EditBox", function(f) return f.text:find("|cfe", 1, true) end)
            assert.is_truthy(box.marked:find("Smite", 1, true))
            box.marked = "" -- as the game does with a new text
            ns.UI.Settings.setColours("soft")
            env.settle()
            assert.is_truthy(box.marked:find("Smite", 1, true))
            assert.are.equal(COLOURED, state().text)
            assert.is_true(state().same)
            assert.is_truthy(state().editing)
            type("/cast Smite")
            local before, at = state(), env.edit.box.pos
            ns.UI.Settings.setColours("contrast")
            env.settle()
            assert.are.equal(at, env.edit.box.pos)
            assert.are.equal(before.followed, state().followed)
            assert.are.equal(before.undo, state().undo)
            assert.is_false(state().redo)
        end)

        it("leave the graph and the explanation where they are, and what's marked", function()
            open("blizzard")
            local long = ("/cast [mod:shift] Smite; Renew\n"):rep(8)
            type(long)
            local function places()
                local out = { state().followed or "none", state().graph.lit or 0 }
                for _, f in ipairs(env.frames) do
                    out[#out + 1] = f.scroll
                    if f.kind == "Button" and f.parts then
                        out[#out + 1] = ("%.1f"):format(f:GetTop())
                    end
                end
                return out
            end
            for _, f in ipairs(env.frames) do -- both back to the top, the caret still at the end
                if f.scroll then f:SetVerticalScroll(0) end
                if f.kind == "Frame" and f.scripts.OnMouseWheel and f.parent ~= nil and f:IsVisible() then
                    for _ = 1, 60 do f.scripts.OnMouseWheel(f, 1) end
                end
            end
            local before = places()
            ns.UI.Settings.setColours("soft")
            env.settle()
            assert.are.same(before, places())
        end)

        it("also change in an open list of ready-made macros, which stays on its class", function()
            open("blizzard")
            _G.UnitClass = function() return "Priest", "PRIEST", 5 end
            _G.C_CreatureInfo = { GetClassInfo = function(id) return { className = "Class " .. id } end }
            ns.Lookups.nameOf = function(id) return "Spell " .. id end
            press(ns.L.UI_EXAMPLES)
            env.click(assert(find("Button", function(f) return f.row and f.row.missing end)))
            press(ns.L.UI_YES)
            local function about()
                return find("FontString", function(f) return f.text and f.text:find("You don't have", 1, true) end)
            end
            local before = about().text
            ns.UI.Settings.setColours("contrast")
            assert.are_not.equal(before, about().text)
            assert.is_true(find("Button", function(f) return f.class == 5 and f.on end).on:IsShown())
            _G.UnitClass, _G.C_CreatureInfo = nil, nil
        end)

        it("are picked from the Colours button, whose menu stays open", function()
            start()
            local items = {}
            local menu = { CreateTitle = function() end,
                CreateRadio = function(_, text, is, set, data) items[text] = { is = is, set = set, data = data } end }
            _G.MenuUtil = { CreateContextMenu = function(owner, fill) fill(owner, menu) end }
            _G.MenuResponse = { Refresh = "stays open" }
            press(ns.L.UI_COLOURS)
            assert.is_true(items["Automatic"].is(items["Automatic"].data))
            assert.is_false(items["Blizzard"].is(items["Blizzard"].data))
            assert.is_false(items["Soft"].is(items["Soft"].data))
            assert.are.equal("stays open", items["Soft"].set(items["Soft"].data))
            assert.are.equal("soft", ns.db.theme)
            assert.is_true(items["Soft"].is(items["Soft"].data))
        end)
    end)

    describe("ready-made macros (#76)", function()
        local function game(...)
            start(...)
            local names = dofile("tests/fixtures/example_names.lua")
            _G.UnitClass = function() return "Priest", "PRIEST", 5 end
            _G.C_CreatureInfo = { GetClassInfo = function(id)
                return { className = "Class " .. id, classFile = "C" .. id }
            end }
            _G.GetClassAtlas = function(file) return "classicon-" .. file end
            _G.C_Spell = { GetSpellName = function(id) return names[id] end,
                GetSpellTexture = function(id) return id end }
            return names
        end
        after_each(function() _G.UnitClass, _G.C_CreatureInfo, _G.C_Spell, _G.GetClassAtlas = nil, nil, nil, nil end)
        local function row(name)
            return find("Button", function(f) return f.row and f.row.name == name end)
        end
        local function tab(class)
            env.click(assert(find("Button", function(f) return f.class == class and f.on end)))
        end
        local function reads(text)
            return find("FontString", function(f) return f.text and f.text:find(text, 1, true) end)
        end
        local function look(name)
            env.click(assert(row(name), name))
            return state().text
        end
        local function nameBox(text)
            return assert(find("EditBox", function(f)
                return f.text == text and f.template ~= "SearchBoxTemplate" -- not the macro search (#99)
            end), text)
        end
        -- The stored account macros: { name = text }. grid opens one.
        local function store(macros)
            _G.Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = 120, MAX_CHARACTER_MACROS = 30 } }
            local names = {}
            for name in pairs(macros) do names[#names + 1] = name end
            _G.GetNumMacros = function() return #names, 0 end
            _G.GetMacroInfo = function(i) if names[i] then return names[i], 1, macros[names[i]] end end
        end
        local function unstore() _G.Constants, _G.GetNumMacros, _G.GetMacroInfo = nil, nil, nil end
        local function grid(name)
            ns.UI.Toggle() -- reads the macros again
            ns.UI.Toggle()
            env.settle()
            env.click(assert(find("Button", function(f) return f.entry and f.entry.name == name end), name))
            if not row("Mouse heal") then press(ns.L.UI_EXAMPLES) end
        end
        local function listWindow() return row("Mouse heal").parent.parent.parent.parent end
        local HEAL = "#showtooltip\n/cast [@mouseover,help,nodead][help,nodead][@player] Flash Heal"

        it("lists your class first, and shows one as a new macro that isn't saved", function()
            game()
            press(ns.L.UI_EXAMPLES)
            assert.are.equal(5, ns.UI.ExamplePicker.classes()[1].class)
            assert.are.equal(0, ns.UI.ExamplePicker.classes()[2].class)
            assert.are.equal(10, #ns.UI.ExamplePicker.classes())
            assert.truthy(reads("Class 5"))
            assert.truthy(reads(ns.L.EXAMPLES_HINT))
            assert.are.equal(HEAL, look("Mouse heal"))
            assert.is_nil(state().open)
            nameBox("Mouse heal")
            assert.truthy(reads(ns.L.EXAMPLES_OPENED))
            part("Casts Flash Heal")
        end)

        it("puts the tabs of retail's thirteen classes in two rows (#107)", function()
            game()
            local nine = ns.Examples.CLASSES
            ns.Examples.CLASSES = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13 }
            press(ns.L.UI_EXAMPLES)
            local rows, right = {}, 0
            for _, f in ipairs(env.frames) do
                if f.kind == "Button" and f.class and f.on then
                    local x, y = f.points[1][4], f.points[1][5]
                    rows[y] = (rows[y] or 0) + 1
                    right = math.max(right, x + 26)
                end
            end
            ns.Examples.CLASSES = nine
            assert.are.same({ [-10] = 7, [-41] = 7 }, rows)
            assert.is_true(right < 326)
        end)

        it("stays open, marks the one you look at and says what it does (#94)", function()
            game()
            press(ns.L.UI_EXAMPLES)
            look("Mouse heal")
            assert.truthy(reads(row("Mouse heal").row.about))
            assert.is_true(row("Mouse heal").mark:IsShown())
            assert.truthy(look("Wand"):find("!Shoot", 1, true))
            assert.is_false(row("Mouse heal").mark:IsShown())
            assert.is_true(row("Wand").mark:IsShown())
            tab(1)
            assert.is_false(find("Button", function(f) return f.row end).mark:IsShown())
            tab(5)
            assert.is_true(row("Wand").mark:IsShown())
            press(ns.L.UI_NEW)
            assert.is_false(row("Wand").mark:IsShown())
            assert.truthy(reads(ns.L.EXAMPLES_HINT))
            press(ns.L.UI_EXAMPLES) -- a second click closes it
            assert.is_nil(row("Wand"))
        end)

        it("shows another class, and everyone's, each with its icon and name", function()
            game()
            press(ns.L.UI_EXAMPLES)
            tab(1)
            assert.truthy(row("Mouse Sunder"))
            assert.truthy(reads("Class 1"))
            assert.is_nil(row("Mouse heal"))
            local warrior = find("Button", function(f) return f.class == 1 and f.on end)
            warrior.scripts.OnEnter(warrior)
            assert.are.equal("Class 1", env.tooltip)
            assert.are.equal("classicon-c1", ns.UI.ExamplePicker.classes()[3].atlas)
            tab(0)
            assert.are.equal("/use 13\n/use 14", look("Both trinkets"))
        end)

        it("asks once before unsaved changes are lost, and brings them back (#94)", function()
            game()
            type("/cast Smite")
            nameBox(""):SetText("Mine")
            press(ns.L.UI_EXAMPLES)
            assert.is_true(find("Button", function(f) return f.text == ns.L.EXAMPLES_BACK end).disabled)
            assert.are.equal("/cast Smite", look("Mouse heal"))
            assert.truthy(reads(ns.L.EXAMPLES_UNSAVED))
            press(ns.L.UI_NO)
            assert.are.equal("/cast Smite", state().text)
            look("Mouse heal")
            press(ns.L.UI_YES)
            assert.are.equal(HEAL, state().text)
            look("Wand")
            press(ns.L.EXAMPLES_BACK)
            assert.are.equal("/cast Smite", state().text)
            nameBox("Mine")
            assert.is_nil(state().open)
            assert.is_true(find("Button", function(f) return f.text == ns.L.EXAMPLES_BACK end).disabled)
        end)

        it("goes back to a stored macro with its unsaved changes, or keeps the text if it's gone (#94)", function()
            for _, gone in ipairs({ false, true }) do
                game()
                _G.Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = 120, MAX_CHARACTER_MACROS = 30 } }
                _G.GetNumMacros = function() return 1, 0 end
                _G.GetMacroInfo = function(i) if i == 1 then return "Mine", 1, "/cast Smite" end end
                press(ns.L.UI_NEW)
                env.click(assert(find("Button", function(f) return f.entry and f.entry.name == "Mine" end)))
                type("/cast Renew")
                press(ns.L.UI_EXAMPLES)
                look("Mouse heal")
                press(ns.L.UI_YES)
                if gone then _G.GetNumMacros = function() return 0, 0 end end
                press(ns.L.EXAMPLES_BACK)
                assert.are.equal("/cast Renew", state().text)
                assert.are.equal(not gone and "account:Mine" or nil, state().open)
                nameBox("Mine")
                _G.Constants, _G.GetNumMacros, _G.GetMacroInfo = nil, nil, nil
            end
        end)

        it("keeps your unsaved macro as the draft while you only look (#94)", function()
            game()
            type("/cast Smite")
            press(ns.L.UI_EXAMPLES)
            look("Mouse heal")
            press(ns.L.UI_YES)
            assert.are.equal("/cast Smite", ns.db.drafts["Tester-Realm"].text)
            type("/cast Renew") -- now the example is your work
            assert.are.equal("/cast Renew", ns.db.drafts["Tester-Realm"].text)
        end)

        it("asks again once you changed one, also before going back (#94)", function()
            game()
            type("/cast Smite")
            press(ns.L.UI_EXAMPLES)
            look("Mouse heal")
            press(ns.L.UI_YES)
            type("/cast Renew")
            assert.are.equal("/cast Renew", look("Wand"))
            assert.truthy(reads(ns.L.UI_UNSAVED))
            press(ns.L.UI_NO)
            press(ns.L.EXAMPLES_BACK)
            assert.are.equal("/cast Renew", state().text)
            press(ns.L.UI_YES)
            assert.are.equal("/cast Smite", state().text)
        end)

        it("has nothing to go back to when the window was empty or you opened another macro (#94)", function()
            game()
            local function back() return find("Button", function(f) return f.text == ns.L.EXAMPLES_BACK end) end
            press(ns.L.UI_EXAMPLES)
            look("Mouse heal")
            assert.is_true(back().disabled)
            store({ Mine = "/cast Smite" })
            grid("Mine")
            look("Mouse heal") -- nothing unsaved, so there's no question
            assert.are.equal(HEAL, state().text)
            assert.is_false(back().disabled)
            press(ns.L.UI_NEW)
            assert.is_true(back().disabled)
            unstore()
        end)

        -- Puts your unsaved /cast Renew aside and looks at Mouse heal.
        local function setAside()
            type("/cast Renew")
            press(ns.L.UI_EXAMPLES)
            look("Mouse heal")
            press(ns.L.UI_YES)
            assert.are.equal(HEAL, state().text)
        end
        local function back()
            press(ns.L.EXAMPLES_BACK)
            return state().text
        end
        local function draft() return ns.db.drafts["Tester-Realm"] end

        it("keeps your unsaved macro while you save, delete or revert a ready-made one (#94)", function()
            for _, label in ipairs({ "", ns.L.UI_DELETE, ns.L.UI_REVERT }) do
                game()
                store({ ["Mouse heal"] = HEAL })
                ns.UI.MacroStore.save = function(macro) return { status = "saved", name = macro.name } end
                ns.UI.MacroStore.delete = function(_, name) return { status = "deleted", name = name } end
                setAside()
                press(ns.L.UI_SAVE)
                assert.are.equal("account:Mouse heal", state().open)
                assert.are.equal("/cast Renew", draft().text)
                if label == ns.L.UI_REVERT then type("/cast Smite") end
                if label ~= "" then press(label) end
                if label == ns.L.UI_DELETE then press(ns.L.UI_YES) end
                look("Wand")
                look("Mouse dispel")
                assert.are.equal("/cast Renew", back(), label)
                assert.is_nil(state().open)
                unstore()
            end
        end)

        it("keeps it while you open other macros (#94)", function()
            game()
            store({ Other = "/cast Smite" })
            setAside()
            grid("Other")
            assert.are.equal("/cast Smite", state().text)
            press(ns.L.UI_NEW)
            assert.are.equal("/cast Renew", draft().text)
            type("/cast Fade")
            look("Wand")
            assert.truthy(reads(ns.L.UI_UNSAVED)) -- only one is kept, and this isn't it
            press(ns.L.UI_NO)
            grid("Other")
            press(ns.L.UI_YES)
            assert.are.equal("/cast Renew", back())
            unstore()
        end)

        it("keeps both over a reload when you changed a ready-made one (#94)", function()
            game()
            setAside()
            type("/cast Smite")
            game(nil, ns.db)
            assert.are.equal("/cast Smite", state().text)
            press(ns.L.UI_EXAMPLES)
            press(ns.L.EXAMPLES_BACK)
            press(ns.L.UI_YES)
            assert.are.equal("/cast Renew", state().text)
            assert.is_nil(draft().mine)
        end)

        it("closes a question or preview about the macro before (#94)", function()
            game()
            store({ Old = "/cast Smite" })
            grid("Old")
            press(ns.L.UI_DELETE)
            look("Mouse heal")
            assert.is_nil(find("Button", function(f) return f.text == ns.L.UI_YES end))
            local function shorten()
                return find("Button", function(f) return f.text == ns.L.UI_SHORTEN_USE end)
            end
            type("/cast [ @mouseover , help ]" .. (" "):rep(240) .. "Smite")
            env.click(assert(find("Button", function(f) return f.text == ns.L.UI_SHORTEN end)))
            assert.truthy(shorten())
            look("Wand")
            press(ns.L.UI_YES)
            assert.is_nil(shorten())
            unstore()
        end)

        it("goes back to the macro a save in combat created (#94)", function()
            game()
            local done
            ns.UI.MacroStore.save = function(macro, later)
                done = function() later({ status = "saved", name = macro.name }) end
                return { status = "queued" }
            end
            type("/cast Smite")
            nameBox(""):SetText("Mine")
            press(ns.L.UI_SAVE)
            press(ns.L.UI_EXAMPLES)
            look("Mouse heal")
            press(ns.L.UI_YES)
            store({ Mine = "/cast Smite" })
            done()
            assert.are.equal(HEAL, state().text)
            assert.are.equal("/cast Smite", back())
            assert.are.equal("account:Mine", state().open)
            assert.is_nil(draft())
            unstore()
        end)

        it("still takes such a save when you're back before it's done (#94)", function()
            game()
            local done
            ns.UI.MacroStore.save = function(macro, later)
                done = function() later({ status = "saved", name = macro.name }) end
                return { status = "queued" }
            end
            type("/cast Smite")
            nameBox(""):SetText("Mine")
            press(ns.L.UI_SAVE)
            press(ns.L.UI_EXAMPLES)
            look("Mouse heal")
            press(ns.L.UI_YES)
            back()
            done()
            assert.are.equal("account:Mine", state().open)
        end)

        it("goes back to a macro as it's stored now, and marks it in the list of macros (#94)", function()
            game()
            store({ Mine = "/cast Smite" })
            grid("Mine")
            look("Mouse heal")
            store({ Mine = "/cast Fade" })
            assert.are.equal("/cast Fade", back())
            local entry = find("Button", function(f) return f.entry and f.entry.name == "Mine" end)
            assert.is_true(entry.selected:IsShown())
            unstore()
        end)

        it("makes room on a small screen, and goes out of the way of the graph's window (#94)", function()
            local function apart(a, b)
                local l1, _, r1 = env.rect(a)
                local l2, _, r2 = env.rect(b)
                return r1 <= l2 + 0.5 or r2 <= l1 + 0.5
            end
            game({ width = 1365, height = 768 })
            local before = BlueprintMacroFrame:GetLeft()
            press(ns.L.UI_EXAMPLES)
            assert.is_true(apart(listWindow(), BlueprintMacroFrame))
            press(ns.L.UI_EXAMPLES)
            assert.is_near(before, BlueprintMacroFrame:GetLeft(), 1)
            game()
            press(ns.L.UI_EXAMPLES)
            press(ns.L.UI_GRAPH_OUT)
            assert.is_true(state().graphOut)
            local graph
            for _, f in ipairs(env.frames) do
                if f.template == "ButtonFrameTemplate" and f:IsVisible() and f ~= listWindow()
                    and f ~= BlueprintMacroFrame then graph = f end
            end
            assert.is_true(apart(listWindow(), graph))
            assert.is_true(apart(listWindow(), BlueprintMacroFrame))
        end)

        it("lets Escape close the panel you're working in first (#94)", function()
            game()
            press(ns.L.UI_EXAMPLES)
            look("Mouse heal")
            local f = listWindow()
            part("Casts Flash Heal")
            local block = find("Button", function(b) return b.parts and b:IsVisible() end)
            env.click(block)
            assert.is_truthy(state().editing)
            f.scripts.OnKeyDown(f, "ESCAPE")
            assert.truthy(row("Mouse heal"))
        end)

        it("tries a spell again that wasn't loaded, and closes with the window", function()
            local names = game()
            local heal = names[2061]
            names[2061] = nil
            press(ns.L.UI_EXAMPLES)
            assert.are.equal("", look("Mouse heal"))
            assert.truthy(reads(ns.L.EXAMPLES_LOADING))
            names[2061] = heal
            assert.are.equal(HEAL, look("Mouse heal"))
            ns.UI.Toggle()
            ns.UI.Toggle()
            assert.is_nil(row("Mouse heal"))
        end)

        it("has each guide's address ready to copy, and keeps it as it is", function()
            game()
            press(ns.L.UI_EXAMPLES)
            local f = listWindow()
            press(ns.L.EXAMPLES_SOURCES)
            assert.is_nil(row("Mouse heal"))
            local _, bottom = env.rect(f)
            for _, guide in ipairs(ns.Examples.GUIDES) do
                local box = nameBox(guide.address)
                assert.is_true(select(2, env.rect(box)) > bottom + 30 * f:GetEffectiveScale(), guide.site)
                box:SetFocus()
                assert.are.equal(guide.address, box.marked)
                box.text = "x"
                box.scripts.OnTextChanged(box, true)
                assert.are.equal(guide.address, box.text)
                box:ClearFocus()
            end
            press(ns.L.EXAMPLES_LIST)
            assert.truthy(row("Mouse heal"))
            press(ns.L.EXAMPLES_SOURCES)
            tab(1)
            assert.truthy(row("Mouse Sunder"))
        end)

        it("also asks for a saved macro with only a new name", function()
            game()
            type("/cast Smite")
            ns.UI.open = { tab = "account", name = "Old", body = "/cast Smite" }
            nameBox(""):SetText("New")
            press(ns.L.UI_EXAMPLES)
            assert.are.equal("/cast Smite", look("Mouse heal"))
            press(ns.L.UI_NO)
            nameBox("New"):SetText("Old")
            assert.are.equal(HEAL, look("Mouse heal"))
        end)

        it("asks for a new name on one, or just a name", function()
            game()
            press(ns.L.UI_EXAMPLES)
            look("Mouse heal")
            nameBox("Mouse heal"):SetText("My heal")
            assert.are.equal(HEAL, look("Wand"))
            press(ns.L.UI_NO)
            press(ns.L.UI_NEW)
            press(ns.L.UI_YES)
            nameBox(""):SetText("Just a name")
            assert.are.equal("", look("Wand"))
        end)

        it("says when you don't have a spell yet, only for your class", function()
            game()
            ns.Lookups.spell = function(name) return name == "Shoot" and { id = 5019, known = true } or nil end
            press(ns.L.UI_EXAMPLES)
            assert.is_nil(row("Wand").row.missing)
            look("Mouse heal")
            assert.truthy(reads(ns.L.EXAMPLES_MISSING:format("Flash Heal")))
            tab(1)
            assert.is_nil(row("Mouse Sunder").row.missing)
        end)

        it("says whose idea one follows, and that Shift may turn the action bar page", function()
            game()
            press(ns.L.UI_EXAMPLES)
            assert.truthy(row("Mouse dispel").row.about:find(ns.L.EXAMPLES_THANKS:format("Elvenbane"), 1, true))
            assert.is_nil(row("Mouse dispel").row.about:find(ns.L.EXAMPLES_SHIFT, 1, true))
            tab(1)
            assert.truthy(find("Button", function(f)
                return f.row and f.row.text:find("mod:shift", 1, true)
                    and f.row.about:find(ns.L.EXAMPLES_SHIFT, 1, true)
            end))
            assert.is_nil(row("Mouse Sunder").row.about:find("Idea", 1, true))
        end)

        it("shows no leftovers of a class with more macros", function()
            game()
            table.insert(ns.Examples.LIST, { class = 5, key = "mage_sheep", text = "/cast {118}" })
            table.insert(ns.Examples.LIST, { class = 5, key = "mage_nova", text = "/cast {122}" })
            press(ns.L.UI_EXAMPLES)
            assert.truthy(row("Emergency Nova"))
            tab(1)
            assert.is_nil(row("Emergency Nova"))
        end)

        it("is next to the main window and clear of the graph's, with everything inside it (#94)", function()
            game()
            press(ns.L.UI_EXAMPLES)
            local f = listWindow()
            local l, b, r, t = env.rect(f)
            local ml, _, mr = env.rect(BlueprintMacroFrame)
            assert.is_true(l >= mr - 0.5 or r <= ml + 0.5)
            assert.is_true(f:GetFrameLevel() >= BlueprintMacroFrame:GetFrameLevel() + 500)
            for _, g in ipairs(env.frames) do
                if g.kind == "Button" and g:IsVisible() and (g.class and g.on or g.text == ns.L.EXAMPLES_BACK
                    or g.text == ns.L.EXAMPLES_SOURCES) then
                    local x1, y1, x2, y2 = env.rect(g)
                    assert.is_true(x1 >= l and x2 <= r and y1 >= b and y2 <= t, g.text or g.name)
                end
            end
            local x2 = select(3, env.rect(find("Button", function(g) return g.text == ns.L.EXAMPLES_BACK end)))
            assert.is_true(x2 < env.rect(find("Button", function(g) return g.text == ns.L.EXAMPLES_SOURCES end)))
        end)

        it("remembers where it's dragged, never leaves the screen, and closes with Escape (#94)", function()
            game()
            press(ns.L.UI_EXAMPLES)
            local f = listWindow()
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", _G.UIParent, "TOPLEFT", 33, -44)
            f.scripts.OnDragStop(f)
            assert.are.same({ x = 33, y = 44 }, ns.db.window.examplesAt)
            f.scripts.OnKeyDown(f, "ESCAPE")
            assert.is_nil(row("Mouse heal"))
            assert.is_true(state().shown)
            ns.db.window.examplesAt = { x = 9000, y = 9000 }
            press(ns.L.UI_EXAMPLES)
            local _, b, r = env.rect(listWindow())
            local _, _, w = env.rect(_G.UIParent)
            assert.is_true(b >= -0.5 and r <= w + 0.5)
        end)

        it("leaves the main window usable: its icon window opens above it (#94)", function()
            game()
            press(ns.L.UI_EXAMPLES)
            look("Mouse heal")
            _G.GetMacroIcons = function(t) t[1] = "A" end
            env.click(assert(find("Button", function(f) return f.scripts.OnEnter and f.tex and not f.mark end)))
            local icons = find("Button", function(f) return f.text == ns.L.UI_ICON_OK end).parent.parent
            assert.is_true(icons:GetFrameLevel() > listWindow():GetFrameLevel() + 500)
            assert.truthy(row("Mouse heal"))
            _G.GetMacroIcons = nil
        end)
    end)

    it("stays on the same panel when a choice changes nothing", function()
        start()
        book()
        type("/castsequence Smite, Renew")
        env.click(part("Casts the next one"))
        choose(ns.L.EDIT_RESET_never)
        assert.is_true(offered(ns.L.EDIT_RESET_never))
        env.click(part("Smite"))
        choose("Smite") -- the same spell: done
        assert.is_nil(state().editing)
    end)

    it("sets when a sequence starts over, and stays open for more", function()
        start()
        type("/castsequence Smite, Renew")
        env.click(part("Casts the next one"))
        choose(ns.L.EDIT_RESET_target)
        choose(ns.L.EDIT_RESET_SECONDS:format("5"))
        assert.are.equal("/castsequence reset=5/target Smite, Renew", state().text)
        choose(ns.L.EDIT_RESET_OTHER)
        search("8")
        env.edit.box.scripts.OnEnterPressed(env.edit.box)
        assert.are.equal("/castsequence reset=8/target Smite, Renew", state().text)
        choose(ns.L.EDIT_RESET_never)
        assert.are.equal("/castsequence Smite, Renew", state().text)
        press(ns.L.EDIT_STEP)
        assert.are.equal("+step.1.1.seq", state().editing)
    end)

    it("drags the graph from a + button without pressing it", function()
        start()
        type(MACRO)
        local b = part("+ option")
        local view = b
        while not view.scripts.OnMouseWheel do view = view.parent end
        env.press(b)
        env.mouse.x = env.mouse.x - 30
        view:fire("OnUpdate")
        env.release(b)
        assert.is_nil(state().editing)
        b:fire("OnEnter") -- no code to show
        assert.is_nil(env.tooltip)
    end)

    it("forgets the block it kept lit when Escape hides the panel", function()
        start()
        book()
        type("/cast [help] Heal; Smite")
        env.click(part("Casts Heal"))
        env.edit.box:ClearFocus()
        panel():fire("OnKeyDown", "ESCAPE")
        assert.is_nil(state().editing)
        assert.is_nil(state().graph.lit)
    end)

    it("goes to the code for a line it can't edit", function()
        start()
        type("/say hi\n/cast A")
        env.edit.blur()
        env.click(part("hi"))
        press(ns.L.EDIT_IN_CODE)
        assert.is_true(env.edit.box:HasFocus())
        assert.are.equal("/say hi", (ns.UI.Highlight.strip(env.edit.box.text:sub(1, env.edit.box.pos))))
        assert.is_nil(state().editing)
    end)

    it("closes with Escape, a click next to the blocks, typing, and with its window", function()
        start()
        local function open()
            type(MACRO)
            env.click(part("Your target is friendly"))
            assert.truthy(state().editing)
        end
        open()
        env.edit.box.scripts.OnEscapePressed(env.edit.box) -- while the code has the keyboard
        assert.is_nil(state().editing)
        assert.is_true(env.edit.box:HasFocus())
        open()
        panel():fire("OnKeyDown", "ESCAPE")
        assert.is_nil(state().editing)
        assert.is_true(state().shown)
        open()
        local view = part("Casts Smite")
        while not view.scripts.OnMouseWheel do view = view.parent end
        env.click(view)
        assert.is_nil(state().editing)
        open()
        env.edit.type("x")
        assert.is_nil(state().editing)
        open()
        ns.UI.Toggle()
        ns.UI.Toggle()
        env.settle()
        assert.is_nil(state().editing)
        open()
        press("Own window")
        assert.is_nil(state().editing)
    end)

    for _, screen in ipairs({ { 1024, 768 }, { 1366, 768 }, { 2133, 1200 } }) do
        it(("keeps the panel inside the graph's own window on a %d x %d screen, however small"):format(
            screen[1], screen[2]), function()
            for _, size in ipairs({ { 320, 240 }, { 700, 500 } }) do
                start({ width = screen[1], height = screen[2] }, { schemaVersion = 2, window = { graphOut = true,
                    graphRect = { x = 10, y = 10, w = size[1], h = size[2] } } })
                type(MACRO)
                for _, text in ipairs({ "It is friendly", "Casts Smite", "Otherwise", "/cast" }) do
                    env.click(part(text))
                    within(panel(), sideWindow())
                    local add = find("Button", function(f) return f.text == ns.L.EDIT_ADD_CONDITION end)
                    if add then
                        env.click(add)
                        within(panel(), sideWindow())
                    end
                end
            end
        end)
    end

    -- The border and title of Blizzard's window template are up to 510 levels above their frame.
    it("keeps the graph's own window wholly above the main one", function()
        start()
        type(MACRO)
        press("Own window")
        assert.is_true(sideWindow():GetFrameLevel() > BlueprintMacroFrame:GetFrameLevel() + 510)
        BlueprintMacroFrame:SetFrameLevel(700) -- it was raised meanwhile
        press(ns.L.UI_GRAPH_BACK)
        press("Own window")
        assert.is_true(sideWindow():GetFrameLevel() > 700 + 510)
    end)

    it("moves with its block", function()
        start()
        type(MACRO)
        env.click(part("It is friendly"))
        local p, view = panel(), part("Casts Smite")
        while not view.scripts.OnMouseWheel do view = view.parent end
        local top = select(4, env.rect(p))
        view:fire("OnMouseWheel", -1)
        assert.are_not.equal(top, (select(4, env.rect(p))))
        within(p, BlueprintMacroFrame)
    end)

    it("doesn't take the keyboard in combat, and still edits", function()
        start()
        type(MACRO)
        _G.InCombatLockdown = function() return true end
        local asked = false
        env.click(part("Your target is friendly"))
        panel().EnableKeyboard = function() asked = true end
        choose("Isn't friendly")
        panel():fire("OnKeyDown", "ESCAPE")
        assert.is_false(asked)
        assert.truthy(state().text:find("[nohelp]", 1, true))
        _G.InCombatLockdown = function() return false end
    end)

    it("a save that waited for combat doesn't take over a macro opened since", function()
        start()
        local done
        ns.UI.MacroStore.save = function(macro, later)
            done = function() later({ status = "saved", name = macro.name }) end
            return { status = "queued" }
        end
        local function save()
            type("/cast Smite")
            find("EditBox", function(f)
                return (f.text == "" or f.text == "Mine") and f.template ~= "SearchBoxTemplate"
            end):SetText("Mine")
            press(ns.L.UI_SAVE)
        end
        save()
        press(ns.L.UI_NEW)
        press(ns.L.UI_YES) -- it isn't saved yet
        type("/cast Renew")
        done()
        assert.is_nil(state().open)
        assert.are.equal("/cast Renew", state().text)
        press(ns.L.UI_NEW)
        press(ns.L.UI_YES)
        save()
        type("/cast Smite\n/cast Renew") -- the same macro, changed meanwhile
        done()
        assert.are.equal("account:Mine", state().open)
        assert.are.equal("/cast Smite", ns.UI.open.body)
    end)

    describe("with a misspelled spell (#64)", function()
        local function startAsPriest()
            start()
            local names = { [585] = "Smite", [116] = "Frostbolt" }
            _G.C_Spell = {
                GetSpellInfo = function(name) return name == "Smite" and { spellID = 585, iconID = 1 } or nil end,
                GetSpellName = function(id) return names[id] end,
                GetSpellTexture = function() return 1 end,
            }
            _G.UnitClass = function() return "Priest", "PRIEST", 5 end
            _G.C_CreatureInfo = { GetClassInfo = function(id) return { className = id == 8 and "Mage" or "Other" } end }
        end
        local function write(text) -- without the rest that type() takes
            env.edit.box:SetFocus()
            env.edit.box:SetCursorPosition(#env.edit.box.text)
            env.edit.type(text)
        end

        it("fixes it with one click and one undo step, once you stop typing", function()
            startAsPriest()
            type("/cast ")
            write("Frostblt")
            assert.is_false(says("Did you mean"))
            assert.are.equal(0, state().problems)
            env.settle()
            assert.is_true(says("Did you mean"))
            assert.is_true(says("(|"))
            assert.are.equal("/cast Frostblt", state().text)
            press(ns.L.UI_FIX)
            assert.are.equal("/cast Frostbolt", state().text)
            assert.is_true(says("Mage"))
            assert.is_false(says("Did you mean"))
            press(ns.L.EDIT_UNDO)
            assert.are.equal("/cast Frostblt", state().text)
        end)

        it("keeps a block you clicked meanwhile open, lit and selected", function()
            startAsPriest()
            type("/cast ")
            local timers = C_Timer.After -- hold the rest back until the click is done
            local rest
            _G.C_Timer.After = function(delay, fn)
                if delay == 1 then rest = fn else timers(delay, fn) end
            end
            write("[mod] Smitte")
            env.click(part("Casts Smitte"))
            local lit, written = state().graph.lit, env.edit.setTexts
            assert.truthy(lit)
            assert.is_false(says("Did you mean"))
            rest()
            env.settle()
            assert.is_true(says("Did you mean"))
            assert.truthy(state().editing)
            assert.are.equal(lit, state().graph.lit)
            assert.are.equal(written, env.edit.setTexts) -- new colours would drop the selection
        end)
    end)

    describe("with a spell or item from the game (#50)", function()
        local held, chatOpen
        local RENEW = "|cff71d5ff|Hspell:10928:0|h[Renew (Rank 8)]|h|r"

        -- Installed before the add-on loads, as in game.
        local function startWithGame()
            held, chatOpen = nil, false
            _G.hooksecurefunc = function(t, name, fn)
                local original = t[name]
                t[name] = function(...)
                    original(...)
                    fn(...)
                end
            end
            _G.ChatFrameUtil = { InsertLink = function() end,
                GetActiveWindow = function() return chatOpen and {} or nil end }
            start()
            _G.GetCursorInfo = function()
                if held then return "spell", 1, "spell", held, held end
            end
            _G.ClearCursor = function() held = nil end
            _G.C_Spell = {
                GetSpellName = function(id) return ({ [10928] = "Renew", [81] = "Dodge" })[id] end,
                GetSpellSubtext = function(id) return id == 10928 and "Rank 8" or "" end,
                IsSpellPassive = function(id) return id == 81 end,
                GetSpellInfo = function() end,
                GetSpellTexture = function() end,
            }
        end
        local function drop(id)
            held = id
            env.edit.box:fire("OnReceiveDrag")
            env.settle()
        end
        local function shows(text)
            return find("FontString", function(f) return f.text == text end) ~= nil
        end

        it("writes a dropped spell at the caret, as one undo step, and empties the cursor", function()
            startWithGame()
            type("/cast Smite\n")
            drop(10928)
            assert.are.equal("/cast Smite\n/cast Renew(Rank 8)\n", state().text)
            assert.is_nil(held)
            press(ns.L.EDIT_UNDO)
            assert.are.equal("/cast Smite\n", state().text)
        end)

        it("takes a spell put down with a click, once", function()
            startWithGame()
            type("/cast ")
            held = 10928
            env.edit.box:fire("OnMouseDown", "LeftButton")
            env.settle()
            assert.are.equal("/cast Renew(Rank 8)", state().text)
            env.edit.box:fire("OnReceiveDrag")
            assert.are.equal("/cast Renew(Rank 8)", state().text)
        end)

        it("writes at the caret you left, also when dropped below the text", function()
            startWithGame()
            type("/cast ; Smite")
            env.edit.box:SetCursorPosition(env.edit.box.text:find(";", 1, true) - 1)
            env.edit.box:ClearFocus()
            held = 10928
            env.edit.box.parent:fire("OnMouseDown", "LeftButton")
            env.settle()
            assert.are.equal("/cast Renew(Rank 8); Smite", state().text)
        end)

        it("refuses passive spells, unknown names and too many characters, and says why", function()
            startWithGame()
            type("/cast ")
            drop(81)
            assert.is_true(shows(ns.L.UI_DROP_PASSIVE:format("Dodge")))
            drop(999)
            assert.is_true(shows(ns.L.UI_DROP_UNKNOWN))
            assert.are.equal("/cast ", state().text)
            local long = "/cast " .. ("a"):rep(240) .. ";"
            type(long)
            drop(10928)
            assert.are.equal(long, state().text)
            assert.is_true(shows(ns.L.UI_DROP_TOO_LONG:format(260, 255)))
        end)

        it("leaves out the last line break when only that is over the limit", function()
            startWithGame()
            local long = "/cast " .. ("a"):rep(229) .. "\n" -- 236, and the command is 19
            type(long)
            drop(10928)
            assert.are.equal(long .. "/cast Renew(Rank 8)", state().text)
        end)

        -- As a click on a spell in the explanation does.
        local function clickSpell(name)
            for _, f in ipairs(env.frames) do
                local link = f.scripts.OnHyperlinkClick
                if link then
                    for _, row in ipairs(env.frames) do
                        local id = row.text and tostring(row.text):match("|H([^|]+)|h[^H]-" .. name)
                        if id then return link(f, id) end
                    end
                end
            end
            error("no link for " .. name)
        end

        it("swaps the spell you clicked in the explanation or the graph", function()
            startWithGame()
            type("/cast [harm] Smite; Heal")
            local code = env.edit.box
            clickSpell("Smite")
            ChatFrameUtil.InsertLink(RENEW)
            assert.are.equal("/cast [harm] Renew(Rank 8); Heal", state().text)
            env.click(part("Casts Heal"))
            held = 10928
            code:fire("OnMouseDown", "LeftButton")
            env.settle()
            assert.are.equal("/cast [harm] Renew(Rank 8); Renew(Rank 8)", state().text)
        end)

        it("doesn't swap once you clicked or typed elsewhere", function()
            startWithGame()
            type("/cast Smite\n")
            clickSpell("Smite")
            env.edit.box:fire("OnMouseDown", "LeftButton")
            env.edit.box:SetCursorPosition(#env.edit.box.text)
            ChatFrameUtil.InsertLink(RENEW)
            assert.are.equal("/cast Smite\n/cast Renew(Rank 8)\n", state().text)
        end)

        it("writes a Shift-clicked spell only while you type in the code and chat is closed", function()
            startWithGame()
            type("/cast ")
            chatOpen = true
            ChatFrameUtil.InsertLink(RENEW)
            assert.are.equal("/cast ", state().text)
            chatOpen = false
            ChatFrameUtil.InsertLink("|Hquest:1:2|h[A quest]|h")
            assert.is_false(shows(ns.L.UI_DROP_UNKNOWN))
            assert.are.equal("/cast ", state().text)
            ChatFrameUtil.InsertLink(RENEW)
            assert.are.equal("/cast Renew(Rank 8)", state().text)
            env.edit.box:ClearFocus()
            ChatFrameUtil.InsertLink(RENEW)
            assert.are.equal("/cast Renew(Rank 8)", state().text)
        end)

        -- On the graph (#83).
        local function over(f, id)
            held = id
            f:fire("OnEnter")
            env.settle()
        end
        local function dropOn(f, id)
            over(f, id)
            f:fire("OnReceiveDrag")
            env.settle()
        end
        local function add(label)
            return assert(find("Button", function(f) return f.part and f.part.add and f.words
                and f.words.text == label end), "no " .. label)
        end
        local function isLit(f) -- the block's border
            local r, g, b = ns.UI.Theme.rgba("blockLit")
            local block = f.edge and f or f.parent
            return block.edge.filled and block.edge.filled[1] == r and block.edge.filled[2] == g
                and block.edge.filled[3] == b
        end
        local function pane()
            local f = part("Casts Smite")
            while not f.scripts.OnMouseWheel do f = f.parent end
            return f
        end

        it("swaps a block's spell, as one undo step, and lights that block", function()
            startWithGame()
            type("/cast [harm] Smite; Heal")
            dropOn(part("Casts Smite"), 10928)
            assert.are.equal("/cast [harm] Renew(Rank 8); Heal", state().text)
            assert.is_nil(held)
            assert.is_true(isLit(part("Casts Renew")))
            assert.truthy(env.edit.box.marked:find("Renew", 1, true)) -- its code is selected
            press(ns.L.EDIT_UNDO)
            assert.are.equal("/cast [harm] Smite; Heal", state().text)
        end)

        it("lights only where a held spell can go, and only while it's there", function()
            startWithGame()
            type("/cast [harm] Smite; Heal")
            env.edit.box:ClearFocus()
            env.settle()
            local smite, check, option = part("Casts Smite"), part("can be attacked"), add(ns.L.EDIT_OPTION)
            over(smite, 10928)
            assert.is_true(isLit(smite))
            smite:fire("OnLeave")
            assert.is_false(isLit(smite))
            over(option, 10928)
            assert.is_true(isLit(option))
            option:fire("OnLeave")
            assert.is_false(isLit(option))
            over(check, 10928)
            assert.is_false(isLit(check))
            over(smite, 81) -- passive
            assert.is_false(isLit(smite))
            over(smite, nil)
            assert.is_false(isLit(smite))
            over(smite, 10928)
            core.fire("CURSOR_CHANGED")
            assert.is_true(isLit(smite))
            held = nil -- put back
            core.fire("CURSOR_CHANGED")
            assert.is_false(isLit(smite))
        end)

        it("keeps the spell on the cursor where it can't go, and opens nothing", function()
            startWithGame()
            type("/cast [harm] Smite; Heal")
            for _, f in ipairs({ part("can be attacked"), pane() }) do
                dropOn(f, 10928)
                env.click(f)
                assert.are.equal(10928, held)
                assert.are.equal("/cast [harm] Smite; Heal", state().text)
                assert.is_nil(state().editing)
            end
        end)

        it("puts a spell down with a click, without opening the block", function()
            startWithGame()
            type("/cast Smite")
            held = 10928
            env.click(part("Casts Smite"))
            assert.are.equal("/cast Renew(Rank 8)", state().text)
            assert.is_nil(state().editing)
            env.click(part("Casts Renew"))
            assert.truthy(state().editing)
        end)

        it("starts an option with a spell dropped on + option, and adds it once there's a condition", function()
            startWithGame()
            type("/cast [harm] Smite")
            dropOn(add(ns.L.EDIT_OPTION), 10928)
            assert.are.equal("/cast [harm] Smite", state().text)
            assert.are.equal("+option.1", state().editing)
            choose(ns.L.EDIT_COND_help)
            press(ns.L.EDIT_ADD_OPTION)
            assert.are.equal("/cast [harm] Smite; [help] Renew(Rank 8)", state().text)
        end)

        it("keeps a long spell name in the panel's title clear of the X", function()
            startWithGame()
            _G.C_Spell.GetSpellName = function() return ("Very Long Blessing "):rep(5) end
            type("/cast [harm] Smite")
            dropOn(add(ns.L.EDIT_OPTION), 10928)
            local title = find("FontString", function(f) return f.text and f.text:find("Very Long", 1, true) end)
            within(title, title.parent)
        end)

        it("adds a command on + command, and anywhere in an empty graph", function()
            startWithGame()
            type("/cast Smite")
            dropOn(add(ns.L.EDIT_NEW), 10928)
            assert.are.equal("/cast Smite\n/cast Renew(Rank 8)", state().text)
            local empty = pane()
            type("")
            dropOn(empty, 10928)
            assert.are.equal("#showtooltip\n/cast Renew(Rank 8)", state().text)
            type("")
            local begin = assert(find("Button", function(f) return f.text == ns.L.EDIT_START end))
            held = 10928
            env.click(begin)
            assert.are.equal("#showtooltip\n/cast Renew(Rank 8)", state().text)
            assert.is_nil(state().editing)
        end)

        it("says why a dropped spell is refused, and leaves the macro alone", function()
            startWithGame()
            type("/cast Smite")
            dropOn(part("Casts Smite"), 81)
            assert.is_true(shows(ns.L.UI_DROP_PASSIVE:format("Dodge")))
            assert.is_nil(held)
            local long = "/cast [harm] " .. ("a"):rep(230) .. "; B"
            type(long)
            dropOn(part("Casts B"), 10928)
            assert.are.equal(long, state().text)
            assert.is_true(shows(ns.L.UI_DROP_TOO_LONG:format(258, 255)))
        end)

        it("works in the graph's own window, and says a refusal in chat too", function()
            startWithGame()
            type("/cast Smite")
            press("Own window")
            local said = {}
            ns.Print = function(text) said[#said + 1] = text end
            dropOn(part("Casts Smite"), 81)
            assert.are.same({ ns.L.UI_DROP_PASSIVE:format("Dodge") }, said)
            dropOn(part("Casts Smite"), 10928)
            assert.are.equal("/cast Renew(Rank 8)", state().text)
        end)

        it("picks a Shift-clicked spell in the open spell search", function()
            startWithGame()
            type("/cast Smite")
            env.click(part("Casts Smite"))
            assert.truthy(state().editing)
            ChatFrameUtil.InsertLink("|Hspell:81:0|h[Dodge]|h")
            assert.are.equal("/cast Smite", state().text)
            assert.is_true(shows(ns.L.UI_DROP_PASSIVE:format("Dodge")))
            ChatFrameUtil.InsertLink(RENEW)
            assert.are.equal("/cast Renew(Rank 8)", state().text)
            assert.is_nil(state().editing)
            type("/equip Hat")
            env.click(part("Hat"))
            ChatFrameUtil.InsertLink(RENEW)
            assert.are.equal("/equip Hat", state().text)
            assert.is_true(shows(ns.L.UI_DROP_NOT_HERE:format("Renew(Rank 8)")))
        end)
    end)

    describe("searching your macros (#99)", function()
        local ACCOUNT = { { "Mount", "/cast Swift Mount" }, { "heal", "/cast Flash Heal" },
            { "Flash", "/cast Flash of Light" }, { "Smite", "/cast Smite" } }
        local CHARACTER = { { "Hearth", "/use Hearthstone" } }
        local function stored()
            start()
            _G.Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = 120, MAX_CHARACTER_MACROS = 30 } }
            _G.GetNumMacros = function() return #ACCOUNT, #CHARACTER end
            _G.GetMacroInfo = function(i)
                local m = i <= 120 and ACCOUNT[i] or CHARACTER[i - 120]
                if m then return m[1], i, m[2] end
            end
            ns.UI.Toggle() -- reads the macros again
            ns.UI.Toggle()
            env.settle()
        end
        after_each(function() _G.Constants, _G.GetNumMacros, _G.GetMacroInfo = nil, nil, nil end)
        local function box()
            return assert(find("EditBox", function(f) return f.template == "SearchBoxTemplate" end), "no search box")
        end
        local function lookFor(text)
            local b = box()
            env.edit.box = b
            b:SetFocus()
            b.text, b.pos = "", 0
            env.edit.type(text)
            env.settle()
        end
        -- The grid as it reads: names in order, greyed-out ones marked.
        local function grid()
            local icons = {}
            for _, f in ipairs(env.frames) do
                if f.kind == "Button" and f.entry and f:IsVisible() then icons[#icons + 1] = f end
            end
            table.sort(icons, function(a, b)
                local _, _, _, ax, ay = a:GetPoint(1)
                local _, _, _, bx, by = b:GetPoint(1)
                if ay ~= by then return ay > by end
                return ax < bx
            end)
            for i, f in ipairs(icons) do icons[i] = f.entry.name .. ((f.alpha or 1) < 1 and " (grey)" or "") end
            return icons
        end
        local function tabs()
            local general = find("Button", function(f) return f.text and f.text:find("^General") end)
            local character = find("Button", function(f) return f.text and f.text:find("^Character") end)
            return general.text, character.text
        end

        it("puts name matches first, then text matches, and greys out the rest", function()
            stored()
            assert.are.same({ "Mount", "heal", "Flash", "Smite" }, grid())
            lookFor("flash")
            assert.are.same({ "Flash", "heal", "Mount (grey)", "Smite (grey)" }, grid())
            local general, character = tabs()
            assert.are.equal("General (2 of 4)", general)
            assert.are.equal("Character (0 of 1)", character)
            assert.are.same({}, core.errors)
        end)

        it("searches the other tab too, and a greyed-out macro still opens", function()
            stored()
            lookFor("hearth")
            press("Character (1 of 1)")
            assert.are.same({ "Hearth" }, grid())
            press("General (0 of 4)")
            assert.are.same({ "Mount (grey)", "heal (grey)", "Flash (grey)", "Smite (grey)" }, grid())
            env.click(find("Button", function(f) return f.entry and f.entry.name == "Smite" end))
            assert.are.equal("/cast Smite", state().text)
            assert.are.same({}, core.errors)
        end)

        it("shows the icons when they're hidden", function()
            stored()
            press("Hide macros")
            assert.are.same({}, grid())
            lookFor("smite")
            assert.are.same({ "Smite", "Mount (grey)", "heal (grey)", "Flash (grey)" }, grid())
            assert.truthy(find("Button", function(f) return f.text == "Hide macros" end))
        end)

        local function icon(name)
            return assert(find("Button", function(f) return f.entry and f.entry.name == name end), name)
        end

        it("scrolls back to the top, where the matches are", function()
            stored()
            local scroll = icon("Smite").parent.parent
            function scroll:SetVerticalScroll(y) self.y = y end
            scroll.y = 200
            lookFor("smite")
            assert.are.equal(0, scroll.y)
            scroll.y = 200
            box():fire("OnEscapePressed")
            assert.are.equal(0, scroll.y)
        end)

        it("greys out with a grey icon, keeps the tab, and the opened macro stays marked", function()
            stored()
            env.click(icon("Flash"))
            for _, f in ipairs(env.frames) do
                if f.kind == "Button" and f.icon then function f.icon:SetDesaturated(on) self.grey = on end end
            end
            lookFor("heal")
            assert.are.equal("account", state().tab)
            assert.are.same({ "heal", "Mount (grey)", "Flash (grey)", "Smite (grey)" }, grid())
            assert.is_true(icon("Flash").icon.grey)
            assert.is_false(icon("heal").icon.grey)
            assert.is_true(icon("Flash").selected:IsShown())
            assert.is_false(icon("heal").selected:IsShown())
        end)

        it("drags the macro you see, and works in combat without changing any macro", function()
            stored()
            local picked, changed = {}, {}
            _G.PickupMacro = function(index) picked[#picked + 1] = index end
            _G.EditMacro = function() changed[#changed + 1] = "edit" end
            _G.CreateMacro = function() changed[#changed + 1] = "create" end
            lookFor("flash")
            icon("Flash"):fire("OnDragStart")
            icon("heal"):fire("OnDragStart")
            assert.are.same({ 3, 2 }, picked)
            core.combat = true
            lookFor("smite")
            assert.are.same({ "Smite", "Mount (grey)", "heal (grey)", "Flash (grey)" }, grid())
            box():fire("OnEscapePressed")
            core.combat = false
            assert.are.same({}, changed)
            assert.are.same({}, core.errors)
            _G.PickupMacro, _G.EditMacro, _G.CreateMacro = nil, nil, nil
        end)

        it("clears with Escape, and when the window closes", function()
            stored()
            lookFor("flash")
            box():fire("OnEscapePressed")
            env.settle()
            assert.are.equal("", box():GetText())
            assert.are.same({ "Mount", "heal", "Flash", "Smite" }, grid())
            assert.are.equal("General (4/120)", (tabs()))
            lookFor("flash")
            local hidden = box()
            function hidden:SetText(text) self.text = text end -- a hidden box may not get OnTextChanged
            ns.UI.Toggle()
            ns.UI.Toggle()
            env.settle()
            assert.are.equal("", box():GetText())
            assert.are.same({ "Mount", "heal", "Flash", "Smite" }, grid())
        end)
    end)

    describe("with the keyboard (#101)", function()
        local ACCOUNT = { { "Mount", "/cast Swift Mount" }, { "heal", "/cast Flash Heal" },
            { "Flash", "/cast Flash of Light" }, { "Smite", "/cast Smite" } }
        for i = 5, 40 do ACCOUNT[i] = { "Spare " .. i, "/cast Fade" } end
        local function stored(count)
            start()
            _G.Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = 120, MAX_CHARACTER_MACROS = 30 } }
            _G.GetNumMacros = function() return count or 4, 0 end
            _G.GetMacroInfo = function(i) local m = ACCOUNT[i] if m then return m[1], i, m[2] end end
            ns.UI.Toggle()
            ns.UI.Toggle()
            env.settle()
        end
        after_each(function()
            _G.Constants, _G.GetNumMacros, _G.GetMacroInfo, _G.GetMacroIcons = nil, nil, nil, nil
        end)
        local function boxes(test)
            return find("EditBox", function(f) return f.template == "SearchBoxTemplate" and test(f) end)
        end
        local function macroSearch()
            return assert(boxes(function(f) return f.parent and f.parent:GetParent() == _G.BlueprintMacroFrame end))
        end
        local function nameBox()
            return assert(find("EditBox", function(f) return f.template == "InputBoxTemplate" end))
        end
        local function codeBox()
            return assert(find("EditBox", function(f) return f.scripts.OnEditFocusGained and not f.template end))
        end
        local function write(box, text)
            box:SetFocus()
            box.text, box.pos = "", 0
            if text == "" then box:SetText("") else env.edit.type(text) end
            env.settle()
        end
        local function keys(box, ...)
            for _, key in ipairs({ ... }) do box:fire("OnKeyDown", key) env.settle() end
        end
        local function frames() env.settle() env.settle() end -- a step that waits, then one that waits after it
        local function enter(box) box:fire("OnEnterPressed") frames() end
        local function escape(box) box:fire("OnEscapePressed") env.settle() end
        local function spy(f) -- the highlight a pointed-at button has
            function f:LockHighlight() self.held = true end
            function f:UnlockHighlight() self.held = false end
        end
        local function held()
            local name
            for _, f in ipairs(env.frames) do
                if f.kind == "Button" and f.held and f:IsVisible() then
                    assert.is_nil(name)
                    name = f.entry and f.entry.name or f.label and f.label.text
                end
            end
            return name
        end
        local function watch() for _, f in ipairs(env.frames) do if f.kind == "Button" then spy(f) end end end

        it("goes round the boxes with Tab, and back with Shift+Tab", function()
            stored()
            local s, n, c = macroSearch(), nameBox(), codeBox()
            s:SetFocus()
            for _, step in ipairs({ { s, n }, { n, c }, { c, s } }) do
                step[1]:fire("OnTabPressed")
                assert.is_true(step[2]:HasFocus())
            end
            env.edit.shift = true
            for _, step in ipairs({ { s, c }, { c, n }, { n, s } }) do
                step[1]:fire("OnTabPressed")
                assert.is_true(step[2]:HasFocus())
            end
            env.edit.shift = false
        end)

        it("goes to the macro search with Ctrl+F from the name and the code", function()
            stored()
            for _, box in ipairs({ nameBox(), codeBox() }) do
                box:SetFocus()
                keys(box, "F")
                assert.is_true(box:HasFocus())
                env.edit.ctrl = true
                keys(box, "F")
                env.edit.ctrl = false
                assert.is_true(macroSearch():HasFocus())
            end
        end)

        it("opens the first match with Enter and goes on to the code", function()
            stored()
            write(macroSearch(), "flash")
            enter(macroSearch())
            assert.are.equal("account:Flash", state().open)
            assert.is_true(codeBox():HasFocus())
            assert.are.equal("/cast Flash of Light", state().text) -- Enter added no line
        end)

        it("does nothing with Enter when nothing matches or nothing is typed, but leaves the box", function()
            stored()
            for _, text in ipairs({ "zzz", "" }) do
                write(macroSearch(), text)
                enter(macroSearch())
                assert.is_nil(state().open)
                assert.is_false(macroSearch():HasFocus())
            end
        end)

        it("moves through the matches with the arrows, and opens the marked one", function()
            stored()
            watch()
            local s = macroSearch()
            write(s, "flash")
            assert.is_nil(held())
            keys(s, "DOWN")
            assert.are.equal("Flash", held())
            keys(s, "RIGHT", "RIGHT") -- two match: it stops before the greyed-out ones
            assert.are.equal("heal", held())
            enter(s)
            assert.are.equal("account:heal", state().open)
            write(s, "smite") -- typing takes the mark away
            assert.is_nil(held())
            keys(s, "DOWN")
            assert.are.equal("Smite", held())
            nameBox():SetFocus()
            assert.is_nil(held())
        end)

        it("goes down a row of the grid, and scrolls to it", function()
            stored(40)
            watch()
            local s = macroSearch()
            s:SetFocus()
            keys(s, "DOWN", "DOWN")
            assert.are.equal("Spare 16", held())
            local scroll = find("Button", function(f) return f.entry end).parent.parent
            assert.are.equal(0, scroll:GetVerticalScroll())
            keys(s, "DOWN")
            assert.are.equal("Spare 31", held())
            assert.is_true(scroll:GetVerticalScroll() > 0)
        end)

        it("leaves Ctrl and Shift with the arrows to the box, and keeps the caret at the end", function()
            stored()
            watch()
            local s = macroSearch()
            write(s, "flash")
            for _, held_ in ipairs({ "ctrl", "shift" }) do
                env.edit[held_] = true
                keys(s, "DOWN")
                env.edit[held_] = false
                assert.is_nil(held())
            end
            keys(s, "DOWN")
            s.pos = 2 -- the game moves the caret with Left
            keys(s, "LEFT")
            assert.are.equal(5, s.pos)
        end)

        it("shows hidden icons for the arrows, and forgets the mark when the macros are read again", function()
            stored()
            press("Hide macros")
            watch()
            macroSearch():SetFocus()
            keys(macroSearch(), "DOWN")
            assert.are.equal("Mount", held())
            core.fire("UPDATE_MACROS")
            env.settle()
            assert.is_nil(held())
            enter(macroSearch())
            assert.is_nil(state().open)
        end)

        it("moves on to the code only after the key press, or Enter would add a line there", function()
            stored()
            write(macroSearch(), "flash")
            macroSearch():fire("OnEnterPressed")
            assert.is_false(codeBox():HasFocus())
            frames()
            assert.is_true(codeBox():HasFocus())
            nameBox():SetText("Changed")
            write(macroSearch(), "smite")
            enter(macroSearch())
            local yes = find("Button", function(f) return f.text == ns.L.UI_YES end)
            function yes:Click() self:fire("OnClick") end
            yes.parent.parent:fire("OnKeyDown", "ENTER")
            assert.are.equal("account:Smite", state().open)
            assert.is_false(codeBox():HasFocus())
            frames()
            assert.is_true(codeBox():HasFocus())
        end)

        it("asks before Enter leaves unsaved changes", function()
            stored()
            write(codeBox(), "/cast Renew")
            write(macroSearch(), "flash")
            macroSearch():fire("OnEnterPressed")
            local function yes() return find("Button", function(f) return f.text == ns.L.UI_YES end) end
            assert.is_nil(yes()) -- not yet: the same Enter could answer it
            env.settle()
            assert.truthy(yes())
            assert.is_nil(state().open)
            press(ns.L.UI_NO)
            assert.are.equal("/cast Renew", state().text)
            enter(macroSearch())
            press(ns.L.UI_YES)
            assert.are.equal("account:Flash", state().open)
            assert.is_true(codeBox():HasFocus())
        end)

        describe("with unsaved changes,", function()
            local function icon(name)
                return assert(find("Button", function(f) return f.entry and f.entry.name == name end), name)
            end
            local function asked() return find("Button", function(f) return f.text == ns.L.UI_YES end) ~= nil end
            local function editing(text)
                stored()
                env.click(icon("Flash"))
                assert.is_false(asked())
                write(codeBox(), text)
            end

            it("asks before a click on another macro", function()
                editing("/cast Renew")
                env.click(icon("Smite"))
                assert.is_true(asked())
                assert.are.equal("account:Flash", state().open)
                assert.is_true(icon("Flash").selected:IsShown()) -- still the one that's open
                assert.is_false(icon("Smite").selected:IsShown())
                press(ns.L.UI_NO)
                assert.are.equal("/cast Renew", state().text)
                env.click(icon("Smite"))
                press(ns.L.UI_YES)
                assert.are.equal("account:Smite", state().open)
                assert.is_true(icon("Smite").selected:IsShown())
                assert.is_false(icon("Flash").selected:IsShown())
            end)

            it("asks before New, and the name is ready to type after Enter too", function()
                editing("/cast Renew")
                press(ns.L.UI_NEW)
                assert.is_true(asked())
                press(ns.L.UI_NO)
                assert.are.equal("account:Flash", state().open)
                assert.are.equal("/cast Renew", state().text)
                press(ns.L.UI_NEW)
                local yes = find("Button", function(f) return f.text == ns.L.UI_YES end)
                function yes:Click() self:fire("OnClick") end
                yes.parent.parent:fire("OnKeyDown", "ENTER")
                assert.is_nil(state().open)
                assert.are.equal("", state().text)
                assert.is_false(nameBox():HasFocus()) -- not yet: the same Enter would leave it again
                frames()
                assert.is_true(nameBox():HasFocus())
            end)

            it("asks for a new name, a new icon and a macro that was never saved too", function()
                editing("/cast Flash Heal")
                nameBox():SetText("Changed")
                env.click(icon("Smite"))
                assert.is_true(asked())
                press(ns.L.UI_YES)
                ns.UI.pendingIcon = "Fire_A"
                env.click(icon("Flash"))
                assert.is_true(asked())
                press(ns.L.UI_YES)
                press(ns.L.UI_NEW)
                assert.is_false(asked())
                write(codeBox(), "/cast Renew")
                env.click(icon("Smite"))
                assert.is_true(asked())
            end)

            it("keeps them when you click the macro you're in", function()
                editing("/cast Renew")
                env.click(icon("Flash"))
                assert.is_false(asked())
                assert.are.equal("/cast Renew", state().text)
                assert.are.equal("account:Flash", state().open)
                write(macroSearch(), "flash")
                enter(macroSearch())
                assert.is_false(asked())
                assert.are.equal("/cast Renew", state().text)
                assert.is_true(codeBox():HasFocus())
            end)

            it("doesn't ask when there are none", function()
                editing("/cast Renew")
                press(ns.L.UI_REVERT)
                env.click(icon("Smite"))
                assert.are.equal("account:Smite", state().open)
                press(ns.L.UI_NEW)
                assert.is_nil(state().open)
                assert.is_true(nameBox():HasFocus())
                assert.is_false(asked())
            end)
        end)

        local function iconSearch()
            return assert(boxes(function(f) return f ~= macroSearch() end))
        end
        local function openIcons(icons)
            stored()
            _G.GetMacroIcons = function(t) for i, icon in ipairs(icons) do t[i] = icon end end
            env.click(assert(find("Button", function(f) return f.scripts.OnEnter and f.tex and not f.mark end)))
        end

        it("opens the icon window ready to type, picks with arrows and Enter", function()
            openIcons({ "Fire_A", "Fire_B", "Frost_A", "Fire_C" })
            local s = iconSearch()
            assert.is_true(s:HasFocus())
            write(s, "fire")
            keys(s, "DOWN", "RIGHT")
            enter(s)
            assert.is_nil(boxes(function(f) return f == s end)) -- closed
            assert.are.equal("Fire_B", ns.UI.pendingIcon)
        end)

        it("takes the first icon with Enter, or the clicked one", function()
            openIcons({ "Fire_A", "Fire_B", "Fire_C" })
            write(iconSearch(), "fire")
            enter(iconSearch())
            assert.are.equal("Fire_A", ns.UI.pendingIcon)
            openIcons({ "Fire_A", "Fire_B", "Fire_C" })
            write(iconSearch(), "fire")
            env.click(assert(find("Button", function(f) return f.icon == "Fire_C" end)))
            enter(iconSearch())
            assert.are.equal("Fire_C", ns.UI.pendingIcon)
        end)

        it("forgets the marked icon when the list changes, and lets go of the keyboard when closed", function()
            openIcons({ "Fire_A", "Fire_B", "Fire_C" })
            local s = iconSearch()
            write(s, "fire")
            keys(s, "DOWN", "RIGHT", "RIGHT")
            local function marked(name)
                return find("Button", function(f) return f.icon == name and f.mark end).mark:IsShown()
            end
            assert.is_true(marked("Fire_C"))
            press(ns.L.UI_ICON_SPELLS)
            assert.is_false(marked("Fire_C")) -- what's marked is what Enter takes
            enter(s)
            assert.are.equal("Fire_A", ns.UI.pendingIcon)
            assert.is_false(s:HasFocus())
        end)

        it("goes on with the arrows from an icon you clicked", function()
            openIcons({ "Fire_A", "Fire_B", "Fire_C" })
            write(iconSearch(), "fire")
            env.click(assert(find("Button", function(f) return f.icon == "Fire_B" end)))
            keys(iconSearch(), "RIGHT")
            enter(iconSearch())
            assert.are.equal("Fire_C", ns.UI.pendingIcon)
        end)

        it("still takes the marked icon after you were in another box", function()
            openIcons({ "Fire_A", "Fire_B" })
            local s = iconSearch()
            write(s, "fire")
            keys(s, "DOWN", "RIGHT")
            nameBox():SetFocus()
            s:SetFocus()
            enter(s)
            assert.are.equal("Fire_B", ns.UI.pendingIcon)
        end)

        it("clears the icon search with Escape first, then closes the window", function()
            openIcons({ "Fire_A" })
            local s = iconSearch()
            write(s, "fire")
            escape(s)
            assert.are.equal("", s:GetText())
            assert.is_true(s:HasFocus())
            escape(s)
            assert.is_nil(boxes(function(f) return f == s end))
            assert.is_true(state().shown)
        end)

        local function openSpells()
            stored()
            write(codeBox(), "/cast Heal")
            env.click(part("Casts Heal"))
            return assert(boxes(function(f) return f ~= macroSearch() end), "no spell search")
        end

        it("goes through the spell list of the edit panel, and Escape clears it first", function()
            local s = openSpells()
            write(s, "Frostbolt")
            watch()
            keys(s, "DOWN")
            assert.truthy(held():find("Frostbolt", 1, true))
            escape(s)
            assert.is_nil(held())
            assert.are.equal("", s:GetText())
            assert.truthy(state().editing)
            write(s, "Frostbolt")
            keys(s, "DOWN")
            enter(s)
            assert.are.equal("/cast Frostbolt", state().text)
            s = openSpells()
            escape(s)
            assert.is_nil(state().editing)
            assert.is_true(state().shown)
        end)

        it("lights up one line at a time in a long spell list, and scrolls to it", function()
            stored()
            local many = {}
            for i = 1, 60 do many[i] = { name = ("Spell %02d"):format(i), icon = i } end
            ns.Lookups.spells = function() return many end
            write(codeBox(), "/cast Heal")
            env.click(part("Casts Heal"))
            local s = assert(boxes(function(f) return f ~= macroSearch() end))
            write(s, "spell")
            watch()
            keys(s, "DOWN", "DOWN")
            assert.are.equal("Spell 02", held())
            write(s, "spell 0") -- the same lines, used again
            assert.is_nil(held())
            write(s, "spell")
            for _ = 1, 50 do s:fire("OnKeyDown", "DOWN") end
            env.settle()
            assert.are.equal("Spell 50", held())
            local line = find("Button", function(f) return f.held end)
            assert.is_true(line.parent.parent:GetVerticalScroll() > 0)
        end)

        it("works in combat", function()
            stored()
            core.combat = true
            write(macroSearch(), "smite")
            keys(macroSearch(), "DOWN")
            enter(macroSearch())
            assert.are.equal("account:Smite", state().open)
            openIcons({ "Fire_A" })
            core.combat = false
            assert.are.same({}, core.errors)
        end)
    end)
end)
