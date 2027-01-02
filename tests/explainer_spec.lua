local Macro = require("tests.helpers.macro").load()
local Parser, Validator, Explainer = Macro.Parser, Macro.Validator, Macro.Explainer

local ns = {}
assert(loadfile("Locales/enUS.lua"))("BlueprintMacro", ns)
local L = ns.L

local function explain(text, ctx)
    local result = Parser.parse(text)
    local report = Validator.validate(result, ctx)
    return Explainer.explain(result, report, L), result
end

-- The plain text of every clause sentence on line n.
local function sentences(text, n)
    local out = {}
    for _, s in ipairs(explain(text).lines[n or 1].clauses) do
        out[#out + 1] = s.text
    end
    return out
end

local function summary(text, n)
    local s = explain(text).lines[n or 1].summary
    return s and s.text
end

local function notes(text, n)
    local out = {}
    for _, s in ipairs(explain(text).lines[n or 1].notes) do
        out[#out + 1] = s.text
    end
    return out
end

describe("Explainer: voice and priority order", function()
    it("explains the spec's sample macro clause by clause", function()
        assert.are.same({
            "Casts Flash Heal on your mouseover target if it is friendly and it isn't dead.",
            "Otherwise, casts Flash Heal if your target is friendly.",
            "Otherwise, casts Smite.",
        }, sentences("/cast [@mouseover,help,nodead][help] Flash Heal; Smite"))
    end)

    it("gives one Otherwise sentence per OR'd group and per later clause", function()
        assert.are.same({ "Casts A if you're holding Shift.", "Otherwise, casts A if you're in combat.",
            "Otherwise, casts B." }, sentences("/cast [mod:shift][combat] A; B"))
    end)

    it("says the rank, so two ranks of a spell don't read the same", function()
        assert.are.same({ "Casts Renew (Rank 1) if you're holding Shift.", "Otherwise, casts Renew." },
            sentences("/cast [mod:shift] Renew(Rank 1); Renew"))
        assert.are.same({ "Casts Renew (Rank 1) if you're holding Shift.", "Otherwise, casts Renew." },
            sentences("/cast [mod:shift] Renew (Rank 1); Renew"))
    end)

    it("says when a clause never happens, or does nothing", function()
        assert.are.same({ "Casts X.", "Never happens: the part before it always matches first." },
            sentences("/cast X; Y"))
        assert.are.same({ "Does nothing if you're in combat.", "Otherwise, casts X." },
            sentences("/cast [combat]; X"))
    end)
end)

describe("Explainer: sentences and segments", function()
    it("returns each sentence as segments tied to node ids, plus the plain text", function()
        local ex, result = explain("/cast [@focus] Polymorph")
        local s = ex.lines[1].clauses[1]
        local clause = result.lines[1].command.clauses[1]
        assert.are.equal(clause.groups[1].id, s.id)
        assert.are.equal("Casts Polymorph on your focus.", s.text)
        local kinds = {}
        for _, seg in ipairs(s.segments) do
            kinds[#kinds + 1] = seg.kind .. ":" .. seg.text .. (seg.node and ("@" .. seg.node) or "")
        end
        assert.are.same({ "text:Casts ", "action:Polymorph@1.1.a", "text: on ",
            "unit:your focus@1.1.g1.t1", "text:." }, kinds)
    end)
end)

describe("Explainer: units and conditions", function()
    it("names known units, numbered units, and shows unknown ones as typed", function()
        assert.are.same({ "Casts X on yourself." }, sentences("/cast [@player] X"))
        assert.are.same({ "Casts X on party member 2." }, sentences("/cast [@party2] X"))
        assert.are.same({ "Casts X on Bob-Realm." }, sentences("/cast [@Bob-Realm] X"))
        assert.are.same({ "Casts X on your target's target." }, sentences("/cast [target=targettarget] X"))
    end)

    it("words negations, argument values and bare optional conditions", function()
        assert.are.same({ "Casts X if you're out of combat and you're holding Shift or Ctrl." },
            sentences("/cast [nocombat,mod:shift/ctrl] X"))
        assert.are.same({ "Casts X if you aren't holding any modifier key." }, sentences("/cast [nomod] X"))
        assert.are.same({ "Casts X if you're in form 1 or 2." }, sentences("/cast [stance:1/2] X"))
        assert.are.same({ "Casts X if you're holding Ctrl and Alt together." }, sentences("/cast [mod:ctrlalt] X"))
        assert.are.same({ "Casts X if your target can be attacked." }, sentences("/cast [harm] X"))
    end)

    it("shows unknown conditions inline as always true, or always false with no", function()
        assert.are.same({ "Casts X if mouseover (not a real condition, so always true) and "
            .. "your target can be attacked." }, sentences("/cast [mouseover,harm] X"))
        assert.are.same({ "Casts X if nofake (not a real condition, so always false)." },
            sentences("/cast [nofake] X"))
    end)

    it("marks condition and unit segments with their nodes", function()
        local s = explain("/cast [@focus,dead] X").lines[1].clauses[1]
        local found = {}
        for _, seg in ipairs(s.segments) do
            found[#found + 1] = seg.kind .. "@" .. tostring(seg.node)
        end
        assert.are.same({ "text@nil", "action@1.1.a", "text@nil", "unit@1.1.g1.t1", "text@nil",
            "unit@1.1.g1.t1", "condition@1.1.g1.c1", "text@nil" }, found)
    end)
end)

describe("Explainer: commands and actions", function()
    it("uses each command's own phrase, putting the unit where the phrase names it", function()
        assert.are.same({ "Sets your focus to your mouseover target if it exists." },
            sentences("/focus [@mouseover,exists]"))
        assert.are.same({ "Starts attacking your target if your target can be attacked." },
            sentences("/startattack [harm]"))
        assert.are.same({ "Stops the macro here if you're channeling Void Ray." },
            sentences("/stopmacro [channeling:Void Ray]"))
        assert.are.same({ "Targets your mouseover target." }, sentences("/tar [@mouseover]"))
        assert.are.same({ "Uses X." }, sentences("/use X"))
        assert.are.same({ "Runs /petautocasttoggle with Growl." }, sentences("/petautocasttoggle Growl"))
    end)

    it("explains !, slots, bag slots and item IDs", function()
        assert.are.same({ "Casts Stealth (and won't turn it off if it's already on)." },
            sentences("/cast !Stealth"))
        assert.are.same({ "Uses your top trinket (slot 13)." }, sentences("/use 13"))
        assert.are.same({ "Uses the item in bag 0, slot 1." }, sentences("/use 0 1"))
        assert.are.same({ "Uses item 5512." }, sentences("/use item:5512"))
    end)

    it("explains sequences with their reset, and random lists", function()
        assert.are.same({ "Casts the next spell in the sequence: A, then B, then C. "
            .. "Starts over after 5 seconds or when you change target." },
            sentences("/castsequence reset=5/target A, B, C"))
        assert.are.same({ "Casts one of A, B, or C at random." }, sentences("/castrandom A, B, C"))
    end)

    it("explains a spell before its group as doing nothing", function()
        assert.are.same({ "Does nothing if you're in combat." }, sentences("/cast X [combat]"))
    end)
end)

describe("Explainer: line summaries", function()
    it("sums up lines that have one meaning as a whole", function()
        assert.are.equal("This line does nothing: a [ is missing its ].", summary("/cast [combat X; Y"))
        assert.are.equal("Says \"/cast X\" in chat, because of the spaces before /.", summary("  /cast X"))
        assert.are.equal("Says \"hello there\" in chat.", summary("hello there"))
        assert.are.equal("A note. The game skips it.", summary("-- heal"))
        assert.are.equal("A note. The game ignores it.", summary("# note"))
        assert.are.equal("Runs Lua code (not explained here).", summary("/run print(1)"))
        assert.are.equal("Runs /foo, which isn't a built-in command.", summary("/foo [combat] X"))
        assert.are.equal("Runs /say hi.", summary("/say hi"))
        assert.are.equal("Runs /forfeit.", summary("/forfeit"))
        assert.is_nil(summary("/cast X"))
        assert.are.same({}, explain("/cast [combat X").lines[1].clauses)
    end)

    it("sums up #showtooltip and #show, and explains them clause by clause when they have conditions", function()
        assert.are.equal("Shows the tooltip of the first spell this macro casts.", summary("#showtooltip"))
        assert.are.equal("Shows the tooltip of Smite.", summary("#showtooltip Smite"))
        assert.are.equal("Shows the icon of Smite.", summary("#show Smite"))
        assert.are.equal("The game ignores this line: #Showtooltip must be lowercase.", summary("#Showtooltip"))
        assert.are.same({ "Shows the tooltip of A if you're holding Shift.", "Otherwise, shows the tooltip of B." },
            sentences("#showtooltip [mod:shift] A; B"))
    end)
end)

describe("Explainer: notes and diagnostic messages", function()
    it("puts each diagnostic's message on its line, in source order", function()
        assert.are.same({ "The game ignores a because a condition comes after it." },
            notes("/cast a [nocombat] b"))
        assert.are.same({ "mouseover without @ isn't a condition, so it's always true. Did you mean @mouseover?" },
            notes("/cast [mouseover] X"))
        assert.are.same({ "comabt isn't a real condition, so the game treats it as always true. Did you mean combat?" },
            notes("/cast [comabt] X"))
        assert.are.same({ "fake isn't a real condition, so nofake is always false." }, notes("/cast [nofake] X"))
        assert.are.same({ "spec needs a value." }, notes("/cast [spec] X"))
    end)

    it("says which side a spell is for when it doesn't fit its condition (#77)", function()
        local text = "/cast [help] Smite; [harm] Renew"
        local result = Macro.Parser.parse(text)
        local report = Macro.Validator.validate(result, { lookup = { spell = function(name)
            return { id = 1, side = name == "Smite" and "enemy" or "friend" }
        end } })
        local said = Macro.Explainer.explain(result, report, L).diagnostics
        assert.are.equal("This condition needs a friend, but Smite is for enemies.", said[1].text)
        assert.are.equal("This condition needs someone you can attack, but Renew is for friends. The game may cast "
            .. "it on you instead.", said[2].text)
    end)

    it("gives a message for every diagnostic in the report", function()
        local ex = explain("/cast [@party5] X\n/cast Smite(Rank 2)")
        assert.are.same({ "party5 never exists: party members go from party1 to party4.",
            "This always uses Rank 2 of Smite. Without the rank, the game uses the highest one you know." },
            { ex.diagnostics[1].text, ex.diagnostics[2].text })
    end)
end)

describe("Explainer: lessons from the corpus", function()
    it("reads a plain number as a slot only for /cast, /use and /equip", function()
        assert.are.same({ "Puts marker 3 on your mouseover target if it exists.",
            "Otherwise, puts marker 3 on your target." },
            sentences("/tm [@mouseover,exists] [] 3"))
    end)

    it("doesn't aim commands that have nothing to aim", function()
        assert.are.same({ "Stops the macro here if your focus doesn't exist." },
            sentences("/stopmacro [@focus,noexists]"))
    end)

    it("names the unit before a sequence's steps", function()
        assert.are.same({ "Casts the next spell in the sequence on your focus: A, then B." },
            sentences("/castsequence [@focus] A, B"))
    end)

    it("says each thing once: no note repeats a sentence, and a trailing ; gets no sentence", function()
        assert.are.same({}, notes("/cast X; Y"))
        assert.are.same({}, notes("  /cast X"))
        assert.are.same({ "Casts X." }, sentences("/cast X;"))
        assert.are.same({ "This ; at the end adds an empty part that does nothing." }, notes("/cast X;"))
    end)
end)

describe("Explainer: commands on their own", function()
    it("explains a command with nothing after it, on any line", function()
        assert.are.equal("Stops your current cast.", summary("/stopcasting"))
        assert.are.equal("Stops your current cast.", summary("#showtooltip\n/stopcasting \n/cast X", 2))
        assert.are.equal("Gets off your mount.", summary("/dismount"))
        assert.are.equal("Starts attacking your target.", summary("/startattack"))
        assert.are.equal("Does nothing.", summary("/cast"))
        assert.are.equal("Runs /castsequence.", summary("/castsequence"))
    end)

    it("says a sequence without steps does nothing", function()
        assert.are.same({ "Does nothing if you're in combat." }, sentences("/castsequence [combat]"))
    end)

    it("leaves no line of any kind unexplained", function()
        for _, text in ipairs({ "/cleartarget", "/use", "/target", "/foo", "/run", "/say", "#show", "--x", "hi" }) do
            local line = explain(text).lines[1]
            assert.is_true(line.summary ~= nil or #line.clauses > 0, text)
        end
    end)
end)

describe("Explainer: no flying on Forever", function()
    it("notes that flying conditions never or always hold", function()
        assert.are.same({ "There's no flying in this game, so flyable is never true." }, notes("/cast [flyable] X"))
        assert.are.same({ "There's no flying in this game, so noflyable is always true." },
            notes("/cast [noflyable] X"))
    end)
end)
