local wow = require("tests.helpers.wow")

-- Our page in the game's add-on settings (#62).
describe("UI/Settings", function()
    local env, ns, game

    local function load(saved, without)
        env = wow.install()
        _G.BlueprintMacroDB = saved
        game = { told = 0 }
        _G.Settings = not without and {
            VarType = { String = "string" },
            RegisterVerticalLayoutCategory = function(name)
                game.name = name
                return {}
            end,
            RegisterProxySetting = function(_, variable, kind, name, default, get, set)
                game.setting = { variable = variable, kind = kind, name = name, default = default, get = get,
                    set = set }
                return game.setting
            end,
            CreateControlTextContainer = function()
                local data = {}
                return { Add = function(_, value, label, about) data[#data + 1] = { value, label, about } end,
                    GetData = function() return data end }
            end,
            CreateDropdown = function(_, setting, options) game.dropdown, game.options = setting, options() end,
            RegisterAddOnCategory = function() game.registered = true end,
            NotifyUpdate = function(variable)
                assert.are.equal(game.setting.variable, variable)
                game.told = game.told + 1
            end,
        } or nil
        local files = { unpack(wow.CORE) }
        for _, f in ipairs({ "Core/DB.lua", "UI/Theme.lua", "UI/Settings.lua" }) do files[#files + 1] = f end
        ns = env.load(files)
        env.fire("ADDON_LOADED", "SomeOtherAddon")
        assert.is_nil(game.name)
        env.fire("ADDON_LOADED", wow.ADDON_NAME)
        assert.are.same({}, env.errors)
    end

    insulate("with the game's settings", function()
        it("adds one page where the colours can be picked", function()
            load({ schemaVersion = 3, theme = "soft" })
            assert.are.equal("Blizzard,Easy to tell apart,High contrast,Soft", (function()
                local names = {}
                for i, o in ipairs(game.options) do names[i] = o[2] end
                return table.concat(names, ",")
            end)())
            assert.is_true(game.registered)
            assert.are.equal("blizzard", game.setting.default)
            assert.are.equal("soft", game.setting.get())
            game.setting.set("contrast")
            assert.are.equal("contrast", ns.UI.Theme.current)
            assert.are.equal("contrast", ns.db.theme)
            assert.are.equal(0, game.told)
            ns.UI.Settings.setColours("soft") -- from our window, with the page open
            assert.are.equal(1, game.told)
        end)

        it("keeps a choice it doesn't know, and shows the default", function()
            load({ schemaVersion = 3, theme = "from the future" })
            assert.are.equal("blizzard", ns.UI.Theme.current)
            assert.are.equal("from the future", ns.db.theme)
        end)
    end)

    insulate("without them", function()
        it("still has the saved colours and the menu's choice", function()
            load({ schemaVersion = 3, theme = "soft" }, true)
            assert.are.equal("soft", ns.UI.Theme.current)
            ns.UI.Settings.setColours("contrast")
            assert.are.equal("contrast", ns.db.theme)
        end)
    end)
end)
