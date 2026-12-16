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

-- name → { id, known, icon } or nil
function Lookups.spell(name)
    if not (C_Spell and C_Spell.GetSpellInfo) then
        return nil
    end
    local info = C_Spell.GetSpellInfo(name)
    if not info or isSecret(info.spellID) or isSecret(info.iconID) then
        return nil
    end
    return { id = info.spellID, known = spellKnown(info.spellID), icon = info.iconID }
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

-- Every spell in your spellbook, in its order and once per name: { name, icon, id, passive }. The icon
-- picker and the graph's spell search share it (#68).
function Lookups.spells()
    local out, seen = {}, {}
    local book = C_SpellBook
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
    if not (book and book.GetNumSpellBookSkillLines and book.GetSpellBookSkillLineInfo
        and book.GetSpellBookItemInfo and bank) then
        return out
    end
    for line = 1, book.GetNumSpellBookSkillLines() do
        local info = book.GetSpellBookSkillLineInfo(line)
        for i = 1, (info and info.numSpellBookItems or 0) do
            local item = book.GetSpellBookItemInfo(info.itemIndexOffset + i, bank) or {}
            local name, icon, id, passive = item.name, item.iconID, item.spellID, item.isPassive
            local secret = isSecret(name) or isSecret(icon) or isSecret(id) or isSecret(passive)
            if not secret and name and icon and not seen[name] then
                seen[name] = true
                out[#out + 1] = { name = name, icon = icon, id = id, passive = passive == true }
            end
        end
    end
    return out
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
