local addonName, ns = ...
local L = ns.L

-- SavedVariables schema. Bump CURRENT and add migrations[CURRENT] for every change.
local CURRENT = 1

local migrations = {
    [1] = function(db)
        db.debug = db.debug or { results = {} }
    end,
}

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

ns.On("ADDON_LOADED", function(_, name)
    if name ~= addonName then
        return
    end
    BlueprintMacroDB = BlueprintMacroDB or {}
    if not migrate(BlueprintMacroDB) then
        ns.Print(L.DB_NEWER)
    end
    ns.db = BlueprintMacroDB
end)
