-- Which game we're in decides the rules (docs/spec/profiles.md). Loads right after the profiles, before anything
-- reads a macro.
local _, ns = ...

local Profiles = ns.Macro.Profiles
Profiles.default = Profiles.forProject(WOW_PROJECT_ID)

-- Which spell lists and ready-made macros load (Core/ClassSpells*.lua, Core/Examples*.lua). Retail's only on retail
-- itself: a game we don't know yet is an older one, whose spells are closer to Forever's.
ns.spellSet = WOW_PROJECT_ID == Profiles.retail.project and "retail" or "forever"
