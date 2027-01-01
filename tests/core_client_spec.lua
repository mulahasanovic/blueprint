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
            assert.is_true(has["/cast"] and has["/focus"])
        end)
    end)
end)
