-- The ready-made macros (#76): a panel over the main window with a few macros for a class, yours first. A click
-- opens one as a new macro that isn't saved yet, so it can be looked at in the graph and "What it does" first.
local _, ns = ...
local L = ns.L
ns.UI = ns.UI or {}

local ExamplePicker = {}
ns.UI.ExamplePicker = ExamplePicker

local ICON, GAP = 32, 6
local GUIDES_HEIGHT = 26 + 26 * #ns.Examples.GUIDES

-- The first spell of an example that you don't have, when you're of that class.
local function missing(example)
    local _, _, yours = UnitClass("player")
    for id in example.text:gmatch(example.class == yours and "{(%d+)}" or "$^") do
        local name = ns.Lookups.nameOf(tonumber(id))
        local spell = name and ns.Lookups.spell(name)
        if name and not (spell and spell.known) then
            return name
        end
    end
end

-- What's said about an example: what it does, and what to know about it.
local function aboutOf(example)
    local about = L["EXAMPLE_" .. example.key .. "_ABOUT"]
    if example.text:find("mod:shift", 1, true) then
        about = about .. " " .. L.EXAMPLES_SHIFT
    end
    local by = ns.Examples.thanks(example)
    return by and about .. " " .. L.EXAMPLES_THANKS:format(by) or about
end

-- What the list shows for a class: { name, about, text?, icon, missing? } per macro. Without text, the game hasn't
-- loaded one of its spells yet; missing: a spell you don't have.
function ExamplePicker.rows(class)
    local out = {}
    for i, example in ipairs(ns.Examples.of(class)) do
        local spell = tonumber(example.text:match("{(%d+)}"))
        out[i] = { name = L["EXAMPLE_" .. example.key], about = aboutOf(example),
            text = ns.Examples.text(example, ns.Lookups.nameOf), missing = missing(example),
            icon = spell and ns.Lookups.iconOf(spell) or ns.UI.IconList.QUESTION_MARK }
    end
    return out
end

-- The class buttons: { class, name }, yours first, then everyone, then the others. One without a name is left out.
function ExamplePicker.classes()
    local _, _, yours = UnitClass("player")
    local out = { { class = 0, name = L.EXAMPLES_EVERYONE } }
    for _, class in ipairs(ns.Examples.CLASSES) do
        local name = ns.SpellNames.className(class)
        if name then
            table.insert(out, class == yours and 1 or #out + 1, { class = class, name = name })
        end
    end
    return out
end

-- parent: the main window. onPick(row) gets the clicked one of rows().
function ExamplePicker.build(parent, onPick)
    local picker, filters, rows = {}, {}, {}

    -- Over the whole window: the descriptions need the room, and the macro behind it is replaced anyway (#91).
    local panel = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
    panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 6, -24)
    panel:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -6, 6)
    panel:SetFrameStrata("DIALOG")
    panel:SetToplevel(true)
    panel:EnableMouse(true) -- clicks stay in the panel
    panel:Hide()
    ns.UI.EscapeFirst(panel)
    local bg = panel:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetAllPoints()
    ns.UI.Theme.fill(bg, "panel")
    ns.UI.Theme.pane(panel)

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -10)
    title:SetText(L.EXAMPLES_TITLE)
    local hint = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    hint:SetText(L.EXAMPLES_HINT)
    local close = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    close:SetSize(90, 22)
    close:SetText(L.UI_ICON_CANCEL)
    close:SetPoint("TOPRIGHT", -10, -8)
    close:SetScript("OnClick", function() panel:Hide() end)

    local scroll = ns.UI.ScrollFrame(panel)
    ns.UI.AutoHideScrollBar(scroll)
    scroll:SetPoint("BOTTOMRIGHT", -32, GUIDES_HEIGHT + 10)
    local list = CreateFrame("Frame", nil, scroll)
    list:SetSize(1, 1)
    scroll:SetScrollChild(list)

    local function newRow()
        local b = CreateFrame("Button", nil, list)
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(ICON, ICON)
        b.icon:SetPoint("TOPLEFT", 6, -GAP)
        b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        b.name:SetPoint("TOPLEFT", ICON + 16, -GAP)
        b.about = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.about:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -3)
        b.about:SetJustifyH("LEFT")
        b.about:SetWordWrap(true)
        ns.UI.Theme.words(b.about, "text")
        b:SetScript("OnClick", function(self)
            panel:Hide()
            onPick(self.row)
        end)
        return b
    end

    local function layout()
        local width, y = list:GetWidth(), 0
        for _, b in ipairs(rows) do
            if b:IsShown() then
                b.about:SetWidth(math.max(1, width - ICON - 26))
                local height = math.max(ICON, b.name:GetStringHeight() + 3 + b.about:GetStringHeight()) + 2 * GAP
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -y)
                b:SetSize(width, height)
                y = y + height
            end
        end
        list:SetHeight(math.max(1, y))
    end
    scroll:SetScript("OnSizeChanged", function(_, w)
        list:SetWidth(w)
        layout()
    end)

    function picker:show(class)
        local shown = ExamplePicker.rows(class)
        for i, row in ipairs(shown) do
            local b = rows[i] or newRow()
            rows[i], b.row = b, row
            b.icon:SetTexture(ns.UI.IconList.texture(row.icon))
            b.name:SetText(row.name)
            b.about:SetText(row.text and row.about .. (row.missing and "\n|c" .. ns.UI.Theme.hex("info")
                .. L.EXAMPLES_MISSING:format(row.missing) .. "|r" or "") or L.EXAMPLES_LOADING)
            b:SetEnabled(row.text ~= nil)
            b:Show()
        end
        for i = #shown + 1, #rows do
            rows[i]:Hide()
        end
        for _, b in ipairs(filters) do
            b:SetEnabled(b.class ~= class)
        end
        self.class = class
        scroll:SetVerticalScroll(0)
        layout()
    end

    -- The class buttons, in as many rows as they need. Names can differ in length between languages.
    local function buildFilters()
        local x, y, right = 12, -46, parent:GetWidth() - 24 -- the window's width is set, this panel's follows
        for i, choice in ipairs(ExamplePicker.classes()) do
            local b = filters[i] or CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
            filters[i], b.class = b, choice.class
            b:SetText(choice.name)
            b:SetSize(math.max(60, b:GetTextWidth() + 20), 22)
            if x + b:GetWidth() > right and x > 12 then
                x, y = 12, y - 26
            end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y)
            b:SetScript("OnClick", function(self) picker:show(self.class) end)
            x = x + b:GetWidth() + 4
        end
        scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, y - 32)
    end

    -- Where to read more. The game can't open a browser, so each address is in a box to copy from.
    local more = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    more:SetPoint("BOTTOMLEFT", 12, GUIDES_HEIGHT - 12)
    more:SetText(L.EXAMPLES_MORE)
    for i, guide in ipairs(ns.Examples.GUIDES) do
        local y = GUIDES_HEIGHT - 12 - i * 26
        local box = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
        box:SetSize(300, 20)
        box:SetPoint("BOTTOMLEFT", 20, y)
        box:SetAutoFocus(false)
        box:SetText(guide.address)
        box:SetCursorPosition(0)
        box:SetScript("OnEditFocusGained", box.HighlightText)
        box:SetScript("OnMouseUp", function(self) self:HighlightText() end) -- a click only places the cursor
        box:SetScript("OnEscapePressed", box.ClearFocus)
        box:SetScript("OnEnterPressed", box.ClearFocus)
        box:SetScript("OnTextChanged", function(self, byPlayer)
            if byPlayer then -- it's only for copying
                self:SetText(guide.address)
                self:HighlightText()
            end
        end)
        local label = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        label:SetPoint("LEFT", box, "RIGHT", 10, 0)
        label:SetText(L.EXAMPLES_GUIDE:format(guide.site, guide.title, guide.checked))
    end

    ns.UI.Theme.onChange(function()
        if panel:IsShown() then
            local at = scroll:GetVerticalScroll()
            picker:show(picker.class)
            scroll:SetVerticalScroll(at)
        end
    end)
    panel:SetScript("OnSizeChanged", function()
        if panel:IsShown() then
            buildFilters()
        end
    end)

    function picker:open()
        local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
        if focus then
            focus:ClearFocus() -- or typing would go to a box behind the list
        end
        ns.UI.Sound("IG_CHARACTER_INFO_OPEN")
        panel:Show()
        buildFilters()
        self:show(self.class or filters[1].class)
    end

    function picker.isShown()
        return panel:IsShown()
    end

    function picker.hide()
        panel:Hide()
    end

    return picker
end
