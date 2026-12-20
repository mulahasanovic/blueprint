-- The player's settings (#62): for now the colour preset. The choice is in ns.db.theme: a preset, or AUTO, which
-- follows the game's own colour-blind settings. It can be changed from
-- the window's Colours button and on our page in the game's add-on settings. The button doesn't open that page: the
-- game closes our window when its settings open.
local addonName, ns = ...
local L = ns.L
ns.UI = ns.UI or {}

local Settings = {}
ns.UI.Settings = Settings

local Theme = ns.UI.Theme
local VARIABLE = "BLUEPRINTMACRO_COLOURS" -- how the game finds our setting
local AUTO = "auto"
local registered = false

-- The game's settings under Accessibility: the colorblind mode, on or off, and the filter over the whole screen:
-- none, red (protanopia), green (deuteranopia) or blue (tritanopia).
local MODE, FILTER = "colorblindMode", "colorblindSimulator"
local FILTER_BLUE = "3"

-- Whether "distinct" helps. It's made for red and green; for blue, Blizzard's colours are further apart.
local function usesColourBlind()
    local filter = C_CVar and C_CVar.GetCVar(FILTER) or "0"
    if filter ~= "0" then
        return filter ~= FILTER_BLUE
    end
    return C_CVar ~= nil and C_CVar.GetCVar(MODE) == "1"
end

-- The choice, as it's shown: one we don't know (from a newer version) counts as automatic.
local function chosen()
    local saved = ns.db and ns.db.theme
    return saved and Theme.has(saved) and saved or AUTO
end

local function paint()
    local choice = chosen()
    if choice == AUTO then
        choice = usesColourBlind() and "distinct" or Theme.DEFAULT
    end
    Theme.use(choice)
end

local function apply(key)
    if ns.db then
        ns.db.theme = key
    end
    paint()
end

-- The choices, in the order they're offered.
local function choices()
    local keys = { AUTO }
    for i, preset in ipairs(Theme.PRESETS) do keys[i + 1] = preset.key end
    return keys
end

-- Switches to a preset and remembers it.
function Settings.setColours(key)
    apply(key)
    if registered and _G.Settings.NotifyUpdate then
        _G.Settings.NotifyUpdate(VARIABLE) -- our page may be open
    end
end

local function isCurrent(key)
    return chosen() == key
end

-- A choice in the menu, which stays open to try another.
local function pick(key)
    Settings.setColours(key)
    return MenuResponse and MenuResponse.Refresh
end

-- The menu of the Colours button.
function Settings.menu(owner)
    MenuUtil.CreateContextMenu(owner, function(_, menu)
        menu:CreateTitle(L.UI_COLOURS)
        for _, key in ipairs(choices()) do
            menu:CreateRadio(L["COLOURS_" .. key], isCurrent, pick, key)
        end
    end)
end

local function register()
    local Game = _G.Settings
    if not (Game and Game.RegisterVerticalLayoutCategory and Game.RegisterProxySetting) then
        return
    end
    local page = Game.RegisterVerticalLayoutCategory(L.ADDON_TITLE)
    local setting = Game.RegisterProxySetting(page, VARIABLE, Game.VarType.String, L.UI_COLOURS, AUTO, chosen, apply)
    Game.CreateDropdown(page, setting, function()
        local options = Game.CreateControlTextContainer()
        for _, key in ipairs(choices()) do
            options:Add(key, L["COLOURS_" .. key], L["COLOURS_" .. key .. "_ABOUT"])
        end
        return options:GetData()
    end, L.UI_COLOURS_TIP)
    Game.RegisterAddOnCategory(page)
    registered = true
end

local function onLoaded(event, name)
    if name == addonName then
        ns.Off(event, onLoaded)
        paint() -- an unknown choice isn't written back: a newer version may know it
        register()
    end
end
ns.On("ADDON_LOADED", onLoaded)

ns.On("CVAR_UPDATE", function(_, name)
    name = type(name) == "string" and name:lower()
    if name == MODE:lower() or name == FILTER:lower() then
        paint()
    end
end)
