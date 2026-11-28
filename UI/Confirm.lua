-- A small yes/no popup over the main window, styled like Blizzard's (#33, user: Delete should ask
-- like the native macro window does). Our own frame rather than a StaticPopup, so our code stays out
-- of Blizzard's shared dialog frames (taint risk, research #26). Escape or No cancels.
local _, ns = ...
local L = ns.L
ns.UI = ns.UI or {}

local Confirm = {}
ns.UI.Confirm = Confirm

function Confirm.build(parent)
    local dialog = {}
    local ok, f = pcall(CreateFrame, "Frame", nil, parent, "DialogBorderTemplate")
    if not ok then
        f = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
    end
    f:SetSize(340, 110)
    f:SetPoint("CENTER", parent, "CENTER", 0, 60)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:Hide()
    local bg = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetPoint("TOPLEFT", 6, -6)
    bg:SetPoint("BOTTOMRIGHT", -6, 6)
    bg:SetColorTexture(0, 0, 0, 0.9)
    ns.UI.EscapeFirst(f)

    local text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", 20, -20)
    text:SetPoint("TOPRIGHT", -20, -20)
    text:SetJustifyH("CENTER")
    text:SetWordWrap(true)

    local yes = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    yes:SetSize(110, 22)
    yes:SetText(L.UI_YES)
    yes:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -4, 16)
    local no = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    no:SetSize(110, 22)
    no:SetText(L.UI_NO)
    no:SetPoint("BOTTOMLEFT", f, "BOTTOM", 4, 16)
    no:SetScript("OnClick", function() f:Hide() end)
    yes:SetScript("OnClick", function()
        f:Hide()
        if dialog.onYes then
            dialog.onYes()
        end
    end)

    -- Shows message; onYes runs only if the player confirms.
    function dialog.ask(message, onYes)
        dialog.onYes = onYes
        text:SetText(message)
        ns.UI.Sound("IG_MAINMENU_OPEN")
        f:Show()
    end

    function dialog.hide()
        f:Hide()
    end

    return dialog
end
