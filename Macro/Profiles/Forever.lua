-- The WoW: Forever Client profile (docs/spec/profiles.md). Facts come from the in-game runs on #5.
local _, ns = ...
local Macro = ns.Macro

local Profiles = Macro.Profiles or {}
Macro.Profiles = Profiles

-- The profile of the game with this WOW_PROJECT_ID. Retail's for one we don't know: it has everything and says
-- nothing special.
function Profiles.forProject(project)
    for _, profile in pairs(Profiles) do
        if type(profile) == "table" and project ~= nil and profile.project == project then
            return profile
        end
    end
    return Profiles.retail
end

-- Can this conditional never be true in the profile's game?
function Profiles.neverTrue(profile, name)
    return profile.facts ~= nil and profile.facts.noFlying == true
        and Macro.Conditionals.NEEDS_FLYING[name] == true and profile.conditionals.lookup(name) ~= nil
end

-- Is this conditional worth offering in the profile's game? absent lists those about something the game doesn't have:
-- the client may still know the condition (Classic Era knows [house]), or take it for an unknown one, always true.
function Profiles.offers(profile, name)
    return profile.conditionals.lookup(name) ~= nil and not Profiles.neverTrue(profile, name)
        and not (profile.absent and profile.absent[name])
end

-- Can this unit never be there in the profile's game? "focus", and what comes from it, such as "focustarget". A
-- player's name can start with it too.
function Profiles.noUnit(profile, unit)
    local rest = unit:lower():match("^focus(.*)$")
    return profile.facts ~= nil and profile.facts.noFocus == true and rest ~= nil
        and rest:gsub("target", ""):gsub("pet", "") == ""
end

-- Does this command do nothing in the profile's game? The client knows it all the same.
function Profiles.noEffect(profile, name)
    return profile.facts ~= nil and profile.facts.noFocus == true and Macro.Commands.NEEDS_FOCUS[name] == true
end

Profiles.forever = {
    id = "forever",
    project = 18, -- WOW_PROJECT_CAMELOT
    commands = Macro.Commands,
    conditionals = Macro.Conditionals,
    -- Not in the game (player). Specializations exist, but [spec] probably has nothing to tell apart: take it out of
    -- this list if it turns out to work.
    absent = { house = true, petbattle = true, vehicleui = true, unithasvehicleui = true, canexitvehicle = true,
        spec = true },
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
Profiles.default = Profiles.forever -- until Core/Client.lua picks the one of the game
