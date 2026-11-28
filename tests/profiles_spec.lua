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
        assert.is_true(p.facts.rankIgnored)
        assert.is_true(p.facts.resetWorks)
        assert.is_true(p.facts.noFlying)
    end)
end)
