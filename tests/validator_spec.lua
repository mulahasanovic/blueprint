local Macro = require("tests.helpers.macro").load()
local Parser, Validator = Macro.Parser, Macro.Validator

local function validate(text, ctx)
    local result = Parser.parse(text)
    return Validator.validate(result, ctx), result
end

-- "code s-e" for every diagnostic, in report order.
local function codes(text, ctx)
    local out = {}
    for _, d in ipairs(validate(text, ctx).diagnostics) do
        out[#out + 1] = d.code .. " " .. d.s .. "-" .. d.e
    end
    return out
end

-- Just the codes, for tests that don't care where.
local function codeSet(text, ctx)
    local out = {}
    for _, d in ipairs(validate(text, ctx).diagnostics) do
        out[#out + 1] = d.code
    end
    return out
end

local function find(text, code, ctx)
    for _, d in ipairs(validate(text, ctx).diagnostics) do
        if d.code == code then
            return d
        end
    end
end

describe("Validator: report", function()
    it("returns diagnostics, resolved and analysis, and nothing for a clean macro", function()
        local report = validate("#showtooltip\n/cast [@mouseover,help,nodead][] Flash Heal")
        assert.are.same({}, report.diagnostics)
        assert.is_table(report.resolved)
        assert.is_table(report.analysis)
    end)

    it("includes the Parser's diagnostics, sorted by position", function()
        assert.are.same({ "textBeforeGroup 7-7", "unknownCondition 10-13" }, codes("/cast a [fake] b"))
    end)

    it("never throws on random input", function()
        math.randomseed(42)
        local pieces = { "[", "]", "@", ";", ",", "/", ":", "!", "#", " ", "\n", "a", "no", "mod", "help",
            "/cast ", "/castsequence ", "#showtooltip ", "reset=", "target=", "(Rank 2)", "13", "party9", "--" }
        for _ = 1, 1000 do
            local parts = {}
            for k = 1, math.random(0, 16) do
                parts[k] = pieces[math.random(#pieces)]
            end
            local input = table.concat(parts)
            local ok, err = pcall(Validator.validate, Parser.parse(input), {
                lookup = { spell = function() return nil end, item = function() return nil end } })
            assert.is_true(ok, ("%q"):format(input) .. ": " .. tostring(err))
        end
    end)
end)

describe("Validator: overLimit", function()
    it("is an error over 255 characters, counted as characters", function()
        assert.are.same({}, codes("/cast " .. ("ж"):rep(249)))     -- 255 characters, 504 bytes
        local d = find("/cast " .. ("ж"):rep(250), "overLimit")    -- 256 characters
        assert.are.equal("error", d.severity)
        assert.are.same({ count = 256, limit = 255 }, d.args)
        assert.are.equal(6 + 249 * 2 + 1, d.s)                     -- the first character over the limit
    end)
end)

describe("Validator: inert commands", function()
    it("reports only syntax diagnostics on a command with an unclosed group", function()
        assert.are.same({ "unclosedGroup 7-7" }, codes("/cast [fake X; Y"))
        local report, result = validate("/cast [fake X")
        assert.is_true(report.analysis[result.lines[1].command].inert)
    end)
end)

describe("Validator: lines and commands", function()
    it("flags a missing space after a known command, with a fix that inserts it", function()
        local d = find("/cast[nocombat] X", "noSpaceAfterCommand")
        assert.are.equal("error", d.severity)
        assert.are.same({ s = 6, e = 5, replacement = " " }, d.fix)
        assert.are.same({ "noSpaceAfterCommand 1-15" }, codes("/cast[nocombat] X"))
    end)

    it("warns about unknown commands, which may come from an add-on", function()
        assert.are.same({ "unknownCommand 1-4" }, codes("/foo [combat] X"))
    end)

    it("flags an indented line, which the game sends as chat (run 3)", function()
        local d = find("  /cast X", "indentedLine")
        assert.are.equal("error", d.severity)
        assert.are.same({ s = 1, e = 2, replacement = "" }, d.fix)
    end)

    it("explains plain lines: a missing #, a -- note, or chat", function()
        assert.are.same({ s = 1, e = 0, replacement = "#" }, find("showtooltip\n/cast X", "missingHash").fix)
        local dash = find("-- heal\n/cast X", "luaComment")
        assert.are.equal("info", dash.severity)
        assert.are.same({ s = 1, e = 2, replacement = "#" }, dash.fix)
        assert.are.same({ "chatLine 1-5" }, codes("hello"))
    end)

    it("errors on a meta command in the wrong case and notes unknown meta words", function()
        local d = find("#Showtooltip\n/cast X", "metaCase")
        assert.are.equal("error", d.severity)
        assert.are.same({ s = 1, e = 12, replacement = "#showtooltip" }, d.fix)
        assert.are.same({ "unknownMeta 1-1", "unknownMeta 8-11" }, codes("# note\n#foo\n/cast X"))
    end)

    it("warns about a second #show or #showtooltip, which the game ignores", function()
        assert.are.same({ "duplicateShow 14-31" }, codes("#showtooltip\n#showtooltip Smite\n/cast Smite"))
    end)

    it("notes a #showtooltip spell that no command casts", function()
        assert.are.same({ "showtooltipMismatch 14-18" }, codes("#showtooltip Smite\n/cast Heal"))
        assert.are.same({}, codes("#showtooltip Smite\n/cast [combat] Heal; Smite"))
    end)
end)

describe("Validator: groups and conditions", function()
    it("warns about unknown conditions and suggests the one close known name", function()
        local d = find("/cast [comabt] X", "unknownCondition")
        assert.are.same({ name = "comabt", negated = false, suggestion = "combat" }, d.args)
        assert.are.same({ s = 8, e = 13, replacement = "combat" }, d.fix)
        assert.is_nil(find("/cast [xyzzy] X", "unknownCondition").fix)
        assert.are.same({ 10, 13 }, { find("/cast [nofake] X", "unknownCondition").s,
            find("/cast [nofake] X", "unknownCondition").e })
    end)

    it("gives one specific code per common mistake instead of unknownCondition", function()
        assert.are.same({ "conditionCase" }, codeSet("/cast [Help] X"))
        assert.are.same({ s = 8, e = 11, replacement = "help" }, find("/cast [Help] X", "conditionCase").fix)
        assert.are.same({ "spacedNo" }, codeSet("/cast [no combat] X"))
        assert.are.same({ s = 10, e = 10, replacement = "" }, find("/cast [no combat] X", "spacedNo").fix)
        assert.are.same({ "unitWithoutAt" }, codeSet("/cast [mouseover,harm] X"))
        assert.are.same({ s = 8, e = 7, replacement = "@" }, find("/cast [mouseover] X", "unitWithoutAt").fix)
        assert.are.same({ "spacedTargetEq" }, codeSet("/cast [target = focus] X"))
        assert.are.same({ s = 8, e = 21, replacement = "@focus" },
            find("/cast [target = focus] X", "spacedTargetEq").fix)
        assert.are.same({ "removedCondition" }, codeSet("/cast [talent:2/1] X"))
    end)

    it("checks arguments against what each conditional takes", function()
        assert.are.same({ "badArg" }, codeSet("/cast [mod:shiftt] X"))
        assert.are.same({ "badArg" }, codeSet("/cast [stance:x] X"))
        assert.are.same({ "badArg" }, codeSet("/cast [spec] X"))     -- spec needs a number
        assert.are.same({ "badArg" }, codeSet("/cast [combat:1] X")) -- combat takes none
        assert.are.same({}, codeSet("/cast [mod:shift/ctrlalt,mod:SELFCAST,form:0/1,group:raid] X"))
    end)

    it("warns about an ignored Target override and notes party5", function()
        local d = find("/cast [@focus,@player] X", "duplicateTarget")
        assert.are.same({ unit = "focus" }, d.args)
        assert.are.same({ s = 8, e = 14, replacement = "" }, d.fix)
        assert.are.same({ "partyUnitRange" }, codeSet("/cast [@party5] X"))
        assert.are.same({}, codeSet("/cast [@party4] X"))
    end)

    it("notes a repeated condition and warns about a contradiction", function()
        local dup = find("/cast [combat,combat] X", "duplicateCondition")
        assert.are.same({ s = 14, e = 20, replacement = "" }, dup.fix)
        assert.are.same({ "contradiction" }, codeSet("/cast [combat,nocombat] X; Y"))
    end)
end)

describe("Validator: clauses and actions", function()
    it("warns about clauses after an unconditional one, with a fix that removes them", function()
        local d = find("/cast [] X; Y", "unreachableClause")
        assert.are.same({ 13, 13 }, { d.s, d.e })
        assert.are.same({ s = 11, e = 13, replacement = "" }, d.fix)
        assert.are.same({ "unreachableClause" }, codeSet("/cast X; Y"))
        assert.are.same({ "unknownCondition", "unreachableClause" }, codeSet("/cast [fake] X; Y")) -- always true
        assert.are.same({ "unknownCondition" }, codeSet("/cast [nofake] X; Y"))  -- negated unknown never is
    end)

    it("notes an empty clause as a do-nothing idiom, and a trailing ; on its own", function()
        assert.are.same({ "emptyClause 7-14" }, codes("/cast [combat]; X"))
        assert.are.same({ "trailingSemicolon 8-8" }, codes("/cast X;"))
        assert.are.same({ s = 8, e = 8, replacement = "" }, find("/cast X;", "trailingSemicolon").fix)
    end)

    it("warns about a stray ], a spaced rank and a bad slot, and notes a rank", function()
        assert.are.same({ "strayBracket" }, codeSet("/cast nocombat] X"))
        assert.are.same({ "rank 12-19" }, codes("/cast Smite(Rank 2)"))
        assert.are.same({ s = 12, e = 19, replacement = "" }, find("/cast Smite(Rank 2)", "rank").fix)
        assert.are.same({ "spacedRank 12-12" }, codes("/cast Smite (Rank 2)"))
        assert.are.same({ "badSlot" }, codeSet("/cast 20554"))
        assert.are.same({ "badSlot" }, codeSet("/use 0"))
        assert.are.same({}, codeSet("/use 13"))
    end)
end)

describe("Validator: sequences", function()
    it("warns about Reset= in the wrong case, with a fix that lowercases it", function()
        local d = find("/castsequence Reset=10 A, B", "resetCase")
        assert.are.same({ s = 15, e = 20, replacement = "reset=" }, d.fix)
    end)

    it("checks reset words and numbers", function()
        assert.are.same({}, codeSet("/castsequence reset=5/target/combat A, B"))
        assert.are.same({ "resetUnknownWord" }, codeSet("/castsequence reset=10/nocombat A, B"))
        assert.are.same({ "resetNumber" }, codeSet("/castsequence reset=1.5 A, B"))
        assert.are.same({ "resetNumber" }, codeSet("/castsequence reset=5/10 A, B"))
    end)

    it("warns about an empty step", function()
        assert.are.same({ "emptyStep" }, codeSet("/castsequence A,,B"))
    end)
end)

describe("Validator: analysis facts", function()
    it("marks unknown conditions always true, or always false when negated", function()
        local report, result = validate("/cast [fake,nofake2] X")
        local g = result.lines[1].command.clauses[1].groups[1]
        assert.is_true(report.analysis[g.conditions[1]].alwaysTrue)
        assert.is_true(report.analysis[g.conditions[2]].alwaysFalse)
        assert.is_true(report.analysis[g].neverMatches)
    end)

    it("marks groups that always match, unconditional and unreachable clauses, and do-nothing ones", function()
        local report, result = validate("/cast [combat]; [] X; Y")
        local cs = result.lines[1].command.clauses
        assert.is_true(report.analysis[cs[1]].doesNothing)
        assert.is_true(report.analysis[cs[2].groups[1]].alwaysMatches)
        assert.is_true(report.analysis[cs[2]].unconditional)
        assert.is_true(report.analysis[cs[3]].unreachable)
        assert.is_true(report.analysis[cs[3]].unconditional)
    end)
end)

describe("Validator: lookups", function()
    local book = {
        spell = function(name)
            local known = { ["Flash Heal"] = { id = 2061, known = true, icon = 135907 } }
            return known[name]
        end,
        item = function(text)
            local items = { Healthstone = { id = 5512, icon = 538745 }, ["item:5512"] = { id = 5512, icon = 538745 } }
            return items[text]
        end,
    }

    it("resolves Actions into the side table and leaves the tree untouched", function()
        local report, result = validate("/cast Flash Heal\n/use Healthstone\n/use item:5512", { lookup = book })
        local a1 = result.lines[1].command.clauses[1].action
        local a2 = result.lines[2].command.clauses[1].action
        local a3 = result.lines[3].command.clauses[1].action
        assert.are.same({ id = 2061, known = true, icon = 135907 }, report.resolved[a1])
        assert.are.same({ id = 5512, icon = 538745 }, report.resolved[a2])
        assert.are.equal(5512, report.resolved[a3].id)
        assert.is_nil(a1.known) -- resolved data never goes into the AST
        assert.are.same({}, report.diagnostics)
    end)

    it("warns about names the lookups can't find", function()
        assert.are.same({ "spellUnknown 7-15" }, codes("/cast Flsh Heal", { lookup = book }))
        assert.are.same({ "itemNotFound 6-12" }, codes("/use Nothing", { lookup = book }))
        assert.are.same({ "itemNotFound 6-13" }, codes("/use item:123", { lookup = book }))
        assert.are.same({}, codes("/castsequence Flash Heal, Flash Heal", { lookup = book }))
        assert.are.same({}, codes("/target Flsh Heal", { lookup = book })) -- not a spell command
    end)

    -- Ranks count (#80): Renew(Rank 1) is another spell than Renew, and Levitate has no ranks.
    it("finds the rank that's written, and warns when there is no such rank", function()
        local ranks = { spell = function(name)
            return ({ ["Renew"] = { id = 10928, icon = 1 }, ["Renew(Rank 1)"] = { id = 139, icon = 1 },
                ["Levitate"] = { id = 1706, icon = 2 } })[name]
        end }
        local report, result = validate("/cast Renew(Rank 1)\n/cast Renew\n/cast Renew (Rank 1)", { lookup = ranks })
        local function id(line) return report.resolved[result.lines[line].command.clauses[1].action].id end
        assert.are.same({ 139, 10928, 139 }, { id(1), id(2), id(3) })
        assert.are.same({ "rank 12-19" }, codes("/cast Renew(Rank 1)", { lookup = ranks }))

        local d = find("/cast Levitate(Rank 1)", "rankUnknown", { lookup = ranks })
        assert.are.equal("warning", d.severity)
        assert.are.same({ name = "Levitate", rank = "Rank 1" }, d.args)
        assert.are.same({ s = 15, e = 22, replacement = "" }, d.fix)
        assert.are.same({ "rankUnknown 12-19" }, codes("/cast Renew(Rank 9)", { lookup = ranks }))
        assert.are.same({ "rankUnknown 11-18" }, codes("/use Renew(Rank 9)", { lookup = ranks }))
        -- An unknown spell may belong to another class: its rank can't be judged.
        assert.are.same({ "spellUnknown 7-11", "rank 12-19" }, codes("/cast Smite(Rank 2)", { lookup = ranks }))
    end)

    it("skips the checks a missing lookup would need", function()
        assert.are.same({}, codes("/cast Flsh Heal"))
        assert.are.same({}, codes("/use Nothing"))
    end)
end)

describe("Validator: commands that need no value", function()
    it("doesn't call an empty clause a do-nothing on /focus, /stopmacro, /startattack and friends", function()
        assert.are.same({}, codes("/focus [@mouseover]"))
        assert.are.same({}, codes("/stopmacro [channeling:Void Ray]"))
        assert.are.same({}, codes("/startattack [harm]"))
        assert.are.same({ "emptyClause 7-14" }, codes("/cast [combat]; X"))
    end)
end)

describe("Validator: no double reports", function()
    it("doesn't read a chat link's [Name] as a stray ]", function()
        assert.are.same({}, codes("/use |cffffffff|Hitem:5512::::::::80:::::|h[Healthstone]|h|r"))
    end)

    it("reports a spell before its group once, as groupAfterAction", function()
        assert.are.same({ "groupAfterAction" }, codeSet("/cast X [combat]"))
    end)
end)

-- Names the player's character doesn't have (#64). The lists are made up as Core/SpellNames.lua makes them.
describe("Validator: spells of others, and typos", function()
    local names = { classNames = { [1] = "Warrior", [3] = "Hunter", [5] = "Priest", [8] = "Mage" },
        class = 5, list = {}, index = {}, meant = {} }
    for _, e in ipairs({
        { name = "Flash Heal", id = 2061, icon = 1, classes = { 5 }, own = true },
        { name = "Smite", id = 585, icon = 2, classes = { 5 }, own = true },
        { name = "Shadowform", id = 15473, icon = 3, classes = { 5 } },
        { name = "Frostbolt", id = 116, icon = 4, classes = { 8 } },
        { name = "Frost Nova", id = 122, icon = 5, classes = { 8 } },
        { name = "Charge", id = 100, icon = 6, classes = { 1, 3 } },
        { name = "Blood Fury", id = 20572, icon = 7, classes = {} },
    }) do
        names.list[#names.list + 1] = e
        names.index[Macro.Typos.key(e.name)] = e
    end
    local mine = { ["Flash Heal"] = { id = 2061, known = true, icon = 1 },
        ["Smite"] = { id = 585, known = true, icon = 2 } }
    local ctx = { lookup = { spell = function(name) return mine[name] end,
        item = function(name) return name == "Healthstone" and { id = 5512, icon = 9 } or nil end,
        names = function() return names end } }

    it("says whose spell it is, as a fact and not a mistake", function()
        local d = find("/cast Frostbolt", "spellOtherClass", ctx)
        assert.are.equal("info", d.severity)
        assert.are.same({ name = "Frostbolt", class = "Mage" }, d.args)
        assert.is_nil(d.fix)
        assert.are.same({ name = "charge", class = "Warrior", other = "Hunter" },
            find("/cast charge", "spellTwoClasses", ctx).args)
        assert.are.same({ name = "Blood Fury" }, find("/cast Blood Fury", "spellElsewhere", ctx).args)
        assert.are.same({ name = "Shadowform" }, find("/cast Shadowform", "spellNotLearned", ctx).args)
        assert.are.same({ "spellOtherClass" }, codeSet("/use Frostbolt", ctx))
        assert.are.same({}, codeSet("/cast Smite\n/cast Healthstone", ctx))
    end)

    it("gives such a spell its icon", function()
        local report, result = validate("/cast Frostbolt", ctx)
        assert.are.same({ id = 116, known = false, icon = 4 },
            report.resolved[result.lines[1].command.clauses[1].action])
    end)

    it("suggests the name that was meant, and only replaces the name", function()
        local d = find("/cast [help] Flsh Heal(Rank 2); Smite", "spellTypo", ctx)
        assert.are.equal("warning", d.severity)
        assert.are.same({ name = "Flsh Heal", suggestion = "Flash Heal" }, d.args)
        assert.are.same({ s = 14, e = 22, replacement = "Flash Heal" }, d.fix)
        assert.are.same({ name = "Frostblt", suggestion = "Frostbolt", class = "Mage" },
            find("/cast Frostblt", "spellTypo", ctx).args)
        assert.are.equal("Warrior/Hunter", find("/cast Chaarge", "spellTypo", ctx).args.class)
        assert.is_nil(find("/cast Shadowfrom", "spellTypo", ctx).args.class) -- the player's class
        assert.are.same({ "spellTypo 22-27" }, codes("/castsequence Smite, Smitte", ctx))
        assert.are.same({ "spellUnknown" }, codeSet("/cast Qwerty", ctx))
        assert.are.same({ "itemNotFound" }, codeSet("/use Helthstone", ctx)) -- may just not be loaded
    end)

    it("looks first at the class most of the macro's spells belong to", function()
        local extra = { name = "Frost Nava", id = 1, icon = 1, classes = { 5 } }
        names.list[#names.list + 1], names.meant = extra, {}
        assert.are.same({ "spellUnknown" }, codeSet("/cast Frost Nxva", ctx)) -- a tie
        local report = validate("/cast Frostbolt\n/cast Frost Nxva", ctx)
        assert.are.equal("Frost Nova", report.diagnostics[2].args.suggestion)
        report = validate("/cast Smite\n/cast Frost Nxva", ctx)
        assert.are.equal("Frost Nava", report.diagnostics[1].args.suggestion)
        names.list[#names.list], names.meant = nil, {}
    end)

    it("has no main class when two fit as well", function()
        local extra = { name = "Frost Nava", id = 1, icon = 1, classes = { 1 } }
        local another = { name = "Frost Neva", id = 2, icon = 1, classes = { 3 } }
        names.list[#names.list + 1], names.list[#names.list + 2], names.meant = extra, another, {}
        local report = validate("/cast Charge\n/cast Frost Nxva", ctx)
        assert.are.equal("spellUnknown", report.diagnostics[2].code)
        names.list[#names.list] = nil
        names.list[#names.list], names.meant = nil, {}
    end)

    it("says nothing yet about the name being typed, and that it left something out", function()
        local typing = setmetatable({ typingAt = 11 }, { __index = ctx })
        local report = validate("/cast Smitt", typing)
        assert.are.same({}, report.diagnostics)
        assert.is_true(report.pending)
        assert.are.equal("spellUnknown", validate("/cast Qwerty; Smitt", setmetatable({ typingAt = 19 },
            { __index = ctx })).diagnostics[1].code)
        assert.is_nil(validate("/cast Smite", typing).pending)
        local between = setmetatable({ typingAt = 12 }, { __index = ctx })
        assert.is_true(validate("/cast Flash ", between).pending)
        assert.are.same({}, validate("/cast Flash ", between).diagnostics)
        assert.is_nil(validate("/cast Smitt\n/cast ", setmetatable({ typingAt = 18 }, { __index = ctx })).pending)
    end)
end)

describe("Validator: spells for friends and enemies (#77)", function()
    local sides = { Smite = "enemy", ["Flash Heal"] = "friend", Renew = "friend", Dispel = false }
    local ctx = { lookup = { spell = function(name)
        if sides[name] ~= nil then return { id = 1, known = true, icon = 1, side = sides[name] or nil } end
    end } }
    local function said(text)
        local out = {}
        for _, d in ipairs(validate(text, ctx).diagnostics) do
            if d.code == "wrongSide" then
                local fixed = d.fix and Macro.Compiler.apply(text, { d.fix })
                out[#out + 1] = text:sub(d.s, d.e) .. " " .. d.args.name .. " -> " .. tostring(fixed)
                assert.are.equal("warning", d.severity)
            end
        end
        return out
    end

    it("warns when the condition and the spell are for different sides, and swaps the condition", function()
        assert.are.same({ "help Smite -> /cast [harm] Smite; Renew" }, said("/cast [help] Smite; Renew"))
        assert.are.same({ "harm Flash Heal -> /cast [@mouseover,help,nodead] Flash Heal" },
            said("/cast [@mouseover,harm,nodead] Flash Heal"))
        assert.are.same({ "help Smite -> /use [combat][harm] Smite" }, said("/use [combat][help] Smite"))
    end)

    it("doesn't offer the swap when it would stop an option from ever running", function()
        for _, text in ipairs({ "/cast [help] Smite; [harm] Frostbolt; Renew", "/cast [harm] Frostbolt; [help] Smite",
            "/cast [help][harm] Renew", "/cast [nohelp,harm] Renew", "/cast [help,noharm] Smite",
            "/cast [help,help] Smite", "/cast [@Focus,harm] Smite; [@focus,help,nodead] Smite" }) do
            local out = said(text)
            assert.are.equal(1, #out, text)
            assert.truthy(out[1]:find(" -> nil", 1, true), text)
        end
    end)

    it("swaps next to another unit, and when both are the wrong way round", function()
        assert.are.same({ "harm Renew -> /cast [@mouseover,help][help] Renew" },
            said("/cast [@mouseover,help][harm] Renew"), "another unit")
        assert.are.same({ "help Smite -> /cast [harm] Smite; [harm] Renew",
            "harm Renew -> /cast [help] Smite; [help] Renew" }, said("/cast [help] Smite; [harm] Renew"))
    end)

    it("says it once per condition of a sequence, and keeps a condition another step needs", function()
        assert.are.same({ "help Smite -> /castsequence [harm] reset=5 Smite, Smite" },
            said("/castsequence [help] reset=5 Smite, Smite"))
        assert.are.same({ "help Smite -> nil" }, said("/castsequence [help] Renew, Smite, Smite"))
    end)

    it("says nothing when it fits or isn't clear", function()
        for _, text in ipairs({ "/cast [help] Renew; [harm] Smite", "/cast [nohelp] Smite; [noharm] Renew",
            "/cast [help] Dispel; [harm] Dispel", "/cast [@player] Smite", "/cast [@cursor] Smite", "/cast Smite",
            "/cast [help,harm] Smite", "/cast [harm,help] Smite", "/cast [help] Frostbolt", "#showtooltip [help] Smite",
            "/cast [help] 13", "/target [help] Smite" }) do
            assert.are.same({}, said(text), text)
        end
    end)

    it("says nothing without a lookup", function()
        assert.is_nil(find("/cast [help] Smite", "wrongSide"))
    end)
end)

describe("Validator.CODES", function()
    it("lists every code the Parser and Validator report, once", function()
        local listed = {}
        for _, code in ipairs(Validator.CODES) do
            assert.is_nil(listed[code], "listed twice: " .. code)
            listed[code] = true
        end
        assert.are.equal(48, #Validator.CODES)
        for _, entry in ipairs(dofile("tests/fixtures/index.lua")) do
            local f = assert(io.open("tests/fixtures/macros/" .. entry.id .. ".macro", "rb"))
            local text = f:read("*a")
            f:close()
            for _, d in ipairs(validate(text).diagnostics) do
                assert.is_true(listed[d.code] == true, "not in CODES: " .. d.code)
            end
        end
    end)
end)

describe("Validator: no flying on Forever", function()
    it("notes that [flyable] and [advflyable] are never true, and analyses them that way", function()
        local d = find("/cast [flyable] X; Y", "noFlying")
        assert.are.equal("info", d.severity)
        assert.are.same({ name = "flyable", negated = false }, d.args)
        local report, result = validate("/cast [flyable] X; Y")
        local c1 = result.lines[1].command.clauses[1]
        assert.is_true(report.analysis[c1.groups[1].conditions[1]].alwaysFalse)
        assert.is_true(report.analysis[c1.groups[1]].neverMatches)
        assert.is_nil(find("/cast [flyable] X; Y", "unreachableClause"))
    end)

    it("treats [noflyable] as always true, so later clauses never happen", function()
        assert.are.same({ name = "advflyable", negated = true }, find("/cast [noadvflyable] X", "noFlying").args)
        assert.is_truthy(find("/cast [noflyable] X; Y", "unreachableClause"))
    end)

    it("says the same of [flying]: it's false even on a flight path (in game, #24)", function()
        assert.are.same({ name = "flying", negated = false }, find("/cast [flying] X; Y", "noFlying").args)
        assert.are.same({ name = "flying", negated = true }, find("/cast [noflying] X", "noFlying").args)
        assert.is_truthy(find("/cast [noflying] X; Y", "unreachableClause"))
    end)

    it("applies only to a client without flying", function()
        local profile = {}
        for k, v in pairs(Macro.Profiles.forever) do
            profile[k] = v
        end
        profile.facts = { unknownConditionTrue = true }
        assert.is_nil(find("/cast [flyable] X", "noFlying", { profile = profile }))
    end)
end)

describe("Validator: no flying in Classic Era", function()
    local era = { profile = Macro.Profiles.classicEra }
    local function inEra(text)
        local result = Parser.parse(text, era)
        return Validator.validate(result, era), result
    end

    it("says the game doesn't know [flyable], which makes it always true", function()
        local report, result = inEra("/cast [flyable] X; Y")
        local d = report.diagnostics[1]
        assert.are.equal("unknownCondition", d.code)
        assert.are.same({ name = "flyable", negated = false, elsewhere = true }, d.args)
        assert.is_nil(d.fix) -- not "did you mean flying?"
        assert.are.equal("unreachableClause", report.diagnostics[2].code)
        assert.is_true(report.analysis[result.lines[1].command.clauses[1].groups[1]].alwaysMatches)
        assert.is_true(inEra("/cast [noadvflyable] X").diagnostics[1].args.negated)
    end)

    it("says [flying] is never true", function()
        local report, result = inEra("/cast [flying] X; Y")
        assert.are.equal("noFlying", report.diagnostics[1].code)
        assert.is_nil(report.diagnostics[2])
        assert.is_true(report.analysis[result.lines[1].command.clauses[1].groups[1]].neverMatches)
    end)

    it("knows the rest as everywhere else", function()
        assert.are.same({}, inEra("/cast [combat,mod:shift][@mouseover,harm,nodead] X").diagnostics)
        assert.are.equal(#Macro.Conditionals.ALL - 2, #Macro.Profiles.classicEra.conditionals.ALL)
        assert.is_truthy(Macro.Conditionals.lookup("flyable"))
    end)
end)

describe("Validator: no focus in Classic Era", function()
    local era = { profile = Macro.Profiles.classicEra }

    it("says a bracket for the focus never fits, and that the next one gets its turn", function()
        local d = find("/cast [@focus,harm,nodead][] Kick", "noFocus", era)
        assert.are.equal("info", d.severity)
        assert.are.same({ unit = "focus" }, d.args)
        assert.are.same({ "noFocus" }, codeSet("/cast [@focus,harm,nodead][] Kick", era))
        local report, result = validate("/cast [@focus,harm,nodead][] Kick", era)
        local groups = result.lines[1].command.clauses[1].groups
        assert.is_true(report.analysis[groups[1]].neverMatches)
        assert.is_true(report.analysis[groups[1].conditions[1]].alwaysFalse)
        assert.is_true(report.analysis[groups[1].conditions[2]].alwaysTrue)
        assert.is_nil((report.analysis[groups[2]] or {}).neverMatches)
    end)

    it("warns when the spell would go to the focus", function()
        assert.are.equal("warning", find("/cast [@focus] Kick", "noFocus", era).severity)
        assert.are.equal("warning", find("/cast [target=focustarget,combat] Kick", "noFocus", era).severity)
        assert.are.equal("warning", find("/cast [@focus,noexists] Kick", "noFocus", era).severity)
    end)

    it("warns when nothing else in the command gets its turn", function()
        for _, text in ipairs({ "/cast [@focus,harm] Kick", "/tm [@focus,harm] 8", "/target [@focus,harm]",
            "/cast [@focus,party] A; [@focustarget,raid] B" }) do
            assert.are.equal("warning", find(text, "noFocus", era).severity, text)
        end
        assert.are.equal("info", find("/cast [@focus,party] A; B", "noFocus", era).severity)
        assert.are.equal("info", find("/cast [@focus,raid][@mouseover,harm] A", "noFocus", era).severity)
    end)

    it("knows it without the brackets, but not as the start of a name", function()
        for _, text in ipairs({ "/assist focus", "/target focustarget", "/petattack focus", "/startattack Focus" }) do
            assert.are.equal("warning", find(text, "noFocus", era).severity, text)
        end
        assert.is_nil(find("/target Focusmaster", "noFocus", era))
        assert.is_nil(find("/target [@Focusmaster]", "noFocus", era))
        assert.is_nil(find("/assist focus", "noFocus"))
    end)

    it("warns about the commands that set and clear it", function()
        local d = find("/focus [@mouseover]", "noFocus", era)
        assert.are.equal("warning", d.severity)
        assert.are.same({ command = "/focus" }, d.args)
        assert.is_truthy(find("/clearfocus", "noFocus", era))
        assert.is_nil(find("/clearfocus", "unknownCommand", era))
    end)

    it("says nothing in the other games, or about another unit", function()
        for _, id in ipairs({ "forever", "retail" }) do
            assert.are.same({}, codeSet("/focus\n/cast [@focus,harm][] Kick", { profile = Macro.Profiles[id] }))
        end
        assert.are.same({}, codeSet("/cast [@mouseover,harm][] Kick", era))
    end)
end)

describe("Validator: a rank in another language", function()
    it("finds the spell behind it, and a misspelled name", function()
        local known = { ["Heilige Pein"] = { id = 10934, known = true },
            ["Heilige Pein(Rang 1)"] = { id = 585, known = true } }
        local ctx = { lookup = { spell = function(name) return known[name] end } }
        assert.is_truthy(find("/cast Heilige Pein(Rang 1)", "rank", ctx))
        assert.is_truthy(find("/cast Heilige Pein(Rang 9)", "rankUnknown", ctx))
    end)

    it("still suggests the right name for a misspelled one", function()
        local key = Macro.Typos.key
        local names = { list = { { name = "Heilige Pein", key = key("Heilige Pein") } }, index = {},
            classNames = {}, meant = {} }
        local ctx = { lookup = { spell = function() end, names = function() return names end } }
        local d = find("/cast Heilge Pein(Rang 2)", "spellTypo", ctx)
        assert.are.equal("Heilige Pein", d and d.fix.replacement)
    end)
end)

describe("Validator: a rank in a game without ranks", function()
    local lookup = { spell = function(name) return name == "Judgment" and { id = 20271, known = true } or nil end }
    local ctx = { profile = Macro.Profiles.retail, lookup = lookup }

    it("says so once, and takes the rank out with the space before it", function()
        for _, text in ipairs({ "/cast Judgment(Rank 1)", "/cast Judgment (Rank 1)" }) do
            assert.are.same({ "noRanks" }, codeSet(text, ctx))
            local d = find(text, "noRanks", ctx)
            assert.are.same({ name = "Judgment", rank = "Rank 1" }, d.args)
            assert.are.same({ s = 15, e = #text, replacement = "" }, d.fix)
        end
    end)

    it("says nothing about other brackets", function()
        assert.is_nil(find("/cast Judgment(Racial)", "noRanks", ctx))
    end)
end)
