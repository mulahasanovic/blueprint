local Macro = require("tests.helpers.macro").load()
local Parser = Macro.Parser

local function parse(text)
    return Parser.parse(text)
end

describe("Parser: lines", function()
    it("returns an empty result for an empty macro", function()
        local r = parse("")
        assert.are.same({}, r.lines)
        assert.are.same({}, r.tokens)
        assert.are.same({}, r.diagnostics)
    end)

    it("gives one Line per line break plus one, with the break in spans.newline", function()
        local r = parse("/cast X\r\n\nhi")
        assert.are.equal(3, #r.lines)
        local l1, l2, l3 = r.lines[1], r.lines[2], r.lines[3]
        assert.are.equal("command", l1.kind)
        assert.are.same({ s = 8, e = 9 }, l1.spans.newline)
        assert.are.same({ 1, 7 }, { l1.s, l1.e })
        assert.are.equal("empty", l2.kind)
        assert.are.equal("chat", l3.kind)
        assert.are.equal("hi", l3.chat.text)
        assert.is_nil(l3.spans.newline)
        assert.are.equal(2, #parse("a\n").lines)
    end)

    it("marks indentation and whitespace-only lines", function()
        local r = parse("  /cast X\n \t")
        assert.are.same({ s = 1, e = 2 }, r.lines[1].spans.indent)
        assert.are.equal("command", r.lines[1].kind)
        assert.are.equal("empty", r.lines[2].kind)
    end)
end)

describe("Parser: commands", function()
    it("records the typed word, canonical cmd and mode", function()
        local c = parse("/TAR focus").lines[1].command
        assert.are.equal("command", c.type)
        assert.are.equal("/TAR", c.word)
        assert.are.equal("target", c.cmd)
        assert.are.equal("options", c.mode)
        assert.are.same({ s = 1, e = 4 }, c.spans.word)
        assert.are.equal("list", parse("/castsequence A").lines[1].command.mode)
    end)

    it("holds one Raw node in raw mode, never split", function()
        local c = parse("/run print(\"a;b\") -- [x]").lines[1].command
        assert.are.equal("raw", c.mode)
        assert.are.equal("print(\"a;b\") -- [x]", c.raw.text)
        assert.is_nil(c.clauses)
        assert.is_nil(parse("/run").lines[1].command.raw)
    end)

    it("treats unknown commands and meta words as raw with cmd = nil", function()
        local c = parse("/cast[nocombat] X").lines[1].command
        assert.is_nil(c.cmd)
        assert.are.equal("raw", c.mode)
        assert.are.equal("X", c.raw.text)
        local m = parse("#note hi").lines[1]
        assert.are.equal("meta", m.kind)
        assert.is_nil(m.command.cmd)
        assert.are.equal("hi", m.command.raw.text)
    end)

    it("gives meta commands full clauses, and a bare command word zero clauses", function()
        local m = parse("#showtooltip [mod] A; B").lines[1].command
        assert.are.equal("showtooltip", m.cmd)
        assert.are.equal(2, #m.clauses)
        assert.are.equal(0, #parse("#showtooltip").lines[1].command.clauses)
        assert.are.equal(0, #parse("/stopcasting ").lines[1].command.clauses)
    end)
end)

describe("Parser: clauses and groups", function()
    local function clauses(text)
        return parse(text).lines[1].command.clauses
    end

    it("keeps clause n in the text as clause n in the tree, empty ones included", function()
        local cs = clauses("/cast a;;b;")
        assert.are.equal(4, #cs)
        assert.are.equal("a", cs[1].action.name)
        assert.are.equal("empty", cs[2].action.kind)
        assert.are.equal("b", cs[3].action.name)
        assert.are.equal("empty", cs[4].action.kind)
        assert.are.same({ s = 8, e = 8 }, cs[1].spans.semicolon)
        assert.is_nil(cs[4].spans.semicolon)
    end)

    it("keeps groups separate, in order, with an empty group always matching", function()
        local c = clauses("/cast [mod:shift][] X")[1]
        assert.are.equal(2, #c.groups)
        assert.are.equal(1, #c.groups[1].conditions)
        assert.are.equal(0, #c.groups[2].conditions)
        assert.is_true(c.groups[2].closed)
        assert.are.same({ s = 7, e = 7 }, c.groups[1].spans.lbracket)
        assert.are.same({ s = 17, e = 17 }, c.groups[1].spans.rbracket)
    end)

    it("splits no off conditions, folds aliases, and matches names case-sensitively", function()
        local cs = clauses("/cast [nomodifier:shift/ctrl,Help,no combat] X")[1].groups[1].conditions
        assert.are.equal(4, #cs)
        assert.is_true(cs[1].negated)
        assert.are.equal("modifier", cs[1].name)
        assert.are.equal("mod", cs[1].canonical)
        assert.is_true(cs[1].known)
        assert.are.same({ s = 8, e = 9 }, cs[1].spans.no)
        assert.are.same({ "shift", "ctrl" }, { cs[1].args[1].text, cs[1].args[2].text })
        assert.are.equal("Help", cs[2].name)
        assert.is_false(cs[2].known)
        assert.is_nil(cs[2].canonical)
        assert.are.equal("no", cs[3].name) -- "no combat": the space ends the name (run 2)
        assert.is_false(cs[3].negated)
        assert.are.equal("combat", cs[4].name)
    end)

    it("keeps every Target override in order, the last one as target", function()
        local g = clauses("/cast [@focus,target=player,help] X")[1].groups[1]
        assert.are.equal(2, #g.targets)
        assert.are.equal("@", g.targets[1].form)
        assert.are.equal("focus", g.targets[1].unit)
        assert.are.equal("target=", g.targets[2].form)
        assert.are.equal(g.targets[2], g.target)
        assert.are.equal("help", g.conditions[1].name)
        assert.is_nil(clauses("/cast [mouseover] X")[1].groups[1].target) -- a Condition, not a target
    end)

    it("makes a command with an unclosed group inert and reports it at the [", function()
        local r = parse("/cast [combat X; Y")
        local cmd = r.lines[1].command
        assert.is_true(cmd.inert)
        assert.is_false(cmd.clauses[1].groups[1].closed)
        assert.is_nil(cmd.clauses[1].groups[1].spans.rbracket)
        assert.are.equal(1, #cmd.clauses) -- the ; is inside the unclosed group
        assert.are.same({ s = 7, e = 7, severity = "error", code = "unclosedGroup", args = {} },
            r.diagnostics[1])
        assert.is_false(parse("/cast [combat] X").lines[1].command.inert)
    end)
end)

describe("Parser: actions", function()
    local function action(text)
        return parse(text).lines[1].command.clauses[1].action
    end

    it("keeps the literal text and name, and counts leading !", function()
        local a = action("/cast !!Stealth")
        assert.are.equal("!!Stealth", a.text)
        assert.are.equal("Stealth", a.name)
        assert.are.equal(2, a.bang)
        assert.are.equal("spell", a.kind)
        assert.are.same({ s = 7, e = 8 }, a.spans.bang)
        assert.are.same({ s = 9, e = 15 }, a.spans.name)
        assert.are.equal(0, action("/cast Frostwyrm’s Fury").bang)
        assert.are.equal("Frostwyrm’s Fury", action("/cast Frostwyrm’s Fury").name)
    end)

    it("splits a trailing (Rank N) off the name, with or without a space before it", function()
        local a = action("/cast Smite(Rank 2)")
        assert.are.equal("Smite(Rank 2)", a.text)
        assert.are.equal("Smite", a.name)
        assert.are.equal("Rank 2", a.rank)
        assert.are.same({ s = 13, e = 18 }, a.spans.rank)
        local spaced = action("/cast Smite (Rank 2)")
        assert.are.equal("Smite", spaced.name)
        assert.are.same({ s = 7, e = 11 }, spaced.spans.name) -- the space is not part of the name
    end)

    it("classifies item IDs, slots and bag slots", function()
        assert.are.equal("itemId", action("/use item:5512").kind)
        assert.are.equal("slot", action("/use 13").kind)
        assert.are.equal("bagSlot", action("/use 0 1").kind)
        assert.are.equal("empty", action("/cast [combat]").kind)
        assert.are.equal("nocombat] a", action("/cast nocombat] a; b").name) -- stray ] stays (run 1)
    end)
end)

describe("Parser: sequences", function()
    local function seq(text)
        return parse(text).lines[1].command.clauses[1].action
    end

    it("holds reset= and one Action per step", function()
        local s = seq("/castsequence reset=5/target A, !B,,C")
        assert.are.equal("sequence", s.type)
        assert.are.equal("5/target", s.reset)
        assert.are.equal(4, #s.steps)
        assert.are.equal("A", s.steps[1].name)
        assert.are.equal(1, s.steps[2].bang)
        assert.are.equal("empty", s.steps[3].kind)
        assert.are.equal("C", s.steps[4].name)
        assert.is_nil(seq("/castsequence Reset=10 A, B").reset)
        assert.are.equal("Reset=10 A", seq("/castsequence Reset=10 A, B").steps[1].name)
    end)

    it("gives an empty list-mode clause one empty step", function()
        local s = seq("/castsequence [combat]")
        assert.are.equal(1, #s.steps)
        assert.are.equal("empty", s.steps[1].kind)
    end)
end)

describe("Parser: text before a group", function()
    it("ignores text before a group and reports it, with a fix that removes it", function()
        local r = parse("/cast a [nocombat] b")
        local c = r.lines[1].command.clauses[1]
        assert.are.equal(1, #c.ignored)
        assert.are.equal("a", c.ignored[1].text)
        assert.are.equal("beforeGroup", c.ignored[1].reason)
        assert.are.equal("b", c.action.name)
        assert.are.same({ s = 7, e = 7, severity = "warning", code = "textBeforeGroup", args = { text = "a" },
            fix = { s = 7, e = 8, replacement = "" } }, r.diagnostics[1])
    end)

    it("ignores a spell written before its group, leaving an empty Action (run 3)", function()
        local r = parse("/cast X [combat]")
        local c = r.lines[1].command.clauses[1]
        assert.are.equal("X", c.ignored[1].text)
        assert.are.equal("empty", c.action.kind)
        assert.are.equal("groupAfterAction", r.diagnostics[1].code)
        assert.are.equal("error", r.diagnostics[1].severity)
    end)
end)

describe("Parser: path ids and spans", function()
    it("gives every node an id from its position", function()
        local r = parse("#showtooltip\n/cast [@focus,help] A; X [combat]\n/castsequence A, B\n/run x\nhi")
        local l2 = r.lines[2]
        assert.are.equal("2", l2.id)
        assert.are.equal("2.cmd", l2.command.id)
        local c1, c2 = l2.command.clauses[1], l2.command.clauses[2]
        assert.are.equal("2.1", c1.id)
        assert.are.equal("2.1.g1", c1.groups[1].id)
        assert.are.equal("2.1.g1.t1", c1.groups[1].targets[1].id)
        assert.are.equal("2.1.g1.c1", c1.groups[1].conditions[1].id)
        assert.are.equal("2.1.a", c1.action.id)
        assert.are.equal("2.2.i1", c2.ignored[1].id)
        local s = r.lines[3].command.clauses[1].action
        assert.are.equal("3.1.seq", s.id)
        assert.are.equal("3.1.seq.2", s.steps[2].id)
        assert.are.equal("4.raw", r.lines[4].command.raw.id)
        assert.are.equal("5.chat", r.lines[5].chat.id)
        require("tests.helpers.tree").assertWellFormed(r)
    end)

    it("finds the path of nodes containing an offset", function()
        local r = parse("/cast [@focus,help] Flash Heal")
        local types = {}
        for _, n in ipairs(Parser.nodeAt(r, 17)) do -- inside "help"
            types[#types + 1] = n.type
        end
        assert.are.same({ "line", "command", "clause", "group", "condition" }, types)
        local last = Parser.nodeAt(r, 25) -- inside "Flash Heal"
        assert.are.equal("action", last[#last].type)
        assert.are.same({}, Parser.nodeAt(r, 99))
    end)
end)

describe("Parser on random input", function()
    local pieces = { "[", "]", "@", ";", ",", "/", ":", "!", "#", "=", "|", " ", "\t", "\r", "\n",
        "a", "X", "ж", "\255", "/cast ", "/castsequence ", "/run ", "#showtooltip ", "reset=", "target=",
        "no", "mod", "help", "(Rank 2)", "item:1", "13", "|Hitem:1|h[x]|h" }

    it("never throws and always returns a well-formed tree (2000 strings)", function()
        local tree = require("tests.helpers.tree")
        math.randomseed(1128)
        for _ = 1, 2000 do
            local parts = {}
            for k = 1, math.random(0, 20) do
                parts[k] = pieces[math.random(#pieces)]
            end
            local input = table.concat(parts)
            local ok, r = pcall(Parser.parse, input)
            assert.is_true(ok, "parse threw on " .. ("%q"):format(input) .. ": " .. tostring(r))
            tree.assertWellFormed(r)
        end
    end)
end)

describe("Parser.walk", function()
    it("visits every node once, depth first in source order, with its parent", function()
        local r = parse("/cast [@focus,help] A; B\nhi")
        local seen = {}
        Parser.walk(r, function(n, parent)
            seen[#seen + 1] = n.id .. "<" .. (parent and parent.id or "-")
        end)
        assert.are.same({ "1<-", "1.cmd<1", "1.1<1.cmd", "1.1.g1<1.1", "1.1.g1.c1<1.1.g1", "1.1.g1.t1<1.1.g1",
            "1.1.a<1.1", "1.2<1.cmd", "1.2.a<1.2", "2<-", "2.chat<2" }, seen)
    end)
end)

describe("Parser: ranks in every language", function()
    local function action(text)
        local a = Macro.Parser.parse("/cast " .. text).lines[1].command.clauses[1].action
        return a.name, a.rank
    end

    it("splits off the rank, whatever the client calls it", function()
        for _, rank in ipairs({ "Rank 2", "rank 2", "Rang 2", "Rango 10", "Grade 3", "Grau 1", "Уровень 2",
            "等级2", "2 등급", "2-й уровень" }) do
            assert.are.same({ "Heilige Pein", rank }, { action("Heilige Pein(" .. rank .. ")") })
        end
    end)

    it("leaves other brackets in the name", function()
        for _, name in ipairs({ "Berserking(Racial)", "Potion (10)", "Faerie Fire (Feral)", "Name()",
            "A (one two 3)" }) do
            assert.are.same({ name }, { action(name) })
        end
    end)
end)
