-- The ready-made macros (#76): a small window (#94) with a few macros for a class, yours first. A click shows one in
-- the main window as a new macro that isn't saved yet, so you can see its code, graph and "What it does".
local _, ns = ...
local L = ns.L
ns.UI = ns.UI or {}

local ExamplePicker = {}
ns.UI.ExamplePicker = ExamplePicker

local WIDTH, HEIGHT = 340, 480
local ICON, ROW = 26, 32
local TAB, TAB_GAP = 26, 5
local TABS = 10 -- in a row; with more (retail has 14), they go in two rows of the same length
local ABOUT_HEIGHT = 64
local ABOVE = 1000 -- over the main window and what's in it (UI/GraphWindow.lua); the icon window is above this one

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
        out[i] = { key = example.key, name = L["EXAMPLE_" .. example.key], about = aboutOf(example),
            text = ns.Examples.text(example, ns.Lookups.nameOf), missing = missing(example),
            icon = spell and ns.Lookups.iconOf(spell) or ns.UI.IconList.QUESTION_MARK }
    end
    return out
end

-- The tabs: { class, name, atlas }, yours first, then everyone, then the others. One without a name is left out.
function ExamplePicker.classes()
    local _, _, yours = UnitClass("player")
    local out = { { class = 0, name = L.EXAMPLES_EVERYONE, atlas = "socialqueuing-icon-group" } }
    for _, class in ipairs(ns.Examples.CLASSES) do
        local name, file = ns.SpellNames.className(class)
        if name then
            table.insert(out, class == yours and 1 or #out + 1,
                { class = class, name = name, atlas = file and GetClassAtlas(file:lower()) })
        end
    end
    return out
end

-- parent: the main window. opts:
--   onPick(row)   a macro was clicked: show it in the main window
--   onBack()      "Back to my macro" was clicked
--   place         load() gives where the window was last time, { x, y }, or nil; save(at) keeps that
--   yields()      whether Escape should close something in the main window first
--   avoid()       another window to stay clear of when it opens for the first time, as a rectangle, or nil
function ExamplePicker.build(parent, opts)
    local picker, tabs, rows = {}, {}, {}
    local GraphWindow, Theme = ns.UI.GraphWindow, ns.UI.Theme

    -- Next to the main window, and it stays open: a click shows the macro there, so you can compare them (#94).
    -- The icon window is above it.
    local window
    window = GraphWindow.shell(parent, L.EXAMPLES_TITLE, function()
        local rect = GraphWindow.rect(window)
        opts.place.save({ x = rect.x, y = rect.y })
    end)
    window:SetFrameStrata("DIALOG")
    ns.UI.EscapeFirst(window, nil, opts.yields)
    if window.CloseButton then
        window.CloseButton:SetScript("OnClick", function() window:Hide() end)
    end
    local panel = CreateFrame("Frame", nil, window, "InsetFrameTemplate")
    panel:SetPoint("TOPLEFT", 8, -24)
    panel:SetPoint("BOTTOMRIGHT", -6, 6)
    local bg = panel:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetAllPoints()
    Theme.fill(bg, "panel")
    Theme.pane(panel)

    local className = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")

    -- The extra height of the tabs, when there's more than one row of them.
    local function belowTabs(lines)
        return (lines - 1) * (TAB + TAB_GAP)
    end

    local function button(text, onClick)
        local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        b:SetText(text)
        b:SetSize(math.max(80, b:GetTextWidth() + 24), 22)
        b:SetScript("OnClick", onClick)
        return b
    end
    local back = button(L.EXAMPLES_BACK, function() opts.onBack() end)
    back:SetPoint("BOTTOMLEFT", 8, 8)
    local sourcesButton = button(L.EXAMPLES_SOURCES, function() picker:showSources(not picker.sources) end)
    sourcesButton:SetPoint("BOTTOMRIGHT", -8, 8)
    local narrow = sourcesButton:GetWidth() -- wide enough for both of its texts
    sourcesButton:SetText(L.EXAMPLES_LIST)
    sourcesButton:SetWidth(math.max(narrow, sourcesButton:GetTextWidth() + 24))

    -- What the clicked macro does, below the list. The list gets the room that's left.
    local about = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    about:SetPoint("BOTTOMLEFT", 12, 40)
    about:SetWidth(WIDTH - 38)
    about:SetJustifyH("LEFT")
    about:SetWordWrap(true)
    Theme.words(about, "text")

    local scroll = ns.UI.ScrollFrame(panel)
    ns.UI.AutoHideScrollBar(scroll)
    local list = CreateFrame("Frame", nil, scroll)
    list:SetSize(1, 1)
    scroll:SetScrollChild(list)
    scroll:SetScript("OnSizeChanged", function(_, w) list:SetWidth(w) end)

    local function describe()
        local row = picker.described
        local text = L.EXAMPLES_HINT
        if row and not row.text then
            text = L.EXAMPLES_LOADING
        elseif row then
            text = row.about .. (row.missing and "\n|c" .. Theme.hex("info") .. L.EXAMPLES_MISSING:format(row.missing)
                .. "|r" or "")
        end
        about:SetText(text)
        scroll:SetPoint("BOTTOMRIGHT", -30, 48 + math.max(ABOUT_HEIGHT, about:GetStringHeight()))
    end

    local function newRow(i)
        local b = CreateFrame("Button", nil, list)
        b:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
        b:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW)
        b:SetHeight(ROW)
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        b.mark = b:CreateTexture(nil, "BACKGROUND")
        b.mark:SetAllPoints()
        Theme.fill(b.mark, "choiceOn")
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(ICON, ICON)
        b.icon:SetPoint("LEFT", 4, 0)
        b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        b.name:SetPoint("LEFT", ICON + 12, 0)
        Theme.words(b.name, "text")
        b:SetScript("OnClick", function(self)
            local row = self.row
            if not row.text then -- its spell may be loaded by now
                picker:show(picker.class)
                row = self.row
            end
            if row.text then
                opts.onPick(row)
            else
                picker.described = row
                describe()
            end
        end)
        return b
    end

    -- Shows a class. The clicked macro stays marked, also when you come back to its class.
    function picker:show(class)
        if class ~= self.class then
            scroll:SetVerticalScroll(0)
        end
        self.class = class
        self:showSources(false)
        local shown = ExamplePicker.rows(class)
        for i, row in ipairs(shown) do
            local b = rows[i] or newRow(i)
            rows[i], b.row = b, row
            b.icon:SetTexture(ns.UI.IconList.texture(row.icon))
            b.icon:SetDesaturated(row.missing ~= nil)
            b.name:SetText(row.name)
            b.mark:SetShown(row.key == self.picked)
            b:Show()
        end
        for i = #shown + 1, #rows do
            rows[i]:Hide()
        end
        list:SetHeight(math.max(1, #shown * ROW))
        for _, tab in ipairs(tabs) do
            tab.on:SetShown(tab.class == class)
            if tab.class == class then
                className:SetText(tab.name)
            end
        end
    end

    -- row: the macro that's in the main window now, or nil. canGoBack: whether there's one of yours to go back to.
    function picker:pick(row, canGoBack)
        self.picked, self.described = row and row.key, row
        back:SetEnabled(canGoBack == true)
        describe()
        if window:IsShown() then
            self:show(self.class)
        end
    end

    -- The tabs: an icon per class, with its name when you point at it.
    local function buildTabs()
        local choices = ExamplePicker.classes()
        local lines = math.ceil(#choices / TABS)
        local perLine, extra = math.ceil(#choices / lines), belowTabs(lines)
        className:SetPoint("TOPLEFT", 10, -44 - extra)
        scroll:SetPoint("TOPLEFT", 8, -62 - extra)
        picker.more:SetPoint("TOPLEFT", 12, -66 - extra)
        for i, choice in ipairs(choices) do
            local b = tabs[i] or CreateFrame("Button", nil, panel)
            tabs[i], b.class, b.name = b, choice.class, choice.name
            if not b.icon then
                b:SetSize(TAB, TAB)
                b:SetPoint("TOPLEFT", 9 + (i - 1) % perLine * (TAB + TAB_GAP),
                    -10 - belowTabs(math.ceil(i / perLine)))
                b.on = b:CreateTexture(nil, "BACKGROUND")
                b.on:SetPoint("TOPLEFT", -2, 2)
                b.on:SetPoint("BOTTOMRIGHT", 2, -2)
                Theme.fill(b.on, "choiceOnEdge")
                b.icon = b:CreateTexture(nil, "ARTWORK")
                b.icon:SetAllPoints()
                b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
                b:SetScript("OnClick", function(self) picker:show(self.class) end)
                b:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_TOP")
                    GameTooltip:SetText(self.name)
                    GameTooltip:Show()
                end)
                b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            end
            b.icon:SetAtlas(choice.atlas)
        end
    end

    -- Where to read more, in place of the list. The game can't open a browser, so each address is in a box to copy
    -- from.
    local more = CreateFrame("Frame", nil, panel)
    picker.more = more
    more:SetPoint("BOTTOMRIGHT", -12, 40)
    more:Hide()
    local moreHint = more:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    moreHint:SetPoint("TOPLEFT")
    moreHint:SetWidth(WIDTH - 38)
    moreHint:SetJustifyH("LEFT")
    moreHint:SetText(L.EXAMPLES_MORE)
    local above = moreHint
    for _, guide in ipairs(ns.Examples.GUIDES) do
        local label = more:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label:SetPoint("TOPLEFT", above, "BOTTOMLEFT", above == moreHint and 0 or -6, -10)
        label:SetWidth(WIDTH - 38)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(true)
        label:SetText(L.EXAMPLES_GUIDE:format(guide.site, guide.title, guide.checked))
        local box = CreateFrame("EditBox", nil, more, "InputBoxTemplate")
        box:SetSize(WIDTH - 50, 20)
        box:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 6, -2)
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
        above = box
    end

    function picker:showSources(on)
        self.sources = on
        more:SetShown(on)
        scroll:SetShown(not on)
        about:SetShown(not on)
        className:SetShown(not on)
        sourcesButton:SetText(on and L.EXAMPLES_LIST or L.EXAMPLES_SOURCES)
    end

    Theme.onChange(function()
        if window:IsShown() then
            describe() -- "You don't have ..." has a colour of its own
        end
    end)

    -- Where it was last time, or next to the main window. That slides left if it has to, as for the graph's window.
    local slid
    local function put()
        local screen = { w = UIParent:GetWidth(), h = UIParent:GetHeight() }
        local at, Room = opts.place.load(), ns.UI.Room
        if not at then
            local main, other = GraphWindow.rect(parent), opts.avoid()
            local spot, clear = Room.next(screen, main, other, WIDTH, HEIGHT)
            at = spot
            if not clear and not other then
                local to = Room.dock(screen, main, WIDTH, HEIGHT)
                if to.x ~= main.x then
                    GraphWindow.place(parent, to)
                    slid = { from = main, to = to }
                end
                at = Room.next(screen, to, nil, WIDTH, HEIGHT)
            end
        end
        GraphWindow.place(window, Room.inside(screen, { x = at.x, y = at.y, w = WIDTH, h = HEIGHT }))
    end
    window:HookScript("OnHide", function()
        if slid and not opts.avoid() then -- the graph's window may be next to it by now
            GraphWindow.slideBack(parent, slid)
        end
        slid = nil
    end)

    -- The graph's window has opened: goes out of its way, unless you put this one where it is.
    function picker.makeRoom()
        if window:IsShown() and not opts.place.load() then
            put()
        end
    end

    function picker:open()
        if window:IsShown() then -- a second click on the button closes it
            window:Hide()
            return
        end
        ns.UI.Sound("IG_CHARACTER_INFO_OPEN")
        put()
        window:SetFrameLevel(parent:GetFrameLevel() + ABOVE)
        window:Show()
        buildTabs()
        describe()
        self:show(self.class or tabs[1].class)
    end

    function picker.isShown()
        return window:IsShown()
    end

    function picker.hide()
        window:Hide()
    end

    back:SetEnabled(false)
    return picker
end
