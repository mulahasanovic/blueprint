-- In-game test cases. Dev builds only. Case text is developer-facing data, so it stays English.
--
-- Fields:
--   id        stable, unique; shows up in the report
--   ticket    the GitHub issue that asked the question
--   kind      "auto" (runs without you) or "guided" (needs you to do something)
--   question  what we want to learn; guided questions are answered Yes / No
--   steps     guided only: what to do
--   macro     guided only: body of the BPM_TEST macro ("Macro to cursor" puts it on your cursor)
--   run       function(ctx) -> result string; for guided cases it runs when you click Run
local _, ns = ...

local cases = {}
ns.DebugCases = cases

local function add(case)
    cases[#cases + 1] = case
end

-- SecureCmdOptionParse probe: one auto case per options string.
local function probe(id, options, question, ticket)
    add({
        id = id,
        ticket = ticket or "#5",
        kind = "auto",
        question = question,
        run = function(ctx)
            return ctx.parse(options)
        end,
        options = options,
    })
end

---------------------------------------------------------------- environment

add({
    id = "env.build", ticket = "#5", kind = "auto",
    question = "Client version, build, date and interface number (for the TOC).",
    run = function(ctx) return ctx.show(GetBuildInfo()) end,
})

add({
    id = "env.project", ticket = "#5", kind = "auto",
    question = "WOW_PROJECT_ID, WOW_PROJECT_CAMELOT, WOW_PROJECT_MAINLINE.",
    run = function(ctx)
        return ctx.show(WOW_PROJECT_ID, WOW_PROJECT_CAMELOT, WOW_PROJECT_MAINLINE)
    end,
})

add({
    id = "env.player", ticket = "#5", kind = "auto",
    question = "Locale, class and level.",
    run = function(ctx)
        local _, class = UnitClass("player")
        return ctx.show(GetLocale(), class, UnitLevel("player"))
    end,
})

add({
    id = "env.macro_slots", ticket = "#5", kind = "auto",
    question = "Macro slot limits (Constants.MacroConsts, then the old globals) and slots in use.",
    run = function(ctx)
        local consts = Constants and Constants.MacroConsts or {}
        return "consts=" .. ctx.show(consts.MAX_ACCOUNT_MACROS, consts.MAX_CHARACTER_MACROS)
            .. " // globals=" .. ctx.show(MAX_ACCOUNT_MACROS, MAX_CHARACTER_MACROS)
            .. " // used=" .. ctx.show(GetNumMacros())
    end,
})

---------------------------------------------------------------- option parsing (#3 section 12)

probe("parse.baseline", "[help] a; b", "Baseline. With no friendly target: b.")
probe("parse.case_cond", "[NoCombat] a; b", "Are conditionals case-sensitive? Out of combat: a if not.")
probe("parse.case_help", "[Help] a; b", "Case of a target conditional.")
probe("parse.ws_inside", "[ nocombat ] a; b", "Whitespace inside brackets. Out of combat: a if allowed.")
probe("parse.ws_comma", "[nocombat , noflying] a; b", "Whitespace around a comma.")
probe("parse.ws_colon", "[nocombat,nomod: shift] a; b", "Space after a colon (don't hold Shift).")
probe("parse.trim", "  [nocombat]   a  ;  b  ", "Is the value trimmed? Look for spaces in the result.")
probe("parse.no_space", "[nocombat]a;b", "No spaces at all.")
probe("parse.at_last", "[nocombat,@player] a", "@unit after another condition. Expect target=player.")
probe("parse.at_first", "[@player,nocombat] a", "@unit first.")
probe("parse.two_at", "[@focus,@player] a", "Two @ in one group: which target wins?")
probe("parse.target_eq", "[target=player] a", "target= spelling.")
probe("parse.target_eq_ws", "[target = player] a", "target = with spaces.")
probe("parse.at_ws", "[@ player] a", "Space after @.")
probe("parse.nohelp", "[nohelp] a; b", "nohelp with no target: a (nohelp is true with no target).")
probe("parse.commas_outside", "a,b,c", "Commas outside brackets are part of the value?")
probe("parse.unknown_cond", "[fakecond] a; b", "Unknown conditional: error, false or true?")
probe("parse.unknown_no", "[nofakecond] a; b", "Negated unknown conditional.")
probe("parse.empty_group", "[] a; b", "[] always true: a.")
probe("parse.space_group", "[ ] a; b", "[ ] with a space: same as []?")
probe("parse.empty_last", "[combat] a;", "Trailing ; out of combat: nil or empty string?")
probe("parse.unclosed", "[nocombat a; b", "Unclosed bracket.")
probe("parse.stray_close", "nocombat] a; b", "Stray ].")
probe("parse.after_action", "a [nocombat] b; c", "A group after value text.")
probe("parse.pipe", "a||b", "Pipes in a value.")
probe("parse.link", "|cffffffff|Hitem:6948::::::::1:::::::|h[Hearthstone]|h|r",
    "An item link as the value (its [Name] looks like a group).")

add({
    id = "parse.forever_conds", ticket = "#5", kind = "auto",
    question = "advflyable, house and pvpcombat right now. Re-run in a house plot or a dragonriding zone.",
    run = function(ctx)
        return "advflyable " .. ctx.parse("[advflyable] y; n")
            .. " // house " .. ctx.parse("[house] y; n")
            .. " // pvpcombat " .. ctx.parse("[pvpcombat] y; n")
    end,
})

---------------------------------------------------------------- spell lookups

add({
    id = "spell.bang", ticket = "#5", kind = "auto",
    question = "Does a leading ! break spell lookup? (castsequence ! hypothesis, #3 section 3)",
    run = function(ctx)
        local f = C_Spell.GetSpellIDForSpellIdentifier
        return "PW:S=" .. ctx.show(f("Power Word: Shield"))
            .. " // !PW:S=" .. ctx.show(f("!Power Word: Shield"))
            .. " // lower=" .. ctx.show(f("power word: shield"))
            .. " // Stealth=" .. ctx.show(f("Stealth"))
            .. " // !Stealth=" .. ctx.show(f("!Stealth"))
    end,
})

add({
    id = "spell.info", ticket = "#6", kind = "auto",
    question = "C_Spell.GetSpellInfo by lowercase name and by ID (for the name lookup functions).",
    run = function(ctx)
        local byName = C_Spell.GetSpellInfo("power word: fortitude")
        local byId = C_Spell.GetSpellInfo(21562)
        return "byName=" .. ctx.show(byName and byName.name, byName and byName.spellID)
            .. " // byId=" .. ctx.show(byId and byId.name, byId and byId.spellID)
    end,
})

---------------------------------------------------------------- EditBox (Q23)

add({
    id = "editbox.units", ticket = "#6", kind = "auto",
    question = "Are EditBox cursor positions and GetNumLetters bytes or characters? \"üü\" is 2 chars, 4 bytes.",
    run = function(ctx)
        local eb = ctx.scratchEditBox()
        eb:SetText("üü")
        eb:SetCursorPosition(99)
        local endPos = eb:GetCursorPosition()
        eb:SetCursorPosition(1)
        local onePos = eb:GetCursorPosition()
        return "end=" .. ctx.show(endPos) .. " (4=bytes, 2=chars)"
            .. " // set(1)->" .. ctx.show(onePos)
            .. " // numLetters=" .. ctx.show(eb:GetNumLetters())
    end,
})

add({
    id = "editbox.secret", ticket = "#6", kind = "auto",
    question = "Does our own EditBox return secret text or cursor values?",
    run = function(ctx)
        local eb = ctx.scratchEditBox()
        eb:SetText("abc")
        local isSecret = issecretvalue or function() return "no issecretvalue()" end
        return "text=" .. ctx.show(isSecret(eb:GetText()))
            .. " // cursor=" .. ctx.show(isSecret(eb:GetCursorPosition()))
    end,
})

---------------------------------------------------------------- macro storage (255 limit)

add({
    id = "store.ascii", ticket = "#5", kind = "auto",
    question = "EditMacro with 300 ASCII chars: how many are kept?",
    run = function(ctx)
        return ctx.storeAndRead(string.rep("a", 300))
    end,
})

add({
    id = "store.cyrillic", ticket = "#5", kind = "auto",
    question = "EditMacro with 200 Cyrillic chars (400 bytes): 255 bytes or all 200 chars kept?",
    run = function(ctx)
        return ctx.storeAndRead(string.rep("ж", 200))
    end,
})

add({
    id = "store.cyrillic_reload", ticket = "#5", kind = "guided",
    question = "After /reload, is the BPM_STORE macro the same length as store.cyrillic said?",
    steps = "Run store.cyrillic first (Run all auto does it). Type /reload, reopen /bpm debug, "
        .. "come back here and click Run. Answer Yes if the numbers match store.cyrillic.",
    run = function(ctx)
        return ctx.readStore()
    end,
})

add({
    id = "store.pipe_api", ticket = "#6", kind = "auto",
    question = "EditMacro with \"a|b\": does GetMacroBody return a|b or a||b?",
    run = function(ctx)
        return ctx.storeAndRead("a|b")
    end,
})

---------------------------------------------------------------- guided: modifiers

add({
    id = "mod.case", ticket = "#5", kind = "guided",
    question = "Are modifier arguments case-sensitive?",
    steps = "Hold Shift and click Run. Answer Yes once the result shows shift=true.",
    run = function(ctx)
        return "shift=" .. ctx.show(IsShiftKeyDown() and true or false)
            .. " // mod:shift " .. ctx.parse("[mod:shift] a; b")
            .. " // mod:SHIFT " .. ctx.parse("[mod:SHIFT] a; b")
            .. " // MOD:shift " .. ctx.parse("[MOD:shift] a; b")
            .. " // mod: shift " .. ctx.parse("[mod: shift] a; b")
    end,
})

add({
    id = "mod.ctrlalt", ticket = "#3", kind = "guided",
    question = "Does [mod:ctrlalt] mean Ctrl and Alt together?",
    steps = "Hold Ctrl and Alt and click Run. Then hold only Ctrl and click Run again; "
        .. "the result keeps the last run, so add a note with the first one.",
    run = function(ctx)
        return "ctrl=" .. ctx.show(IsControlKeyDown() and true or false)
            .. " alt=" .. ctx.show(IsAltKeyDown() and true or false)
            .. " // mod:ctrlalt " .. ctx.parse("[mod:ctrlalt] a; b")
            .. " // mod:ctrl,mod:alt " .. ctx.parse("[mod:ctrl,mod:alt] a; b")
    end,
})

---------------------------------------------------------------- guided: macros from HANDOFF.md

local function macroCase(id, ticket, question, macro, steps)
    add({
        id = id, ticket = ticket, kind = "guided",
        question = question, macro = macro,
        steps = steps or "Click Macro to cursor, drop it on an action bar slot, press it, then answer.",
    })
end

macroCase("handoff.1_branches", "#5",
    "Does each branch behave as written? (Shift: Shield on you; mouseover friend: Flash Heal; enemy: Smite)",
    "#showtooltip\n/cast [mod:shift,@player] Power Word: Shield; [@mouseover,help,nodead] Flash Heal; "
        .. "[harm] Smite; Flash Heal",
    "Click Macro to cursor, drop it on a bar. Try it with Shift, with a friendly mouseover, "
        .. "with an enemy target, and with nothing. Use Lesser Heal if you don't have Flash Heal yet (note it).")

macroCase("handoff.2_focus", "#5",
    "Does it cast on your focus when you have a hostile focus?",
    "#showtooltip\n/stopcasting\n/cast [@focus,harm,exists] Shadow Word: Pain; Shadow Word: Pain")

macroCase("handoff.3_sequence", "#5",
    "Does it step through Pain, Smite, Smite? (Press it on an enemy.)",
    "/castsequence Shadow Word: Pain, Smite, Smite")

macroCase("handoff.4_reset", "#5",
    "Does it restart at Pain after you change target, and after you leave combat?",
    "/castsequence reset=target/combat Shadow Word: Pain, Smite, Smite")

macroCase("handoff.5_click", "#5",
    "Put a Power Word: Fortitude macro in action slot 1. Does this macro FAIL to run it? (Yes = blocked)",
    "/click ActionButton1")

add({
    id = "handoff.6_editor_255", ticket = "#5", kind = "guided",
    question = "Does the Blizzard macro editor stop you at 255 characters?",
    steps = "Type /macro, open any macro you don't mind (or BPM_TEST), keep typing past 255. "
        .. "Note what the counter shows. Don't save if it's your own macro.",
})

add({
    id = "editor.pipe", ticket = "#6", kind = "guided",
    question = "Does the macro editor store a typed | as || ? (Yes = it doubles it)",
    steps = "Click Macro to cursor once (this creates BPM_TEST), then press Escape to drop it. "
        .. "Type /macro, open BPM_TEST, replace its text with a|b, save and close. Click Run.",
    macro = "/run print('BPM')",
    run = function(ctx)
        return ctx.readMacro()
    end,
})

---------------------------------------------------------------- guided: syntax edges (#3)

macroCase("meta.upper", "#5",
    "Does #Showtooltip (capital S) still set the icon to Power Word: Fortitude?",
    "#Showtooltip Power Word: Fortitude\n/run print('BPM: meta.upper pressed')",
    "Click Macro to cursor and drop it on a bar. Look at the icon (don't need to press it).")

macroCase("meta.line3", "#5",
    "Does #showtooltip on line 3 still set the icon to Power Word: Fortitude?",
    "/run print('BPM: line 1')\n/run print('BPM: line 2')\n#showtooltip Power Word: Fortitude",
    "Click Macro to cursor and drop it on a bar. Look at the icon.")

macroCase("line.dashdash", "#5",
    "Is the \"-- bpm test\" line sent as a chat message? (Do this alone, somewhere quiet.)",
    "-- bpm test\n/run print('BPM: after the -- line')")

macroCase("line.unknown_cmd", "#5",
    "After an unknown command, does the next line still run (prints \"BPM: line 2 ran\")?",
    "/bpmfakecommand\n/run print('BPM: line 2 ran')")

macroCase("line.leading_ws", "#6",
    "Does an indented line still run (prints \"BPM: indented line ran\")?",
    "  /run print('BPM: indented line ran')")

macroCase("line.no_space", "#3",
    "Does /cast[nocombat] (no space) cast Power Word: Fortitude? (Expected: no, unknown command)",
    "/cast[nocombat] Power Word: Fortitude")

macroCase("cast.spell_id", "#5",
    "Does /cast 21562 cast Power Word: Fortitude?",
    "/cast 21562")

macroCase("use.item_id", "#5",
    "Does /use item:6948 start casting your Hearthstone? (Move to cancel it.)",
    "/use item:6948")

macroCase("seq.control", "#5",
    "Control: does this go Fortitude, then Flash Heal, then Fortitude again?",
    "/castsequence Power Word: Fortitude, Flash Heal")

macroCase("seq.bang", "#5",
    "With ! on step 1: does it still advance to Flash Heal on the second press?",
    "/castsequence !Power Word: Fortitude, Flash Heal")

macroCase("seq.reset3", "#5",
    "reset=3: press once, wait 5 seconds, press again. Does it cast Fortitude again (Yes = reset worked)?",
    "/castsequence reset=3 Power Word: Fortitude, Flash Heal")

macroCase("seq.reset8", "#5",
    "reset=8: press once, wait 10 seconds, press again. Does it cast Fortitude again (Yes = reset worked)?",
    "/castsequence reset=8 Power Word: Fortitude, Flash Heal")
