-- The UI pieces that don't need the game: the pane rules and the document model.
local function loadUI()
    local ns = {}
    for _, path in ipairs(require("tests.helpers.macro").FILES) do
        assert(loadfile(path))("BlueprintMacro", ns)
    end
    assert(loadfile("Locales/enUS.lua"))("BlueprintMacro", ns)
    assert(loadfile("UI/Panes.lua"))("BlueprintMacro", ns)
    assert(loadfile("UI/Document.lua"))("BlueprintMacro", ns)
    return ns
end

describe("UI.Panes", function()
    it("starts with every pane open, in order", function()
        local panes = loadUI().UI.Panes.new({ "code", "explain" })
        assert.are.same({ "code", "explain" }, panes:openIds())
        assert.is_true(panes:isOpen("explain"))
    end)

    it("toggles panes but never closes the last open one", function()
        local panes = loadUI().UI.Panes.new({ "code", "explain" })
        assert.is_true(panes:toggle("code"))
        assert.are.same({ "explain" }, panes:openIds())
        assert.is_false(panes:toggle("explain")) -- refused: one must stay open
        assert.are.same({ "explain" }, panes:openIds())
        assert.is_true(panes:toggle("code"))
        assert.are.same({ "code", "explain" }, panes:openIds())
    end)

    it("takes a later pane as one more entry, and restores a saved set", function()
        local panes = loadUI().UI.Panes.new({ "code", "explain", "graph" },
            { code = false, explain = true, graph = true })
        assert.are.same({ "explain", "graph" }, panes:openIds())
        assert.are.same({ code = false, explain = true, graph = true }, panes:state())
        local none = loadUI().UI.Panes.new({ "code", "explain" }, { code = false, explain = false })
        assert.are.same({ "code" }, none:openIds()) -- a saved set with nothing open falls back to the first
    end)
end)

describe("UI.Document", function()
    it("re-runs the engine on every change and counts characters", function()
        local ns = loadUI()
        local doc = ns.UI.Document.new()
        local seen = 0
        doc:onChange(function() seen = seen + 1 end)
        doc:setText("/cast [comabt] X")
        assert.are.equal(1, seen)
        assert.are.equal(16, doc.count)
        assert.is_false(doc.over)
        assert.are.equal("unknownCondition", doc.report.diagnostics[1].code)
        assert.are.equal("Casts X if comabt (not a real condition, so always true).",
            doc.explanation.lines[1].clauses[1].text)
    end)

    it("marks a macro over 255 characters and doesn't re-run for the same text", function()
        local ns = loadUI()
        local doc = ns.UI.Document.new()
        local seen = 0
        doc:onChange(function() seen = seen + 1 end)
        doc:setText("/cast " .. ("ж"):rep(250))
        assert.is_true(doc.over)
        assert.are.equal(256, doc.count)
        doc:setText("/cast " .. ("ж"):rep(250))
        assert.are.equal(1, seen)
    end)

    it("passes lookups through to the Validator", function()
        local ns = loadUI()
        local doc = ns.UI.Document.new({ spell = function() return nil end })
        doc:setText("/cast Flsh Heal")
        assert.are.equal("spellUnknown", doc.report.diagnostics[1].code)
    end)
end)

describe("UI: closing on Escape", function()
    it("uses UISpecialFrames, never the game menu's Escape chain (it taints, found in game)", function()
        for _, path in ipairs({ "UI/MainFrame.lua", "UI/Panes.lua", "UI/Document.lua" }) do
            local f = assert(io.open(path))
            local src = f:read("*a")
            f:close()
            assert.is_nil(src:find("RegisterGameMenuEscHandler", 1, true), path)
        end
        local f = assert(io.open("UI/MainFrame.lua"))
        local src = f:read("*a")
        f:close()
        assert.truthy(src:find('UISpecialFrames', 1, true))
        assert.truthy(src:find('"BlueprintMacroFrame"', 1, true))
    end)
end)
