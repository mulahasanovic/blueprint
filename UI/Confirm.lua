-- A small yes/no popup over the main window, styled like Blizzard's (#33, user: Delete should ask
-- like the native macro window does). Our own frame rather than a StaticPopup, so our code stays out
-- of Blizzard's shared dialog frames (taint risk, research #26). Escape or No cancels; Enter is Yes,
-- as in the native popup (user: Enter opened chat).
local _, ns = ...
local L = ns.L
ns.UI = ns.UI or {}

local Confirm = {}
ns.UI.Confirm = Confirm

function Confirm.build(parent)
    local dialog = {}
    -- A plain frame of its own size. DialogBorderTemplate pins itself to all four corners of its
    -- parent (found in game: the popup covered the whole window), so it is a child that dresses this
    -- frame, not the frame itself.
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(340, 110)
    f:SetPoint("CENTER", parent, "CENTER", 0, 60)
    f:SetFrameStrata("FULLSCREEN_DIALOG") -- a question is above the icon window too
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:Hide()
    local bg = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetPoint("TOPLEFT", 6, -6)
    bg:SetPoint("BOTTOMRIGHT", -6, 6)
    ns.UI.Theme.fill(bg, "dialog")
    local ok, border = pcall(CreateFrame, "Frame", nil, f, "DialogBorderTemplate")
    if not ok then
        border = CreateFrame("Frame", nil, f, "InsetFrameTemplate")
    end
    border:ClearAllPoints()
    border:SetAllPoints(f)
    -- The text and buttons sit above the border, whose own background would cover them.
    local content = CreateFrame("Frame", nil, f)
    content:SetAllPoints(f)
    content:SetFrameLevel(border:GetFrameLevel() + 1)

    local text = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", 20, -20)
    text:SetPoint("TOPRIGHT", -20, -20)
    text:SetJustifyH("CENTER")
    text:SetWordWrap(true)

    local yes = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    yes:SetSize(110, 22)
    yes:SetText(L.UI_YES)
    yes:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -4, 16)
    local no = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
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

    ns.UI.EscapeFirst(f, { ENTER = function() yes:Click() end })

    -- Shows message; onYes runs only if the player confirms.
    function dialog.ask(message, onYes)
        dialog.onYes = onYes
        text:SetText(message)
        local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
        if focus then
            focus:ClearFocus() -- or Enter would add a line to the code instead of answering
        end
        ns.UI.Sound("IG_MAINMENU_OPEN")
        f:Show()
    end

    function dialog.hide()
        f:Hide()
    end

    return dialog
end
