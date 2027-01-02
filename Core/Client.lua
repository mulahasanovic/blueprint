-- Which game we're in decides the rules (docs/spec/profiles.md). Loads right after the profiles, before anything
-- reads a macro.
local _, ns = ...

local Profiles = ns.Macro.Profiles
Profiles.default = Profiles.forProject(WOW_PROJECT_ID)

-- Which spell list and ready-made macros load (Core/ClassSpells*.lua, Core/Examples*.lua): those of the game we're in.
-- One we don't know gets Forever's, not retail's as for the rules: it's an older game, so its spells are closer.
ns.spellSet = WOW_PROJECT_ID == Profiles.default.project and Profiles.default.id or "forever"
