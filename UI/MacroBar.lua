-- The top of the main window (#32): General and Character tabs over an icon grid of your macros,
-- like Blizzard's macro window. Click an icon to open the macro; drag it onto an action bar.
local _, ns = ...
local L = ns.L
ns.UI = ns.UI or {}

local MacroBar = {}
ns.UI.MacroBar = MacroBar

local ICON = 36       -- the native macro grid's icon size
local COLUMNS = 15    -- 30 character slots = 2 rows, 120 general slots = 8 rows (user's choice)
local ROW = 46        -- row height: icon plus room for the slot frame
local PAD = 8         -- keeps the slot frame (wider than the icon) inside the scroll area
MacroBar.VISIBLE_HEIGHT = PAD + 2 * ROW -- exactly two rows: no sliver of a third, and the Character
-- tab (30 = 2 rows) fits without scrolling (found in game)
MacroBar.SCROLL_INSET = 10 -- room above and below the scroll bar's arrows (found in game)

local function tabButton(parent, onClick)
    local ok, b = pcall(CreateFrame, "Button", nil, parent, "PanelTopTabButtonTemplate")
    if not ok then
        b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        b:SetSize(140, 22)
    end
    b:SetScript("OnClick", onClick)
    return b
end

local function setTabSelected(b, selected)
    if selected and PanelTemplates_SelectTab then
        PanelTemplates_SelectTab(b)
    elseif not selected and PanelTemplates_DeselectTab then
        PanelTemplates_DeselectTab(b)
    else
        b:SetAlpha(selected and 1 or 0.6)
    end
end

MacroBar.TABS_HEIGHT = 32 -- what stays when the icons are hidden

-- The order a tab's macros show in while searching (#99): those whose name matches, then those whose text
-- matches, each in slot order, then the rest, greyed out. Returns { { entry, dim } }, and how many matched
-- (nil for a blank query, when every macro keeps its slot).
function MacroBar.arrange(entries, query)
    local matches = ns.UI.Search.matcher(query)
    local byName, byText, rest = {}, {}, {}
    for _, entry in ipairs(entries) do
        if not matches or matches(entry.name) then
            byName[#byName + 1] = { entry = entry }
        elseif matches(entry.body or "") then
            byText[#byText + 1] = { entry = entry }
        else
            rest[#rest + 1] = { entry = entry, dim = true }
        end
    end
    local found = matches and #byName + #byText or nil
    for _, list in ipairs({ byText, rest }) do
        for _, slot in ipairs(list) do
            byName[#byName + 1] = slot
        end
    end
    return byName, found
end

-- parent: the frame to fill. onOpen(entry) is called when an icon is clicked, onTab() when a tab is clicked or a
-- search typed: both want the icons in view. onEnter(entry): a macro was chosen with the keyboard.
function MacroBar.build(parent, onOpen, onTab, onEnter)
    local bar = { tab = "account", buttons = {}, selected = nil, query = "", found = 0 }

    local tabs = {}
    for i, tab in ipairs(ns.UI.MacroList.TABS) do
        local b = tabButton(parent, function()
            ns.UI.Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
            bar.tab = tab
            bar:refresh()
            onTab()
        end)
        if i == 1 then
            b:SetPoint("TOPLEFT", parent, "TOPLEFT", 6, 0)
        else
            b:SetPoint("LEFT", tabs[i - 1], "RIGHT", 2, 0)
        end
        tabs[tab] = b
        tabs[i] = b
    end

    -- Search your macros (#99), by name and by text. The main window places it in the tab row.
    local ok, search = pcall(CreateFrame, "EditBox", nil, parent, "SearchBoxTemplate")
    if not ok then
        search = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    end
    search:SetSize(180, 22)
    search:SetAutoFocus(false)
    local keys = ns.UI.ListKeys.attach(search, {
        count = function() return bar.found end,
        columns = function() return COLUMNS end,
        show = function(at)
            if at then
                onTab()
            end
            bar:mark(at)
        end,
        pick = function(at) onEnter(bar.buttons[at].entry) end,
        enter = function()
            if ns.UI.Search.matcher(bar.query) and bar.found > 0 then
                onEnter(bar.buttons[1].entry)
            else
                search:ClearFocus()
            end
        end,
    })
    search:HookScript("OnTextChanged", function(self)
        bar.query = self:GetText() or ""
        if ns.UI.Search.matcher(bar.query) then
            onTab()
        end
        bar:refresh()
        bar.scrollTop() -- the matches are at the top
    end)
    search:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    if search.Instructions then
        search.Instructions:SetText(L.UI_MACRO_SEARCH)
    end
    bar.search = search

    -- Also when the window closes: set here, not left to OnTextChanged, which a hidden box may not get.
    function bar.clearSearch()
        bar.query = ""
        search:SetText("")
        search:ClearFocus()
        bar:refresh()
    end

    local box = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -MacroBar.TABS_HEIGHT) -- clear of the tabs (found in game)
    box:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
    local scroll = ns.UI.ScrollFrame(box)
    scroll:SetPoint("TOPLEFT", 4, -MacroBar.SCROLL_INSET) -- the grid's padding keeps slot frames clear
    scroll:SetPoint("RIGHT", -28, 0)
    scroll:SetHeight(MacroBar.VISIBLE_HEIGHT)
    scroll:SetScript("OnMouseWheel", function(self, delta) -- scroll whole rows
        local y = self:GetVerticalScroll() - delta * ROW
        self:SetVerticalScroll(math.max(0, math.min(y, self:GetVerticalScrollRange())))
    end)
    ns.UI.AutoHideScrollBar(scroll)
    function bar.scrollTop()
        scroll:SetVerticalScroll(0)
    end
    local grid = CreateFrame("Frame", nil, scroll)
    grid:SetSize(1, 1)
    scroll:SetScrollChild(grid)
    scroll:SetScript("OnSizeChanged", function(_, w)
        grid:SetWidth(w)
        bar:layout()
    end)

    local empty = box:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    empty:SetPoint("CENTER")
    empty:SetText(L.UI_NO_MACROS)

    -- Looks like the native grid's buttons (Blizzard_MacroUI, SelectorButtonTemplate): an empty-slot
    -- frame, the icon, and the name in small outlined text across the bottom.
    local function iconButton()
        local b = CreateFrame("Button", nil, grid)
        b:SetSize(ICON, ICON)
        b.slot = b:CreateTexture(nil, "BACKGROUND")
        b.slot:SetTexture("Interface\\Buttons\\UI-EmptySlot-Disabled")
        b.slot:SetSize(ICON * 64 / 36, ICON * 64 / 36)
        b.slot:SetPoint("CENTER")
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmallOutline")
        b.name:SetPoint("BOTTOMLEFT", 1, 2)
        b.name:SetPoint("BOTTOMRIGHT", -1, 2)
        b.name:SetWordWrap(false)
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        b.selected = b:CreateTexture(nil, "OVERLAY")
        b.selected:SetTexture("Interface\\Buttons\\CheckButtonHilight")
        b.selected:SetBlendMode("ADD")
        b.selected:SetAllPoints()
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnClick", function(self)
            if not self.entry then
                return -- an empty slot
            end
            bar.selected = self.entry.name
            bar:refresh()
            onOpen(self.entry)
        end)
        b:SetScript("OnDragStart", function(self)
            if not self.entry then
                return
            end
            if InCombatLockdown() then
                ns.Print(L.UI_DRAG_COMBAT)
                return
            end
            -- Re-find by name: the index may have shifted since the grid was drawn (research #26).
            local entry = ns.UI.MacroList.find(self.entry.tab, self.entry.name)
            if entry then
                PickupMacro(entry.index)
            end
        end)
        b:SetScript("OnEnter", function(self)
            if not self.entry then
                return
            end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.entry.name)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)
        return b
    end

    -- The macro the arrow keys are at looks as if you point at it.
    function bar:mark(at)
        for i, b in ipairs(self.buttons) do
            if i == at then
                b:LockHighlight()
            else
                b:UnlockHighlight()
            end
        end
        if at then
            ns.UI.ListKeys.reveal(scroll, PAD + math.floor((at - 1) / COLUMNS) * ROW, ROW)
        end
    end

    -- 15 columns spread evenly across the width, each icon centred in its cell.
    function bar:layout()
        local cell = (grid:GetWidth() - 2 * PAD) / COLUMNS
        local n = 0
        for _, b in ipairs(self.buttons) do
            if b:IsShown() then
                local col, row = n % COLUMNS, math.floor(n / COLUMNS)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", grid, "TOPLEFT", PAD + col * cell + (cell - ICON) / 2,
                    -(PAD + row * ROW + (ROW - ICON) / 2))
                n = n + 1
            end
        end
        grid:SetHeight(math.max(1, PAD + math.ceil(n / COLUMNS) * ROW))
    end

    function bar.showIcons(shown)
        box:SetShown(shown)
    end

    function bar:refresh()
        local ML = ns.UI.MacroList
        for _, tab in ipairs(ML.TABS) do
            local slots = ML.slots(tab)
            local _, found = MacroBar.arrange(ML.entries(tab), self.query)
            if found then
                local label = tab == "account" and L.UI_TAB_GENERAL_FOUND or L.UI_TAB_CHARACTER_FOUND
                tabs[tab]:SetText(label:format(found, slots.used))
            else
                local label = tab == "account" and L.UI_TAB_GENERAL or L.UI_TAB_CHARACTER
                tabs[tab]:SetText(label:format(slots.used, slots.max))
            end
            if PanelTemplates_TabResize then
                PanelTemplates_TabResize(tabs[tab], 0)
            end
            setTabSelected(tabs[tab], tab == self.tab)
        end
        local entries, found = MacroBar.arrange(ML.entries(self.tab), self.query)
        self.found = found or #entries -- the arrow keys stop before the greyed-out ones
        -- Every slot up to the tab's maximum, like the native grid: unused ones stay empty.
        local slots = math.max(ML.slots(self.tab).max, #entries)
        for i = 1, slots do
            local entry, dim = entries[i] and entries[i].entry, entries[i] and entries[i].dim
            local b = self.buttons[i] or iconButton()
            self.buttons[i] = b
            b.entry = entry
            b:SetAlpha(dim and 0.35 or 1) -- doesn't match the search
            b.icon:SetDesaturated(dim == true)
            b.icon:SetTexture(entry and entry.icon or nil)
            b.icon:SetShown(entry ~= nil)
            b.name:SetText(entry and entry.name or "")
            b.selected:SetShown(entry ~= nil and entry.name == self.selected)
            b:Show()
        end
        for i = slots + 1, #self.buttons do
            self.buttons[i]:Hide()
        end
        keys.at = nil -- another macro may be in its place
        self:mark(nil)
        empty:SetShown(slots == 0) -- empty boxes already show an empty tab
        self:layout()
    end

    return bar
end
