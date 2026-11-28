-- PROTOTYPE (#41), throwaway: does live colouring work in WoW's multi-line EditBox?
-- Lives on the prototype/m3-colour branch only. The real Code view (#43) is built from the answer.
--
-- Our colour codes use alpha "fe" (|cfeRRGGBB) so they can be told apart from a pasted link's own
-- |cff… codes: strip() removes ours and the |r that closes them, and keeps everything else.
local _, ns = ...

local Spike = {}
ns.DebugSpikeColour = Spike

local byte, sub = string.byte, string.sub
local PIPE, LC, LR = 124, 99, 114 -- | c r

local OURS = "fe"
local CLASS = {
    command = "ffd100", meta = "ffd100",
    cond = "9fe870", arg = "9fe870", bang = "9fe870", colon = "9fe870", argSep = "9fe870",
    unit = "69ccf0", at = "69ccf0", targetEq = "69ccf0",
    action = "ffffff",
    resetKey = "bbbbbb", resetValue = "bbbbbb",
    semicolon = "ff7f50", comma = "ff7f50", stepSep = "ff7f50", lbracket = "888888", rbracket = "888888",
}

-- plain → display text, and p2d[plainOffset] = displayOffset (0-based offsets, as the box uses).
function Spike.colourise(plain)
    local tokens = ns.Macro.Lexer.lex(plain)
    local out, p2d, d = {}, {}, 0
    p2d[0] = 0
    for _, t in ipairs(tokens) do
        local colour = CLASS[t.kind]
        local open = colour and ("|c" .. OURS .. colour) or ""
        local close = colour and "|r" or ""
        out[#out + 1] = open
        d = d + #open
        for i = t.s, t.e do
            d = d + 1
            p2d[i] = d
        end
        out[#out + 1] = sub(plain, t.s, t.e) .. close
        d = d + #close
    end
    return table.concat(out), p2d
end

-- display → plain text, d2p[displayOffset] = plainOffset, and how many broken codes were seen.
function Spike.strip(display)
    local out, d2p, stack, broken = {}, {}, {}, 0
    local i, n, p = 1, #display, 0
    d2p[0] = 0
    local function keep(s)
        out[#out + 1] = s
        for k = 1, #s do
            p = p + 1
            d2p[i - 1 + k] = p
        end
    end
    local function drop(len)
        for k = 1, len do
            d2p[i - 1 + k] = p
        end
    end
    while i <= n do
        local b = byte(display, i)
        if b == PIPE then
            local nb = byte(display, i + 1)
            if nb == PIPE then
                keep("||")
                i = i + 2
            elseif nb == LC and sub(display, i + 2, i + 3) == OURS
                and sub(display, i + 2, i + 9):match("^%x%x%x%x%x%x%x%x$") then
                stack[#stack + 1] = true
                drop(10)
                i = i + 10
            elseif nb == LC then
                stack[#stack + 1] = false -- someone else's colour (a link): kept
                keep(sub(display, i, i + 9))
                i = i + 10
            elseif nb == LR then
                if table.remove(stack) then
                    drop(2)
                else
                    keep("|r")
                end
                i = i + 2
            else
                if nb ~= 72 and nb ~= 104 and nb ~= 84 and nb ~= 116 and nb ~= 65 and nb ~= 97 then
                    broken = broken + 1 -- not ||, |c, |r, |H, |h, |T, |t, |A, |a
                end
                keep("|")
                i = i + 1
            end
        else
            keep(sub(display, i, i))
            i = i + 1
        end
    end
    return table.concat(out), d2p, broken
end

local function visible(s)
    return (s:gsub("|", "¦"):gsub("\n", "⏎\n"))
end

---------------------------------------------------------------- the test window

local win, log
Spike.mode = "now" -- "now": re-colour inside OnTextChanged; "frame": on the next frame
Spike.stats = { changes = 0, recoloured = 0, broken = 0, caretMoved = 0 }

local function report(edit, raw, caretBefore, plain, pc, display, caretAfter)
    local st = Spike.stats
    log:SetText(("mode=%s changes=%d recoloured=%d broken=%d caretMoved=%d\n"
        .. "caret raw=%d → plain=%d → set=%d, box says %d\nplain: %s\n\nraw as received:\n%s\n\ndisplay sent:\n%s")
        :format(Spike.mode, st.changes, st.recoloured, st.broken, st.caretMoved,
            caretBefore, pc, caretAfter, edit:GetCursorPosition(), visible(plain), visible(raw), visible(display)))
end

local busy = false
local function recolour(edit)
    local raw = edit:GetText()
    local caretBefore = edit:GetCursorPosition()
    local plain, d2p, broken = Spike.strip(raw)
    local pc = d2p[caretBefore] or #plain
    local display, p2d = Spike.colourise(plain)
    local st = Spike.stats
    st.broken = st.broken + broken
    local target = p2d[pc] or #display
    if display ~= raw then
        busy = true
        edit:SetText(display)
        edit:SetCursorPosition(target)
        busy = false
        st.recoloured = st.recoloured + 1
        if edit:GetCursorPosition() ~= target then
            st.caretMoved = st.caretMoved + 1
        end
    end
    Spike.lastPlain = plain
    report(edit, raw, caretBefore, plain, pc, display, target)
end

local function build()
    win = CreateFrame("Frame", "BlueprintMacroSpikeColour", UIParent, "ButtonFrameTemplate")
    win:SetSize(720, 560)
    win:SetPoint("CENTER", 0, 40)
    win:SetFrameStrata("DIALOG")
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    if ButtonFrameTemplate_HidePortrait then
        ButtonFrameTemplate_HidePortrait(win)
    end
    if win.SetTitle then
        win:SetTitle("PROTOTYPE #41: live colouring")
    end

    local scroll = ns.UI.ScrollFrame(win)
    scroll:SetPoint("TOPLEFT", 14, -64)
    scroll:SetPoint("TOPRIGHT", -34, -64)
    scroll:SetHeight(150)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject("GameFontHighlight")
    edit:SetMaxLetters(0)
    edit:SetWidth(640)
    scroll:SetScrollChild(edit)
    edit:SetScript("OnEscapePressed", edit.ClearFocus)
    edit:SetScript("OnTextChanged", function(self, userInput)
        if busy or not userInput then
            return
        end
        Spike.stats.changes = Spike.stats.changes + 1
        if Spike.mode == "now" then
            recolour(self)
        else
            C_Timer.After(0, function() recolour(self) end)
        end
    end)
    Spike.edit = edit

    local mode = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    mode:SetSize(200, 22)
    mode:SetPoint("TOPLEFT", 14, -34)
    local function label()
        mode:SetText(Spike.mode == "now" and "Mode: re-colour now" or "Mode: next frame")
    end
    label()
    mode:SetScript("OnClick", function()
        Spike.mode = Spike.mode == "now" and "frame" or "now"
        label()
    end)
    local reset = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    reset:SetSize(160, 22)
    reset:SetPoint("LEFT", mode, "RIGHT", 6, 0)
    reset:SetText("Load sample macro")
    reset:SetScript("OnClick", function()
        Spike.stats = { changes = 0, recoloured = 0, broken = 0, caretMoved = 0 }
        local sample = "#showtooltip\n/cast [@mouseover,help,nodead][] Flash Heal; Smite\n"
            .. "/castsequence reset=8,target Sinister Strike, Eviscerate"
        local display = Spike.colourise(sample)
        busy = true
        edit:SetText(display)
        busy = false
        edit:SetFocus()
        recolour(edit)
    end)

    local logScroll = ns.UI.ScrollFrame(win)
    logScroll:SetPoint("TOPLEFT", scroll, "BOTTOMLEFT", 0, -14)
    logScroll:SetPoint("BOTTOMRIGHT", -34, 30)
    log = CreateFrame("EditBox", nil, logScroll)
    log:SetMultiLine(true)
    log:SetAutoFocus(false)
    log:SetFontObject("GameFontHighlightSmall")
    log:SetWidth(640)
    log:SetScript("OnEscapePressed", log.ClearFocus)
    logScroll:SetScrollChild(log)
end

function Spike.Toggle()
    if not win then
        build()
    end
    win:SetShown(not win:IsShown())
end

---------------------------------------------------------------- cases

local cases = ns.DebugCases

local function scratch()
    if not Spike.box then
        local eb = CreateFrame("EditBox", nil, UIParent)
        eb:SetMultiLine(true)
        eb:SetAutoFocus(false)
        eb:SetFontObject("GameFontHighlight")
        eb:SetMaxLetters(0)
        eb:SetSize(300, 100)
        eb:SetPoint("TOPLEFT", UIParent, "BOTTOMRIGHT", 100, -100) -- off screen
        Spike.box = eb
    end
    return Spike.box
end

local COLOURED = "|cfeff0000ab|r" -- 14 bytes, 2 visible letters

cases[#cases + 1] = {
    id = "spike.units", ticket = "#41", kind = "auto",
    question = "In a multi-line box, does the cursor count colour-code bytes? ||cfeff0000ab||r is 14 bytes, "
        .. "2 letters. Does GetText return the codes, and what is GetNumLetters?",
    run = function(ctx)
        local eb = scratch()
        eb:SetText(COLOURED)
        eb:SetCursorPosition(999)
        local endPos = eb:GetCursorPosition()
        return "end=" .. ctx.show(endPos) .. " (14=bytes with codes, 2=letters)"
            .. " // getText same=" .. ctx.show(eb:GetText() == COLOURED)
            .. " // numLetters=" .. ctx.show(eb:GetNumLetters())
    end,
}

cases[#cases + 1] = {
    id = "spike.inside", ticket = "#41", kind = "auto",
    question = "Where does the cursor go when set inside a colour code? (Positions 0..14 of ||cfeff0000ab||r.)",
    run = function()
        local eb = scratch()
        eb:SetText(COLOURED)
        local got = {}
        for p = 0, 14 do
            eb:SetCursorPosition(p)
            got[#got + 1] = p .. "→" .. eb:GetCursorPosition()
        end
        return table.concat(got, " ")
    end,
}

cases[#cases + 1] = {
    id = "spike.insert", ticket = "#41", kind = "auto",
    question = "Insert(\"X\") with the cursor after the letters (before ||r): what text comes back?",
    run = function(ctx)
        local eb = scratch()
        eb:SetText(COLOURED)
        eb:SetCursorPosition(12)
        eb:Insert("X")
        return "text=" .. ctx.show(visible(eb:GetText())) .. " cursor=" .. ctx.show(eb:GetCursorPosition())
    end,
}

cases[#cases + 1] = {
    id = "spike.roundtrip", ticket = "#41", kind = "auto",
    question = "Our own strip(colourise(text)) == text for the sample macros (pure, but run in game too).",
    run = function()
        local samples = {
            "#showtooltip\n/cast [@mouseover,help,nodead][] Flash Heal; Smite",
            "/castsequence reset=8,target Sinister Strike, Eviscerate",
            "/run print(\"a||b\")",
            "/use |cffa335ee|Hitem:19019::::::::60:::::|h[Thunderfury]|h|r",
        }
        local bad = {}
        for i, s in ipairs(samples) do
            local display = Spike.colourise(s)
            local back = Spike.strip(display)
            if back ~= s then
                bad[#bad + 1] = i .. ":" .. visible(back)
            end
        end
        return #bad == 0 and "all " .. #samples .. " round-trip" or ("broken " .. table.concat(bad, " | "))
    end,
}

cases[#cases + 1] = {
    id = "spike.live", ticket = "#41", kind = "guided",
    question = "Does live colouring hold up while typing: colours right, cursor where you expect, no stray "
        .. "||c or ¦ codes, in both modes?",
    steps = "Type /bpm spike to open the test window (it is separate from the main window). Click Load sample "
        .. "macro. Then, in \"re-colour now\" mode: type in the middle of a spell name; type at the very end; "
        .. "Backspace across a coloured boundary (e.g. the [ before @mouseover); Enter to make a new line; "
        .. "Ctrl+V a macro; type a || (it should show as one ||); Shift-click an item into the box. Watch the "
        .. "cursor after each key and the counters at the top of the log. Then click the mode button "
        .. "(next frame) and repeat a few. Click Run: it copies the counters and the last text.",
    run = function(ctx)
        local st = Spike.stats
        return ("mode=%s changes=%d recoloured=%d broken=%d caretMoved=%d plain=%s"):format(Spike.mode,
            st.changes, st.recoloured, st.broken, st.caretMoved, ctx.show(Spike.lastPlain))
    end,
}

ns.RegisterSlash("spike", Spike.Toggle)
