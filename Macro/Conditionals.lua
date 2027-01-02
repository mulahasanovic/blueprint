-- Every macro conditional on the 12.x / Forever client, as data. From research #2
-- (docs/research/conditionals-12x.md). All of them accept the "no" prefix; the Parser splits it.
--
-- Fields:
--   name      canonical name (house style, docs/spec/round-trip.md)
--   aliases   other spellings the client accepts
--   args      "none", "optional" or "required"; arguments are /-separated alternatives
--   argKind   what an argument is (absent when args = "none")
--   about     "unit" (tests the Target override, default @target), "player" (always you) or
--             "ui" (interface or input state)
--   category  grouping for the side panel
local _, ns = ...
ns.Macro = ns.Macro or {}

local Conditionals = {}
ns.Macro.Conditionals = Conditionals

local ALL = {}
Conditionals.ALL = ALL

local function add(about, category, name, args, argKind, aliases)
    ALL[#ALL + 1] = {
        name = name,
        aliases = aliases or {},
        args = args,
        argKind = argKind,
        about = about,
        category = category,
    }
end

-- About the unit (the Target override, or your target).
add("unit", "unit", "exists", "none")
add("unit", "unit", "help", "none")
add("unit", "unit", "harm", "none")
add("unit", "unit", "dead", "none")
add("unit", "unit", "party", "none")
add("unit", "unit", "raid", "none")
add("unit", "unit", "unithasvehicleui", "none")

-- About you.
add("player", "state", "advflyable", "none")
add("player", "state", "canexitvehicle", "none")
add("player", "state", "channeling", "optional", "spell")
add("player", "state", "combat", "none")
add("player", "equipment", "equipped", "required", "itemType", { "worn" })
add("player", "state", "flyable", "none")
add("player", "state", "flying", "none")
add("player", "form", "form", "optional", "number", { "stance" })
add("player", "group", "group", "optional", "group")
add("player", "state", "indoors", "none")
add("player", "state", "outdoors", "none")
add("player", "state", "known", "required", "spellOrId")
add("player", "state", "mounted", "none")
add("player", "state", "pet", "optional", "pet")
add("player", "state", "petbattle", "none")
add("player", "state", "pvpcombat", "none")
add("player", "state", "resting", "none")
add("player", "state", "spec", "required", "number")
add("player", "state", "stealth", "none")
add("player", "state", "swimming", "none")

-- About the interface or input.
add("ui", "other", "actionbar", "required", "number", { "bar" })
add("ui", "other", "bonusbar", "optional", "number")
add("ui", "modifier", "button", "required", "button", { "btn" })
add("ui", "other", "cursor", "none")
add("ui", "other", "extrabar", "none")
add("ui", "modifier", "mod", "optional", "modifier", { "modifier" })
add("ui", "other", "overridebar", "none")
add("ui", "other", "possessbar", "none")
add("ui", "other", "shapeshift", "none")
add("ui", "other", "vehicleui", "none")
add("ui", "other", "house", "optional", "house")

-- Conditionals the client no longer knows. Old guides still use them; they count as unknown.
Conditionals.REMOVED = {
    talent = { removed = "10.0.0", suggest = "known" },
}

-- The ones that need a client with flying (profile fact noFlying).
Conditionals.NEEDS_FLYING = { flyable = true, advflyable = true, flying = true }

-- Gives a table with a list ALL its lookup.
local function indexed(conditionals)
    local index = {}
    for _, entry in ipairs(conditionals.ALL) do
        index[entry.name] = entry
        for _, alias in ipairs(entry.aliases) do
            index[alias] = entry
        end
    end

    -- Finds a current conditional by name or alias. Case-sensitive, like the client (in-game run 1).
    -- The name must not carry its "no" prefix. Returns the entry or nil.
    function conditionals.lookup(name)
        return index[name]
    end
    return conditionals
end
indexed(Conditionals)

-- The same conditionals without the ones named, for a client that doesn't know them (Profiles/). ELSEWHERE has those:
-- real in another game, and always true in this one.
function Conditionals.without(names)
    local left, gone = {}, {}
    for _, name in ipairs(names) do
        gone[name] = true
    end
    for _, entry in ipairs(ALL) do
        if not gone[entry.name] then
            left[#left + 1] = entry
        end
    end
    return indexed({ ALL = left, REMOVED = Conditionals.REMOVED, ELSEWHERE = gone })
end
