-- Which macros are in which tab, from the game's macro API (#32). No frames.
local wow = require("tests.helpers.wow")

-- A fake set of stored macros: account ones from index 1, character ones from MAX_ACCOUNT + 1.
local function fakeMacros(account, character)
    _G.Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = 120, MAX_CHARACTER_MACROS = 30 } }
    _G.GetNumMacros = function() return #account, #character end
    _G.GetMacroInfo = function(index)
        local m = index <= 120 and account[index] or character[index - 120]
        if m then
            return m[1], m[2], m[3]
        end
    end
end

local function load()
    local env = wow.install()
    local files = { unpack(wow.CORE) }
    files[#files + 1] = "UI/MacroList.lua"
    return env.load(files), env
end

describe("UI.MacroList", function()
    insulate("on Classic Era", function()
        it("takes the limits from the older globals", function()
            fakeMacros({ { "HEAL", 135907, "/cast Heal" } }, { { "HIT", 132282, "/cast Heroic Strike" } })
            _G.Constants = {}
            _G.MAX_ACCOUNT_MACROS, _G.MAX_CHARACTER_MACROS = 120, 18
            local list = load().UI.MacroList.entries("character")
            assert.are.equal("HIT", list[1].name)
            assert.are.equal(121, list[1].index)
        end)
    end)

    insulate("entries", function()
        it("lists each tab's macros with index, name, icon and body", function()
            fakeMacros({ { "HEAL", 135907, "/cast Flash Heal" }, { "SMITE", 135924, "/cast Smite" } },
                { { "MOUNT", 132261, "/cast Swift Mount" } })
            local ns = load()
            local ML = ns.UI.MacroList
            assert.are.same({
                { index = 1, name = "HEAL", icon = 135907, body = "/cast Flash Heal", tab = "account" },
                { index = 2, name = "SMITE", icon = 135924, body = "/cast Smite", tab = "account" },
            }, ML.entries("account"))
            assert.are.same({ { index = 121, name = "MOUNT", icon = 132261, body = "/cast Swift Mount",
                tab = "character" } }, ML.entries("character"))
        end)

        it("counts slots used and available per tab", function()
            fakeMacros({ { "A", 1, "" } }, {})
            local ns = load()
            assert.are.same({ used = 1, max = 120 }, ns.UI.MacroList.slots("account"))
            assert.are.same({ used = 0, max = 30 }, ns.UI.MacroList.slots("character"))
        end)

        it("finds a macro again by tab and name after indexes shift", function()
            fakeMacros({ { "AAA", 1, "/a" }, { "HEAL", 2, "/cast Heal" } }, {})
            local ns = load()
            assert.are.equal(2, ns.UI.MacroList.find("account", "HEAL").index)
            fakeMacros({ { "HEAL", 2, "/cast Heal" } }, {}) -- AAA was deleted: HEAL moved to index 1
            assert.are.equal(1, ns.UI.MacroList.find("account", "HEAL").index)
            assert.is_nil(ns.UI.MacroList.find("character", "HEAL"))
        end)

    end)

    insulate("a client without the macro API", function()
        it("works when the macro API or constants are missing", function()
            local ns = load()
            assert.are.same({}, ns.UI.MacroList.entries("account"))
            assert.are.same({ used = 0, max = 0 }, ns.UI.MacroList.slots("character"))
        end)
    end)
end)
