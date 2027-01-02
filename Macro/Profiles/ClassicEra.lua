-- The Classic Era Client profile, for Hardcore and Season of Discovery too (docs/spec/profiles.md). Facts come from
-- the in-game runs of 2027-01-01 and -02 (1.15.9, #108). A fact that isn't listed wasn't checked there.
local _, ns = ...
local Macro = ns.Macro

Macro.Profiles.classicEra = {
    id = "classicEra",
    project = 2, -- WOW_PROJECT_CLASSIC
    commands = Macro.Commands.without({ "abandon", "loadoutindex", "loadoutname", "outfit", "pingitem", "pingspell",
        "specindex", "specname" }),
    -- True outdoors and indoors, in a game without flying: it doesn't know them.
    conditionals = Macro.Conditionals.without({ "flyable", "advflyable" }),
    -- What came to the game later: flying (2.0), vehicles (3.0), the extra button (4.3), override bars, pet battles and
    -- specializations (5.0), PvP talents (7.0), skyriding (10.0) and housing (12.0).
    absent = { flying = true, flyable = true, advflyable = true, vehicleui = true, unithasvehicleui = true,
        canexitvehicle = true, extrabar = true, overridebar = true, petbattle = true, spec = true, pvpcombat = true,
        house = true },
    limit = 255,
    facts = {
        unknownConditionTrue = true,
        conditionsCaseSensitive = true,
        noFlying = true, -- it came with 2.0; [flying] is known, and false
        noFocus = true, -- it came with 2.0 too; /focus does nothing
    },
}
