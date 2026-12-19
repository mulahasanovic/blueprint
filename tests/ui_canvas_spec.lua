-- The graph pane without its frames: what blocks say, what lights up, and the camera (#59, #60).
local ns = {}
for _, path in ipairs(require("tests.helpers.macro").FILES) do
    assert(loadfile(path))("BlueprintMacro", ns)
end
for _, path in ipairs({ "Locales/enUS.lua", "Model/Graph.lua", "Model/Layout.lua", "UI/Theme.lua", "UI/Document.lua",
    "UI/ExplainText.lua", "UI/CodeView/Follow.lua", "UI/Canvas/BlockText.lua", "UI/Canvas/Link.lua",
    "UI/Canvas/Camera.lua" }) do
    assert(loadfile(path))("BlueprintMacro", ns)
end
local UI = ns.UI

local book = { spell = function(name)
    return name ~= "Flsh Heal" and { id = 1, known = true, icon = 135907 } or nil
end }

local function open(text)
    local doc = UI.Document.new(book)
    doc:setText(text)
    local graph = ns.Model.Graph.build(doc.result, doc.report, doc.explanation, ns.L)
    local cards = {}
    for i, box in ipairs(ns.Model.Layout.plan(graph).boxes) do
        cards[i] = { box = box, content = UI.BlockText.of(box) }
    end
    return doc, cards
end

local function plain(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "#"))
end

local function says(card)
    local out = {}
    for i, part in ipairs(card.content.parts) do out[i] = plain(part.text) end
    return (card.content.title and card.content.title .. ": " or "") .. table.concat(out, " / ")
end

