-- Which game we're in decides the rules (docs/spec/profiles.md). Loads right after the profiles, before anything
-- reads a macro.
local _, ns = ...

local Profiles = ns.Macro.Profiles
Profiles.default = Profiles.forProject(WOW_PROJECT_ID)
