-- Which game's rules are used, chosen when the add-on loads (Core/Client.lua).
local wow = require("tests.helpers.wow")

local function load(project)
    local env = wow.install()
    _G.WOW_PROJECT_ID = project
    local files = { unpack(wow.CORE) }
    for _, path in ipairs(require("tests.helpers.macro").FILES) do
        files[#files + 1] = path
    end
    for _, path in ipairs({ "Core/Client.lua", "UI/EditPanel/Choices.lua" }) do
        files[#files + 1] = path
    end
    return env.load(files)
end

local function offered(ns)
    local out = {}
    for _, c in ipairs(ns.UI.EditChoices.conditions()) do out[c.name] = true end
    for _, c in ipairs(ns.UI.EditChoices.commands()) do out[c.word] = true end
    return out
end

describe("Core/Client", function()
    it("loads after every profile and before the rest of the engine", function()
        local order, n = {}, 0
        for line in io.lines("BlueprintMacro.toc") do
            n = n + 1
            order[(line:gsub("\r$", ""):gsub("\\", "/"))] = n
        end
        local at = assert(order["Core/Client.lua"])
        for _, path in ipairs(require("tests.helpers.macro").FILES) do
            assert(order[path], path .. " isn't in the TOC")
            if path:find("^Macro/Profiles/") then
                assert.is_true(order[path] < at, path)
            end
        end
        assert.is_true(at < order["Macro/Lexer.lua"])
        -- These look at which game it is while they load.
        for _, name in ipairs({ "ClassSpells", "ClassSpellsRetail", "ClassSpellsClassic", "ExamplesRetail",
            "ExamplesClassic" }) do
            assert.is_true(at < assert(order["Core/" .. name .. ".lua"]), name)
        end
        assert.is_true(order["Core/Examples.lua"] < order["Core/ExamplesRetail.lua"])
        assert.is_true(order["Core/Examples.lua"] < order["Core/ExamplesClassic.lua"])
    end)

    insulate("the spells and ready-made macros", function()
        local function lists(project)
            local ns = load(project)
            for _, name in ipairs({ "ClassSpells", "ClassSpellsRetail", "ClassSpellsClassic", "Examples",
                "ExamplesRetail", "ExamplesClassic" }) do
                assert(loadfile("Core/" .. name .. ".lua"))("BlueprintMacro", ns)
            end
            local keys = {}
            for _, example in ipairs(ns.Examples.LIST) do keys[example.key] = true end
            return ns.ClassSpells, #ns.Examples.CLASSES, keys
        end

        local function has(spells, class, id)
            for _, one in ipairs(spells[class]) do
                if one == id then return true end
            end
            return false
        end

        it("are Classic Era's there, with the rune spells of Season of Discovery", function()
            local spells, classes, keys = lists(2)
            assert.are.equal(9, classes)
            assert.is_true(has(spells, 8, 401556), "Living Flame is a mage's")
            assert.is_true(has(spells, 3, 437123), "Steady Shot, a rune in no class line")
            assert.is_true(has(spells, 2, 20375), "Seal of Command is a talent")
            assert.is_false(has(spells, 5, 402927), "Victory Rush isn't a priest's")
            assert.is_true(keys.rogue_mouseKick)
            assert.is_nil(keys.rogue_kick)
        end)

        it("are retail's on retail, and Forever's on Forever and in a game we don't know", function()
            local spells, classes = lists(1)
            for class = 1, 13 do assert.is_true(#spells[class] > 40, class) end
            assert.are.equal(13, classes)
            for _, project in ipairs({ 18, 5, 99 }) do
                local keys
                spells, classes, keys = lists(project)
                assert.is_true(keys.rogue_kick, project)
                assert.is_nil(spells[6], project)
                assert.are.equal(9, classes, project)
            end
        end)
    end)

    insulate("on Forever", function()
        it("uses Forever's rules and offers no flying", function()
            local ns = load(18)
            assert.are.equal("forever", ns.Macro.Profiles.default.id)
            local has = offered(ns)
            assert.is_nil(has.flying or has.flyable or has.advflyable or has.house or has.petbattle or has.spec)
            assert.is_nil(has.vehicleui or has.unithasvehicleui or has.canexitvehicle)
            assert.is_true(has.combat and has["/outfit"])
        end)
    end)

    insulate("on retail", function()
        it("uses retail's rules and offers flying", function()
            local ns = load(1)
            assert.are.equal("retail", ns.Macro.Profiles.default.id)
            local has = offered(ns)
            assert.is_true(has.flying and has.flyable and has.advflyable and has.house and has["/outfit"])
        end)
    end)

    insulate("on Classic Era", function()
        it("offers only what it has", function()
            local has = offered(load(2))
            for _, name in ipairs({ "flying", "flyable", "advflyable", "spec", "house", "petbattle", "vehicleui",
                "unithasvehicleui", "canexitvehicle", "extrabar", "overridebar", "pvpcombat" }) do
                assert.is_nil(has[name], name)
            end
            assert.is_true(has.combat and has.form and has.possessbar)
            assert.is_nil(has["/outfit"] or has["/specname"] or has["/pingitem"])
            assert.is_true(has["/cast"] and has["/assist"])
            assert.is_nil(has["/focus"] or has["/clearfocus"])
        end)
    end)
end)
