-- Our entry in the add-on compartment, the game's add-on menu by the minimap (#46). Registered at
-- runtime: the TOC's AddonCompartmentFunc would need a global function (addon-patterns.md, rule 14).
local addonName, ns = ...
local L = ns.L

if AddonCompartmentFrame and AddonCompartmentFrame.RegisterAddon then
    AddonCompartmentFrame:RegisterAddon({
        text = L.ADDON_TITLE,
        icon = C_AddOns.GetAddOnMetadata(addonName, "IconTexture"),
        func = function()
            ns.UI.Toggle()
        end,
        funcOnEnter = function(button)
            GameTooltip:SetOwner(button, "ANCHOR_LEFT")
            GameTooltip:SetText(L.ADDON_TITLE)
            GameTooltip:AddLine(L.COMPARTMENT_HINT, 1, 1, 1)
            GameTooltip:Show()
        end,
        funcOnLeave = function()
            GameTooltip:Hide()
        end,
    })
end
