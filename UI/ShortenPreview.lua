-- Shorten with a preview (#31, docs/spec/round-trip.md): before and after side by side with their
-- character counts. Nothing changes until "Use shortened text". Same meaning, fewer characters.
local _, ns = ...
local L = ns.L
ns.UI = ns.UI or {}

local ShortenPreview = {}
ns.UI.ShortenPreview = ShortenPreview

-- parent: the main window. onUse(text) replaces the code box's text.
function ShortenPreview.build(parent, onUse)
    local preview = {}

    local panel = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
    panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 6, -24)
    panel:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -6, 6)
    panel:SetFrameStrata("DIALOG")
    panel:SetToplevel(true)
    panel:EnableMouse(true)
    panel:Hide()
    ns.UI.EscapeFirst(panel)
    local bg = panel:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetAllPoints()
    ns.UI.Theme.fill(bg, "panel")
    ns.UI.Theme.pane(panel)

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -10)
    local note = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    note:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    note:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
    note:SetJustifyH("LEFT")

    local function textBox(label, anchor)
        local header = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        header:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -10)
        local box = CreateFrame("Frame", nil, panel, "InsetFrameTemplate")
        box:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -4)
        box:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
        box:SetHeight(200)
        local scroll = ns.UI.ScrollFrame(box)
        scroll:SetPoint("TOPLEFT", 6, -6)
        scroll:SetPoint("BOTTOMRIGHT", -28, 6)
        ns.UI.AutoHideScrollBar(scroll)
        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(1, 1)
        local text = child:CreateFontString(nil, "OVERLAY", "ChatFontNormal")
        text:SetPoint("TOPLEFT", 2, -2)
        text:SetJustifyH("LEFT")
        text:SetJustifyV("TOP")
        scroll:SetScrollChild(child)
        scroll:SetScript("OnSizeChanged", function(_, w)
            child:SetWidth(w)
            text:SetWidth(w - 6)
            child:SetHeight(text:GetStringHeight() + 6)
        end)
        header:SetText(label)
        return header, box, text, child
    end
    local beforeHeader, beforeBox, beforeText, beforeChild = textBox(L.UI_SHORTEN_BEFORE, note)
    local afterHeader, _, afterText, afterChild = textBox(L.UI_SHORTEN_AFTER, beforeBox)

    local use = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    use:SetText(L.UI_SHORTEN_USE)
    use:SetSize(math.max(140, use:GetTextWidth() + 30), 22)
    use:SetPoint("BOTTOMRIGHT", -10, 10)
    local cancel = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    cancel:SetText(L.UI_ICON_CANCEL)
    cancel:SetSize(90, 22)
    cancel:SetPoint("RIGHT", use, "LEFT", -6, 0)
    cancel:SetScript("OnClick", function() panel:Hide() end)
    use:SetScript("OnClick", function()
        panel:Hide()
        onUse(preview.text)
    end)

    function preview:open(doc)
        local s = ns.UI.ProblemText.shortened(doc)
        self.text = s.text
        title:SetFormattedText(L.UI_SHORTEN_TITLE, s.before, s.after)
        note:SetText(s.fits and L.UI_SHORTEN_FITS or L.UI_SHORTEN_NOT_ENOUGH)
        local escape = ns.UI.ExplainText.escape
        beforeHeader:SetFormattedText(L.UI_SHORTEN_BEFORE, s.before)
        afterHeader:SetFormattedText(L.UI_SHORTEN_AFTER, s.after)
        beforeText:SetText(escape(doc.text))
        afterText:SetText(escape(s.text))
        beforeChild:SetHeight(beforeText:GetStringHeight() + 6)
        afterChild:SetHeight(afterText:GetStringHeight() + 6)
        use:SetEnabled(s.after < s.before)
        ns.UI.Sound("IG_CHARACTER_INFO_OPEN")
        panel:Show()
    end

    function preview.isShown()
        return panel:IsShown()
    end

    function preview.hide()
        panel:Hide()
    end

    return preview
end
