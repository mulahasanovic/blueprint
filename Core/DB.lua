local addonName, ns = ...
local L = ns.L

-- SavedVariables schema. Bump CURRENT and add migrations[CURRENT] for every change.
-- Migrations restructure old data and never read DEFAULTS; defaults fill missing keys afterwards,
-- so a new default reaches every user (CLAUDE.md → SavedVariables).
local CURRENT = 3

local migrations = {
    [1] = function(db)
        db.debug = db.debug or { results = {} }
    end,
    -- 2 (#34): drafts per character and window settings. Both are new keys, which the defaults add;
    -- nothing old needs reshaping.
    [2] = function() end,
    -- 3 (#62): the colour preset, a new key.
    [3] = function() end,
}

local DEFAULTS = {
    drafts = {}, -- ["Name-Realm"] = { text, open = { tab, name }, icon }
    window = {}, -- point, x, y, panes, advanced (nil: Simple)
    theme = "auto", -- the colours: a preset from UI/Theme.lua, or "auto" (UI/Settings.lua)
}

-- Fills keys that are missing (recursively for tables), never overwriting saved values.
local function applyDefaults(db, defaults)
    for key, value in pairs(defaults) do
        if db[key] == nil then
            if type(value) == "table" then
                db[key] = {}
                applyDefaults(db[key], value)
            else
                db[key] = value
            end
        elseif type(value) == "table" and type(db[key]) == "table" then
            applyDefaults(db[key], value)
        end
    end
end

ns.SCHEMA_VERSION = CURRENT

local function migrate(db)
    local from = db.schemaVersion or 0
    if from > CURRENT then
        return false
    end
    for version = from + 1, CURRENT do
        migrations[version](db)
        db.schemaVersion = version
    end
    return true
end

local function onLoaded(event, name)
    if name ~= addonName then
        return
    end
    ns.Off(event, onLoaded)
    BlueprintMacroDB = BlueprintMacroDB or {}
    if not migrate(BlueprintMacroDB) then
        ns.Print(L.DB_NEWER)
    else
        applyDefaults(BlueprintMacroDB, DEFAULTS)
    end
    ns.db = BlueprintMacroDB
end

ns.On("ADDON_LOADED", onLoaded)
