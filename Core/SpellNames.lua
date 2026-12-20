-- The names of every class's spells, in the player's language (#64). The add-on ships only the IDs
-- (ClassSpells.lua); the game has the names and icons, also of spells the character doesn't have (#81).
local _, ns = ...

local SpellNames = {}
ns.SpellNames = SpellNames

local function readable(v)
    return v ~= nil and v ~= "" and not (issecretvalue ~= nil and issecretvalue(v))
end

local shipped -- built on first use: the names don't change while playing
local last -- the answer for the spellbook as it was: { book = "id,id,...", names }

local function className(class)
    local info = C_CreatureInfo and C_CreatureInfo.GetClassInfo and C_CreatureInfo.GetClassInfo(class)
    if info and readable(info.className) then
        return info.className, info.classFile
    end
end

SpellNames.className = className -- class ID → its name in the player's language and its English key ("PRIEST"), or nil

local function build()
    local key = ns.Macro.Typos.key
    local out = { list = {}, index = {}, classNames = {} }
    for class, ids in pairs(ns.ClassSpells) do
        out.classNames[class] = class > 0 and (className(class)) or nil
        for _, id in ipairs(ids) do
            local name = C_Spell.GetSpellName(id)
            if readable(name) then
                local k = key(name)
                local entry = out.index[k]
                if not entry then
                    entry = { name = name, key = k, id = id, icon = C_Spell.GetSpellTexture(id), classes = {} }
                    entry.icon = readable(entry.icon) and entry.icon or nil
                    out.index[k] = entry
                    out.list[#out.list + 1] = entry
                end
                if class > 0 and entry.classes[#entry.classes] ~= class then
                    entry.classes[#entry.classes + 1] = class
                    table.sort(entry.classes)
                end
            end
        end
    end
    return out
end

-- Frees the names, and the letters Typos keeps of them. They're made again when a name isn't found.
function SpellNames.forget()
    shipped, last = nil, nil
end

-- { list, index, classNames, class, meant } for Validator's lookup.names (docs/spec/validator.md). mine: the spellbook,
-- from Lookups.spells(); its spells are marked as the player's own, without what can't be cast.
function SpellNames.all(mine)
    if not (C_Spell and C_Spell.GetSpellName and ns.ClassSpells) then
        return nil
    elseif last and last.mine == mine then
        return last.names
    end
    local castable, ids = {}, {}
    for _, spell in ipairs(mine) do
        if spell.id and not spell.passive and not spell.missing then
            castable[#castable + 1], ids[#ids + 1] = spell, spell.id
        end
    end
    local book = table.concat(ids, ",")
    if last and last.book == book then
        last.mine = mine
        return last.names
    end
    shipped = shipped or build()
    local key = ns.Macro.Typos.key
    local out = { list = {}, index = setmetatable({}, { __index = shipped.index }), classNames = shipped.classNames,
        class = select(3, UnitClass("player")), meant = {} }
    local own = {}
    for _, spell in ipairs(castable) do
        local k = key(spell.name)
        local known = shipped.index[k]
        own[k] = true
        out.index[k] = { name = spell.name, id = spell.id, icon = spell.icon, own = true,
            classes = known and known.classes or {} }
        out.list[#out.list + 1] = out.index[k]
    end
    for _, entry in ipairs(shipped.list) do
        if not own[entry.key] then
            out.list[#out.list + 1] = entry
        end
    end
    last = { book = book, names = out, mine = mine }
    return out
end
