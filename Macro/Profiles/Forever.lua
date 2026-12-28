-- The WoW: Forever Client profile (docs/spec/profiles.md). Facts come from the in-game runs on #5.
local _, ns = ...
local Macro = ns.Macro

local Profiles = Macro.Profiles or {}
Macro.Profiles = Profiles

Profiles.forever = {
    id = "forever",
    commands = Macro.Commands,
    conditionals = Macro.Conditionals,
    limit = 255,
    facts = {
        unknownConditionTrue = true,    -- run 1
        conditionsCaseSensitive = true, -- run 1
        metaCaseSensitive = true,       -- run 3: #Showtooltip is ignored
        indentSendsChat = true,         -- run 3
        dashLineSkipped = true,         -- run 3
        ranksCount = true,              -- #80: Name(Rank 1) is Rank 1, Name the highest
        resetWorks = true,              -- run 3: reset=3, reset=8, reset=target/combat
        noFlying = true,                -- only flight paths (player report); [flying] is false there too (#24)
    },
}
Profiles.default = Profiles.forever
