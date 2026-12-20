-- The player's settings (#62): for now the colour preset. The choice is in ns.db.theme. It can be changed from
-- the window's Colours button and on our page in the game's add-on settings. The button doesn't open that page: the
-- game closes our window when its settings open.
local addonName, ns = ...
local L = ns.L
ns.UI = ns.UI or {}

local Settings = {}
ns.UI.Settings = Settings

local Theme = ns.UI.Theme
local VARIABLE = "BLUEPRINTMACRO_COLOURS" -- how the game finds our setting
local registered = false

local function apply(key)
    key = Theme.use(key)
    if ns.db then
        ns.db.theme = key
    end
end

-- Switches to a preset and remembers it.
function Settings.setColours(key)
    apply(key)
    if registered and _G.Settings.NotifyUpdate then
        _G.Settings.NotifyUpdate(VARIABLE) -- our page may be open
    end
end

local function isCurrent(key)
    return Theme.current == key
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
        for _, preset in ipairs(Theme.PRESETS) do
            menu:CreateRadio(L["COLOURS_" .. preset.key], isCurrent, pick, preset.key)
        end
    end)
end

local function register()
    local Game = _G.Settings
    if not (Game and Game.RegisterVerticalLayoutCategory and Game.RegisterProxySetting) then
        return
    end
    local page = Game.RegisterVerticalLayoutCategory(L.ADDON_TITLE)
    local setting = Game.RegisterProxySetting(page, VARIABLE, Game.VarType.String, L.UI_COLOURS, Theme.DEFAULT,
        function() return Theme.current end, apply)
    Game.CreateDropdown(page, setting, function()
        local options = Game.CreateControlTextContainer()
        for _, preset in ipairs(Theme.PRESETS) do
            options:Add(preset.key, L["COLOURS_" .. preset.key], L["COLOURS_" .. preset.key .. "_ABOUT"])
        end
        return options:GetData()
    end, L.UI_COLOURS_TIP)
    Game.RegisterAddOnCategory(page)
    registered = true
end

local function onLoaded(event, name)
    if name == addonName then
        ns.Off(event, onLoaded)
        Theme.use(ns.db and ns.db.theme) -- an unknown one isn't written back: a newer version may know it
        register()
    end
end
ns.On("ADDON_LOADED", onLoaded)
