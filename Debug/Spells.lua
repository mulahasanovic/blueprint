-- Spell roles for the debug cases. Each role lists candidate spell IDs. The first one the
-- player knows is used, with its name in the client's language, so cases work on a low-level
-- Rogue or Priest without editing. Dev builds only.
local _, ns = ...

local Spells = {}
ns.DebugSpells = Spells

-- Order matters: the first known candidate wins. Rogue first, then Priest.
local ROLES = {
    { key = "harm1", what = "an attack on an enemy target",
      -- Sinister Strike, Smite; Judgment, Crusader Strike (Paladin); then a level 1 of each other class:
      -- Heroic Strike, Fireball, Shadow Bolt, Wrath, Lightning Bolt
      ids = { 1752, 585, 20271, 35395, 78, 133, 686, 5176, 403 } },
    { key = "harm2", what = "a second attack on an enemy target",
      -- Eviscerate (2098 on Forever, from run 2's spellbook; 196819 on retail), Ambush, SW: Pain, Smite
      -- then Hammer of Justice, Crusader Strike
      ids = { 2098, 196819, 8676, 589, 585, 853, 35395 } },
    { key = "self1", what = "a spell with no target",
      -- Crimson Vial, Sprint, Feint, PW: Fortitude, Berserking (Troll racial), Stealth
      -- then Divine Shield, Battle Shout, Battle Stance, Frost Armor, Demon Skin, Holy Light
      ids = { 185311, 2983, 1966, 21562, 20554, 1784, 642, 6673, 2457, 168, 687, 635 } },
    { key = "self2", what = "a different spell with no target",
      -- Sprint, Feint, Crimson Vial, PW: Shield, Flash Heal, Berserking, Stealth
      -- then Flash of Light, Battle Stance, Holy Light
      ids = { 2983, 1966, 185311, 17, 2061, 20554, 1784, 19750, 2457, 635 } },
    { key = "toggle", what = "a spell that toggles off when cast again",
      ids = { 1784 } },                        -- Stealth
}
Spells.ROLES = ROLES

local function isKnown(id)
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        return C_SpellBook.IsSpellKnown(id)
    end
    return IsPlayerSpell and IsPlayerSpell(id)
end

local function nameOf(id)
    if C_Spell and C_Spell.GetSpellName then
        return C_Spell.GetSpellName(id)
    end
    local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(id)
    return info and info.name
end

-- Returns role key -> { id, name, known }. self1 and self2 (and harm1 and harm2) prefer
-- different spells when the player knows more than one.
function Spells.Pick()
    local picks, used = {}, {}
    for _, role in ipairs(ROLES) do
        local choice
        for _, id in ipairs(role.ids) do
            if isKnown(id) and not used[id] then
                choice = { id = id, name = nameOf(id), known = true }
                break
            end
        end
        if not choice then -- fall back to a known spell already used by another role
            for _, id in ipairs(role.ids) do
                if isKnown(id) then
                    choice = { id = id, name = nameOf(id), known = true }
                    break
                end
            end
        end
        if not choice then
            local id = role.ids[1]
            choice = { id = id, name = nameOf(id) or ("spell " .. id), known = false }
        end
        if role.key ~= "toggle" then
            used[choice.id] = true
        end
        picks[role.key] = choice
    end
    return picks
end

-- Replaces {role} with the spell name and {role.id} with its ID.
function Spells.Fill(text, picks)
    if not text then
        return nil
    end
    picks = picks or Spells.Pick()
    return (text:gsub("{(%w+)(%.?i?d?)}", function(key, suffix)
        local p = picks[key]
        if not p then
            return nil
        end
        if suffix == ".id" then
            return tostring(p.id)
        end
        return p.name
    end))
end
