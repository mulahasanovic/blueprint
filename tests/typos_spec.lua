-- Typos (#64): how far a written name is from a real one, and which one was meant.
local Macro = require("tests.helpers.macro").load()
local Typos = Macro.Typos

describe("Typos.distance", function()
    local function cost(a, b)
        local there, back = Typos.distance(a, b, 9), Typos.distance(b, a, 9)
        assert.are.equal(there, back, "not the same both ways: " .. a .. ", " .. b)
        return there
    end

    it("costs nothing for other capitals, also outside English", function()
        assert.are.equal(0, cost("flash HEAL", "Flash Heal"))
        assert.are.equal(0, cost("ÉCLAIR", "éclair"))
        assert.are.equal(0, cost("ОГНЕННЫЙ ШАР", "огненный шар"))
    end)

    it("costs half for the slips fingers make", function()
        assert.are.equal(0.5, cost("Fladh", "Flash")) -- the key next to it
        assert.are.equal(0.5, cost("Falsh", "Flash")) -- swapped
        assert.are.equal(0.5, cost("Smitte", "Smite")) -- doubled
        assert.are.equal(0.5, cost("Amunition", "Ammunition")) -- not doubled
        assert.are.equal(0.5, cost("Frodt", "Frost")) -- above or below counts too
    end)

    it("knows the neighbours on QWERTZ and AZERTY keyboards", function()
        assert.are.equal(0.5, cost("Tz", "Tt")) -- QWERTZ: z is next to t
        assert.are.equal(0.5, cost("Za", "Zz")) -- AZERTY: a is next to z
        assert.are.equal(1, cost("Pa", "Pp"))
    end)

    it("costs one for any other letter, counted as characters", function()
        assert.are.equal(1, cost("Flsh Heal", "Flash Heal"))
        assert.are.equal(1, cost("FlashHeal", "Flash Heal"))
        assert.are.equal(1, cost("Smipe", "Smite"))
        assert.are.equal(1, cost("Огненый шор", "Огненый шар"))
        assert.are.equal(1.5, cost("Blésure", "Blessure")) -- é for e, and a single s
    end)

    it("stops at the limit", function()
        assert.is_true(Typos.distance("Smite", "Renew", 1) > 1)
        assert.is_true(Typos.distance("A", "A much longer name", 2) > 2)
    end)
end)

describe("Typos.closest", function()
    local function list(...)
        local out = {}
        for i, name in ipairs({ ... }) do
            out[i] = type(name) == "table" and name or { name = name }
        end
        return out
    end
    local function closest(name, names, class)
        local found = Typos.closest(name, names, class)
        return found and found.name
    end

    it("finds the one that was meant", function()
        local names = list("Flash Heal", "Greater Heal", "Heal", "Holy Fire", "Smite", "Renew")
        assert.are.equal("Flash Heal", closest("Flsh Heal", names))
        assert.are.equal("Flash Heal", closest("flahs heal", names))
        assert.are.equal("Smite", closest("Smitte", names))
        assert.are.equal("Renew", closest("Rnew", names))
        assert.is_nil(closest("Qwerty", names))
    end)

    it("allows little in a short name and more in a long one", function()
        assert.are.equal("Maul", closest("Mual", list("Maul")))
        assert.is_nil(closest("Mxxl", list("Maul")))
        assert.are.equal("Hex", closest("Hexx", list("Hex")))
        assert.is_nil(closest("Hax", list("Hex")))
        assert.are.equal("Greater Blessing of Wisdom",
            closest("Graeter Blesing of Wizdum", list("Greater Blessing of Wisdom")))
    end)

    it("says nothing when two are equally close", function()
        assert.is_nil(closest("Fire Wxrd", list("Fire Ward", "Fire Word")))
        assert.are.equal("Frost Ward", closest("Frost Wad", list("Frost Ward", "Fire Ward")))
    end)

    it("settles a tie for your own spell", function()
        assert.are.equal("Fire Ward", closest("Fire Wxrd", list({ name = "Fire Ward", own = true }, "Fire Word")))
    end)

    it("looks at the macro's class first", function()
        local names = list({ name = "Fire Ward", classes = { 8 } }, { name = "Fire Word", classes = { 5 } },
            { name = "Fire Wurd", classes = { 5 }, own = true })
        assert.are.equal("Fire Ward", closest("Fire Wxrd", names, 8))
        assert.are.equal("Fire Wurd", closest("Fire Wxrd", names))
        assert.are.equal("Fire Word", closest("Fire Wxrd", { names[1], names[2] }, 5))
        assert.are.equal("Fire Ward", closest("Fire Wafd", names, 4)) -- that class has nothing like it
    end)
end)
