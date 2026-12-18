-- Where the graph's boxes go (#57, docs/spec/graph.md → Layout). Pure: sizes in, positions out.
local ns = {}
for _, path in ipairs(require("tests.helpers.macro").FILES) do
    assert(loadfile(path))("BlueprintMacro", ns)
end
for _, path in ipairs({ "Locales/enUS.lua", "Model/Graph.lua", "Model/Layout.lua" }) do
    assert(loadfile(path))("BlueprintMacro", ns)
end
local M, Layout = ns.Macro, ns.Model.Layout

local WIDTH = { label = 200, command = 62, check = 150, action = 136, sequence = 156, note = 240 }

-- A placed plan; a box's height grows with what's in it, as text would.
-- adds: where "+" buttons are wanted, as EditContent.adds gives them; "all" for every place there is.
local function place(text, round, adds)
    local result = M.Parser.parse(text)
    local report = M.Validator.validate(result, {})
    local graph = ns.Model.Graph.build(result, report, M.Explainer.explain(result, report, ns.L), ns.L)
    if adds == "all" then
        adds = { command = true }
        for _, g in ipairs(graph.groups) do adds[g.node] = { condition = true, when = true, option = true } end
    end
    local plan = Layout.plan(graph, adds)
    for _, add in ipairs(plan.adds) do
        add.w, add.h = 12 + 6 * #add.add, 16
    end
    for i, box in ipairs(plan.boxes) do
        box.w, box.h = WIDTH[box.kind], 30 + 17 * #box.blocks + (i * 7) % 23
    end
    return plan, Layout.place(plan, round), graph
end

local function kinds(plan)
    local out = {}
    for i, box in ipairs(plan.boxes) do
        out[i] = box.kind .. (#box.blocks > 1 and "x" .. #box.blocks or "")
    end
    return table.concat(out, " ")
end

local function overlap(a, b)
    return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

describe("Model.Layout", function()
    it("puts the command left, checks in the middle and spells right, top to bottom", function()
        local plan = place("/cast [help] A; [harm] B; C")
        assert.are.equal("command check action check action check action", kinds(plan))
        local cmd, c1, a1, c2, a2, c3, a3 = unpack(plan.boxes)
        assert.is_true(cmd.x + cmd.w < c1.x and c1.x + c1.w < a1.x)
        assert.are.equal(c1.x, c2.x)
        assert.are.equal(a1.x, a3.x)
        assert.is_true(c1.y < c2.y and c2.y < c3.y)
        assert.is_true(a1.y < a2.y and a2.y < a3.y)
    end)

    it("stacks the brackets of one spell in one box with one wire to it", function()
        local plan, out = place("/cast [@mouseover,help][help][] A; B")
        assert.are.equal("command checkx3 action check action", kinds(plan))
        local wires = {}
        for i, w in ipairs(out.wires) do wires[i] = w.kind end
        assert.are.same({ "start", "yes", "no", "yes" }, wires)
    end)

    it("never stacks across another spell's bracket, so the order stays true", function()
        -- /target names its target, so @focus and @pet are different actions.
        local plan = place("/target [@focus,help][@pet,help][@focus,harm]")
        assert.are.equal("command check check action check action", kinds(plan)) -- three separate checks
    end)

    it("puts a label above and lines below each other", function()
        local plan = place("#showtooltip\n/cast A\n/say hi")
        assert.are.equal("label command action note", kinds(plan))
        assert.is_true(plan.boxes[1].y + plan.boxes[1].h <= plan.boxes[2].y)
        assert.is_true(plan.boxes[2].y + plan.boxes[2].h <= plan.boxes[4].y)
    end)

    it("fades the wires of an option that never runs", function()
        local _, out = place("/cast A; [harm] B")
        local faded = {}
        for i, w in ipairs(out.wires) do faded[i] = w.kind .. (w.faded and " faded" or "") end
        assert.are.same({ "start", "yes", "no faded", "yes faded" }, faded)
    end)

    it("keeps everything on the caller's grid", function()
        local plan, out = place("/cast [help] A; B\n/cast C", function(v) return math.floor(v / 5 + 0.5) * 5 end)
        for _, box in ipairs(plan.boxes) do
            assert.are.equal(0, box.x % 5)
            assert.are.equal(0, box.y % 5)
        end
        assert.is_true(out.w > 0)
    end)

    it("puts + option under the last check, + when under a bare spell and + command last", function()
        local function adds(text, wanted)
            local plan = place(text, nil, wanted)
            local out = {}
            for i, a in ipairs(plan.adds) do out[i] = a.add .. " " .. a.node end
            return out, plan
        end
        local some = { command = true, ["1"] = { condition = true, option = true }, ["2"] = { when = true } }
        local out, plan = adds("/cast [help] A; B\n/stopcasting", some)
        assert.are.same({ "option 1", "when 2", "command " }, out)
        local check = plan.boxes[4]
        assert.are.equal("check", check.kind)
        assert.are.equal(check.x, plan.adds[1].x)
        assert.is_true(plan.adds[1].y >= check.y + check.h)
        assert.is_true(check.grows)
        assert.are.same({}, (adds("/cast A", nil)))
    end)

    it("is empty for an empty macro", function()
        local plan, out = place("")
        assert.are.same({}, plan.boxes)
        assert.are.same({}, out.wires)
    end)

    for _, entry in ipairs(dofile("tests/fixtures/index.lua")) do
        it("is clean for " .. entry.id, function()
            local f = assert(io.open("tests/fixtures/macros/" .. entry.id .. ".macro", "rb"))
            local text = f:read("*a")
            f:close()
            local plan, out, graph = place(text)
            local again = place(text)
            local count, seen, lastCheck = 0, {}, {}
            for i, a in ipairs(plan.boxes) do
                assert.is_true(a.x >= 0 and a.y >= 0 and a.x + a.w <= out.w and a.y + a.h <= out.h)
                assert.are.equal(a.x, again.boxes[i].x)
                assert.are.equal(a.y, again.boxes[i].y)
                for j = i + 1, #plan.boxes do
                    assert.is_false(overlap(a, plan.boxes[j]), a.key .. " overlaps " .. plan.boxes[j].key)
                end
                for _, b in ipairs(a.blocks) do
                    assert.is_nil(seen[b.key])
                    seen[b.key], count = true, count + 1
                end
                if a.kind == "check" then -- options run down in macro order
                    local above = lastCheck[a.group]
                    assert.is_true(above == nil or above.y + above.h <= a.y)
                    lastCheck[a.group] = a
                end
            end
            -- The same with every "+" button: clear of each other, the boxes and the wires.
            local full, size = place(text, nil, "all")
            local all = {}
            for _, list in ipairs({ full.boxes, full.adds }) do
                for _, b in ipairs(list) do all[#all + 1] = b end
            end
            for _, a in ipairs(full.adds) do
                assert.is_true(a.x >= 0 and a.x + a.w <= size.w and a.y + a.h <= size.h)
                for _, b in ipairs(all) do
                    assert.is_true(a == b or not overlap(a, b), a.add .. " overlaps " .. (b.key or b.add))
                end
                for _, w in ipairs(size.wires) do
                    for _, p in ipairs(w.points) do
                        assert.is_false(p[1] > a.x and p[1] < a.x + a.w and p[2] > a.y and p[2] < a.y + a.h)
                    end
                end
            end
            local want = 0
            for _, g in ipairs(graph.groups) do want = want + #g.blocks end
            assert.are.equal(want + #graph.labels, count)
            for _, w in ipairs(out.wires) do
                assert.is_true(#w.points >= 2)
            end
        end)
    end
end)
