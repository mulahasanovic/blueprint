std = "lua51"
max_line_length = 120
codes = true
exclude_files = { "Libs/", ".release/", ".lua/", ".luarocks/", ".install/", ".claude/", "tests/data/" }

-- Written by the add-on.
globals = {
    "BlueprintMacroDB",
    "BlueprintMacroFrame", -- the main window's name, for UISpecialFrames (CLAUDE.md → Conventions)
    UISpecialFrames = { other_fields = true },
    "SLASH_BLUEPRINTMACRO1",
    "SLASH_BLUEPRINTMACRO2",
    "SLASH_BLUEPRINTPAYED1", -- the /payed easter egg
    SlashCmdList = { other_fields = true },
}

-- WoW API used so far. Add to this list as the code grows.
read_globals = {
    "_G",
    "AddonCompartmentFrame",
    "C_AddOns",
    "C_AddOnProfiler",
    "GetAddOnMemoryUsage",
    "UpdateAddOnMemoryUsage",
    "C_CreatureInfo",
    "GetClassAtlas",
    "C_Timer",
    "ChatFrameUtil",
    "ClearCursor",
    "FocusUnit",
    "GetCursorInfo",
    "hooksecurefunc",
    "GameTooltip",
    "GetTime",
    "PanelTemplates_DeselectTab",
    "PanelTemplates_SelectTab",
    "PanelTemplates_TabResize",
    "C_Item",
    "C_Spell",
    "C_SpellBook",
    "ChatFontNormal",
    "Constants",
    "CreateFrame",
    "RequestTimePlayed",
    "GetCurrentKeyBoardFocus",
    "CreateColor",
    "CreateMacro",
    "DeleteMacro",
    "EditMacro",
    "Enum",
    "GetBuildInfo",
    "GetClassInfo", "GetCursorPosition", "GetNumClasses",
    "GetLocale",
    "GetPhysicalScreenSize",
    "GetMacroBody",
    "GetMacroIndexByName",
    "GetMacroInfo",
    "GetNumMacros",
    "GetNumSpellTabs", "GetSpellTabInfo", "GetSpellBookItemInfo", "GetSpellBookItemName", -- Classic Era
    "GetSpellBookItemTexture", "IsPassiveSpell",
    "GetRealmName",
    "ButtonFrameTemplate_HidePortrait",
    "InCombatLockdown",
    "IsInInstance",
    "IsAltKeyDown",
    "IsControlKeyDown",
    "IsMouseButtonDown",
    "IsPlayerSpell",
    "IsShiftKeyDown",
    "MAX_ACCOUNT_MACROS",
    "MAX_CHARACTER_MACROS",
    "PickupMacro",
    "SOUNDKIT",
    "MenuUtil",
    "C_CVar",
    "MenuResponse",
    "PlaySound",
    "SecureCmdOptionParse",
    "UIParent",
    "UnitClass",
    "UnitExists",
    "UnitLevel",
    "UnitName",
    "geterrorhandler",
    "securecallfunction",
    "WOW_PROJECT_CAMELOT",
    "WOW_PROJECT_ID",
    "WOW_PROJECT_MAINLINE",
    "issecretvalue",
    "strlenutf8",
    "time",
}

-- Macro/ must stay pure Lua 5.1: no WoW globals at all.
files["Macro/"] = { read_globals = {} }
files["Model/"] = { read_globals = {} }

-- The WoW stub (tests/helpers/wow.lua) sets WoW globals on purpose, inside insulate blocks.
files["tests/"] = { std = "+busted", ignore = { "122" } }
-- Player-facing strings read better unbroken.
files["Locales/"] = { max_line_length = false }
-- Long `exercises` descriptions copied from the corpus.
files["tests/fixtures/index.lua"] = { max_line_length = false }
