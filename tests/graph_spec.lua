-- Macro → blocks and wires for the graph (#56, docs/spec/graph.md). Pure: no frames.
local ns = {}
for _, path in ipairs(require("tests.helpers.macro").FILES) do
    assert(loadfile(path))("BlueprintMacro", ns)
end
assert(loadfile("Locales/enUS.lua"))("BlueprintMacro", ns)
assert(loadfile("Model/Graph.lua"))("BlueprintMacro", ns)
local M = ns.Macro

local function graph(text, lookup)
    local result = M.Parser.parse(text)
    local report = M.Validator.validate(result, { lookup = lookup })
    return ns.Model.Graph.build(result, report, M.Explainer.explain(result, report, ns.L), ns.L), result
end

local function plain(segments)
    local out = {}
    for i, s in ipairs(segments or {}) do out[i] = s.text end
    return table.concat(out)
end

-- One readable line per block, e.g. "check On your focus: It is friendly" (faded ones start with ~).
local function describeBlock(b)
    local out = (b.faded and "~" or "") .. b.kind .. " "
    if b.kind == "check" then
        local items = {}
        for i, item in ipairs(b.items) do items[i] = plain(item.segments) end
        out = out .. (b.target and plain(b.target.segments) .. ": " or "") .. table.concat(items, " + ")
    elseif b.kind == "sequence" then
        local steps = {}
        for i, s in ipairs(b.steps) do steps[i] = plain(s.segments) .. (s.count > 1 and " x" .. s.count or "") end
        out = out .. plain(b.segments) .. " " .. table.concat(steps, ", ")
            .. (b.reset and " / " .. plain(b.reset) or "")
    else
        out = out .. plain(b.segments)
    end
    return out .. (b.reason and " (" .. plain(b.reason) .. ")" or "")
end

local function blocks(text, n)
    local out = {}
    for i, b in ipairs(graph(text).groups[n or 1].blocks) do out[i] = describeBlock(b) end
    return out
end

-- "1>2 yes" per wire, by block position.
local function wires(text, n)
    local g, at, out = graph(text).groups[n or 1], {}, {}
    for i, b in ipairs(g.blocks) do at[b.key] = i end
    for i, w in ipairs(g.wires) do
        out[i] = at[w.from] .. ">" .. at[w.to] .. " " .. w.kind .. (w.faded and " faded" or "")
    end
    return out
end

describe("Model.Graph: who a spell is for (#77)", function()
    it("is on the action and on each step", function()
        local sides = { Smite = "enemy", Renew = "friend" }
        local lookup = { spell = function(name) return { id = 1, icon = 1, side = sides[name] } end }
        assert.are.equal("enemy", graph("/cast [harm] Smite", lookup).groups[1].blocks[3].side)
        local steps = graph("/castsequence Renew, Fade", lookup).groups[1].blocks[2].steps
        assert.are.equal("friend", steps[1].side)
        assert.is_nil(steps[2].side)
    end)
end)

describe("Model.Graph: the ladder", function()
    it("gives a command, one check per option and its spell, in order", function()
        local text = "/cast [mod:shift] Flash Heal; [combat] Renew; Smite"
        assert.are.same({ "command /cast", "check You're holding Shift", "action Casts Flash Heal",
            "check You're in combat", "action Casts Renew", "check Otherwise", "action Casts Smite" }, blocks(text))
        assert.are.same({ "1>2 start", "2>3 yes", "2>4 no", "4>5 yes", "4>6 no", "6>7 yes" }, wires(text))
    end)

    it("joins several brackets to the same spell, each with its own target", function()
        local text = "/cast [@mouseover,help,nodead][mod:shift] Flash Heal; Smite"
        assert.are.same({ "command /cast", "check On your mouseover target: It is friendly + It isn't dead",
            "check You're holding Shift", "action Casts Flash Heal", "check Otherwise", "action Casts Smite" },
            blocks(text))
        assert.are.same({ "1>2 start", "2>4 yes", "2>3 no", "3>4 yes", "3>5 no", "5>6 yes" }, wires(text))
    end)

    it("connects a command without conditions straight to what it does", function()
        assert.are.same({ "command /cast", "action Casts Smite" }, blocks("/cast Smite"))
        assert.are.same({ "1>2 start" }, wires("/cast Smite"))
        assert.are.same({ "command /stopcasting", "action Stops your current cast" }, blocks("/stopcasting"))
    end)

    it("skips the check when the only bracket decides nothing", function()
        assert.are.same({ "command /cast", "action Casts A" }, blocks("/cast [] A"))
        assert.are.same({ "command /focus", "action Sets your focus to your mouseover target" },
            blocks("/focus [@mouseover]"))
        assert.are.same({ "1>2 start" }, wires("/focus [@mouseover]"))
    end)

    it("shows an always-matching bracket as Always first, Otherwise later, with its target", function()
        assert.are.same({ "command /cast", "check Always", "check You're holding a modifier key", "action Casts A" },
            blocks("/cast [][mod] A"))
        assert.are.same({ "command /cast", "check On your focus: You're in combat", "check On yourself: Otherwise",
            "action Casts A" }, blocks("/cast [@focus,combat][@player] A"))
    end)

    it("gives each bracket its own action when the action names the target", function()
        local text = "/target [@mouseover,exists][@focus]"
        assert.are.same({ "command /target", "check Your mouseover target exists",
            "action Targets your mouseover target", "check Otherwise", "action Targets your focus" },
            blocks(text))
        assert.are.same({ "1>2 start", "2>3 yes", "2>4 no", "4>5 yes" }, wires(text))
    end)

    it("names the unit in the conditions when the spell isn't aimed at it", function()
        assert.are.same({ "command /cast", "check Your target is friendly", "action Casts A" },
            blocks("/cast [help] A"))
        assert.are.same({ "command /stopmacro", "check Your focus doesn't exist", "action Stops the macro here" },
            blocks("/stopmacro [@focus,noexists]"))
    end)

    it("shows only the target when that is all the bracket says", function()
        assert.are.same({ "command /cast", "check On your focus: ", "action Casts A" }, blocks("/cast [@focus] A"))
    end)
end)

describe("Model.Graph: sequences", function()
    it("makes one block with steps, the reset rule and repeats grouped", function()
        local b = blocks("/castsequence reset=8/target Sinister Strike, Sinister Strike, Eviscerate, Sinister Strike")
        assert.are.equal("sequence Casts the next one each time you press Sinister Strike x2, Eviscerate, "
            .. "Sinister Strike / Starts over after 8 seconds or when you change target.", b[2])
    end)

    it("keeps every repeated step's id, and says random ones are random", function()
        local g = graph("/castsequence A, A, B")
        assert.are.same({ "1.1.seq.1", "1.1.seq.2" }, g.groups[1].blocks[2].steps[1].nodes)
        assert.are.equal("sequence Casts one of these at random A, B", blocks("/castrandom A, B")[2])
    end)
end)

describe("Model.Graph: odd cases", function()
    it("fades an option that never runs, with the reason", function()
        local text = "/cast Smite; [combat] Renew"
        assert.are.same({ "command /cast", "check Always", "action Casts Smite",
            "~check You're in combat (Never happens: the part before it always matches first.)",
            "~action Casts Renew" }, blocks(text))
        assert.are.same({ "1>2 start", "2>3 yes", "2>4 no faded", "4>5 yes faded" }, wires(text))
    end)

    it("fades a check that can never be true, but not the options after it", function()
        assert.are.same({ "command /cast", "~check You're in combat + You're out of combat (This can never be true.)",
            "~action Casts A", "check Otherwise", "action Casts B" }, blocks("/cast [combat,nocombat] A; B"))
    end)

    it("keeps a spell bright when one of its brackets can still be true", function()
        assert.are.equal("action Casts A", blocks("/cast [combat,nocombat][mod] A")[4])
    end)

    it("makes one note block of chat, scripts, unknown and broken lines", function()
        assert.are.same({ 'note Says "hi" in chat.' }, blocks("hi"))
        assert.are.same({ "note Runs Lua code (not explained here)." }, blocks("/run print(1)"))
        assert.are.same({ "note Runs /foo, which isn't a built-in command." }, blocks("/foo bar"))
        assert.are.same({ "note This line does nothing: a [ is missing its ]." }, blocks("/cast [combat X"))
        assert.are.same({ "note A note. The game ignores it." }, blocks("#hello"))
        assert.are.same({}, wires("hi"))
    end)

    it("puts #showtooltip and #show in the labels, not in the groups", function()
        local g = graph("#showtooltip\n/cast A\n#show [mod] B; C")
        assert.are.equal(1, #g.groups)
        assert.are.equal("1", g.labels[1].node)
        assert.are.equal("Shows the tooltip of the first spell this macro casts.", plain(g.labels[1].lines[1]))
        assert.are.equal(2, #g.labels[2].lines)
    end)

    it("says when an option does nothing, and shows text the game ignores", function()
        assert.are.equal("action Does nothing", blocks("/cast [combat]; A")[3])
        local b = graph("/cast a [nocombat] b").groups[1].blocks[3]
        assert.are.equal("The game ignores a.", plain(b.ignored[1].segments))
    end)

    it("leaves out empty lines and a trailing ;", function()
        local g = graph("/cast A;\n\n/cast B")
        assert.are.equal(2, #g.groups)
        assert.are.equal(2, #g.groups[1].blocks)
        assert.are.same({ labels = {}, groups = {} }, graph(""))
    end)
end)

describe("Model.Graph: spells", function()
    it("carries the icon of known spells and flags ones it can't find", function()
        local book = { spell = function(n) return n == "Smite" and { id = 585, known = true, icon = 7 } or nil end }
        local b = graph("/cast [mod] Smite; Smitte", book).groups[1].blocks
        assert.are.equal(7, b[3].icon)
        assert.is_nil(b[3].unknown)
        assert.is_true(b[5].unknown)
        local steps = graph("/castsequence Smite, Smitte", book).groups[1].blocks[2].steps
        assert.are.equal(7, steps[1].icon)
        assert.is_true(steps[2].unknown)
    end)
end)

describe("Model.Graph on every fixture", function()
    for _, entry in ipairs(dofile("tests/fixtures/index.lua")) do
        it("is whole for " .. entry.id, function()
            local f = assert(io.open("tests/fixtures/macros/" .. entry.id .. ".macro", "rb"))
            local text = f:read("*a")
            f:close()
            local g, result = graph(text)
            local ids, shown = {}, {}
            M.Parser.walk(result, function(n) ids[n.id] = true end)
            for _, l in ipairs(g.labels) do shown[l.node:match("^%d+")] = true end
            for _, group in ipairs(g.groups) do
                shown[group.node] = true
                local keys, reached = {}, { [group.blocks[1].key] = true }
                for _, b in ipairs(group.blocks) do
                    assert.is_nil(keys[b.key], "key used twice: " .. b.key)
                    assert.is_true(ids[b.node], "unknown node " .. b.node)
                    assert.is_true(#describeBlock(b) > #b.kind + 1, "empty block " .. b.key)
                    keys[b.key] = true
                end
                for _, w in ipairs(group.wires) do
                    assert.is_true(keys[w.from] and reached[w.from], "wire from an unreached block")
                    assert.is_true(keys[w.to])
                    reached[w.to] = true
                end
                for key in pairs(keys) do assert.is_true(reached[key], "not connected: " .. key) end
            end
            for _, line in ipairs(result.lines) do -- every line with something on it is in the graph
                if line.command or line.chat then assert.is_true(shown[line.id], "line " .. line.id) end
            end
        end)
    end
end)
