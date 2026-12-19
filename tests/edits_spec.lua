-- Graph edits as text edits (#67, docs/spec/round-trip.md → Graph edits).
local M = require("tests.helpers.macro").load()
local Edits, Parser, Compiler = M.Edits, M.Parser, M.Compiler

-- edit(text, "name", ...) → the new text, or nil and the reason.
local function edit(text, name, ...)
    local edits, reason = Edits[name](Parser.parse(text), ...)
    if not edits then
        return nil, reason
    end
    return assert(Compiler.apply(text, edits))
end

local function check(cases, name)
    for _, c in ipairs(cases) do
        local got, reason = edit(c[1], name, unpack(c, 3, 6))
        assert.are.equal(c[2], got, ("%s on %q (%s)"):format(name, c[1], tostring(reason)))
    end
end

local function refuses(reason, text, name, ...)
    local got, why = edit(text, name, ...)
    assert.is_nil(got, ("%s on %q gave %q"):format(name, text, tostring(got)))
    assert.are.equal(reason, why)
end

local COMBAT, SHIFT = { name = "combat" }, { name = "mod", arg = "shift" }
local HELP, HARM = { name = "help" }, { name = "harm" }

describe("Edits: conditions", function()
    it("adds one to a bracket, after the others", function()
        check({
            { "/cast [help] X", "/cast [help,mod:shift] X", "1.1.g1", SHIFT },
            { "/cast [ help , @focus ]X", "/cast [ help , @focus,combat ]X", "1.1.g1", COMBAT },
            { "/cast [] X", "/cast [combat] X", "1.1.g1", COMBAT },
            { "/cast [@focus] X", "/cast [@focus,nodead] X", "1.1.g1", { name = "dead", negated = true } },
        }, "addCondition")
    end)

    it("opens a bracket for an option or a command without one", function()
        check({
            { "/cast X", "/cast [combat] X", "1.1", COMBAT },
            { "/cast [help] X; Y", "/cast [help] X; [combat] Y", "1.2", COMBAT },
            { "/stopcasting", "/stopcasting [combat]", "1.cmd", COMBAT },
            { "/stopcasting  \n/cast X", "/stopcasting [combat]\n/cast X", "1.cmd", COMBAT },
            { "/cast [help] X", "/cast [help,combat] X", "1.1", COMBAT }, -- its first bracket
        }, "addCondition")
    end)

    it("replaces what can't be true at the same time", function()
        check({
            { "/cast [help,nodead] X", "/cast [harm,nodead] X", "1.1.g1", HARM },
            { "/cast [nocombat] X", "/cast [combat] X", "1.1.g1", COMBAT },
            { "/cast [noharm] X", "/cast [noharm,help] X", "1.1.g1", HELP },
            { "/cast [modifier:shift] X", "/cast [nomod:shift] X", "1.1.g1",
                { name = "mod", arg = "shift", negated = true } },
            { "/cast [mod:ctrl] X", "/cast [mod:ctrl,mod:shift] X", "1.1.g1", SHIFT },
        }, "addCondition")
    end)

    it("changes nothing when it's already there", function()
        assert.are.same({}, Edits.addCondition(Parser.parse("/cast [modifier:shift] X"), "1.1.g1", SHIFT))
    end)

    it("removes one with its comma", function()
        check({
            { "/cast [help, nodead] X", "/cast [nodead] X", "1.1.g1.c1" },
            { "/cast [help, nodead] X", "/cast [help] X", "1.1.g1.c2" },
            { "/cast [@focus,help] X", "/cast [@focus] X", "1.1.g1.c1" },
            { "/cast [combat][help] X", "/cast [][help] X", "1.1.g1.c1" }, -- an "or" part that always matches
        }, "removeCondition")
    end)

    it("removes the bracket with its last condition, so the option becomes Otherwise", function()
        check({
            { "/cast [combat] X", "/cast X", "1.1.g1.c1" },
            { "/cast [help]X; [combat]Y ", "/cast [help]X; Y ", "1.2.g1.c1" },
            { "/stopcasting [combat]", "/stopcasting", "1.1.g1.c1" },
            { "/stopmacro [combat]; [help]", "/stopmacro ; [help]", "1.1.g1.c1" }, -- "/stopmacro;" is no command
            { "/cast a [combat] b", "/cast a [] b", "1.1.g1.c1" }, -- or the game would cast "a b"
        }, "removeCondition")
    end)

    it("switches to the opposite and back, keeping the player's spelling", function()
        check({
            { "/cast [modifier:shift] X", "/cast [nomodifier:shift] X", "1.1.g1.c1", true },
            { "/cast [ nodead ] X", "/cast [ dead ] X", "1.1.g1.c1", false },
            { "/cast [dead] X", "/cast [dead] X", "1.1.g1.c1", false },
        }, "negate")
    end)
end)

describe("Edits: the target", function()
    it("sets, changes and removes it", function()
        check({
            { "/cast X", "/cast [@focus] X", "1.1", "focus" },
            { "/cast [help] X", "/cast [@focus,help] X", "1.1.g1", "focus" },
            { "/cast [] X", "/cast [@focus] X", "1.1.g1", "focus" },
            { "/cast [help,target=focus] X", "/cast [help,target=player] X", "1.1.g1", "player" },
            { "/cast [@focus,@player] X", "/cast [@focus,@pet] X", "1.1.g1", "pet" }, -- the last one counts
            { "/cast [@focus,help] X", "/cast [help] X", "1.1.g1", nil },
            { "/cast [@focus,help,@player] X", "/cast [help] X", "1.1.g1", nil },
            { "/cast [@focus] X", "/cast X", "1.1.g1", nil },
            { "/cast [@focus][@player] X", "/cast [][@player] X", "1.1.g1", nil },
            { "/petattack", "/petattack [@focus]", "1.cmd", "focus" },
        }, "setTarget")
        assert.are.same({}, Edits.setTarget(Parser.parse("/cast X"), "1.1", nil))
    end)

    it("refuses a unit that would break the bracket", function()
        refuses("badText", "/cast X", "setTarget", "1.1", "focus]")
        refuses("badText", "/cast X", "setTarget", "1.1", "a,b")
        refuses("badText", "/cast X", "setTarget", "1.1", "")
    end)
end)

describe("Edits: the spell", function()
    it("replaces or fills it in", function()
        check({
            { "/cast [help] Flash Heal(Rank 2) ; Y", "/cast [help] Heal ; Y", "1.1", "Heal" },
            { "/cast !Stealth", "/cast Vanish", "1.1", "Vanish" },
            { "/cast [help]", "/cast [help] Heal", "1.1", "Heal" },
            { "/cast [help] X;", "/cast [help] X; Heal", "1.2", "Heal" },
            { "/cast", "/cast Heal", "1.cmd", "Heal" },
        }, "setAction")
    end)

    it("refuses text that would be read as something else", function()
        for _, name in ipairs({ "", "  ", "A; B", "[combat] A", "A\n/say hi" }) do
            refuses("badText", "/cast X", "setAction", "1.1", name)
        end
        refuses("sequence", "/castsequence A, B", "setAction", "1.1", "C")
    end)
end)

describe("Edits: the steps of a sequence", function()
    it("adds one at the end, also where there is nothing yet", function()
        check({
            { "/castsequence A, B", "/castsequence A, B, New", "1.1.seq", "New" },
            { "/castsequence [help] reset=5 A,B ; C", "/castsequence [help] reset=5 A,B, New ; C", "1.1.seq", "New" },
            { "/castsequence A; B", "/castsequence A; B, New", "1.2", "New" },
            { "/castsequence A,", "/castsequence A, New", "1.1.seq", "New" },
            { "/castsequence reset=5", "/castsequence reset=5 New", "1.1.seq", "New" },
            { "/castsequence [combat]", "/castsequence [combat] New", "1.1.seq", "New" },
            { "/castsequence", "/castsequence New", "1.cmd", "New" },
            { "/castrandom A", "/castrandom A, New", "1.1.seq", "New" },
        }, "addStep")
        assert.are.equal(3, Edits.addStep(Parser.parse("/castsequence A, B"), "1.1.seq", "New").step)
        check({ { "/castsequence", "/castsequence New", "1.cmd", "New" },
            { "/castsequence [combat]", "/castsequence [combat] New", "1.1", "New" } }, "setAction")
    end)

    it("changes a step with its equal neighbours", function()
        check({
            { "/castsequence A, A ,B, A", "/castsequence New, New ,B, A", "1.1.seq.2", "New" },
            { "/castsequence reset=3 !A(Rank 2), B", "/castsequence reset=3 New, B", "1.1.seq.1", "New" },
            { "/castsequence A,, A", "/castsequence New,, New", "1.1.seq.1", "New" },
        }, "setStep")
    end)

    it("sets how many times in a row it's there", function()
        check({
            { "/castsequence A, B", "/castsequence A, A, A, B", "1.1.seq.1", 3 },
            { "/castsequence A,A , A, B", "/castsequence A, B", "1.1.seq.2", 1 },
            { "/castsequence A, B(Rank 1),B(Rank 1)", "/castsequence A, B(Rank 1)", "1.1.seq.3", 1 },
            { "/castsequence A, A", "/castsequence A, A", "1.1.seq.1", 2 },
        }, "repeatStep")
        refuses("notThere", "/castsequence A", "repeatStep", "1.1.seq.1", 0)
    end)

    it("removes one with its equal neighbours, but not the only one", function()
        check({
            { "/castsequence A, B, C", "/castsequence B, C", "1.1.seq.1" },
            { "/castsequence A , B, B, C", "/castsequence A , C", "1.1.seq.3" },
            { "/castsequence reset=5 A, B; C", "/castsequence reset=5 A; C", "1.1.seq.2" },
        }, "removeStep")
        refuses("lastStep", "/castsequence A, A", "removeStep", "1.1.seq.1")
    end)

    it("moves one with its equal neighbours, and says where it is then", function()
        check({
            { "/castsequence reset=5 A ,B,  C", "/castsequence reset=5 B ,C,  A", "1.1.seq.1", 3 },
            { "/castsequence A, B, B, C", "/castsequence B, B, A, C", "1.1.seq.3", 1 },
            { "/castsequence A,, B; C", "/castsequence B,, A; C", "1.1.seq.3", 1 },
        }, "moveStep")
        local function step(text, id, to) return Edits.moveStep(Parser.parse(text), id, to).step end
        assert.are.equal(3, step("/castsequence A, B, B, C", "1.1.seq.1", 2))
        assert.are.equal(1, step("/castsequence A, B, B, C", "1.1.seq.2", 1))
        assert.are.equal(3, step("/castsequence A, B, A, C", "1.1.seq.2", 3)) -- A, A, B, C
        assert.are.equal(3, step("/castsequence A,, B", "1.1.seq.1", 2))
        refuses("notThere", "/castsequence A, B", "moveStep", "1.1.seq.1", 3)
    end)

    it("sets when it starts over", function()
        check({
            { "/castsequence A, B", "/castsequence reset=5/target A, B", "1.1.seq", "5/target" },
            { "/castsequence [help] reset=3  A, B", "/castsequence [help] reset=combat  A, B", "1.1.seq", "combat" },
            { "/castsequence [help] reset=3 A, B", "/castsequence [help] A, B", "1.1.seq" },
            { "/castsequence reset= A", "/castsequence reset=8 A", "1.1.seq", "8" },
            { "/castsequence A", "/castsequence A", "1.1.seq" },
            { "/castsequence reset=5-target A", "/castsequence reset=5-target-x A", "1.1.seq", "5-target-x" },
            { "/castsequence x [mod] reset=5 A, B", "/castsequence x [mod] reset=8 A, B", "1.1.seq", "8" },
        }, "setReset")
        refuses("badText", "/castsequence A", "setReset", "1.1.seq", "5 B")
    end)

    it("refuses what isn't a step, and text that would be read as something else", function()
        for _, name in ipairs({ "", "A, B", "A; B", "[combat] A", "reset=5", "Reset=5 A" }) do
            refuses("badText", "/castsequence X", "addStep", "1.1.seq", name)
            refuses("badText", "/castsequence X", "setStep", "1.1.seq.1", name)
        end
        for _, name in ipairs({ "setStep", "removeStep", "repeatStep", "moveStep" }) do
            refuses("notThere", "/castsequence A, B", name, "1.1.seq.7", name == "setStep" and "New" or 1)
            refuses("notThere", "/castsequence A, B", name, "1.1.seq", name == "setStep" and "New" or 1)
            refuses("notThere", "/cast A", name, "1.1.seq.1", name == "setStep" and "New" or 1)
        end
        refuses("notThere", "/cast A", "addStep", "1.1", "New")
        refuses("inert", "/castsequence [help A", "addStep", "1.1.seq", "New")
    end)
end)

describe("Edits: options", function()
    local NEW = { conditions = { COMBAT }, unit = "focus", name = "New" }

    it("adds one above the option that always matches, or at the end", function()
        check({
            { "/cast [help] X; Y", "/cast [help] X; [@focus,combat] New; Y", "1.cmd", NEW },
            { "/cast X", "/cast [@focus,combat] New; X", "1.cmd", NEW },
            { "/cast [help][] X", "/cast [@focus,combat] New; [help][] X", "1.cmd", NEW },
            { "/cast [help] X ", "/cast [help] X; [@focus,combat] New ", "1.cmd", NEW },
            { "/cast [help] X;", "/cast [help] X; [@focus,combat] New", "1.cmd", NEW },
            { "/cast", "/cast [@focus,combat] New", "1.cmd", NEW },
            { "/stopcasting [help]", "/stopcasting [help]; [combat]", "1.cmd", { conditions = { COMBAT } } },
        }, "addOption")
    end)

    it("refuses one without conditions: it would block everything after it", function()
        -- The game ignores a condition it doesn't know, so [x] always matches.
        assert.are.equal("/cast [combat] New; [x] b",
            (edit("/cast [x] b", "addOption", "1.cmd", { conditions = { { name = "combat" } }, name = "New" })))
        refuses("needsCondition", "/cast X", "addOption", "1.cmd", { conditions = {}, unit = "focus", name = "New" })
    end)

    it("removes one with its semicolon, and the command with its last one", function()
        check({
            { "/cast [help] X;  [harm] Y ; Z", "/cast [harm] Y ; Z", "1.1" },
            { "/cast [help] X;  [harm] Y ; Z", "/cast [help] X;  Z", "1.2" },
            { "/cast [help] X;  [harm] Y ; Z", "/cast [help] X;  [harm] Y", "1.3" },
            { "/stopcasting\n/cast X", "/stopcasting", "2.1" },
        }, "removeOption")
    end)

    it("moves one, keeping each option's own text", function()
        check({
            { "/cast [help]X;  [ harm ] Y ; Z", "/cast [ harm ] Y;  [help]X ; Z", "1.1", 2 },
            { "/cast [help]X;  [ harm ] Y ; Z", "/cast Z;  [help]X ; [ harm ] Y", "1.3", 1 },
            { "/cast A; B", "/cast A; B", "1.2", 2 },
        }, "moveOption")
        refuses("notThere", "/cast A; B", "moveOption", "1.2", 3)
        refuses("notThere", "/cast A; B", "moveOption", "1.1", 0)
    end)

    it("adds and removes an \"or\" bracket", function()
        check({
            { "/cast [help] X", "/cast [help][@focus,combat] X", "1.1", { conditions = { COMBAT }, unit = "focus" } },
            { "/cast [help] [harm]X", "/cast [help] [harm][combat]X", "1.1", { conditions = { COMBAT } } },
        }, "addGroup")
        refuses("always", "/cast X", "addGroup", "1.1", { conditions = { COMBAT } })
        check({
            { "/cast [help] [harm] X", "/cast [harm] X", "1.1.g1" },
            { "/cast [help] [harm] X", "/cast [help] X", "1.1.g2" },
            { "/cast [help] X", "/cast X", "1.1.g1" },
            -- Text the game skips goes with its bracket, or it would become part of the spell.
            { "/cast [help] A, [harm] B", "/cast [help] B", "1.1.g2" },
            { "/cast [help] A, [harm] B", "/cast [harm] B", "1.1.g1" },
            { "/cast a [help][harm] B", "/cast a [help] B", "1.1.g2" },
        }, "removeGroup")
    end)
end)

describe("Edits: lines", function()
    it("adds a command at the end", function()
        check({
            { "/cast X", "/cast X\n/cast Y", "/cast", { name = "Y" } },
            { "/cast X\n", "/cast X\n/stopcasting", "/stopcasting" },
            { "/cast X\r\n/use 13", "/cast X\r\n/use 13\n/cast [combat] Y", "/cast",
                { conditions = { COMBAT }, name = "Y" } },
        }, "addCommand")
    end)

    it("starts an empty macro with its tooltip", function()
        for _, text in ipairs({ "", "\n", "  \n\n" }) do
            assert.are.equal("#showtooltip\n/cast Flash Heal",
                edit(text, "addCommand", "/cast", { name = "Flash Heal" }))
        end
        assert.are.equal("#showtooltip\n/cast X", edit("#showtooltip", "addCommand", "/cast", { name = "X" }))
    end)

    it("removes a line", function()
        check({
            { "/cast X\n/use 13\n/say hi", "/cast X\n/say hi", "2" },
            { "/cast X\r\n/use 13", "/cast X", "2" },
            { "/cast X\n/use 13", "/use 13", "1" },
            { "/cast [broken\n/use 13", "/use 13", "1" },
        }, "removeLine")
    end)

    it("leaves nothing behind after the last command", function()
        check({
            { "#showtooltip\n/cast X", "", "2" },
            { "#showtooltip X\n\n/cast X\n", "", "3" },
            { "# mine\n/cast X", "# mine", "2" },
            { "#showtooltip\n/cast X\n/say hi", "#showtooltip\n/say hi", "2" },
        }, "removeLine")
    end)

    it("moves a command past the next one, over empty lines", function()
        check({
            { "#showtooltip\n/cast X\n\n /say hi\r\n/use 13", "#showtooltip\n /say hi\n\n/cast X\r\n/use 13", "2", 4 },
            { "/cast X\n/use 13\n/say hi", "/say hi\n/cast X\n/use 13", "3", 1 },
        }, "moveLine")
        refuses("notThere", "#showtooltip\n/cast X", "moveLine", "2", 1)
        refuses("notThere", "/cast X\n\n/use 13", "moveLine", "1", 2)
    end)

    it("turns the tooltip on and off", function()
        check({
            { "/cast X", "#showtooltip\n/cast X", true },
            { "#showtooltip X\n/cast X", "#showtooltip X\n/cast X", true },
            { "#show X\n/cast X\n#showtooltip", "/cast X", false },
            { "/cast X", "/cast X", false },
        }, "setTooltip")
    end)
end)

describe("Edits: what they refuse", function()
    it("doesn't touch what the graph can't edit", function()
        refuses("inert", "/cast [combat X", "addCondition", "1.1.g1", HELP)
        refuses("notThere", "/say hi", "addCondition", "1.cmd", HELP)
        refuses("notThere", "/cast X", "addCondition", "4.1", HELP)
        refuses("notThere", "/cast X", "removeCondition", "1.1.g1.c1")
        refuses("badText", "/cast X", "addCommand", "/cast", { name = "Y\n/say hi" })
    end)
end)

-- Every edit, on every real macro.
describe("Edits on the fixtures", function()
    local function key(text)
        return Compiler.meaningKey(Parser.parse(text)).lines
    end

    -- Lines other than n keep their exact text.
    local function sameElsewhere(id, before, after, n)
        local a, b = Parser.parse(before), Parser.parse(after)
        assert.are.equal(#a.lines, #b.lines, id)
        for i = 1, #a.lines do
            if i ~= n then
                assert.are.equal(before:sub(a.lines[i].s, a.lines[i].e), after:sub(b.lines[i].s, b.lines[i].e), id)
            end
        end
    end

    local count = 0
    for _, entry in ipairs(dofile("tests/fixtures/index.lua")) do
        it(entry.id, function()
            local f = assert(io.open("tests/fixtures/macros/" .. entry.id .. ".macro", "rb"))
            local text = f:read("*a")
            f:close()
            local result = Parser.parse(text)
            for n, line in ipairs(result.lines) do
                local cmd = line.command
                local clauses = cmd and not cmd.inert and cmd.clauses or {}
                for i, c in ipairs(clauses) do
                    count = count + 1
                    -- A condition no fixture has, then take it away again: the exact same text.
                    local added = assert(edit(text, "addCondition", c.id, { name = "petbattle" }))
                    sameElsewhere(entry.id, text, added, n)
                    local g = Parser.parse(added).lines[n].command.clauses[i].groups[1]
                    local last = g.conditions[#g.conditions]
                    assert.are.equal("petbattle", last.canonical, entry.id)
                    local first = c.groups[1]
                    local restored = edit(added, "removeCondition", last.id)
                    if first and #first.conditions + #first.targets == 0 then
                        assert.are.equal(#text - (c.action.s - first.s), #restored, entry.id) -- [] goes too
                    else
                        assert.are.equal(text, restored, entry.id)
                    end
                    for _, group in ipairs(c.groups) do
                        for _, cond in ipairs(group.conditions) do
                            local flipped = assert(edit(text, "negate", cond.id, not cond.negated))
                            assert.are_not.same(key(text)[n], key(flipped)[n], entry.id)
                            assert.are.equal(text, (edit(flipped, "negate", cond.id, cond.negated)), entry.id)
                        end
                    end
                    if i > 1 then
                        local moved = assert(edit(text, "moveOption", c.id, i - 1))
                        sameElsewhere(entry.id, text, moved, n)
                        local was, now = key(text)[n].clauses, key(moved)[n].clauses
                        assert.are.same({ was[i], was[i - 1] }, { now[i - 1], now[i] }, entry.id)
                        local back = assert(edit(moved, "moveOption", c.id, i - 1))
                        if c.e < c.s or clauses[i - 1].e < clauses[i - 1].s then
                            assert.are.same(key(text), key(back), entry.id) -- between ; and ; is no exact place
                        else
                            assert.are.equal(text, back, entry.id)
                        end
                    end
                    if c.action.type == "action" and c.action.kind ~= "empty"
                        and not c.action.text:find("[%[%]]") then -- links and stray brackets can't be typed in
                        local other = assert(edit(text, "setAction", c.id, "Other Spell"))
                        assert.are.equal(text, (edit(other, "setAction", c.id, c.action.text)), entry.id)
                    end
                end
                if #clauses > 0 and cmd.mode == "options" then
                    local added = assert(edit(text, "addOption", cmd.id, { conditions = { COMBAT }, name = "New" }))
                    sameElsewhere(entry.id, text, added, n)
                    -- It's there once, nothing before it always matches, and the rest is as it was.
                    local was, now, at = key(text)[n].clauses, key(added)[n].clauses, nil
                    local tree = Parser.parse(added).lines[n].command.clauses
                    for i, c in ipairs(now) do
                        if c.action.text == "New" then
                            assert.is_nil(at, entry.id)
                            at = i
                        end
                    end
                    for i = 1, at - 1 do
                        assert.is_true(#tree[i].groups > 0, entry.id)
                        for _, g in ipairs(tree[i].groups) do assert.is_true(#g.conditions > 0, entry.id) end
                    end
                    table.remove(now, at)
                    if #now < #was then -- it filled an empty place
                        assert.are.equal("empty", table.remove(was, at).action.kind, entry.id)
                    end
                    assert.are.same(was, now, entry.id)
                end
            end
            -- A command added and removed again.
            local added = assert(edit(text, "addCommand", "/cast", { name = "New" }))
            local lines = Parser.parse(added).lines
            assert.are.equal("New", lines[#lines].command.clauses[1].action.text)
            assert.are.equal((text:gsub("\r?\n$", "")), (edit(added, "removeLine", lines[#lines].id)), entry.id)
        end)
    end

    it("really had options to edit", function()
        assert.is_true(count > 100)
    end)
end)
