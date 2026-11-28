local Macro = require("tests.helpers.macro").load()
local Conditionals = Macro.Conditionals

describe("Conditionals.lookup", function()
    it("finds a conditional by its canonical name", function()
        local help = Conditionals.lookup("help")
        assert.are.equal("help", help.name)
        assert.are.equal("unit", help.about)
        assert.are.equal("none", help.args)
        assert.are.equal("player", Conditionals.lookup("combat").about)
        assert.are.equal("ui", Conditionals.lookup("cursor").about)
    end)

    it("folds aliases to the canonical name", function()
        assert.are.equal("mod", Conditionals.lookup("modifier").name)
        assert.are.equal("mod", Conditionals.lookup("mod").name)
        assert.are.equal("form", Conditionals.lookup("stance").name)
        assert.are.equal("equipped", Conditionals.lookup("worn").name)
        assert.are.equal("button", Conditionals.lookup("btn").name)
        assert.are.equal("actionbar", Conditionals.lookup("bar").name)
    end)

    it("is case-sensitive, like the client (in-game run 1)", function()
        assert.is_nil(Conditionals.lookup("Help"))
        assert.is_nil(Conditionals.lookup("COMBAT"))
        assert.is_nil(Conditionals.lookup("Mod"))
    end)

    it("misses unknown names, removed ones, and names that still carry their no", function()
        assert.is_nil(Conditionals.lookup("fakecond"))
        assert.is_nil(Conditionals.lookup("mouseover")) -- a unit, not a conditional (run 2)
        assert.is_nil(Conditionals.lookup("talent"))    -- removed in 10.0.0
        assert.is_nil(Conditionals.lookup("nomod"))     -- the Parser splits off "no"
        assert.is_nil(Conditionals.lookup(""))
    end)

    it("says which arguments a conditional takes", function()
        assert.are.equal("optional", Conditionals.lookup("mod").args)
        assert.are.equal("modifier", Conditionals.lookup("mod").argKind)
        assert.are.equal("required", Conditionals.lookup("spec").args)
        assert.are.equal("number", Conditionals.lookup("spec").argKind)
        assert.are.equal("optional", Conditionals.lookup("form").args)
    end)
end)

describe("Conditionals data", function()
    it("lists the 38 current conditionals with well-formed entries (research #2)", function()
        local about = { unit = 0, player = 0, ui = 0 }
        local args = { none = true, optional = true, required = true }
        local seen = {}
        for _, entry in ipairs(Conditionals.ALL) do
            assert.is_string(entry.name)
            assert.is_table(entry.aliases)
            assert.is_true(args[entry.args], entry.name)
            assert.are.equal(entry.args ~= "none", entry.argKind ~= nil, entry.name .. " argKind")
            assert.is_string(entry.category)
            about[entry.about] = about[entry.about] + 1
            for _, word in ipairs({ entry.name, unpack(entry.aliases) }) do
                assert.is_nil(seen[word], "duplicate " .. word)
                seen[word] = true
            end
        end
        assert.are.equal(38, #Conditionals.ALL)
        assert.are.same({ unit = 7, player = 20, ui = 11 }, about)
    end)

    it("keeps removed conditionals apart, with a suggestion", function()
        local talent = Conditionals.REMOVED.talent
        assert.are.equal("10.0.0", talent.removed)
        assert.are.equal("known", talent.suggest)
    end)

    it("is the Forever profile's conditionals table", function()
        assert.are.equal(Conditionals, Macro.Profiles.forever.conditionals)
    end)
end)
