-- In-game test window: /bpm debug. Dev builds only (stripped from packaged releases).
-- Results are kept in BlueprintMacroDB.debug, so they survive /reload and can be read from
-- WTF/Account/<account>/SavedVariables/BlueprintMacro.lua.
local _, ns = ...
local L = ns.L

local Harness = {}
ns.Debug = Harness

local TEST_MACRO = "BPM_TEST"
local STORE_MACRO = "BPM_STORE"
local QUESTION_MARK_ICON = 134400
local WIDTH, HEIGHT = 900, 580
local LIST_WIDTH = 250

local cases = ns.DebugCases
local frame, reportFrame, scratch
local ui = {}

---------------------------------------------------------------- helpers

-- FontStrings treat "|" as an escape; double it so text shows as written.
local function esc(s)
    return (tostring(s):gsub("|", "||"))
end

local function store()
    local debug = ns.db.debug
    debug.results = debug.results or {}
    return debug
end

local function resultFor(id)
    local results = store().results
    results[id] = results[id] or { status = "not run" }
    return results[id]
end

local function showValue(v)
    if issecretvalue and issecretvalue(v) then
        return "<secret>"
    end
    if type(v) == "string" then
        return "\"" .. v:gsub("\r", "\\r"):gsub("\n", "\\n") .. "\""
    end
    return tostring(v)
end

-- Every test macro the harness creates is remembered, so Clean up can delete it.
local function rememberMacro(name)
    local debug = ns.db.debug
    debug.macros = debug.macros or {}
    debug.macros[name] = true
end

local function upsertMacro(name, body)
    if InCombatLockdown() then
        return nil, L.DEBUG_IN_COMBAT
    end
    rememberMacro(name)
    local index = GetMacroIndexByName(name)
    if index == 0 then
        local ok, created = pcall(CreateMacro, name, QUESTION_MARK_ICON, body, true)
        if not ok or not created then
            return nil, tostring(created)
        end
        return created
    end
    return EditMacro(index, nil, nil, body)
end

local function describeBody(body)
    if not body then
        return "body=nil"
    end
    -- The last bytes in hex show whether a multi-byte character was cut in half.
    local tail = body:sub(-4):gsub(".", function(c) return ("%02X "):format(c:byte()) end)
    return "bytes=" .. #body .. " chars=" .. strlenutf8(body) .. " lastBytes=" .. tail
end

---------------------------------------------------------------- what cases can call

local ctx = {}

function ctx.show(...)
    local parts = {}
    for i = 1, select("#", ...) do
        parts[i] = showValue((select(i, ...)))
    end
    return table.concat(parts, ", ")
end

function ctx.parse(options)
    local ok, result, target = pcall(SecureCmdOptionParse, options)
    if not ok then
        return "error: " .. tostring(result)
    end
    return "result=" .. showValue(result) .. " target=" .. showValue(target)
end

function ctx.scratchEditBox()
    if not scratch then
        scratch = CreateFrame("EditBox", nil, UIParent)
        scratch:SetAutoFocus(false)
        scratch:SetFontObject(ChatFontNormal)
        scratch:SetSize(200, 20)
        scratch:SetPoint("TOPLEFT", UIParent, "BOTTOMRIGHT", 100, -100) -- off screen
    end
    return scratch
end

-- name: which test macro to use (default BPM_STORE). Give each storage test its own, so a
-- later test can't overwrite what an after-relog check wants to read.
function ctx.storeAndRead(body, name)
    local index, err = upsertMacro(name or STORE_MACRO, body)
    if not index then
        return "error: " .. tostring(err)
    end
    return "sent " .. describeBody(body) .. " // stored " .. describeBody(GetMacroBody(index))
end

function ctx.readStore(name)
    name = name or STORE_MACRO
    local index = GetMacroIndexByName(name)
    if index == 0 then
        return "no " .. name .. " macro"
    end
    return "stored " .. describeBody(GetMacroBody(index))
end

function ctx.readMacro()
    local index = GetMacroIndexByName(TEST_MACRO)
    if index == 0 then
        return "no " .. TEST_MACRO .. " macro"
    end
    local body = GetMacroBody(index)
    return "body=" .. showValue(body) .. " " .. describeBody(body)
end

