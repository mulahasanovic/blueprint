-- Choosing a macro's icon (#38): a panel over the main window with the question mark first, then
-- this macro's own spell icons, then every icon the game offers. There can be tens of thousands,
-- so only the visible rows have buttons; they are reused as you scroll.
local _, ns = ...
local L = ns.L
ns.UI = ns.UI or {}

local IconPicker = {}
ns.UI.IconPicker = IconPicker

local SIZE, GAP = 36, 4

-- parent: the main window. onPick(icon) gets the chosen icon (as CreateMacro / EditMacro take it).
function IconPicker.build(parent, onPick)
    local picker = { buttons = {}, list = { icons = {}, suggestedEnd = 0 } }

    local panel = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
    panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, -60)
    panel:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -12, 12)
    panel:SetFrameLevel(parent:GetFrameLevel() + 20)
    panel:EnableMouse(true) -- clicks stay in the panel
    panel:Hide()

    local bg = panel:CreateTexture(nil, "BACKGROUND", nil, -1)
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.04, 0.03, 0.97)

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -10)
    title:SetText(L.UI_ICON_TITLE)
    local hint = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("LEFT", title, "RIGHT", 12, 0)
    hint:SetText(L.UI_ICON_HINT)

    local ok = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    ok:SetSize(90, 22)
    ok:SetText(L.UI_ICON_OK)
    ok:SetPoint("BOTTOMRIGHT", -10, 10)
    local cancel = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    cancel:SetSize(90, 22)
    cancel:SetText(L.UI_ICON_CANCEL)
    cancel:SetPoint("RIGHT", ok, "LEFT", -6, 0)
    cancel:SetScript("OnClick", function() panel:Hide() end)
    ok:SetScript("OnClick", function()
        panel:Hide()
        if picker.selected ~= nil then
            onPick(ns.UI.IconList.forSaving(picker.selected))
        end
    end)

    local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -32)
    scroll:SetPoint("BOTTOMRIGHT", -32, 42)
    local grid = CreateFrame("Frame", nil, scroll)
    grid:SetSize(1, 1)
    scroll:SetScrollChild(grid)

    local function perRow()
        return math.max(1, math.floor((scroll:GetWidth() + GAP) / (SIZE + GAP)))
    end

    -- Places buttons on the visible rows only and gives them their icons.
    function picker:draw()
        local cols = perRow()
        local icons = self.list.icons
        local rows = math.ceil(#icons / cols)
        grid:SetSize(scroll:GetWidth(), math.max(1, rows * (SIZE + GAP)))
        local firstRow = math.floor(scroll:GetVerticalScroll() / (SIZE + GAP))
        local visibleRows = math.ceil(scroll:GetHeight() / (SIZE + GAP)) + 1
        local n = 0
        for row = firstRow, math.min(rows - 1, firstRow + visibleRows - 1) do
            for col = 0, cols - 1 do
                local i = row * cols + col + 1
                local icon = icons[i]
                if icon == nil then
                    break
                end
                n = n + 1
                local b = self.buttons[n]
                if not b then
                    b = CreateFrame("Button", nil, grid)
                    b:SetSize(SIZE, SIZE)
                    b.tex = b:CreateTexture(nil, "ARTWORK")
                    b.tex:SetAllPoints()
                    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
                    b.mark = b:CreateTexture(nil, "OVERLAY")
                    b.mark:SetTexture("Interface\\Buttons\\CheckButtonHilight")
                    b.mark:SetBlendMode("ADD")
                    b.mark:SetAllPoints()
                    b:SetScript("OnClick", function(btn)
                        picker.selected = btn.icon
                        picker:draw()
                    end)
                    b:SetScript("OnDoubleClick", function(btn)
                        picker.selected = btn.icon
                        ok:Click()
                    end)
                    self.buttons[n] = b
                end
                b.icon = icon
                b.tex:SetTexture(ns.UI.IconList.texture(icon))
                b.mark:SetShown(icon == self.selected)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", grid, "TOPLEFT", col * (SIZE + GAP), -row * (SIZE + GAP))
                b:Show()
            end
        end
        for j = n + 1, #self.buttons do
            self.buttons[j]:Hide()
        end
    end

    scroll:HookScript("OnVerticalScroll", function()
        picker:draw()
    end)
    scroll:SetScript("OnSizeChanged", function()
        picker:draw()
    end)

    -- current: the macro's icon now. suggested: icons of the spells this macro casts.
    function picker:open(current, suggested)
        self.list = ns.UI.IconList.build(suggested)
        self.selected = current
        scroll:SetVerticalScroll(0)
        panel:Show()
        self:draw()
    end

    function picker.isShown()
        return panel:IsShown()
    end

    function picker.hide()
        panel:Hide()
    end

    return picker
end
