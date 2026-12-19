-- The icon picker's list (#38): question mark, the macro's own spell icons, then every icon.
local wow = require("tests.helpers.wow")

local function fakeIcons()
    _G.GetLooseMacroIcons = function(t) t[#t + 1] = 111; t[#t + 1] = "Spell_Nature_Heal" end
    _G.GetLooseMacroItemIcons = function(t) t[#t + 1] = 222 end
    _G.GetMacroIcons = function(t) t[#t + 1] = 111; t[#t + 1] = 333 end -- 111 repeats
    _G.GetMacroItemIcons = function(t) t[#t + 1] = 444 end
end

local function load()
    local env = wow.install()
    local files = { unpack(wow.CORE) }
    files[#files + 1] = "UI/Search.lua"
    files[#files + 1] = "UI/IconList.lua"
    return env.load(files).UI.IconList
end

describe("UI.IconList", function()
    insulate("build", function()
        it("puts the question mark first, then suggestions, then every icon once", function()
            fakeIcons()
            local IL = load()
            local list = IL.build({ 333, 999 })
            assert.are.same({ 134400, 333, 999, 111, "Spell_Nature_Heal", 222, 444 }, list.icons)
            assert.are.equal(3, list.suggestedEnd) -- the question mark and two suggestions
        end)
    end)

    insulate("filter", function()
        it("keeps only spell or only item icons, like the native picker's dropdown", function()
            fakeIcons()
            local IL = load()
            assert.are.same({ 134400, 111, "Spell_Nature_Heal", 333 }, IL.build({}, "spell").icons)
            assert.are.same({ 134400, 222, 444 }, IL.build({}, "item").icons)
            assert.are.same(7, #IL.build({ 999 }, "all").icons)
        end)
    end)

    insulate("search", function()
        it("finds icons by file name or by the name of a spell that uses them, ignoring case", function()
            fakeIcons()
            local IL = load()
            local names = { [333] = "Flash Heal", [444] = "Healthstone" }
            assert.are.same({ 333, "Spell_Nature_Heal", 444 }, IL.search(IL.build({ 333 }, "all"), "heal", names).icons)
            assert.are.same({ 333 }, IL.search(IL.build({}, "spell"), "FLASH", names).icons)
            assert.are.same({}, IL.search(IL.build({}, "all"), "nothing", names).icons)
        end)

        it("treats a blank search as no search", function()
            fakeIcons()
            local IL = load()
            local list = IL.build({ 999 }, "all")
            assert.are.equal(list, IL.search(list, "  "))
        end)
    end)

    insulate("textures", function()
        it("turns a saved icon into a texture, and back into what EditMacro takes", function()
            local IL = load()
            assert.are.equal(134400, IL.texture(134400))
            assert.are.equal("Interface\\Icons\\Spell_Nature_Heal", IL.texture("Spell_Nature_Heal"))
            assert.are.equal(134400, IL.forSaving(134400))
            assert.are.equal("Spell_Nature_Heal", IL.forSaving("Spell_Nature_Heal"))
        end)
    end)

    insulate("a client without the icon API", function()
        it("still offers the question mark and the suggestions", function()
            local IL = load()
            assert.are.same({ 134400, 555 }, IL.build({ 555 }).icons)
        end)
    end)
end)
