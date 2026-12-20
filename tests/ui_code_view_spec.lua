-- The code box (#43): coloured while you type, but everything outside it only sees plain text.
local editbox = require("tests.helpers.editbox")

insulate("UI.CodeView", function()
    local ns, env, view, seen, saves, carets

    local function setup(deferred)
        env = editbox.install(deferred)
        ns = { L = setmetatable({}, { __index = function(_, k) return k end }),
            Lookups = { isHolding = function() return false end } }
        for _, path in ipairs(require("tests.helpers.macro").FILES) do
            assert(loadfile(path))("BlueprintMacro", ns)
        end
        for _, path in ipairs({ "UI/Theme.lua", "UI/ExplainText.lua", "UI/TextNav.lua", "UI/History.lua",
            "UI/Drops.lua", "UI/CodeView/Highlight.lua", "UI/CodeView/Keys.lua", "UI/CodeView/CodeView.lua" }) do
            assert(loadfile(path))("BlueprintMacro", ns)
        end
        seen, saves, carets = {}, 0, {}
        view = ns.UI.CodeView.build(editbox.frame(), editbox.frame(), {
            onChange = function(text)
                seen[#seen + 1] = text
                local result = ns.Macro.Parser.parse(text)
                return result.tokens, ns.Macro.Validator.validate(result, {}).diagnostics
            end,
            onSave = function() saves = saves + 1 end,
            onShiftTab = function() end,
            onFocusLost = function() end,
            onCaret = function(at) carets[#carets + 1] = at or "none" end,
        })
    end
    before_each(function() setup(false) end)

    local function plainEverywhere(text)
        assert.are.equal(text, view:text())
        assert.are.equal(text, seen[#seen])
    end

    it("colours a loaded macro and hands out plain text", function()
        view:load("/cast Smite")
        assert.truthy(env.box.text:find("|cfe", 1, true))
        plainEverywhere("/cast Smite")
    end)

    it("colours by what's known after a pause, even if the caret had moved on", function()
        view:load("/cast Smite")
        view.typedAt = -1 -- typed somewhere else than where the caret is now
        local settled = {}
        view.onChange = function(text) return ns.Macro.Parser.parse(text).tokens, settled end
        view:settle()
        assert.are.equal(settled, view.diagnostics)
    end)

    it("keeps the cursor after each typed letter, and re-colours as the text becomes a command", function()
        for letter in ("/cast [mod] Smite"):gmatch(".") do
            env.type(letter)
            assert.are.equal(#view:text(), view:caret())
        end
        plainEverywhere("/cast [mod] Smite")
        local typed = env.box.text
        view:load("/cast [mod] Smite")
        assert.are.equal(env.box.text, typed)
    end)

    it("types in the middle of a spell name", function()
        view:load("/cast Flash Heal")
        view:setCaret(8)
        env.type("a"); env.type("b")
        plainEverywhere("/cast Flabash Heal")
        assert.are.equal(10, view:caret())
    end)

    it("shows a typed | and a pasted macro without touching their bytes", function()
        env.type("/run print('a|b')")
        plainEverywhere("/run print('a||b')")
        env.type("\n/cast [@mouseover,help][] Flash Heal; Smite")
        plainEverywhere("/run print('a||b')\n/cast [@mouseover,help][] Flash Heal; Smite")
    end)

    it("leaves no stray colour codes when a selection across colours is deleted", function()
        view:load("/cast Smite")
        local raw = env.box.text
        env.cut(0, raw:find("mite", 1, true) - 1) -- the opening codes go, the closing |r stays
        plainEverywhere("mite")
        view:load("/cast Smite")
        env.cut(raw:find("mite", 1, true) - 1, #raw)
        plainEverywhere("/cast S")
    end)

    it("keeps a macro's own odd codes exactly, uncoloured", function()
        for _, text in ipairs({ "/say a|r b", "/say |cfe112233a|r" }) do
            view:load(text)
            assert.are.equal(text, env.box.text)
            view:setCaret(#text)
            env.type("!")
            plainEverywhere(text .. "!")
        end
    end)

    it("undoes and redoes plain text, with the cursor", function()
        view:load("/cast Smite")
        env.type(" and a pasted bit")
        env.ctrl = true
        env.key("Z")
        plainEverywhere("/cast Smite")
        assert.are.equal(11, view:caret())
        env.key("Y")
        plainEverywhere("/cast Smite and a pasted bit")
    end)

    it("starts a fresh history for each macro, and records a fix as one step", function()
        view:load("/cast A")
        env.ctrl = true
        env.key("Z")
        plainEverywhere("/cast A")
        view:replace("/cast B", 7)
        env.key("Z")
        plainEverywhere("/cast A")
    end)

    it("jumps by word on plain positions and stops at line breaks", function()
        view:load("#showtooltip\n/cast Smite")
        env.ctrl = true
        local stops = {}
        for _ = 1, 4 do
            env.key("LEFT")
            stops[#stops + 1] = view:caret()
        end
        assert.are.same({ 19, 13, 12, 0 }, stops)
    end)

    it("selects by word, then deletes the selection", function()
        view:load("/cast Flash Heal")
        env.ctrl, env.shift = true, true
        env.key("LEFT")
        env.key("LEFT")
        assert.are.equal("Flash Heal", (ns.UI.Highlight.strip(env.box.marked)))
        env.shift = false
        env.key("BACKSPACE")
        plainEverywhere("/cast ")
    end)

    it("deletes a word without crossing the line break", function()
        view:load("/cast A\n/cast B")
        view:setCaret(8)
        env.ctrl = true
        env.key("BACKSPACE")
        plainEverywhere("/cast A/cast B")
        assert.are.equal(7, view:caret())
    end)

    it("selects a span given in plain positions", function()
        view:load("/cast [combat] Smite")
        view:select({ s = 8, e = 13 }, true)
        assert.are.equal("combat", (ns.UI.Highlight.strip(env.box.marked)))
        assert.is_true(env.box.focus)
        view:select(nil)
        assert.are.equal("", env.box.marked)
    end)

    it("marks a problem while typing and clears it once fixed", function()
        local red, orange = "|cfeff4040", "|cfeff9933"
        env.type("/cast [comabt] Smite")
        assert.truthy(env.box.text:find(orange .. "comabt|r", 1, true))
        view:replace("/cast [combat] Smite", 20)
        assert.is_nil(env.box.text:find(orange, 1, true))
        view:load("/cast[combat] Smite")
        assert.truthy(env.box.text:find(red, 1, true))
    end)

    it("selects a marked problem, also one without any text at the very end", function()
        view:load("/cast [comabt] Smite")
        view:select({ s = 8, e = 13 }, true)
        assert.are.equal("comabt", (ns.UI.Highlight.strip(env.box.marked)))
        view:select({ s = 21, e = 21 }, true)
        assert.are.equal("", (ns.UI.Highlight.strip(env.box.marked)))
        assert.are.equal(20, view:caret())
    end)

    it("forgets a word selection once the mouse moves the cursor", function()
        view:load("/cast Flash Heal")
        env.ctrl, env.shift = true, true
        env.key("LEFT")
        env.ctrl, env.shift = false, false
        env.click(view:toShown(5))
        env.ctrl = true
        env.key("BACKSPACE")
        plainEverywhere(" Flash Heal")
    end)

    it("reports where the cursor is: on focus, clicks and typing, once each, and when focus leaves", function()
        view:load("/cast Smite")
        env.tick()
        assert.are.same({}, carets) -- not in use: nothing to follow
        view:focus()
        env.tick()
        env.click(view:toShown(3))
        env.box:SetCursorPosition(view:toShown(2)) -- several moves in one frame: only the last counts
        env.tick()
        env.box:SetCursorPosition(view:toShown(2))
        env.tick()
        assert.are.same({ 11, 2 }, carets)
        env.type("x")
        assert.are.equal(3, carets[#carets]) -- at once, with the text
        env.tick()
        assert.are.equal(3, #carets)
        env.blur()
        assert.are.same({ 11, 2, 3, "none" }, carets)
    end)

    it("doesn't follow the cursor into a macro just opened, until it moves", function()
        view:focus()
        env.tick()
        view:load("/cast Smite")
        env.tick()
        assert.are.same({ 0 }, carets)
        env.click(view:toShown(8))
        env.tick()
        assert.are.same({ 0, 8 }, carets)
    end)

    it("reports only where a word jump ends", function()
        view:load("/cast Flash Heal")
        view:focus()
        env.tick()
        env.ctrl = true
        env.key("LEFT")
        assert.are.same({ 16, 12 }, carets)
    end)

    it("saves on Ctrl+S", function()
        env.ctrl = true
        env.key("S")
        assert.are.equal(1, saves)
    end)

    it("doesn't rewrite the box while an input method is composing a letter", function()
        env.composing = true
        local before = env.setTexts
        env.type("/cast x")
        assert.are.equal(before, env.setTexts)
        plainEverywhere("/cast x")
        env.composing = false
        env.type("y")
        assert.truthy(env.box.text:find("|cfe", 1, true))
        plainEverywhere("/cast xy")
    end)

    it("works the same when the game reports SetText a frame later", function()
        setup(true)
        view:load("/cast Smite")
        env.type("!")
        env.tick()
        plainEverywhere("/cast Smite!")
        assert.are.equal(12, view:caret())
        local n = env.setTexts
        env.tick()
        assert.are.equal(n, env.setTexts)
    end)
end)
