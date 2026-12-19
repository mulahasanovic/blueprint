-- PROTOTYPE (#80), throwaway: what does the game tell us when a spell or item is dragged or Shift-clicked,
-- do spell ranks count, and can it tell friendly from enemy spells?
-- Lives on the prototype/m6-spells branch only. /bpm spells opens the test window. Everything that happens
-- is logged; clicking Run on a case saves the log with that case and starts a new one.
-- luacheck: globals GetCursorInfo ClearCursor ChatFrameUtil EventRegistry hooksecurefunc StackSplitFrame
local _, ns = ...

local Spike = { log = {} }
ns.DebugSpikeSpells = Spike

local MAX_LOG = 60
local win, box, block, logText, castFrame

---------------------------------------------------------------- the log

local function show(v)
    if issecretvalue and issecretvalue(v) then
        return "<secret>"
    end
    return type(v) == "string" and '"' .. v:gsub("\n", "\\n") .. '"' or tostring(v)
end

local function showAll(...)
    local out = {}
    for i = 1, select("#", ...) do
        out[i] = show((select(i, ...)))
    end
    return table.concat(out, ", ")
end

local function log(text)
    if InCombatLockdown() then
        text = "[combat] " .. text
    end
    Spike.log[#Spike.log + 1] = text
    if #Spike.log > MAX_LOG then
        table.remove(Spike.log, 1)
    end
    if logText then
        local last = {}
        for i = math.max(1, #Spike.log - 13), #Spike.log do
            last[#last + 1] = Spike.log[i]
        end
        logText:SetText((table.concat(last, "\n"):gsub("|", "||")))
    end
end

-- The log as a case result; the next case starts with an empty one.
local function takeLog()
    local out = #Spike.log == 0 and "nothing happened" or table.concat(Spike.log, " // ")
    Spike.log = {}
    if logText then
        logText:SetText("")
    end
    return out
end

-- Runs fn and logs an error instead of stopping.
local function try(what, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        log(what .. " ERROR " .. tostring(err))
    end
end

---------------------------------------------------------------- what to write (Blizzard's macro window)

local function isBlank(s)
    return s == nil or (issecretvalue and issecretvalue(s)) or s == ""
end

local function spellText(id)
    local name, sub = C_Spell.GetSpellName(id), C_Spell.GetSpellSubtext(id)
    log(("spell %s: name %s, small text %s, passive %s"):format(show(id), show(name), show(sub),
        show(C_Spell.IsSpellPassive and C_Spell.IsSpellPassive(id))))
    if isBlank(name) then
        return nil
    end
    return isBlank(sub) and name or name .. "(" .. sub .. ")", "/cast "
end

local function itemText(link)
    local name, use = C_Item.GetItemInfo(link), C_Item.GetItemSpell(link)
    log(("item %s: name %s, use effect %s"):format(show(link), show(name), show(use)))
    if isBlank(name) then
        return nil
    end
    return name, use and "/use " or "/equip "
end

local function insert(text, command)
    if not text then
        log("nothing to write")
        return
    end
    local at, all = box:GetCursorPosition(), box:GetText()
    if at == 0 or all:sub(at, at) == "\n" then
        text = command .. text .. "\n"
    end
    box:Insert(text)
    log(("wrote %s at %d"):format(show(text), at))
end

---------------------------------------------------------------- drops

local function drop(where)
    local kind, a, b, c, d = GetCursorInfo()
    log(where .. ": cursor " .. (kind == nil and "empty" or showAll(kind, a, b, c, d)))
    if kind ~= "spell" and kind ~= "item" then
        return
    end
    local text, command
    if kind == "spell" then
        text, command = spellText(c)
    else
        text, command = itemText(b or a)
    end
    if where:match("^box") then
        insert(text, command)
    else
        block.label:SetText(text or "?")
    end
    ClearCursor()
    log("after ClearCursor: " .. show((GetCursorInfo())))
end

local function takesDrops(frame, name)
    frame:SetScript("OnReceiveDrag", function() try("drop", drop, name .. " OnReceiveDrag") end)
    -- A spell can also be picked up with a click and put down with another one.
    frame:HookScript("OnMouseDown", function()
        if GetCursorInfo() then
            try("drop", drop, name .. " OnMouseDown")
        end
    end)
end

---------------------------------------------------------------- Shift-click

local function focusNow()
    local chat = ChatFrameUtil and ChatFrameUtil.GetActiveWindow and ChatFrameUtil.GetActiveWindow()
    return ("our box has the focus: %s, chat open: %s"):format(tostring(box ~= nil and box:HasFocus() == true),
        tostring(chat ~= nil))
end

local function watchShiftClicks()
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("SpellBookItemMixin.OnModifiedClick", function(_, item, button)
            if not win:IsShown() then
                return
            end
            try("spellbook click", function()
                local info = item and item.spellBookItemInfo or {}
                log(("spellbook signal: %s, shift %s, id %s, name %s, small text %s, passive %s; %s"):format(
                    show(button), show(IsShiftKeyDown()), show(info.spellID), show(info.name), show(info.subName),
                    show(info.isPassive), focusNow()))
            end)
        end, Spike)
    else
        log("no EventRegistry")
    end
    if ChatFrameUtil and ChatFrameUtil.InsertLink then
        hooksecurefunc(ChatFrameUtil, "InsertLink", function(text)
            if not win:IsShown() then
                return
            end
            try("link", function()
                log("link signal: " .. show(text) .. "; " .. focusNow())
                if not box:HasFocus() or isBlank(text) then
                    return
                end
                local spell, item = text:match("|Hspell:(%d+)"), text:match("|H(item:[^|]+)|h")
                if spell then
                    insert(spellText(tonumber(spell)))
                elseif item then
                    insert(itemText(item))
                end
                C_Timer.After(0.1, function()
                    log("after the link: split box open " .. tostring(StackSplitFrame ~= nil
                        and StackSplitFrame:IsShown()) .. "; " .. focusNow())
                end)
            end)
        end)
    else
        log("no ChatFrameUtil.InsertLink")
    end
end

---------------------------------------------------------------- casts

-- The ID of every spell you cast, so a rank can be told apart without reading tooltips.
local function watchCasts()
    castFrame = CreateFrame("Frame")
    castFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    castFrame:SetScript("OnEvent", function(_, _, _, _, id)
        if win:IsShown() then
            try("cast", function()
                log("you cast " .. show(id) .. ": " .. showAll(C_Spell.GetSpellName(id), C_Spell.GetSpellSubtext(id)))
            end)
        end
    end)
end

---------------------------------------------------------------- the window

local function label(parent, text, x, y)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetText(text)
    return fs
end

local function build()
    win = CreateFrame("Frame", nil, UIParent, "BasicFrameTemplateWithInset")
    win:SetSize(460, 460)
    win:SetPoint("RIGHT", -40, 0)
    win:SetFrameStrata("HIGH")
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)

    label(win, "Code box: click in it, then drop or Shift-click", 16, -32)
    local pane = CreateFrame("Frame", nil, win, "InsetFrameTemplate")
    pane:SetPoint("TOPLEFT", 12, -48)
    pane:SetSize(436, 90)
    box = CreateFrame("EditBox", nil, pane)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFontObject(ChatFontNormal)
    box:SetPoint("TOPLEFT", 8, -8)
    box:SetPoint("BOTTOMRIGHT", -8, 8)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEditFocusGained", function() log("box: focus on") end)
    box:SetScript("OnEditFocusLost", function() log("box: focus lost") end)
    takesDrops(box, "box")
    pane:EnableMouse(true)
    takesDrops(pane, "box edge")

    label(win, "Graph block: drop here", 16, -146)
    block = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    block:SetSize(240, 40)
    block:SetPoint("TOPLEFT", 14, -162)
    block.label = block:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    block.label:SetPoint("CENTER")
    block.label:SetText("Then: ...")
    -- Can a place light up while a spell is held over it?
    block:SetScript("OnEnter", function()
        local kind = GetCursorInfo()
        if kind then
            log("block: mouse over while holding " .. show(kind))
            block:LockHighlight()
        end
    end)
    block:SetScript("OnLeave", function() block:UnlockHighlight() end)
    takesDrops(block, "block")

    label(win, "Log", 16, -212)
    logText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    logText:SetPoint("TOPLEFT", 16, -228)
    logText:SetSize(428, 220)
    logText:SetJustifyH("LEFT")
    logText:SetJustifyV("TOP")
    win:Hide()
    watchShiftClicks()
    watchCasts()
end

function Spike.Toggle()
    if not win then
        build()
    end
    win:SetShown(not win:IsShown())
end

---------------------------------------------------------------- cases

local cases = ns.DebugCases

local function add(case)
    case.ticket = "#80"
    cases[#cases + 1] = case
end

-- Every spell in the spellbook: { id, name, sub, passive }, all ranks.
local function book()
    local out, api = {}, C_SpellBook
    local bank = Enum.SpellBookSpellBank.Player
    for line = 1, api.GetNumSpellBookSkillLines() do
        local info = api.GetSpellBookSkillLineInfo(line)
        for i = 1, (info and info.numSpellBookItems or 0) do
            local item = api.GetSpellBookItemInfo(info.itemIndexOffset + i, bank)
            if item and item.spellID then
                out[#out + 1] = { id = item.spellID, name = item.name, sub = item.subName, passive = item.isPassive }
            end
        end
    end
    return out
end

local function cost(id)
    local list = C_Spell.GetSpellPowerCost(id)
    return list and list[1] and show(list[1].cost) or "-"
end

add({
    id = "spells.ranks", kind = "auto",
    question = "Does Name(Rank 1) find another spell than Name? Lists every spell with more than one rank.",
    run = function()
        local byName, order, out = {}, {}, {}
        for _, s in ipairs(book()) do
            if not s.passive then
                if not byName[s.name] then
                    byName[s.name] = {}
                    order[#order + 1] = s.name
                end
                table.insert(byName[s.name], s)
            end
        end
        for _, name in ipairs(order) do
            local list, parts = byName[name], {}
            for i, s in ipairs(list) do
                parts[i] = ("%s=%d cost %s"):format(show(s.sub), s.id, cost(s.id))
            end
            local plain, one = C_Spell.GetSpellInfo(name), C_Spell.GetSpellInfo(name .. "(Rank 1)")
            if #list > 1 or (plain and plain.spellID) ~= (one and one.spellID) then
                out[#out + 1] = ("%s: plain=%s, (Rank 1)=%s; book: %s"):format(name, show(plain and plain.spellID),
                    show(one and one.spellID), table.concat(parts, ", "))
            end
        end
        return ("%d names // "):format(#order) .. (#out == 0 and "no differences" or table.concat(out, " // "))
    end,
})

add({
    id = "spells.small_text", kind = "auto",
    question = "Which small texts are there besides ranks, and does Name(Text) still find the spell?",
    run = function()
        local out = {}
        for _, s in ipairs(book()) do
            if not isBlank(s.sub) and not s.sub:match("^Rank %d+$") then
                local found = C_Spell.GetSpellInfo(s.name .. "(" .. s.sub .. ")")
                out[#out + 1] = ("%s(%s)=%d found=%s passive=%s"):format(s.name, s.sub, s.id,
                    show(found and found.spellID), tostring(s.passive))
            end
        end
        return #out == 0 and "none" or table.concat(out, " // ")
    end,
})

-- Spells of other classes, by ID: healing, damage, both, buffs. Names come from the game.
local OTHERS = { 2061, 139, 17, 1243, 585, 589, 8092, 15237, 527, 528, 586, 133, 116, 1459, 118, 403, 331, 8042, 635,
    19750, 20473, 1752, 1784, 5176, 774, 100, 78, 6673, 1978, 883, 686, 20554 }

add({
    id = "spells.friend_enemy", kind = "auto",
    question = "What does the game say about friendly (H) and enemy (E) spells? (#77)",
    run = function()
        local function say(id, name)
            local help, harm = C_Spell.IsSpellHelpful(id), C_Spell.IsSpellHarmful(id)
            if issecretvalue and (issecretvalue(help) or issecretvalue(harm)) then
                return tostring(name) .. "=secret"
            end
            return ("%s=%s"):format(tostring(name), (help and "H" or "") .. (harm and "E" or "")
                .. ((help or harm) and "" or "-"))
        end
        local mine, other, seen = {}, {}, {}
        for _, s in ipairs(book()) do
            if not s.passive and not seen[s.name] then
                seen[s.name] = true
                mine[#mine + 1] = say(s.id, s.name)
            end
        end
        for _, id in ipairs(OTHERS) do
            other[#other + 1] = say(id, C_Spell.GetSpellName(id))
        end
        return "mine: " .. table.concat(mine, ", ") .. " // by ID: " .. table.concat(other, ", ")
    end,
})

-- The class list from the research (#81): which IDs are real, read while the add-on loads and again now.
local function readList()
    local out = {}
    for class, ids in pairs(ns.ClassSpells) do
        for _, id in ipairs(ids) do
            local name = C_Spell.GetSpellName(id)
            out[id] = { class = class, exists = C_Spell.DoesSpellExist(id), name = not isBlank(name) and name or nil }
        end
    end
    return out
end
local loadedOk, whileLoading = pcall(readList)

add({
    id = "spells.class_list", kind = "auto",
    question = "Is every spell in the class list real, and is every class spell of yours in it? (#81)",
    run = function()
        local now, out, mine = readList(), {}, {}
        local _, _, myClass = UnitClass("player")
        for class, ids in pairs(ns.ClassSpells) do
            local exist, named, early, missing = 0, 0, 0, {}
            for _, id in ipairs(ids) do
                local s = now[id]
                exist, named = exist + (s.exists and 1 or 0), named + (s.name and 1 or 0)
                early = early + (loadedOk and whileLoading[id].name and 1 or 0)
                if not (s.exists and s.name) and #missing < 20 then
                    missing[#missing + 1] = id
                end
                if class == myClass and s.name then
                    mine[s.name] = true
                end
            end
            out[#out + 1] = ("class %d: %d exist, %d named, %d early, of %d%s"):format(class, exist, named,
                early, #ids, #missing > 0 and ", missing " .. table.concat(missing, " ") or "")
        end
        table.sort(out)
        local gaps, seen = {}, {}
        for _, s in ipairs(book()) do
            if not s.passive and not mine[s.name] and not seen[s.name] then
                seen[s.name] = true
                gaps[#gaps + 1] = s.name .. "=" .. s.id
            end
        end
        out[#out + 1] = "in my spellbook but not in the list: " .. (#gaps == 0 and "none" or table.concat(gaps, ", "))
        for _, what in ipairs({ 1310706, 399956, "Frostbolt", "Sinister Strike", "Smite", "Frostblt" }) do
            out[#out + 1] = ("DoesSpellExist(%s)=%s"):format(show(what), show(C_Spell.DoesSpellExist(what)))
        end
        return table.concat(out, " // ")
    end,
})

local OPEN = "Type /bpm spells to open the test window (it stays open for all of these). "

add({
    id = "spells.drag", kind = "guided",
    question = "Can you drop a spell and an item on the code box and on the block?",
    steps = OPEN .. "Open your spellbook. Drag a spell onto the code box, then one onto the block: the block "
        .. "should light up while you hold the spell over it. Do the same with an item from your bags, a usable "
        .. "one and one you can wear. Try a passive spell too, if it can be dragged. Type a word in the box and "
        .. "drop a spell right after it. Nothing may stay on your cursor afterwards. Click Run.",
    run = takeLog,
})

add({
    id = "spells.shift", kind = "guided",
    question = "Does Shift-clicking a spell and an item write it in the code box?",
    steps = OPEN .. "Click in the code box. Shift-click a spell in the spellbook, then a usable item, then a "
        .. "stack of items (does a split box open?), and a passive spell. Then open chat (Enter), and Shift-click "
        .. "a spell: it should go to chat only. Close chat with Escape. Click Run.",
    run = takeLog,
})

add({
    id = "spells.combat", kind = "guided",
    question = "Does all of it work in combat, without an error or a blocked action?",
    steps = OPEN .. "Attack something. In combat: drag a spell and an item onto the code box and onto the block, "
        .. "and Shift-click a spell with the cursor in the code box. Click Run while still in combat.",
    run = takeLog,
})

add({
    id = "spells.rank_cast", kind = "guided",
    question = "Does Renew(Rank 1) cast Rank 1, and plain Renew your highest rank?",
    macro = "/cast [mod:shift,@player] {ranked}(Rank 1); [@player] {ranked}",
    steps = OPEN .. "On your priest: click Macro to cursor and drop it on a bar. Press it without Shift, wait for the "
        .. "cooldown, then press it with Shift held. The log shows which spell was cast each time. Click Run.",
    run = takeLog,
})

add({
    id = "spells.racial_cast", kind = "guided",
    question = "Does /cast with (Racial) behind the name still cast your racial?",
    macro = "/cast {racial}(Racial)",
    steps = OPEN .. "Click Macro to cursor, drop it on a bar and press it. Skip this one if you don't have the "
        .. "racial it names. Click Run.",
    run = takeLog,
})

ns.RegisterSlash("spells", Spike.Toggle)
