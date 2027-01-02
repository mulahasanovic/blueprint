local Macro = require("tests.helpers.macro").load()

describe("Profiles", function()
    it("makes Forever the default", function()
        assert.are.equal(Macro.Profiles.forever, Macro.Profiles.default)
        assert.are.equal("forever", Macro.Profiles.default.id)
    end)

    it("bundles the Forever commands, limit and in-game facts", function()
        local p = Macro.Profiles.forever
        assert.are.equal(Macro.Commands, p.commands)
        assert.are.equal(255, p.limit)
        -- Facts observed in game (#5 runs 1-3), docs/spec/profiles.md
        assert.is_true(p.facts.unknownConditionTrue)
        assert.is_true(p.facts.conditionsCaseSensitive)
        assert.is_true(p.facts.metaCaseSensitive)
        assert.is_true(p.facts.indentSendsChat)
        assert.is_true(p.facts.dashLineSkipped)
        assert.is_true(p.facts.ranksCount)
        assert.is_true(p.facts.resetWorks)
        assert.is_true(p.facts.noFlying)
    end)

    it("finds the profile of the game by its project number", function()
        local P = Macro.Profiles
        assert.are.equal("forever", P.forProject(18).id)
        assert.are.equal("retail", P.forProject(1).id)
        assert.are.equal("classicEra", P.forProject(2).id)
    end)

    it("takes retail's for a game it doesn't know: everything is offered and nothing is claimed", function()
        assert.are.equal("retail", Macro.Profiles.forProject(99).id)
        assert.are.equal("retail", Macro.Profiles.forProject(nil).id)
    end)

    it("knows flying on retail, and not on Forever", function()
        local P = Macro.Profiles
        assert.is_nil(P.retail.facts.noFlying)
        for _, name in ipairs({ "flying", "flyable", "advflyable" }) do
            assert.is_true(P.neverTrue(P.forever, name))
            assert.is_false(P.neverTrue(P.retail, name))
        end
        assert.is_false(P.neverTrue(P.forever, "combat"))
    end)

    it("has no focus in Classic Era, and nothing said about it elsewhere", function()
        local P = Macro.Profiles
        for _, unit in ipairs({ "focus", "focustarget", "Focus" }) do
            assert.is_true(P.noUnit(P.classicEra, unit), unit)
            assert.is_false(P.noUnit(P.forever, unit), unit)
            assert.is_false(P.noUnit(P.retail, unit), unit)
        end
        assert.is_false(P.noUnit(P.classicEra, "mouseover"))
        assert.is_true(P.noEffect(P.classicEra, "clearfocus"))
        assert.is_false(P.noEffect(P.classicEra, "assist"))
        assert.is_false(P.noEffect(P.retail, "focus"))
    end)

    it("leaves out the commands Classic Era doesn't have, and changes nothing for the others", function()
        local P = Macro.Profiles
        for _, word in ipairs({ "/outfit", "/specname", "/spn", "/loadoutindex", "/pingspell", "/abandon" }) do
            assert.is_nil(P.classicEra.commands.lookup(word), word)
            assert.is_truthy(P.retail.commands.lookup(word), word)
            assert.is_truthy(P.forever.commands.lookup(word), word)
        end
        assert.are.equal("cast", P.classicEra.commands.lookup("/spell").name)
        assert.are.equal("focus", P.classicEra.commands.lookup("/focus").name)
        assert.are.equal(#Macro.Commands.ALL - 8, #P.classicEra.commands.ALL)
    end)

    it("parses and explains with the profile that is the default now", function()
        local P = Macro.Profiles
        local function codes(text)
            local out = {}
            for _, d in ipairs(Macro.Validator.validate(Macro.Parser.parse(text)).diagnostics) do
                out[#out + 1] = d.code
            end
            return table.concat(out, " ")
        end
        assert.are.equal("noFlying", codes("/cast [flying] X"))
        P.default = P.retail
        assert.are.equal("", codes("/cast [flying] X"))
        P.default = P.forever
    end)
end)
