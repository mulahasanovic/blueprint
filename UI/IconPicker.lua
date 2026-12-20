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
    local picker = { buttons = {}, list = { icons = {}, suggestedEnd = 0 }, full = {} }

    -- Covers the whole window under its title, on a higher strata, with a solid background: on the
    -- same strata the window's own text drew over the icons (found in game).
    local panel = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
    panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 6, -24)
    panel:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -6, 6)
    panel:SetFrameStrata("DIALOG")
    panel:SetToplevel(true)
    panel:EnableMouse(true) -- clicks stay in the panel
    panel:Hide()
    ns.UI.EscapeFirst(panel)
    panel:HookScript("OnHide", function() -- the lists hold tens of thousands of icons
        picker.list, picker.full, picker.names = { icons = {}, suggestedEnd = 0 }, {}, nil
    end)

    local bg = panel:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetAllPoints()
    ns.UI.Theme.fill(bg, "panel")
    ns.UI.Theme.pane(panel)

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -10)
    title:SetText(L.UI_ICON_TITLE)
    local hint = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(true)
    hint:SetText(L.UI_ICON_HINT)

    -- Filter, like the native picker's dropdown: All icons, Spells, Items.
    picker.kind = "all"
    local filters = {}
    local prevFilter
    for _, f in ipairs({ { "all", L.UI_ICON_ALL }, { "spell", L.UI_ICON_SPELLS }, { "item", L.UI_ICON_ITEMS } }) do
        local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        b:SetText(f[2])
        b:SetSize(math.max(70, b:GetTextWidth() + 24), 22)
        if prevFilter then
            b:SetPoint("RIGHT", prevFilter, "LEFT", -4, 0)
        else
            b:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -10, -8)
        end
        b:SetScript("OnClick", function()
            picker.kind = f[1]
            picker:fill()
        end)
        filters[f[1]], prevFilter = b, b
    end

    -- Search by icon file name or by the name of one of your spells (#38, option a).
    local ok2, search = pcall(CreateFrame, "EditBox", nil, panel, "SearchBoxTemplate")
    if not ok2 then
        search = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    end
    search:SetSize(180, 22)
    search:SetPoint("RIGHT", prevFilter, "LEFT", -12, 0)
    hint:SetPoint("RIGHT", search, "LEFT", -16, 0) -- the search box cut it off (found in game)
    search:SetAutoFocus(false)
    search:HookScript("OnTextChanged", function(self)
        picker.query = self:GetText()
        picker:fill()
    end)
    search:SetScript("OnEnterPressed", search.ClearFocus)
    if search.Instructions then
        search.Instructions:SetText(L.UI_ICON_SEARCH)
    end
    picker.search = search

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

    local scroll = ns.UI.ScrollFrame(panel)
    ns.UI.AutoHideScrollBar(scroll)
    scroll:SetPoint("TOPLEFT", 12, -58) -- below a two-line hint
    scroll:SetPoint("BOTTOMRIGHT", -32, 42)
    picker.none = panel:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    picker.none:SetPoint("CENTER", scroll, "CENTER")
    picker.none:SetText(L.UI_ICON_NONE)
    picker.none:Hide()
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

    -- Shows the current filter's icons that match the search, from the top. The game is asked once per filter
    -- while the picker is open.
    function picker:fill()
        local IconList = ns.UI.IconList
        self.full[self.kind] = self.full[self.kind] or IconList.build(self.suggested, self.kind)
        self.list = IconList.search(self.full[self.kind], self.query, self.names)
        picker.none:SetShown(#self.list.icons == 0)
        for kind, b in pairs(filters) do
            b:SetEnabled(kind ~= self.kind)
        end
        scroll:SetVerticalScroll(0)
        self:draw()
    end

    -- current: the macro's icon now. suggested: icons of the spells this macro casts.
    function picker:open(current, suggested)
        self.suggested, self.selected, self.kind, self.query = suggested, current, "all", ""
        self.full = {}
        self.names = ns.Lookups and ns.Lookups.spellbookIcons() or {}
        ns.UI.Sound("IG_CHARACTER_INFO_OPEN")
        search:SetText("")
        panel:Show()
        self:fill()
    end

    function picker.isShown()
        return panel:IsShown()
    end

    function picker.hide()
        panel:Hide()
    end

    return picker
end
