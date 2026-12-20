-- One search rule for the icon picker and the spell list (#68).
local ns = {}
assert(loadfile("UI/Search.lua"))("BlueprintMacro", ns)
local Search = ns.UI.Search

describe("Search", function()
    it("finds any part of a name, ignoring capitals and spaces around it", function()
        local found = Search.matcher("  HEAL ")
        assert.is_true(found("Flash Heal") and found("healthstone"))
        assert.is_false(found("Smite"))
    end)

    it("takes the text literally", function()
        assert.is_true(Search.matcher("word: p")("Power Word: Pain"))
        assert.is_false(Search.matcher("f.ash")("Flash Heal"))
        assert.is_true(Search.matcher("(rank")("Smite(Rank 2)"))
    end)

    it("is no search when blank", function()
        assert.is_nil(Search.matcher(""))
        assert.is_nil(Search.matcher("  "))
        assert.is_nil(Search.matcher(nil))
    end)

    local SPELLS = { { name = "Lesser Heal" }, { name = "Smite" }, { name = "Heal" }, { name = "Flash Heal" },
        { name = "Healing Rain" } }
    local function names(query)
        local out = {}
        for i, s in ipairs(Search.filter(SPELLS, query)) do out[i] = s.name end
        return out
    end

    it("sorts a list by name, with names that start with the search first", function()
        assert.are.same({ "Heal", "Healing Rain", "Flash Heal", "Lesser Heal" }, names("heal"))
        assert.are.same({ "Flash Heal", "Heal", "Healing Rain", "Lesser Heal", "Smite" }, names(""))
        assert.are.same({}, names("nothing"))
        assert.are.equal("Lesser Heal", SPELLS[1].name) -- the list itself stays as it was
    end)

    it("puts lower ranks first, but names that start with the search before them", function()
        local out = {}
        local function rank(s) return s.name == "Lesser Heal" and 0 or 1 end
        for i, s in ipairs(Search.filter(SPELLS, "heal", rank)) do out[i] = s.name end
        assert.are.same({ "Heal", "Healing Rain", "Lesser Heal", "Flash Heal" }, out)
    end)
end)
