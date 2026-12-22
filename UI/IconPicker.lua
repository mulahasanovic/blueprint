-- Choosing a macro's icon (#38): a small window (#91) with the question mark first, then this macro's own spell
-- icons, then every icon the game offers. There can be tens of thousands, so only the visible rows have buttons;
-- they are reused as you scroll.
local _, ns = ...
local L = ns.L
ns.UI = ns.UI or {}

local IconPicker = {}
ns.UI.IconPicker = IconPicker

local SIZE, GAP = 36, 4
local WIDTH, HEIGHT = 420, 440
local ABOVE = 2000 -- over the window with ready-made macros, which is on the same strata

-- parent: the main window. onPick(icon) gets the chosen icon (as CreateMacro / EditMacro take it).
-- place (optional): load() gives where it was last time, { x, y }, or nil; save(at) keeps that.
function IconPicker.build(parent, onPick, place)
    local picker = { buttons = {}, list = { icons = {}, suggestedEnd = 0 }, full = {} }
    local GraphWindow = ns.UI.GraphWindow

    -- On a higher strata than the main window and the graph's: on the same one their text drew over the icons
    -- (found in game).
    local window
    window = GraphWindow.shell(parent, L.UI_ICON_TITLE, function()
        local rect = GraphWindow.rect(window)
        if place then
            place.save({ x = rect.x, y = rect.y })
        end
    end)
    window:SetFrameStrata("DIALOG")
    ns.UI.EscapeFirst(window)
    if window.CloseButton then
        window.CloseButton:SetScript("OnClick", function() window:Hide() end)
    end
    window:HookScript("OnHide", function()
        picker.search:ClearFocus()
        -- the lists hold tens of thousands of icons
        picker.list, picker.full, picker.names = { icons = {}, suggestedEnd = 0 }, {}, nil
    end)

    local panel = CreateFrame("Frame", nil, window, "InsetFrameTemplate")
    panel:SetPoint("TOPLEFT", 8, -24)
    panel:SetPoint("BOTTOMRIGHT", -6, 6)
    local bg = panel:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetAllPoints()
    ns.UI.Theme.fill(bg, "panel")
    ns.UI.Theme.pane(panel)

    local hint = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", 12, -8)
    hint:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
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
            b:SetPoint("LEFT", prevFilter, "RIGHT", 4, 0)
        else
            b:SetPoint("TOPLEFT", 10, -66)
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
    search:SetHeight(22)
    search:SetPoint("TOPLEFT", 18, -40) -- below a two-line hint
    search:SetPoint("TOPRIGHT", -12, -40)
    search:SetAutoFocus(false)
    local keys = ns.UI.ListKeys.attach(search, {
        count = function() return #picker.list.icons end,
        columns = function() return picker.columns() end,
        show = function(at) picker:mark(at) end,
        pick = function() picker.use() end,
        enter = function() -- the icon you chose, else the first match
            local first = ns.UI.Search.matcher(picker.query) and picker.list.icons[1]
            if picker.selected ~= picker.current then
                picker.use()
            elseif first then
                picker.selected = first
                picker.use()
            end
        end,
    })
    search:HookScript("OnTextChanged", function(self)
        picker.query = self:GetText()
        picker:fill()
    end)
    search:SetScript("OnEscapePressed", function(self) -- first the search, then the window
        if self:GetText() ~= "" then
            self:SetText("")
        else
            window:Hide()
        end
    end)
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
    cancel:SetScript("OnClick", function() window:Hide() end)
    function picker.use()
        window:Hide()
        if picker.selected ~= nil then
            onPick(ns.UI.IconList.forSaving(picker.selected))
        end
    end
    ok:SetScript("OnClick", picker.use)

    local scroll = ns.UI.ScrollFrame(panel)
    ns.UI.AutoHideScrollBar(scroll)
    scroll:SetPoint("TOPLEFT", 12, -96)
    scroll:SetPoint("BOTTOMRIGHT", -32, 42)
    picker.none = panel:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    picker.none:SetPoint("CENTER", scroll, "CENTER")
    picker.none:SetText(L.UI_ICON_NONE)
    picker.none:Hide()
    local grid = CreateFrame("Frame", nil, scroll)
    grid:SetSize(1, 1)
    scroll:SetScrollChild(grid)

    function picker.columns()
        return math.max(1, math.floor((scroll:GetWidth() + GAP) / (SIZE + GAP)))
    end

    -- The arrow keys select an icon, as a click does.
    function picker:mark(at)
        if at then
            self.selected = self.list.icons[at]
            ns.UI.ListKeys.reveal(scroll, math.floor((at - 1) / self.columns()) * (SIZE + GAP), SIZE + GAP)
            self:draw()
        end
    end

    -- Places buttons on the visible rows only and gives them their icons.
    function picker:draw()
        local cols = self.columns()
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
                        picker.selected, keys.at = btn.icon, btn.index
                        picker:draw()
                    end)
                    b:SetScript("OnDoubleClick", function(btn)
                        picker.selected = btn.icon
                        picker.use()
                    end)
                    self.buttons[n] = b
                end
                b.icon, b.index = icon, i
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
        keys.at, self.selected = nil, self.current -- what you chose may not be in it
        picker.none:SetShown(#self.list.icons == 0)
        for kind, b in pairs(filters) do
            b:SetEnabled(kind ~= self.kind)
        end
        scroll:SetVerticalScroll(0)
        self:draw()
    end

    -- Where it was last time, or under the button it's opened from. Always inside the screen.
    local function put(button)
        local at = place and place.load()
        if not at then
            local from = GraphWindow.rect(button or parent)
            at = { x = from.x, y = from.y + (button and from.h + 4 or 0) }
        end
        local screen = { w = UIParent:GetWidth(), h = UIParent:GetHeight() }
        GraphWindow.place(window, ns.UI.Room.inside(screen, { x = at.x, y = at.y, w = WIDTH, h = HEIGHT }))
    end

    -- current: the macro's icon now. suggested: icons of the spells this macro casts. button: what it's opened from.
    function picker:open(current, suggested, button)
        self.suggested, self.current, self.selected, self.kind, self.query = suggested, current, current, "all", ""
        self.full = {}
        self.names = ns.Lookups and ns.Lookups.spellbookIcons() or {}
        ns.UI.Sound("IG_CHARACTER_INFO_OPEN")
        search:SetText("")
        put(button)
        window:SetFrameLevel(parent:GetFrameLevel() + ABOVE)
        window:Show()
        self:fill()
        search:SetFocus() -- ready to type
    end

    function picker.isShown()
        return window:IsShown()
    end

    function picker.hide()
        window:Hide()
    end

    return picker
end
