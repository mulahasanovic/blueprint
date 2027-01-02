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
    _G.WOW_PROJECT_ID = 18
    local files = { unpack(wow.CORE) }
    for _, path in ipairs(require("tests.helpers.macro").FILES) do
        files[#files + 1] = path
    end
    for _, path in ipairs({ "Core/Client.lua", "Core/Lookups.lua", "Core/ClassSpells.lua", "Core/SpellNames.lua" }) do
        files[#files + 1] = path
    end
    return env.load(files), env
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

    insulate("the spellbook on Classic Era", function()
        it("is read with the older functions, once per name", function()
            _G.Enum = { SpellBookSpellBank = { Player = 0 }, SpellBookItemType = { FutureSpell = 2 } }
            _G.C_SpellBook = { IsSpellKnown = function() return true end }
            local book = { { "Attack", 6603, 1, true }, { "Heroic Strike", 78, 2 }, { "Heroic Strike", 284, 2 },
                { "Charge", 100, 3, false, "FUTURESPELL" } }
            _G.GetNumSpellTabs = function() return 2 end
            _G.GetSpellTabInfo = function(tab) return "Tab", 0, tab == 1 and 0 or 1, tab == 1 and 1 or 3 end
            _G.GetSpellBookItemName = function(slot) return book[slot][1], "", book[slot][2] end
            _G.GetSpellBookItemTexture = function(slot) return book[slot][3] end
            _G.IsPassiveSpell = function(slot) return book[slot][4] end
            _G.GetSpellBookItemInfo = function(slot) return book[slot][5] or "SPELL", book[slot][2] end
            assert.are.same({
                { name = "Attack", icon = 1, id = 6603, passive = true },
                { name = "Heroic Strike", icon = 2, id = 78, passive = false },
                { name = "Charge", icon = 3, id = 100, passive = false, missing = true },
            }, load().Lookups.spells())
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

    insulate("the spell list, for spells you can't cast now", function()
        it("marks those you'll learn later and those of another specialization", function()
            _G.Enum = { SpellBookSpellBank = { Player = 0 }, SpellBookItemType = { Spell = 1, FutureSpell = 2 } }
            _G.issecretvalue = nil
            local items = { { name = "A", iconID = 1, spellID = 1, itemType = 1 },
                { name = "B", iconID = 1, spellID = 2, itemType = 2 },
                { name = "C", iconID = 1, spellID = 3, itemType = 1, isOffSpec = true } }
            _G.C_SpellBook = {
                GetNumSpellBookSkillLines = function() return 1 end,
                GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = 3 } end,
                GetSpellBookItemInfo = function(i) return items[i] end,
            }
            local missing = {}
            for i, spell in ipairs(load().Lookups.spells()) do missing[i] = spell.missing or false end
            assert.are.same({ false, true, true }, missing)
        end)
    end)

    insulate("keeping the spell list", function()
        local ns, env, reads, items
        before_each(function()
            _G.Enum = { SpellBookSpellBank = { Player = 0 } }
            _G.issecretvalue = function(v) return v == "secret" end
            reads, items = 0, { { name = "Smite", iconID = 1, spellID = 585 } }
            _G.C_SpellBook = {
                GetNumSpellBookSkillLines = function() return 1 end,
                GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = #items } end,
                GetSpellBookItemInfo = function(index)
                    reads = reads + 1
                    return items[index]
                end,
            }
            ns, env = load()
        end)

        it("reads the spellbook again only after the game says it changed", function()
            local first = ns.Lookups.spells()
            assert.are.equal(first, ns.Lookups.spells())
            assert.are.equal(1, reads)
            for i, event in ipairs({ "SPELLS_CHANGED", "PLAYER_SPECIALIZATION_CHANGED",
                "LEARNED_SPELL_IN_SKILL_LINE" }) do
                items[#items + 1] = { name = "Spell " .. i, iconID = i, spellID = i }
                env.fire(event)
                assert.are.equal(#items, #ns.Lookups.spells(), event)
            end
            items[#items + 1] = { name = "Last", iconID = 9, spellID = 9 }
            ns.Lookups.forget()
            assert.are.equal(#items, #ns.Lookups.spells())
        end)

        it("keeps no list that's empty or has secret values left out", function()
            items[2] = { name = "secret", iconID = 2, spellID = 2 }
            assert.are.equal(1, #ns.Lookups.spells())
            items[2].name = "Renew"
            assert.are.equal(2, #ns.Lookups.spells())
            env.fire("SPELLS_CHANGED")
            local all = items
            items = {}
            assert.are.equal(0, #ns.Lookups.spells())
            items = all
            assert.are.equal(2, #ns.Lookups.spells())
        end)
    end)

    insulate("who a spell is for (#77)", function()
        it("says friend or enemy for spells with a range, when the game is clear about it", function()
            local S = { [1] = { true, true, false }, [2] = { true, false, true }, [3] = { true, false, false },
                [4] = { true, true, true }, [5] = { false, true, false }, [6] = { true, "secret", false } }
            _G.issecretvalue = function(v) return v == "secret" end
            _G.C_Spell = {
                GetSpellInfo = function(name) return { spellID = tonumber(name), iconID = 9 } end,
                SpellHasRange = function(id) return S[id][1] end,
                IsSpellHelpful = function(id) return S[id][2] end,
                IsSpellHarmful = function(id) return S[id][3] end,
            }
            _G.Enum = { SpellBookSpellBank = { Player = 0 } }
            local count = 5
            _G.C_SpellBook = {
                GetNumSpellBookSkillLines = function() return 1 end,
                GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = count } end,
                GetSpellBookItemInfo = function(i) return { name = tostring(i), iconID = 9, spellID = i } end,
            }
            local ns, env = load()
            local said, listed = {}, {}
            for i = 1, 6 do said[i] = ns.Lookups.spell(tostring(i)).side or "-" end
            assert.are.same({ "friend", "enemy", "-", "-", "-", "-" }, said)
            for i, spell in ipairs(ns.Lookups.spells()) do listed[i] = spell.side or "-" end
            assert.are.same({ "friend", "enemy", "-", "-", "-" }, listed)
            count = 6 -- one that can't be read now: the list isn't kept
            env.fire("SPELLS_CHANGED")
            assert.are_not.equal(ns.Lookups.spells(), ns.Lookups.spells())
        end)

        it("gives none to spells that go to your pet or the ground, in any rank", function()
            local names = { [136] = "Mend Pet", [3111] = "Mend Pet", [10] = "Blizzard", [116] = "Frostbolt" }
            _G.issecretvalue = nil
            _G.C_Spell = {
                GetSpellInfo = function(id) return { spellID = tonumber(id), iconID = 9 } end,
                GetSpellName = function(id) return names[id] end,
                SpellHasRange = function() return true end,
                IsSpellHelpful = function(id) return names[id] == "Mend Pet" end,
                IsSpellHarmful = function(id) return names[id] ~= "Mend Pet" end,
            }
            local ns = load()
            local function side(id) return ns.Lookups.spell(tostring(id)).side end
            assert.is_nil(side(3111))
            assert.is_nil(side(10)) -- while other names aren't loaded yet
            for _, id in ipairs({ 755, 2120, 5740, 1510, 1543, 16914, 1725 }) do names[id] = "Spell " .. id end
            names[6219] = names[5740] -- another rank of one that wasn't loaded before
            assert.is_nil(side(6219))
            assert.are.equal("enemy", side(116))
        end)

        it("doesn't wait for spells this game doesn't have (#107)", function()
            local asked = 0
            _G.issecretvalue = nil
            _G.C_Spell = {
                GetSpellInfo = function(id) return { spellID = tonumber(id), iconID = 9 } end,
                GetSpellName = function(id)
                    asked = asked + 1
                    return id == 190356 and "Blizzard" or id == 116 and "Frostbolt" or nil
                end,
                DoesSpellExist = function(id) return id == 190356 or id == 116 end,
                SpellHasRange = function() return true end,
                IsSpellHelpful = function() return false end,
                IsSpellHarmful = function() return true end,
            }
            local ns = load()
            assert.is_nil(ns.Lookups.spell("190356").side)
            asked = 0
            assert.are.equal("enemy", ns.Lookups.spell("116").side)
            assert.is_true(asked <= 2, asked) -- the list is kept
        end)
    end)

    insulate("a spell by its ID (#76)", function()
        it("has its name and icon, and nil for none or a secret one", function()
            _G.issecretvalue = function(v) return v == "secret" or v == 666 end
            local names, icons = { [1] = "Smite", [2] = "secret", [3] = "" }, { [1] = 7, [2] = 666 }
            _G.C_Spell = { GetSpellName = function(id) return names[id] end,
                GetSpellTexture = function(id) return icons[id] end }
            local ns = load()
            assert.are.equal("Smite", ns.Lookups.nameOf(1))
            assert.are.equal(7, ns.Lookups.iconOf(1))
            for id = 2, 4 do
                assert.is_nil(ns.Lookups.nameOf(id))
                assert.is_nil(ns.Lookups.iconOf(id))
            end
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

    insulate("the names of every class's spells", function()
        local ns
        before_each(function()
            fakeGame()
            local names = { [116] = "Frostbolt", [585] = "Smite", [100] = "Charge", [20572] = "Blood Fury" }
            _G.C_Spell.GetSpellName = function(id) return names[id] end
            _G.C_Spell.GetSpellTexture = function(id) return id * 10 end
            _G.C_CreatureInfo = { GetClassInfo = function(id) return { className = "Class " .. id } end }
            _G.issecretvalue = nil
            _G.UnitClass = function() return "Priest", "PRIEST", 5 end
            ns = load()
            ns.ClassSpells = { [0] = { 20572 }, [1] = { 100, 999 }, [3] = { 100 }, [5] = { 585 }, [8] = { 116 } }
            ns.Lookups.spells = function()
                return { { name = "Smite", id = 591, icon = 1 }, { name = "Dodge", id = 81, icon = 2, passive = true },
                    { name = "Portals", icon = 4 }, { name = "Charge", id = 100, icon = 5, missing = true },
                    { name = "Old Trick", id = 7, icon = 3 } }
            end
        end)

        it("finds them by name, with their classes and icon", function()
            local names = ns.Lookups.names()
            local function at(name) return names.index[ns.Macro.Typos.key(name)] end
            assert.are.same({ 8 }, at("frostbolt").classes)
            assert.are.equal(1160, at("Frostbolt").icon)
            assert.are.same({ 1, 3 }, at("Charge").classes)
            assert.are.same({}, at("Blood Fury").classes)
            assert.are.equal("Class 8", names.classNames[8])
            assert.are.equal(5, names.class)
            assert.is_nil(names.classNames[0])
        end)

        it("marks yours, without passive ones, flyouts and what you can not cast yet", function()
            local names, own = ns.Lookups.names(), {}
            for _, e in ipairs(names.list) do own[e.name] = (own[e.name] or "") .. tostring(e.own) end
            assert.are.same({ Smite = "true", ["Old Trick"] = "true", Frostbolt = "nil", Charge = "nil",
                ["Blood Fury"] = "nil" }, own)
            assert.are.equal(591, names.index[ns.Macro.Typos.key("Smite")].id)
            assert.are.same({ 5 }, names.index[ns.Macro.Typos.key("Smite")].classes)
        end)

        it("notices a new spell in the spellbook", function()
            local before = ns.Lookups.names()
            assert.are.equal(before, ns.Lookups.names()) -- not made again for every letter typed
            ns.Lookups.spells = function() return { { name = "Frostbolt", id = 116, icon = 1 } } end
            assert.is_true(ns.Lookups.names().index.frostbolt.own)
            assert.is_nil(ns.Lookups.names().index.smite.own)
        end)

        it("can let go of them, and makes them again", function()
            local before = ns.Lookups.names()
            ns.SpellNames.forget()
            local after = ns.Lookups.names()
            assert.are_not.equal(before, after)
            assert.are.same(before, after)
        end)

        it("works through the Validator", function()
            local Macro = ns.Macro
            local function code(text)
                local d = Macro.Validator.validate(Macro.Parser.parse(text), { lookup = ns.Lookups }).diagnostics[1]
                return d and d.code .. " " .. (d.args.suggestion or d.args.class or "")
            end
            assert.are.equal("spellOtherClass Class 8", code("/cast Frostbolt"))
            assert.are.equal("spellTypo Frostbolt", code("/cast Frostblt"))
            assert.is_nil(code("/cast Old Trick")) -- in the spellbook, though the lookup said nothing
        end)

        it("skips secret names (Midnight)", function()
            _G.issecretvalue = function(v) return v == "Frostbolt" end
            assert.is_nil(ns.Lookups.names().index.frostbolt)
        end)
    end)

    it("ships spells for the nine classes of Forever", function()
        local ns = load()
        for _, class in ipairs({ 1, 2, 3, 4, 5, 7, 8, 9, 11 }) do
            assert.is_true(#ns.ClassSpells[class] > 40)
        end
        assert.is_nil(ns.ClassSpells[6])
    end)

    -- Names, ranks and links as logged in game (#80).
    insulate("a dropped or Shift-clicked spell or item", function()
        local RES = "|cff71d5ff|Hspell:10881:0|h[Resurrection (Rank 4)]|h|r"
        local POTION = "|cnIQ1:|Hitem:6149::::::::54:1487:::::::::|h[Greater Mana Potion]|h|r"
        local STAFF = "|cnIQ1:|Hitem:35::::::::54:1487:::::::::|h[Bent Staff]|h|r"
        local ns, cursor
        before_each(function()
            local names = { [10881] = "Resurrection", [1706] = "Levitate", [20554] = "Berserking", [81] = "Dodge" }
            local small = { [10881] = "Rank 4", [20554] = "Racial", [81] = "Passive" }
            _G.C_Spell = {
                GetSpellName = function(id) return names[id] end,
                GetSpellSubtext = function(id) return small[id] or "" end,
                IsSpellPassive = function(id) return id == 81 end,
            }
            local function item(of) return tostring(of):match("6149") and "Greater Mana Potion"
                or tostring(of):match("item:35:") and "Bent Staff" or nil end
            _G.C_Item = { GetItemInfo = item,
                GetItemSpell = function(of) return item(of) == "Greater Mana Potion" and "Restore Mana" or nil end }
            cursor = {}
            _G.GetCursorInfo = function() return unpack(cursor, 1, 5) end
            _G.issecretvalue = nil
            ns = load()
        end)

        it("reads the spell on the cursor, rank and other small text included", function()
            cursor = { "spell", 12, "spell", 10881, 2006 }
            assert.is_true(ns.Lookups.isHolding())
            assert.are.same({ name = "Resurrection(Rank 4)", command = "/cast" }, ns.Lookups.held())
            cursor = { "spell", 3, "spell", 1706, 1706 }
            assert.are.same({ name = "Levitate", command = "/cast" }, ns.Lookups.held())
            cursor = { "spell", 3, "spell", 20554, 20554 }
            assert.are.same({ name = "Berserking(Racial)", command = "/cast" }, ns.Lookups.held())
            cursor = { "spell", 3, "spell", 81, 81 }
            assert.are.same({ name = "Dodge", passive = true }, ns.Lookups.held())
        end)

        it("takes a pet's spell, whose ID comes second", function()
            cursor = { "petaction", 1706, 4 }
            assert.is_true(ns.Lookups.isHolding())
            assert.are.same({ name = "Levitate", command = "/cast" }, ns.Lookups.held())
        end)

        -- Without its rank it would be another spell.
        it("gives nothing while the rank isn't loaded", function()
            cursor = { "spell", 3, "spell", 1706, 1706 }
            _G.C_Spell.IsSpellDataCached = function() return false end
            assert.is_nil(ns.Lookups.held())
            _G.C_Spell.IsSpellDataCached = function() return true end
            assert.are.equal("Levitate", ns.Lookups.held().name)
            _G.C_Spell.GetSpellSubtext = function() return nil end
            assert.is_nil(ns.Lookups.held())
        end)

        it("reads a profession's link by the name in it", function()
            local link = "|cffffd000|Htrade:Player-1-0A:2550:185|h[Cooking]|h|r"
            assert.are.same({ name = "Cooking", command = "/cast" }, (ns.Lookups.linked(link)))
        end)

        it("uses an item that does something, and equips one that doesn't", function()
            cursor = { "item", 6149, POTION }
            assert.are.same({ name = "Greater Mana Potion", command = "/use" }, ns.Lookups.held())
            cursor = { "item", 35, STAFF }
            assert.are.same({ name = "Bent Staff", command = "/equip" }, ns.Lookups.held())
        end)

        it("leaves anything else on the cursor alone", function()
            assert.is_false(ns.Lookups.isHolding())
            cursor = { "macro", 3 }
            assert.is_false(ns.Lookups.isHolding())
            assert.is_nil(ns.Lookups.held())
        end)

        it("reads spell and item links, and says when a link is something else", function()
            local entry, ours = ns.Lookups.linked(RES)
            assert.are.same({ name = "Resurrection(Rank 4)", command = "/cast" }, entry)
            assert.is_true(ours)
            assert.are.same({ name = "Greater Mana Potion", command = "/use" }, (ns.Lookups.linked(POTION)))
            assert.are.same({ nil, false }, { ns.Lookups.linked("|Hquest:1:2|h[A quest]|h") })
            assert.are.same({ nil, false }, { ns.Lookups.linked(nil) })
            entry, ours = ns.Lookups.linked("|Hitem:99::::|h[Not loaded]|h")
            assert.is_nil(entry)
            assert.is_true(ours)
        end)

        it("gives nothing for a secret value (Midnight)", function()
            cursor = { "spell", 12, "spell", 10881, 2006 }
            _G.issecretvalue = function(v) return v == "Resurrection" end
            assert.is_nil(ns.Lookups.held())
            _G.issecretvalue = function(v) return v == "spell" end
            assert.is_false(ns.Lookups.isHolding())
            _G.issecretvalue = function(v) return v == RES end
            assert.are.same({ nil, false }, { ns.Lookups.linked(RES) })
        end)
    end)
end)
