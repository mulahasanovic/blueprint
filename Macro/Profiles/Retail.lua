-- The retail Client profile (docs/spec/profiles.md). Facts come from the in-game run of 2027-01-01 (12.1.7, #107).
-- A fact that isn't listed wasn't checked there: the rules then do what they do on Forever.
local _, ns = ...
local Macro = ns.Macro

Macro.Profiles.retail = {
    id = "retail",
    project = 1, -- WOW_PROJECT_MAINLINE
    commands = Macro.Commands,
    conditionals = Macro.Conditionals,
    limit = 255,
    facts = {
        unknownConditionTrue = true,
        conditionsCaseSensitive = true,
        noRanks = true, -- Name(Rank 1) is never found
    },
}