---------------------------------------------------------------- running

local function runCase(case)
    if not case.run then
        return
    end
    local r = resultFor(case.id)
    local ok, out = pcall(case.run, ctx)
    r.result = ok and out or ("error: " .. tostring(out))
    if case.kind == "auto" then
        r.status = ok and "auto" or "error"
    else
        r.status = ok and "ran" or "error"
    end
    r.at = time()
end

local function header()
    local version, build, date, interface = GetBuildInfo()
    local _, class = UnitClass("player")
    return {
        { "addon", ns.version },
        { "client", version .. " (" .. build .. ", " .. date .. ")" },
        { "interface", interface },
        { "project", tostring(WOW_PROJECT_ID) },
        { "locale", GetLocale() },
        { "player", tostring(class) .. " " .. UnitLevel("player") },
        { "generated", _G.date("%Y-%m-%d %H:%M") },
    }
end

local function buildReport()
    local text = ns.Report.format(header(), cases, store().results)
    store().lastReport = text
    return text
end

function Harness.RunAllAuto()
    local n = 0
    for _, case in ipairs(cases) do
        if case.kind == "auto" then
            runCase(case)
            n = n + 1
        end
    end
    ns.Print(L.DEBUG_RAN_AUTO, n)
end

Harness.BuildReport = buildReport

---------------------------------------------------------------- the case view

local function current()
    return cases[store().index or 1]
end

local STATUS_COLOURS = {
    yes = "ff40ff40", no = "ffff4040", ran = "ffffd100", auto = "ff99cc99", skip = "ff888888",
    error = "ffff4040",
}

local function refreshList()
    local debug = store()
    for i, case in ipairs(cases) do
        local row = ui.rows[i]
        local r = debug.results[case.id]
        local colour = STATUS_COLOURS[r and r.status or ""] or "ffffffff"
        row.text:SetText(("|c%s%d. %s|r"):format(colour, i, case.id))
        row.selected:SetShown(i == debug.index)
    end
end

