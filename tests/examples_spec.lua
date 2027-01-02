-- The ready-made macros (#76): every one works as it is, and has its words.
local M = require("tests.helpers.macro").load()

for _, game in ipairs({
    { set = "forever", names = "tests/fixtures/example_names.lua", none = 6, ideas = 18 },
    { set = "retail", names = "tests/fixtures/example_names_retail.lua", none = 14, ideas = 8 },
    { set = "classicEra", names = "tests/fixtures/example_names_classicEra.lua", none = 6, ideas = 16 },
}) do
local ns = { Macro = M, spellSet = game.set }
for _, path in ipairs({ "Locales/enUS.lua", "Core/ClassSpells.lua", "Core/ClassSpellsRetail.lua",
    "Core/ClassSpellsClassic.lua", "Core/Examples.lua", "Core/ExamplesRetail.lua", "Core/ExamplesClassic.lua" }) do
    assert(loadfile(path))("BlueprintMacro", ns)
end
local L, Examples = ns.L, ns.Examples
local NAMES = dofile(game.names)

local function nameOf(id) return NAMES[id] end

describe("Examples for " .. game.set, function()
    it("has some for everyone and for each class", function()
        assert.is_true(#Examples.of(0) >= 4)
        for _, class in ipairs(Examples.CLASSES) do assert.is_true(#Examples.of(class) >= 4, "class " .. class) end
        assert.are.same({}, Examples.of(game.none))
    end)

    it("uses only spells of that class, or anyone's", function()
        for _, example in ipairs(Examples.LIST) do
            local theirs = {}
            for _, class in ipairs({ 0, example.class }) do
                for _, id in ipairs(ns.ClassSpells[class]) do theirs[id] = true end
            end
            for id in example.text:gmatch("{(%d+)}") do
                assert.is_true(theirs[tonumber(id)], example.key .. " " .. id)
            end
        end
    end)

    it("fits and gives no warnings, even as another class", function()
        for _, example in ipairs(Examples.LIST) do
            local text = assert(Examples.text(example, nameOf), example.key)
            local known = {}
            for _, name in pairs(NAMES) do known[name] = { id = 1, known = true, icon = 1 } end
            local report = M.Validator.validate(M.Parser.parse(text), { profile = M.Profiles[game.set],
                lookup = { spell = function(name) return known[name] end } })
            assert.are.same({}, report.diagnostics, example.key)
            assert.is_true(M.Compiler.charCount(text) <= 255, example.key)
            assert.is_nil(text:find("[{}]"), example.key)
        end
    end)

    it("has a unique key, a name and a description for each", function()
        local seen = {}
        for _, example in ipairs(Examples.LIST) do
            assert.is_nil(seen[example.key], example.key)
            seen[example.key] = true
            local name = rawget(L, "EXAMPLE_" .. example.key)
            assert.is_true(type(name) == "string" and #name <= 16, example.key)
            assert.is_string(rawget(L, "EXAMPLE_" .. example.key .. "_ABOUT"), example.key)
        end
    end)

    it("credits the guide whose pattern an example follows", function()
        local count = 0
        for _, example in ipairs(Examples.LIST) do
            local by = Examples.thanks(example)
            assert.are.equal(example.idea ~= nil, by ~= nil, example.key)
            count = count + (by and 1 or 0)
        end
        assert.are.equal(game.ideas, count)
    end)

    it("links guides to read more, with the day they were checked", function()
        assert.is_true(#Examples.GUIDES > 0)
        for _, guide in ipairs(Examples.GUIDES) do
            assert.truthy(guide.address:match("^https://%S+$"))
            assert.truthy(guide.checked:match("^%d%d%d%d%-%d%d%-%d%d$"))
            assert.is_string(guide.site)
            assert.is_string(guide.title)
        end
    end)

    it("has no text while the game hasn't loaded a spell", function()
        local example = Examples.of(1)[1]
        assert.is_nil(Examples.text(example, function() return nil end))
        assert.truthy(Examples.text(Examples.of(0)[1], function() return nil end))
    end)
end)
end

-- Who gets which spell, by the game's rules: the first group that's true gives the unit, and [] is always true.
describe("The ready-made macros", function()
    local lists = {}
    for _, set in ipairs({ "retail", "classicEra" }) do
        local ns = { spellSet = set }
        for _, path in ipairs({ "Core/Examples.lua", "Core/ExamplesRetail.lua", "Core/ExamplesClassic.lua" }) do
            assert(loadfile(path))("BlueprintMacro", ns)
        end
        lists[set] = { Examples = ns.Examples, names = dofile("tests/fixtures/example_names_" .. set .. ".lua") }
    end

    -- now: what each unit is ("friend", "enemy", "dead friend"), and what's true besides (mod:shift = true).
    local function holds(condition, unit, now)
        local no, word = condition:match("^(no)(.+)$")
        word = word or condition
        local who, yes = now[unit]
        if word == "help" then yes = who ~= nil and who:find("friend") ~= nil
        elseif word == "harm" then yes = who == "enemy"
        elseif word == "dead" then yes = who ~= nil and who:find("dead") ~= nil
        elseif word == "exists" then yes = who ~= nil
        elseif word == "pet" then yes = now.pet ~= nil
        else yes = now[word] == true end
        return yes == (no == nil)
    end

    local function outcome(set, key, now)
        local Examples, names = lists[set].Examples, lists[set].names
        for _, example in ipairs(Examples.LIST) do
            if example.key == key then
                local line = Examples.text(example, function(id) return names[id] end):match("/%l+ ([^\n]+)$")
                for clause in (line .. ";"):gmatch("%s*(.-);") do
                    local groups, spell = clause:match("^(%[.*%])%s*(.*)$")
                    for group in (groups or "[]"):gmatch("%[(.-)%]") do
                        local unit, ok = "target", true
                        for part in group:gmatch("[^,]+") do unit = part:match("^@(.+)") or unit end
                        for part in group:gmatch("[^,]+") do
                            ok = ok and (part:find("^@") ~= nil or holds(part, unit, now))
                        end
                        if ok then return (spell == "" and "it" or spell or clause) .. " > " .. unit end
                    end
                end
                return "nothing"
            end
        end
        error("no macro " .. key)
    end

    it("give the spell to the one their description says, on retail", function()
        for _, case in ipairs({
            { "warrior_charge", { mouseover = "enemy", target = "friend" }, "Charge > mouseover" },
            { "warrior_charge", { mouseover = "friend", target = "enemy" }, "Intervene > mouseover" },
            { "warrior_charge", { target = "friend" }, "Intervene > target" },
            { "warrior_charge", { target = "enemy" }, "Charge > target" },
            { "warrior_pummel", { focus = "enemy", target = "enemy" }, "Pummel > focus" },
            { "warrior_pummel", { focus = "friend", target = "enemy" }, "Pummel > target" },
            { "paladin_flash", { mouseover = "enemy", target = "friend" }, "Flash of Light > target" },
            { "paladin_flash", { target = "enemy" }, "Flash of Light > player" },
            { "hunter_misdirect", { focus = "friend", pet = "friend" }, "Misdirection > focus" },
            { "hunter_misdirect", { pet = "friend", target = "enemy" }, "Misdirection > pet" },
            { "hunter_petheal", { pet = "dead friend" }, "Revive Pet > pet" },
            { "hunter_petheal", {}, "Call Pet 1 > target" },
            { "hunter_petheal", { pet = "friend" }, "Mend Pet > target" },
            { "rogue_stun", { stealth = true, target = "enemy" }, "Cheap Shot > target" },
            { "rogue_sap", { mouseover = "enemy" }, "Stealth > target" },
            { "rogue_sap", { stealth = true, mouseover = "enemy" }, "Sap > mouseover" },
            { "priest_shield", { ["mod:alt"] = true, mouseover = "friend" }, "Power Word: Shield > player" },
            { "deathknight_decay", {}, "Death and Decay > player" },
            { "deathknight_decay", { ["mod:shift"] = true }, "Death and Decay > cursor" },
            { "deathknight_ally", { mouseover = "dead friend" }, "Raise Ally > mouseover" },
            { "shaman_capacitor", { ["mod:shift"] = true }, "Capacitor Totem > player" },
            { "warlock_circle", {}, "Demonic Circle: Teleport > target" },
            { "warlock_circle", { ["mod:shift"] = true }, "Demonic Circle > target" },
            { "evoker_flame", { mouseover = "friend", target = "enemy" }, "Living Flame > mouseover" },
            { "evoker_flame", { target = "enemy" }, "Living Flame > target" },
        }) do
            assert.are.equal(case[3], outcome("retail", case[1], case[2]), case[1])
        end
    end)

    it("give the spell to the one their description says, in Classic Era", function()
        for _, case in ipairs({
            { "general_assistMouse", { mouseover = "friend", target = "enemy" }, "it > mouseover" },
            { "general_assistMouse", { mouseover = "enemy", target = "enemy" }, "nothing" },
            { "general_skull", { mouseover = "enemy" }, "8 > mouseover" },
            { "general_skull", { mouseover = "friend", target = "friend" }, "nothing" },
            { "warrior_rush", { ["stance:3"] = true, target = "enemy" }, "Intercept > target" },
            { "warrior_rush", { target = "enemy" }, "Charge > target" },
            { "warrior_overpower", { target = "enemy" }, "Battle Stance > target" },
            { "paladin_freedom", { mouseover = "friend", target = "friend" }, "Blessing of Freedom > mouseover" },
            { "paladin_freedom", { target = "enemy" }, "Blessing of Freedom > player" },
            { "rogue_mouseKick", { mouseover = "enemy", target = "enemy" }, "Kick > mouseover" },
            { "rogue_mouseKick", { mouseover = "friend", target = "enemy" }, "Kick > target" },
            { "shaman_mouseShock", { mouseover = "enemy" }, "Earth Shock > mouseover" },
            { "shaman_purge", { mouseover = "friend", target = "enemy" }, "Cure Poison > mouseover" },
            { "mage_mouseSheep", { mouseover = "dead enemy", target = "enemy" }, "Polymorph > target" },
            { "mage_conjure", { ["mod:shift"] = true }, "Conjure Food > target" },
            { "warlock_mouseBanish", { mouseover = "enemy", target = "enemy" }, "Banish > mouseover" },
        }) do
            assert.are.equal(case[3], outcome("classicEra", case[1], case[2]), case[1])
        end
    end)
end)