-- The texts of the lit parts for a cursor placed at the ^ in the macro.
local function lit(marked)
    local at = marked:find("^", 1, true) - 1
    local doc, cards = open((marked:gsub("%^", "")))
    local node = UI.Follow.nodeAt(doc, at)
    local found, out = UI.Link.of(cards, node and node.id), {}
    for c, card in ipairs(cards) do
        for p, part in ipairs(card.content.parts) do
            if found and found.parts[UI.Link.key(c, p)] then out[#out + 1] = plain(part.text) end
        end
    end
    return out
end

describe("UI.BlockText", function()
    it("titles the blocks and stacks brackets as parts", function()
        local _, cards = open("#showtooltip\n/cast [@mouseover,help][help] Flash Heal; Renew\n/say hi")
        local out = {}
        for i, card in ipairs(cards) do out[i] = says(card) end
        assert.are.same({
            "Shows the tooltip of the first spell this macro casts.",
            "Start: /cast",
            "If: On your mouseover target\n• It is friendly / Your target is friendly",
            "Then: Casts Flash Heal",
            "Else: Otherwise",
            "Then: Casts Renew",
            "Line: Runs /say hi.",
        }, out)
        assert.is_true(cards[3].content.stacked)
        assert.are.equal(135907, cards[4].content.icon)
    end)

    it("tags spells for friends or enemies (#77)", function()
        local tag = ns.UI.ExplainText.side
        assert.are.equal("", tag(nil))
        assert.truthy(tag("friend"):find(ns.L.UI_SIDE_friend, 1, true))
        local function text(block, kind)
            local parts = UI.BlockText.of({ kind = kind, blocks = { block } }).parts
            return parts[#parts].text
        end
        local said = { { kind = "action", text = "Smite" } }
        assert.are.equal(text({ segments = said }, "action") .. tag("enemy"),
            text({ segments = said, side = "enemy" }, "action"))
        local function step(side) return { count = 2, nodes = { "1" }, segments = said, icon = 1, side = side } end
        assert.truthy(text({ segments = said, steps = { step("friend") } }, "sequence"):find(" ×2" .. tag("friend"), 1,
            true))
    end)

    it("titles a first check If, also when it always matches", function()
        local _, cards = open("/cast [] A; B")
        assert.are.equal("If: Always", says(cards[2]))
    end)

    it("makes every sequence step a part, with repeats grouped", function()
        local _, cards = open("/castsequence reset=5 A, A, B")
        assert.are.equal("Then: Casts the next one each time you press / 1  # A ×2 / 2  # B / "
            .. "Starts over after 5 seconds.", says(cards[2]))
    end)

    it("shows a spell that wasn't found in the warning colour, with a question mark", function()
        local _, cards = open("/cast Flsh Heal")
        assert.are.equal(134400, cards[2].content.icon)
        assert.truthy(cards[2].content.parts[1].text:find("|c" .. UI.Theme.hex("warning") .. "Flsh Heal", 1, true))
    end)

    it("says why an option never runs and fades it", function()
        local _, cards = open("/cast A; [harm] B")
        assert.is_true(cards[4].content.faded)
        assert.truthy(says(cards[4]):find("Never happens", 1, true))
        assert.is_false(cards[2].content.faded)
    end)
end)

describe("UI.Link", function()
    it("lights the bracket, the spell or the command the cursor is in", function()
        assert.are.same({ "Your target is friendly" }, lit("/cast [@mouseover,help][he^lp] A; B"))
        assert.are.same({ "On your mouseover target\n• It is friendly" }, lit("/cast [@mouse^over,help][help] A; B"))
        assert.are.same({ "Casts A" }, lit("/cast [help] A^; B"))
        assert.are.same({ "/cast" }, lit("/ca^st [help] A; B"))
    end)

    it("lights a sequence's step, also a grouped one", function()
        assert.are.same({ "1  # Aa ×2" }, lit("/castsequence Aa, A^a, Bb"))
        assert.are.same({ "2  # Bb" }, lit("/castsequence Aa, Aa, B^b"))
    end)

    it("finds something for every position of every fixture with a block", function()
        for _, entry in ipairs(dofile("tests/fixtures/index.lua")) do
            local f = assert(io.open("tests/fixtures/macros/" .. entry.id .. ".macro", "rb"))
            local doc, cards = open(f:read("*a"))
            f:close()
            UI.Link.problems(doc, cards)
            for _, line in ipairs(doc.result.lines) do
                if line.command then
                    for at = line.command.s, line.command.e - 1 do
                        local node = UI.Follow.nodeAt(doc, at)
                        assert.is_truthy(UI.Link.of(cards, node.id), entry.id .. " at " .. at)
                    end
                end
            end
        end
    end)

    local function problems(text)
        local doc, cards = open(text)
        local out = {}
        for c, severity in pairs(UI.Link.problems(doc, cards)) do out[says(cards[c])] = severity end
        return out
    end

    it("marks only the blocks with a problem", function()
        assert.are.same({}, problems("/cast [help] A; B"))
        assert.are.same({ ["Then: Casts Flsh Heal"] = "warning" }, problems("/cast [help] Flsh Heal; B"))
        local got = problems("/cast [comabt] A; [help] B")
        assert.are.equal("warning", got["If: comabt (not a real condition, so always true)"])
        assert.is_nil(got["Start: /cast"])
    end)

    it("marks what is over the limit as an error", function()
        local got = problems("/cast A\n" .. ("/cast Long Spell Name\n"):rep(12) .. "/cast Last One")
        assert.are.equal("error", got["Then: Casts Last One"])
        assert.is_nil(got["Then: Casts A"])
    end)
end)

describe("UI.Camera", function()
    local function camera()
        local c = UI.Camera.new()
        c:setPane(400, 200)
        c:setGraph(800, 600)
        return c
    end

    it("keeps the point under the mouse while zooming, within the limits", function()
        local c = camera()
        c:moveTo(-100, -50)
        local before = (120 - c.x) / c.z
        c:zoomAt(1.2, 120, 80)
        assert.is_near(before, (120 - c.x) / c.z, 1e-9)
        c:zoomAt(99, 0, 0)
        assert.are.equal(1.6, c.z)
        c:zoomAt(0, 0, 0)
        assert.are.equal(0.5, c.z)
    end)

    it("never lets the graph leave the pane", function()
        local c = camera()
        c:moveTo(99999, 99999)
        assert.are.same({ 360, 160 }, { c.x, c.y })
        c:moveTo(-99999, -99999)
        assert.are.same({ -760, -560 }, { c.x, c.y })
    end)

    it("fits the graph, but never enlarges it", function()
        local c = camera()
        assert.are.equal(0.5, c:fitZoom())
        c:setGraph(500, 100)
        assert.are.equal(0.8, c:fitZoom())
        c:setGraph(50, 50)
        assert.are.equal(1, c:fitZoom())
    end)

    it("moves only for a block that is out of view", function()
        local c = camera()
        assert.is_false(c:reveal(10, 10, 100, 50))
        assert.is_true(c:reveal(10, 300, 100, 50))
        assert.are.same({ 0, 200 - 8 - 350 }, { c.x, c.y })
        assert.is_true(c:reveal(10, 10, 100, 50))
        assert.are.equal(-2, c.y)
    end)
end)
