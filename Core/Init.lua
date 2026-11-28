local addonName, ns = ...
local L = ns.L

ns.name = addonName

local rawVersion = C_AddOns.GetAddOnMetadata(addonName, "Version")
-- An unpackaged checkout still has the packager's placeholder.
ns.version = (rawVersion and not rawVersion:find("^@")) and rawVersion or "dev"

function ns.Print(fmt, ...)
    local text = select("#", ...) > 0 and fmt:format(...) or fmt
    print("|cff4fa3ff" .. L.ADDON_TITLE .. "|r: " .. text)
end

-- Internal errors: to the error handler (BugSack or the default dialog), never to chat.
function ns.Error(msg)
    geterrorhandler()(L.ADDON_TITLE .. ": " .. tostring(msg))
end