local function refresh()
    local debug = store()
    debug.index = math.min(math.max(debug.index or 1, 1), #cases)
    local case = current()
    local r = debug.results[case.id]

    ui.header:SetText(L.DEBUG_CASE_HEADER:format(debug.index, #cases, case.kind, case.id, case.ticket))
    local picks = ns.DebugSpells.Pick()
    local fill = ns.DebugSpells.Fill
    ui.question:SetText(esc(fill(case.question, picks)))
    ui.steps:SetText(case.steps and esc(fill(case.steps, picks)) or "")
    local macro = case.macro and fill(case.macro, picks) or case.options or ""
    ui.macroLabel:SetShown(macro ~= "")
    ui.macro:SetValue(macro)
    local status = r and r.status or "not run"
    local result = r and r.result
    ui.result:SetValue(status .. (result and ("\n" .. result) or ""))

    ui.run:SetEnabled(case.run ~= nil)
    ui.cursor:SetEnabled(case.macro ~= nil)
    local guided = case.kind == "guided"
    ui.yes:SetEnabled(guided)
    ui.no:SetEnabled(guided)
    ui.note:SetText(r and r.note or "")
    ui.prev:SetEnabled(debug.index > 1)
    ui.next:SetEnabled(debug.index < #cases)
    refreshList()
end

local function answer(status)
    local case = current()
    local r = resultFor(case.id)
    r.status = status
    r.note = ui.note:GetText()
    r.at = time()
    if store().index < #cases then
        store().index = store().index + 1
    end
    refresh()
end

local function macroToCursor()
    local case = current()
    local index, err = upsertMacro(TEST_MACRO, ns.DebugSpells.Fill(case.macro))
    if not index then
        ns.Print(L.DEBUG_MACRO_FAILED, tostring(err))
        return
    end
    PickupMacro(index)
    ns.Print(L.DEBUG_ON_CURSOR)
end

local function cleanUp()
    if InCombatLockdown() then
        ns.Print(L.DEBUG_IN_COMBAT)
        return
    end
    local names = { [TEST_MACRO] = true, [STORE_MACRO] = true }
    for name in pairs(store().macros or {}) do
        names[name] = true
    end
    for name in pairs(names) do
        if GetMacroIndexByName(name) ~= 0 then
            DeleteMacro(name)
        end
    end
    store().macros = {}
    ns.Print(L.DEBUG_CLEANED)
end

---------------------------------------------------------------- widgets

local function button(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local function titled(f, title)
    if f.TitleText then
        f.TitleText:SetText(title)
    else
        local fs = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        fs:SetPoint("TOP", 0, -5)
        fs:SetText(title)
    end
end

local function movable(f)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
end

local function showReport()
    if not reportFrame then
        reportFrame = CreateFrame("Frame", nil, UIParent, "BasicFrameTemplateWithInset")
        reportFrame:SetSize(680, 460)
        reportFrame:SetPoint("CENTER", 40, -20)
        reportFrame:SetFrameStrata("DIALOG")
        movable(reportFrame)
        titled(reportFrame, L.DEBUG_REPORT_TITLE)

        local scroll = CreateFrame("ScrollFrame", nil, reportFrame, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 12, -32)
        scroll:SetPoint("BOTTOMRIGHT", -32, 12)

        local box = CreateFrame("EditBox", nil, scroll)
        box:SetMultiLine(true)
        box:SetAutoFocus(false)
        box:SetFontObject(ChatFontNormal)
        box:SetWidth(620)
        box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        scroll:SetScrollChild(box)
        reportFrame.box = box
    end
    reportFrame.box:SetText(buildReport())
    reportFrame:Show()
    reportFrame.box:SetFocus()
    reportFrame.box:HighlightText()
    ns.Print(L.DEBUG_REPORT_SAVED)
end

-- A text box you can select and copy from (click to select all, then Ctrl+C), but not edit:
-- typing puts the stored text back (user: test macros couldn't be copied).
local function copyBox(parent, height)
    local holder = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
    holder:SetHeight(height)
    local scroll = ns.UI.ScrollFrame(holder)
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -26, 6)
    ns.UI.AutoHideScrollBar(scroll)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFontObject(ChatFontNormal)
    box:SetMaxLetters(0)
    scroll:SetScrollChild(box)
    scroll:SetScript("OnSizeChanged", function(_, w) box:SetWidth(w) end)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    box:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            self:SetText(esc(holder.value or ""))
            self:HighlightText()
        end
    end)
    function holder.SetValue(_, value)
        holder.value = value
        box:SetText(esc(value or ""))
        box:SetCursorPosition(0)
    end
    return holder
end

local function build()
    frame = CreateFrame("Frame", nil, UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("HIGH")
    movable(frame)
    titled(frame, L.DEBUG_TITLE)

    local runAll = button(frame, L.DEBUG_RUN_ALL_AUTO, 120, function()
        Harness.RunAllAuto()
        refresh()
    end)
    runAll:SetPoint("TOPLEFT", 14, -30)
    local report = button(frame, L.DEBUG_REPORT, 90, showReport)
    report:SetPoint("LEFT", runAll, "RIGHT", 6, 0)
    local clean = button(frame, L.DEBUG_CLEAN_UP, 90, cleanUp)
    clean:SetPoint("LEFT", report, "RIGHT", 6, 0)

    -- The numbered list of every case: click one to go straight to it.
    local listBox = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    listBox:SetPoint("TOPLEFT", runAll, "BOTTOMLEFT", -2, -8)
    listBox:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, 12)
    listBox:SetWidth(LIST_WIDTH)
    local listScroll = ns.UI.ScrollFrame(listBox)
    listScroll:SetPoint("TOPLEFT", 6, -6)
    listScroll:SetPoint("BOTTOMRIGHT", -26, 6)
    ns.UI.AutoHideScrollBar(listScroll)
    local list = CreateFrame("Frame", nil, listScroll)
    list:SetSize(LIST_WIDTH - 40, #cases * 18)
    listScroll:SetScrollChild(list)
    ui.rows = {}
    for i in ipairs(cases) do
        local row = CreateFrame("Button", nil, list)
        row:SetSize(LIST_WIDTH - 40, 18)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * 18)
        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.text:SetPoint("LEFT", 4, 0)
        row.text:SetPoint("RIGHT", -4, 0)
        row.text:SetJustifyH("LEFT")
        row.text:SetWordWrap(false)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.selected = row:CreateTexture(nil, "BACKGROUND")
        row.selected:SetAllPoints()
        row.selected:SetColorTexture(1, 0.82, 0, 0.18)
        row:SetScript("OnClick", function()
            store().index = i
            refresh()
        end)
        ui.rows[i] = row
    end

    -- The selected case.
    local right = CreateFrame("Frame", nil, frame)
    right:SetPoint("TOPLEFT", listBox, "TOPRIGHT", 12, 0)
    right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 12)
    local textWidth = WIDTH - LIST_WIDTH - 60
    local function para(font, anchorTo, gap)
        local fs = right:CreateFontString(nil, "OVERLAY", font)
        fs:SetWidth(textWidth)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(true)
        if anchorTo then
            fs:SetPoint("TOPLEFT", anchorTo, "BOTTOMLEFT", 0, -(gap or 8))
        else
            fs:SetPoint("TOPLEFT", right, "TOPLEFT", 0, 0)
        end
        return fs
    end
    ui.header = para("GameFontNormal")
    ui.question = para("GameFontHighlight", ui.header)
    ui.steps = para("GameFontHighlightSmall", ui.question)
    ui.macroLabel = para("GameFontNormalSmall", ui.steps, 10)
    ui.macroLabel:SetText(L.DEBUG_MACRO_LABEL)
    ui.macro = copyBox(right, 70)
    ui.macro:SetPoint("TOPLEFT", ui.macroLabel, "BOTTOMLEFT", 0, -4)
    ui.macro:SetPoint("RIGHT", right, "RIGHT", 0, 0)
    local resultLabel = right:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    resultLabel:SetPoint("TOPLEFT", ui.macro, "BOTTOMLEFT", 0, -8)
    resultLabel:SetText(L.DEBUG_RESULT_LABEL)
    ui.result = copyBox(right, 110)
    ui.result:SetPoint("TOPLEFT", resultLabel, "BOTTOMLEFT", 0, -4)
    ui.result:SetPoint("RIGHT", right, "RIGHT", 0, 0)

    ui.prev = button(right, L.DEBUG_PREV, 80, function()
        store().index = store().index - 1
        refresh()
    end)
    ui.prev:SetPoint("BOTTOMLEFT", 0, 0)
    ui.next = button(right, L.DEBUG_NEXT, 80, function()
        store().index = store().index + 1
        refresh()
    end)
    ui.next:SetPoint("BOTTOMRIGHT", 0, 0)

    ui.run = button(right, L.DEBUG_RUN, 70, function()
        runCase(current())
        refresh()
    end)
    ui.run:SetPoint("BOTTOMLEFT", 0, 32)
    ui.cursor = button(right, L.DEBUG_TO_CURSOR, 120, macroToCursor)
    ui.cursor:SetPoint("LEFT", ui.run, "RIGHT", 6, 0)
    ui.yes = button(right, L.DEBUG_YES, 60, function() answer("yes") end)
    ui.yes:SetPoint("LEFT", ui.cursor, "RIGHT", 18, 0)
    ui.no = button(right, L.DEBUG_NO, 60, function() answer("no") end)
    ui.no:SetPoint("LEFT", ui.yes, "RIGHT", 6, 0)
    local skip = button(right, L.DEBUG_SKIP, 60, function() answer("skip") end)
    skip:SetPoint("LEFT", ui.no, "RIGHT", 6, 0)

    local noteLabel = right:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    noteLabel:SetPoint("BOTTOMLEFT", 2, 66)
    noteLabel:SetText(L.DEBUG_NOTE)
    ui.note = CreateFrame("EditBox", nil, right, "InputBoxTemplate")
    ui.note:SetAutoFocus(false)
    ui.note:SetHeight(20)
    ui.note:SetPoint("LEFT", noteLabel, "RIGHT", 10, 0)
    ui.note:SetPoint("RIGHT", right, "RIGHT", -4, 0)
    ui.note:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            resultFor(current().id).note = self:GetText()
        end
    end)
    ui.note:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    ui.note:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    frame:Hide()
end

function Harness.Toggle()
    if not frame then
        build()
    end
    if frame:IsShown() then
        frame:Hide()
    else
        refresh()
        frame:Show()
    end
end

ns.RegisterSlash("debug", Harness.Toggle)
