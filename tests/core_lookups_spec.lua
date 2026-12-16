local wow = require("tests.helpers.wow")

-- A tiny fake spellbook and item cache, installed as the game's C_Spell / C_SpellBook / C_Item.
local function fakeGame(opts)
    opts = opts or {}
    _G.C_Spell = {
        GetSpellInfo = function(name)
            local spells = { ["Flash Heal"] = { spellID = 2061, iconID = 135907, name = "Flash Heal" },
                ["Smite"] = { spellID = 585, iconID = 135924, name = "Smite" } }
            return spells[name]
        end,
    }
    _G.C_SpellBook = { IsSpellKnown = function(id) return id == 2061 end }
    _G.C_Item = {
        GetItemInfoInstant = function(text)
            if text == "Healthstone" or text == "item:5512" then
                return 5512, "Consumable", "Potion", "", 538745
            end
        end,
    }
    if opts.secret then
        _G.issecretvalue = function(v) return v == 2061 end
    end
end

local function load()
    local env = wow.install()
    local files = { unpack(wow.CORE) }
    files[#files + 1] = "Core/Lookups.lua"
    return env.load(files)
end

describe("Core/Lookups", function()
    insulate("spell", function()
        it("finds a spell by name with its id, whether you know it, and its icon", function()
            fakeGame()
            local ns = load()
            assert.are.same({ id = 2061, known = true, icon = 135907 }, ns.Lookups.spell("Flash Heal"))
            assert.are.same({ id = 585, known = false, icon = 135924 }, ns.Lookups.spell("Smite"))
            assert.is_nil(ns.Lookups.spell("Flsh Heal"))
        end)
    end)

    insulate("item", function()
        it("finds an item by name or item:ID, with its id and icon", function()
            fakeGame()
            local ns = load()
            assert.are.same({ id = 5512, icon = 538745 }, ns.Lookups.item("Healthstone"))
            assert.are.same({ id = 5512, icon = 538745 }, ns.Lookups.item("item:5512"))
            assert.is_nil(ns.Lookups.item("Nothing"))
        end)
    end)

    insulate("secret values", function()
        it("treats a secret value as not found instead of comparing it (Midnight)", function()
            fakeGame({ secret = true })
            local ns = load()
            assert.is_nil(ns.Lookups.spell("Flash Heal"))
            assert.is_not_nil(ns.Lookups.spell("Smite"))
        end)
    end)

    insulate("spellbook icons", function()
        it("maps each spellbook icon to the names of the spells that use it", function()
            _G.Enum = { SpellBookSpellBank = { Player = 0 } }
            local items = {
                { name = "Sinister Strike", iconID = 136189 },
                { name = "Eviscerate", iconID = 132292 },
                { name = "Ambush", iconID = 136189 },
            }
            _G.C_SpellBook = {
                GetNumSpellBookSkillLines = function() return 1 end,
                GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = #items } end,
                GetSpellBookItemInfo = function(index) return items[index] end,
            }
            local ns = load()
            assert.are.same({ [136189] = "Sinister Strike / Ambush", [132292] = "Eviscerate" },
                ns.Lookups.spellbookIcons())
        end)
    end)

    insulate("the spell list", function()
        it("lists your spells in spellbook order, once each, with icon, ID and passive or not", function()
            _G.Enum = { SpellBookSpellBank = { Player = 0 } }
            local secret = {}
            _G.issecretvalue = function(v) return v == secret end
            local lines = {
                { { name = "Smite", iconID = 1, spellID = 585, isPassive = false } },
                { { name = "Renew", iconID = 2, spellID = 139 }, { name = "Smite", iconID = 1, spellID = 585 },
                    { name = secret, iconID = 3, spellID = 4 }, { name = "Hidden", iconID = secret, spellID = 5 },
                    { name = "Meditation", iconID = 6, spellID = 7, isPassive = true }, { iconID = 8 } },
            }
            _G.C_SpellBook = {
                GetNumSpellBookSkillLines = function() return #lines end,
                GetSpellBookSkillLineInfo = function(i)
                    return { itemIndexOffset = i * 100, numSpellBookItems = #lines[i] }
                end,
                GetSpellBookItemInfo = function(index) return lines[math.floor(index / 100)][index % 100] end,
            }
            assert.are.same({
                { name = "Smite", icon = 1, id = 585, passive = false },
                { name = "Renew", icon = 2, id = 139, passive = false },
                { name = "Meditation", icon = 6, id = 7, passive = true },
            }, load().Lookups.spells())
        end)
    end)

    insulate("a client without the APIs", function()
        it("reports nothing rather than failing", function()
            local ns = load()
            assert.are.same({}, ns.Lookups.spells())
            assert.are.same({}, ns.Lookups.spellbookIcons())
            assert.is_nil(ns.Lookups.spell("Flash Heal"))
            assert.is_nil(ns.Lookups.item("Healthstone"))
        end)
    end)

    insulate("with the Validator", function()
        it("plugs straight into ctx.lookup", function()
            fakeGame()
            local ns = load()
            local Macro = require("tests.helpers.macro").load()
            local result = Macro.Parser.parse("/cast Flash Heal\n/cast Flsh Heal")
            local report = Macro.Validator.validate(result, { lookup = ns.Lookups })
            assert.are.equal(1, #report.diagnostics)
            assert.are.equal("spellUnknown", report.diagnostics[1].code)
            assert.are.equal(2061, report.resolved[result.lines[1].command.clauses[1].action].id)
        end)
    end)
end)
