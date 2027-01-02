-- The Validator's spell and item lookups, backed by the game (docs/spec/validator.md → API).
-- Name lookups only find your own spells (in-game run 3), so an unknown name may be a typo or
-- another class's spell. The window re-explains while you type, even in combat, so any secret
-- value (Midnight) counts as "not found" instead of being compared or stored.
local _, ns = ...

local Lookups = {}
ns.Lookups = Lookups

local function isSecret(v)
    return issecretvalue ~= nil and v ~= nil and issecretvalue(v)
end

local function spellKnown(id)
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        return C_SpellBook.IsSpellKnown(id) == true
    end
    return IsPlayerSpell ~= nil and IsPlayerSpell(id) == true
end

-- Who a spell is for: "friend", "enemy", or nil when the game doesn't clearly say; the second result is true when
-- that's because of a secret value. Only for spells with a range: the answers are wrong for some without, such as
-- Fade and Psychic Scream (#80). Spells that go to your pet or a place on the ground, whatever your target is, have
-- no side either. They're listed by one ID each and compared by name, so every rank counts.
local ELSEWHERE = { 136, 755, -- Mend Pet, Health Funnel
    10, 2120, 5740, 1510, 1543, 16914, 1725, -- Blizzard, Flamestrike, Rain of Fire, Volley, Flare, Hurricane, Distract
    -- Retail: Blizzard, Healing Rain, Earthquake, Death and Decay, Anti-Magic Zone, Freezing Trap, Tar Trap,
    -- Mass Dispel
    190356, 73920, 61882, 43265, 51052, 187650, 187698, 32375,
    6544, 30283, 192058, 116844, 102793, 357210, 113724 } -- Heroic Leap, Shadowfury, Capacitor Totem, Ring of Peace,
    -- Ursol's Vortex, Deep Breath, Ring of Frost
local elsewhere

local function goesElsewhere(id)
    if not C_Spell.GetSpellName then
        return false
    end
    local names = elsewhere
    if not names then
        local all = true
        names = {}
        for _, e in ipairs(ELSEWHERE) do
            local name = C_Spell.GetSpellName(e)
            if name ~= nil and not isSecret(name) then
                names[name] = true
            elseif name ~= nil or not C_Spell.DoesSpellExist or C_Spell.DoesSpellExist(e) then
                all = false -- ask again next time; a spell this game doesn't have never gets a name
            end
        end
        elsewhere = all and names or nil
    end
    local name = C_Spell.GetSpellName(id)
    return name ~= nil and not isSecret(name) and names[name] == true
end

local function sideOf(id)
    local S = C_Spell
    if not (id and S and S.IsSpellHelpful and S.IsSpellHarmful and S.SpellHasRange) then
        return nil, false
    end
    local range, helpful, harmful = S.SpellHasRange(id), S.IsSpellHelpful(id), S.IsSpellHarmful(id)
    if isSecret(range) or isSecret(helpful) or isSecret(harmful) then
        return nil, true
    elseif not range or (helpful == true) == (harmful == true) or goesElsewhere(id) then
        return nil, false
    end
    return helpful and "friend" or "enemy", false
end

-- name → { id, known, icon, side } or nil
function Lookups.spell(name)
    if not (C_Spell and C_Spell.GetSpellInfo) then
        return nil
    end
    local info = C_Spell.GetSpellInfo(name)
    if not info or isSecret(info.spellID) or isSecret(info.iconID) then
        return nil
    end
    return { id = info.spellID, known = spellKnown(info.spellID), icon = info.iconID,
        side = (sideOf(info.spellID)) }
end

-- "Name" or "item:123" → { id, icon } or nil. Item data can be uncached, so nil isn't final.
function Lookups.item(text)
    if not (C_Item and C_Item.GetItemInfoInstant) then
        return nil
    end
    local id, _, _, _, icon = C_Item.GetItemInfoInstant(text)
    if not id or isSecret(id) or isSecret(icon) then
        return nil
    end
    return { id = id, icon = icon }
end

-- Is a spellbook item a spell you can cast now? The book also lists ones you'll learn later, and those of a
-- specialization you don't have on.
local function learned(item)
    local types = Enum and Enum.SpellBookItemType
    return not (types and item.itemType == types.FutureSpell or item.isOffSpec)
end

-- The items of your spellbook in its order, as C_SpellBook.GetSpellBookItemInfo gives them.
local function bookItems()
    local out, book = {}, C_SpellBook
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
    if book and book.GetNumSpellBookSkillLines and book.GetSpellBookSkillLineInfo and book.GetSpellBookItemInfo
        and bank then
        for line = 1, book.GetNumSpellBookSkillLines() do
            local info = book.GetSpellBookSkillLineInfo(line)
            for i = 1, (info and info.numSpellBookItems or 0) do
                out[#out + 1] = book.GetSpellBookItemInfo(info.itemIndexOffset + i, bank) or {}
            end
        end
    elseif GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemName then -- Classic Era
        local types = Enum and Enum.SpellBookItemType or {}
        for tab = 1, GetNumSpellTabs() do
            local _, _, offset, count = GetSpellTabInfo(tab)
            for slot = (offset or 0) + 1, (offset or 0) + (count or 0) do
                local name, _, id = GetSpellBookItemName(slot, "spell")
                out[#out + 1] = { name = name, spellID = id, iconID = GetSpellBookItemTexture(slot, "spell"),
                    isPassive = IsPassiveSpell(slot, "spell"),
                    itemType = GetSpellBookItemInfo(slot, "spell") == "FUTURESPELL" and types.FutureSpell or nil }
            end
        end
    end
    return out
end

-- Every spell in your spellbook, in its order and once per name: { name, icon, id, passive, missing, side }.
-- missing: true when you can't cast it now; side: "friend", "enemy" or nil. id is nil for something else in the
-- book, such as a flyout. The icon picker and the graph's spell search share it (#68), so don't change the list.
-- It's read once and kept until the game says the spellbook changed: a name being typed asks for it at every
-- letter (#88).
local kept
for _, event in ipairs({ "SPELLS_CHANGED", "PLAYER_SPECIALIZATION_CHANGED", "LEARNED_SPELL_IN_SKILL_LINE" }) do
    ns.On(event, function() kept = nil end)
end

-- Reads the spellbook again the next time (for the debug case perf.cost).
function Lookups.forget()
    kept = nil
end

function Lookups.spells()
    if kept then
        return kept
    end
    local out, seen, complete = {}, {}, true
    for _, item in ipairs(bookItems()) do
        local name, icon, id, passive = item.name, item.iconID, item.spellID, item.isPassive
        local secret = isSecret(name) or isSecret(icon) or isSecret(id) or isSecret(passive)
        complete = complete and not secret
        if not secret and name and icon and not seen[name] then
            seen[name] = true
            local side, unreadable = sideOf(id)
            complete = complete and not unreadable
            out[#out + 1] = { name = name, icon = icon, id = id, passive = passive == true,
                missing = not learned(item) or nil, side = side }
        end
    end
    kept = complete and out[1] and out or nil -- a secret value may be readable later
    return out
end

-- What the Validator checks unknown names against: the spells of every class, with yours marked.
function Lookups.names()
    return ns.SpellNames.all(Lookups.spells())
end

-- icon → "Spell / Other spell" for every spell in your spellbook, so the icon picker can search
-- icons by spell name (most icons have no name of their own, #38).
function Lookups.spellbookIcons()
    local out = {}
    for _, spell in ipairs(Lookups.spells()) do
        local names = out[spell.icon]
        out[spell.icon] = names and (names .. " / " .. spell.name) or spell.name
    end
    return out
end

-- A value the add-on may look at: there, not empty and not secret.
local function readable(v)
    return v ~= nil and not isSecret(v) and v ~= ""
end

-- The name and the icon of any spell, yours or not, from its ID; nil when the game doesn't have it yet.
function Lookups.nameOf(id)
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
    return readable(name) and name or nil
end

function Lookups.iconOf(id)
    local icon = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)
    return readable(icon) and icon or nil
end

---------------------------------------------------------------- dropped or Shift-clicked (#50)

-- The rank is kept, as in Blizzard's macro window; so is other small text: Berserking(Racial) casts (#80).
local function spellEntry(id)
    local name = C_Spell.GetSpellName(id)
    if not readable(name) then
        return nil
    end
    local passive = C_Spell.IsSpellPassive and C_Spell.IsSpellPassive(id)
    if not isSecret(passive) and passive then
        return { name = name, passive = true }
    end
    local small = C_Spell.GetSpellSubtext(id)
    local loaded = not C_Spell.IsSpellDataCached or C_Spell.IsSpellDataCached(id)
    if small == nil or isSecret(small) or isSecret(loaded) or (small == "" and not loaded) then
        return nil -- without its rank it would be another spell
    end
    return { name = small ~= "" and name .. "(" .. small .. ")" or name, command = "/cast" }
end

-- /use for an item that does something, /equip for one that doesn't.
local function itemEntry(item)
    local name = C_Item.GetItemInfo(item)
    if not readable(name) then
        return nil
    end
    return { name = name, command = C_Item.GetItemSpell(item) ~= nil and "/use" or "/equip" }
end

-- Is a spell or item on the cursor?
function Lookups.isHolding()
    local kind = GetCursorInfo()
    return not isSecret(kind) and (kind == "spell" or kind == "petaction" or kind == "item")
end

-- The spell or item on the cursor, as { name, command } or { name, passive = true }. Nil when the game
-- doesn't give its name.
function Lookups.held()
    local kind, id, link, spellID = GetCursorInfo()
    if isSecret(kind) then
        return nil
    elseif kind == "spell" and readable(spellID) then
        return spellEntry(spellID)
    elseif kind == "petaction" and readable(id) then -- a pet's spell: Blizzard_ClickBindingUI reads it so
        return spellEntry(id)
    elseif kind == "item" and readable(id) then
        return itemEntry(readable(link) and link or id)
    end
end

-- The same for a chat link. The second result is false when it's a link to something else.
function Lookups.linked(link)
    if not readable(link) then
        return nil, false
    end
    local spell, item = link:match("|Hspell:(%d+)"), link:match("|H(item:[^|]+)|h")
    if spell then
        return spellEntry(tonumber(spell)), true
    elseif item then
        return itemEntry(item), true
    end
    local profession = link:match("|Htrade:[^|]*|h%[(.-)%]|h") -- what the spellbook sends for Cooking
    if profession then
        return { name = profession, command = "/cast" }, true
    end
    return nil, false
end
