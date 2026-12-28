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
--
-- Text fields may use spell roles from Debug/Spells.lua: {harm1}, {harm2}, {self1}, {self2},
-- {toggle} become the name of a spell you know, and {harm1.id} etc. its spell ID.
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
    id = "env.spells", ticket = "#5", kind = "auto",
    question = "Which known spells the cases use for each role (id, name, known).",
    run = function(ctx)
        local picks = ns.DebugSpells.Pick()
        local parts = {}
        for _, role in ipairs(ns.DebugSpells.ROLES) do
            local p = picks[role.key]
            parts[#parts + 1] = role.key .. "=" .. ctx.show(p.id, p.name, p.known)
        end
        return table.concat(parts, " // ")
    end,
})

add({
    id = "spell.bang", ticket = "#5", kind = "auto",
    question = "Does a leading ! break spell lookup? (castsequence ! hypothesis, #3 section 3)",
    run = function(ctx)
        local f = C_Spell.GetSpellIDForSpellIdentifier
        local picks = ns.DebugSpells.Pick()
        local out = {}
        for _, key in ipairs({ "toggle", "harm1" }) do
            local name = picks[key].name
            out[#out + 1] = key .. "=" .. ctx.show(f(name))
                .. " !" .. key .. "=" .. ctx.show(f("!" .. name))
                .. " lower=" .. ctx.show(f(name:lower()))
        end
        return table.concat(out, " // ")
    end,
})

add({
    id = "spell.info", ticket = "#6", kind = "auto",
    question = "C_Spell.GetSpellInfo by lowercase name and by ID (for the name lookup functions).",
    run = function(ctx)
        local p = ns.DebugSpells.Pick().harm1
        local byName = C_Spell.GetSpellInfo(p.name:lower())
        local byId = C_Spell.GetSpellInfo(p.id)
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
        return ctx.storeAndRead(string.rep("a", 300), "BPM_S_ASCII")
    end,
})

add({
    id = "store.cyrillic", ticket = "#5", kind = "auto",
    question = "EditMacro with 200 Cyrillic chars (400 bytes): 255 bytes or all 200 chars kept?",
    run = function(ctx)
        return ctx.storeAndRead(string.rep("ж", 200), "BPM_S_CYR200")
    end,
})

add({
    id = "store.pipe_api", ticket = "#6", kind = "auto",
    question = "EditMacro with \"a|b\": does GetMacroBody return a|b or a||b?",
    run = function(ctx)
        return ctx.storeAndRead("a|b", "BPM_S_PIPE")
    end,
})

---------------------------------------------------------------- round 2 (after run 1, 2026-11-28)
-- Run 1 showed unknown conditionals evaluate TRUE, so probes built on nocombat (also true out of
-- combat) couldn't tell "parsed" from "unknown". These use combat, which is false out of combat:
-- b = the client understood it, a = it was treated as unknown.

probe("parse2.baseline", "[combat] a; b", "Baseline out of combat: b.")
probe("parse2.case_upper", "[Combat] a; b", "Capitalised: a = case-sensitive (unknown, so true).")
probe("parse2.case_all", "[COMBAT] a; b", "All caps.")
probe("parse2.ws_inside", "[ combat ] a; b", "Spaces on both sides inside the brackets.")
probe("parse2.ws_lead", "[ combat] a; b", "Space after [.")
probe("parse2.ws_trail", "[combat ] a; b", "Space before ].")
probe("parse2.ws_comma_after", "[nocombat, combat] a; b", "Space after a comma.")
probe("parse2.ws_comma_before", "[combat ,nocombat] a; b", "Space before a comma.")
probe("parse2.colon_after", "[mod: shift] a; b", "Space after a colon (don't hold Shift): b = understood.")
probe("parse2.colon_before", "[mod :shift] a; b", "Space before a colon.")
probe("parse2.no_space", "[combat]a;b", "No spaces at all.")
probe("parse2.no_split", "[no combat] a; b", "Space between no and the name.")
probe("parse2.unknown_and", "[fakecond,combat] a; b", "Unknown AND false: b = the unknown one is just skipped.")
probe("parse2.missing_at", "[mouseover] a; b", "Missing @: is mouseover an unknown conditional (a)?")
probe("parse2.at_order", "[@player,@focus] a", "Two @ the other way round: does the last one win?")
probe("parse2.at_before_bad", "[@player,fakecond] a", "Target with an unknown condition.")

add({
    id = "store2.ascii_cap", ticket = "#5", kind = "auto",
    question = "Exactly 255 and 256 ASCII characters: are both kept whole?",
    run = function(ctx)
        return "255: " .. ctx.storeAndRead(string.rep("b", 255), "BPM_S_A255")
            .. " // 256: " .. ctx.storeAndRead(string.rep("c", 256), "BPM_S_A256")
    end,
})

add({
    id = "store2.cyrillic_cap", ticket = "#5", kind = "auto",
    question = "300 Cyrillic characters (600 bytes): how many characters are kept?",
    run = function(ctx)
        return ctx.storeAndRead(string.rep("ж", 300), "BPM_S_CYR300")
    end,
})

add({
    id = "store2.mixed_cap", ticket = "#5", kind = "auto",
    question = "250 ASCII + 10 Cyrillic (260 chars, 270 bytes): where is it cut?",
    run = function(ctx)
        return ctx.storeAndRead(string.rep("d", 250) .. string.rep("ж", 10), "BPM_S_MIX")
    end,
})

add({
    id = "store2.after_relog", ticket = "#5", kind = "guided",
    question = "After logging out and back in, are the stored lengths the same as before?",
    steps = "Run all auto first. Then log out to character select (not just /reload), log back in, "
        .. "open /bpm debug, come back here and click Run. Answer Yes if every length matches "
        .. "store.ascii, store.cyrillic, store2.*. Don't click Clean up before this.",
    run = function(ctx)
        local out = {}
        for _, name in ipairs({ "BPM_S_ASCII", "BPM_S_CYR200", "BPM_S_A255", "BPM_S_A256",
                                "BPM_S_CYR300", "BPM_S_MIX", "BPM_S_PIPE" }) do
            out[#out + 1] = name .. ": " .. ctx.readStore(name)
        end
        return table.concat(out, " // ")
    end,
})

add({
    id = "env.spellbook", ticket = "#5", kind = "auto",
    question = "Every active spell in your spellbook (id:name), to choose test spells properly.",
    run = function(ctx)
        local book = C_SpellBook
        local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
        if not (book and book.GetNumSpellBookSkillLines and bank) then
            return "C_SpellBook skill-line API not available"
        end
        local out = {}
        for line = 1, book.GetNumSpellBookSkillLines() do
            local info = book.GetSpellBookSkillLineInfo(line)
            if info and info.numSpellBookItems then
                for i = 1, info.numSpellBookItems do
                    local item = book.GetSpellBookItemInfo(info.itemIndexOffset + i, bank)
                    if item and item.spellID and not item.isPassive and not item.isOffSpec then
                        out[#out + 1] = item.spellID .. ":" .. tostring(item.name)
                    end
                end
            end
        end
        return ctx.show(#out) .. " spells // " .. table.concat(out, ", ")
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
-- Written for a low-level Rogue in Durotar (a Priest works too). Fight a boar or scorpid.

local function macroCase(id, ticket, question, macro, steps)
    add({
        id = id, ticket = ticket, kind = "guided",
        question = question, macro = macro,
        steps = steps or "Click Macro to cursor, drop it on an action bar slot, press it, then answer.",
    })
end

macroCase("handoff.1_branches", "#5",
    "Does each branch behave as written? Shift: {self1}. Enemy under the mouse: {harm1} on it. "
        .. "Enemy target: {harm2}. Nothing: {self2}.",
    "#showtooltip\n/cast [mod:shift,@player] {self1}; [@mouseover,harm,nodead] {harm1}; [harm] {harm2}; {self2}",
    "Click Macro to cursor, drop it on a bar. Try it with Shift held, with your mouse over an enemy "
        .. "you're next to, with an enemy targeted, and with no target. Note any branch that misbehaves.")

macroCase("handoff.2_focus", "#5",
    "With an enemy as focus (/focus) and a different enemy targeted, does it hit the focus?",
    "#showtooltip\n/stopcasting\n/cast [@focus,harm,exists] {harm1}; {harm1}",
    "Stand next to two enemies. Target one and type /focus, then target the other. "
        .. "Click Macro to cursor, drop it on a bar, press it.")

macroCase("handoff.3_sequence", "#5",
    "On an enemy, does it go {harm1}, {harm2}, {harm2}, then start over?",
    "/castsequence {harm1}, {harm2}, {harm2}")

macroCase("handoff.4_reset", "#5",
    "Does it restart at {harm1} after you change target, and after you leave combat?",
    "/castsequence reset=target/combat {harm1}, {harm2}, {harm2}")

macroCase("handoff.5_click", "#5",
    "Put any macro that casts {self1} in action slot 1. Does this macro FAIL to run it? (Yes = blocked)",
    "/click ActionButton1")

add({
    id = "handoff.6_editor_255", ticket = "#5", kind = "guided",
    question = "Does the Blizzard macro editor stop you at 255 characters?",
    steps = "Type /macro, open BPM_TEST (click Macro to cursor once, then Escape, to create it), "
        .. "and keep typing past 255. Note what the counter shows.",
    macro = "/run print('BPM')",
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
    "Does #Showtooltip (capital S) still set the button's icon to {self1}?",
    "#Showtooltip {self1}\n/run print('BPM: meta.upper pressed')",
    "Click Macro to cursor and drop it on a bar. Look at the icon (no need to press it).")

macroCase("meta.line3", "#5",
    "Does #showtooltip on line 3 still set the button's icon to {self1}?",
    "/run print('BPM: line 1')\n/run print('BPM: line 2')\n#showtooltip {self1}",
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
    "Does /cast[nocombat] (no space) cast {self1}? (Expected: no, it's an unknown command)",
    "/cast[nocombat] {self1}")

macroCase("cast.spell_id", "#5",
    "Does /cast {self1.id} cast {self1}?",
    "/cast {self1.id}")

macroCase("use.item_id", "#5",
    "Does /use item:6948 start casting your Hearthstone? (Move to cancel it.)",
    "/use item:6948")

macroCase("seq.control", "#5",
    "Control: on an enemy, does it go {harm1}, then {harm2}, then {harm1} again?",
    "/castsequence {harm1}, {harm2}")

macroCase("seq.bang", "#5",
    "With ! on step 1: on an enemy, does it still advance to {harm2} on the second press?",
    "/castsequence !{harm1}, {harm2}")

macroCase("seq.bang_toggle", "#3",
    "Out of combat: does pressing this twice keep you in {toggle} (the ! stops it toggling off)?",
    "/cast !{toggle}")

macroCase("seq.reset3", "#5",
    "reset=3: on an enemy, press once, wait 5 seconds, press again. Does it use {harm1} again (Yes = reset worked)?",
    "/castsequence reset=3 {harm1}, {harm2}")

macroCase("seq.reset8", "#5",
    "reset=8: on an enemy, press once, wait 10 seconds, press again. Does it use {harm1} again (Yes = reset worked)?",
    "/castsequence reset=8 {harm1}, {harm2}")

---------------------------------------------------------------- round 3 (after the M1 specs, 2026-11-28)
-- Questions the specs left "pending #5": docs/spec/ast.md, validator.md, round-trip.md.

-- Other classes' spells. Their names come from their IDs (which works for any spell), so the
-- lookup by name is what's being tested.
local OTHER_CLASS = { 133, 116, 12294, 585, 5176 } -- Fireball, Frostbolt, Mortal Strike, Smite, Wrath

add({
    id = "spell3.unlearned_by_name", ticket = "#10", kind = "auto",
    question = "Does C_Spell.GetSpellInfo(name) find spells you don't have (other classes)? "
        .. "Decides whether spellUnknown can tell a typo from someone else's spell.",
    run = function(ctx)
        local out = {}
        for _, id in ipairs(OTHER_CLASS) do
            local name = C_Spell.GetSpellName(id)
            local info = name and C_Spell.GetSpellInfo(name)
            local known = C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(id)
            out[#out + 1] = id .. ":" .. ctx.show(name) .. " byName=" .. ctx.show(info and info.spellID)
                .. " known=" .. ctx.show(known)
        end
        out[#out + 1] = "typo byName=" .. ctx.show(C_Spell.GetSpellInfo("Fireballl") ~= nil)
        return table.concat(out, " // ")
    end,
})

-- #64: names by ID already work for other classes (the case above). Still open: icons, and whether
-- the game has the answer right at login, before anything asked for these spells. So this asks once
-- while the add-on loads. Two IDs where retail and older clients differ, to see which Forever uses.
local CLASS_SPELLS = {
    { "Warrior", 1464 }, { "Paladin", 19750 }, { "Hunter", 185358 }, { "Hunter", 3044 }, { "Rogue", 1856 },
    { "Priest", 2060 }, { "Death Knight", 49998 }, { "Shaman", 188196 }, { "Shaman", 403 }, { "Mage", 122 },
    { "Warlock", 172 }, { "Monk", 100780 }, { "Druid", 8921 }, { "Demon Hunter", 162794 }, { "Evoker", 361469 },
}

local function askSpells()
    local out = {}
    for i, spell in ipairs(CLASS_SPELLS) do
        local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(spell[2])
        out[i] = { name = info and info.name, icon = info and info.iconID }
    end
    return out
end
local atLoad = askSpells()

add({
    id = "spell4.other_class", ticket = "#64", kind = "auto",
    question = "Does the game give the name and icon of other classes' spells from their IDs, also while the add-on "
        .. "loads? And which classes does Forever have?",
    run = function(ctx)
        local now, out, early, late = askSpells(), {}, 0, 0
        for i, spell in ipairs(CLASS_SPELLS) do
            early = early + (atLoad[i].name and atLoad[i].icon and 1 or 0)
            late = late + (now[i].name and now[i].icon and 1 or 0)
            out[i] = ("%s %d: %s icon=%s"):format(spell[1], spell[2], ctx.show(now[i].name), ctx.show(now[i].icon))
        end
        local classes = {}
        for i = 1, GetNumClasses and GetNumClasses() or 0 do
            local _, file, id = GetClassInfo(i)
            classes[#classes + 1] = tostring(id) .. ":" .. tostring(file)
        end
        return ("found while loading %d, now %d of %d // "):format(early, late, #CLASS_SPELLS)
            .. table.concat(out, " // ") .. " // classes " .. table.concat(classes, ", ")
    end,
})

add({
    id = "spell3.rank_lookup", ticket = "#7", kind = "auto",
    question = "Does a (Rank N) suffix break spell lookup by name?",
    run = function(ctx)
        local p = ns.DebugSpells.Pick().harm1
        local f = C_Spell.GetSpellIDForSpellIdentifier
        local info = C_Spell.GetSpellInfo(p.name .. "(Rank 1)")
        return "plain=" .. ctx.show(f(p.name))
            .. " // (Rank 1)=" .. ctx.show(f(p.name .. "(Rank 1)"))
            .. " // space (Rank 1)=" .. ctx.show(f(p.name .. " (Rank 1)"))
            .. " // info=" .. ctx.show(info and info.spellID)
    end,
})

macroCase("cast3.rank", "#7",
    "On an enemy, does /cast {harm1}(Rank 1) cast {harm1}?",
    "/cast {harm1}(Rank 1)")

probe("parse3.group_after", "a [combat]", "Group after the action, false: value \"a [combat]\", \"a\" or nil?", "#7")
probe("parse3.group_after_true", "a [nocombat]", "Group after the action, true.", "#7")
probe("parse3.group_between", "[nocombat] a [combat]", "A true group, the action, then a false group.", "#7")

macroCase("cast3.group_after", "#7",
    "Out of combat, on an enemy: does /cast {harm1} [combat] cast {harm1}?",
    "/cast {harm1} [combat]")

-- A secure button with macrotext longer than 255 characters. Clicked by hand, because a macro
-- can't /click a button that runs macro text (since 11.0).
local longButton
local LONG_TEXT = table.concat({
    "/run print('BPM: long start')",
    "/run local _ = 'padding padding padding padding padding padding'",
    "/run local _ = 'padding padding padding padding padding padding'",
    "/run local _ = 'padding padding padding padding padding padding'",
    "/run local _ = 'padding padding padding padding padding padding'",
    "/run print('BPM: long end')",
}, "\n")

add({
    id = "long3.macrotext", ticket = "#5", kind = "guided",
    question = "Does a secure button run macro text longer than 255 characters? (Decides milestone M6.)",
    steps = "Out of combat, click Run. A button \"BPM long macro\" appears above the middle of the screen. "
        .. "Click it once. Answer Yes if chat shows both \"BPM: long start\" and \"BPM: long end\" "
        .. "(they may print twice).",
    run = function(ctx)
        if InCombatLockdown() then
            return "in combat: run it again out of combat"
        end
        if not longButton then
            longButton = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate,UIPanelButtonTemplate")
            longButton:SetSize(160, 28)
            longButton:SetPoint("CENTER", 0, 120)
            longButton:SetText("BPM long macro")
            longButton:RegisterForClicks("AnyUp", "AnyDown")
            longButton:SetAttribute("type", "macro")
        end
        longButton:SetAttribute("macrotext", LONG_TEXT)
        longButton:Show()
        return "button ready, macrotext " .. ctx.show(#LONG_TEXT) .. " bytes"
    end,
})

add({
    id = "store3.in_instance", ticket = "#12", kind = "guided",
    question = "Inside a dungeon or delve, out of combat, can the add-on still edit a macro?",
    steps = "Optional, only if one is close. Go inside, stay out of combat and click Run. Answer Yes if the "
        .. "result shows the text was stored, and no \"blocked\" error appeared.",
    run = function(ctx)
        local inInstance, kind = IsInInstance()
        return "instance=" .. ctx.show(inInstance, kind)
            .. " // " .. ctx.storeAndRead("/run print('BPM inst')", "BPM_S_INST")
    end,
})

---------------------------------------------------------------- after M1 (2026-11-28)
-- Forever has no flying apart from flight paths (player report). The Validator treats [flyable],
-- [advflyable] and [flying] as never true: this check said no to all three (2026-12-25).

add({
    id = "fly.on_taxi", ticket = "#24", kind = "guided",
    question = "While riding a flight path, is [flying] true? (And are [flyable] and [advflyable] still false?)",
    steps = "Take a flight path. While in the air, open /bpm debug, find this case and click Run. "
        .. "Answer Yes if the result shows flying=y.",
    run = function(ctx)
        return "flying " .. ctx.parse("[flying] y; n")
            .. " // flyable " .. ctx.parse("[flyable] y; n")
            .. " // advflyable " .. ctx.parse("[advflyable] y; n")
    end,
})

---------------------------------------------------------------- M2 window shell (#29)

local function windowState(ctx)
    local st = ns.UI.DebugState and ns.UI.DebugState()
    if not st then
        return "window never opened"
    end
    local text = st.text or ""
    return "shown=" .. ctx.show(st.shown) .. " panes=" .. table.concat(st.panes, ",")
        .. " bytes=" .. #text .. " count=" .. ctx.show(st.count) .. " problems=" .. ctx.show(st.problems)
        .. " colours=" .. ctx.show(st.colours) .. " same=" .. ctx.show(st.same)
        .. " followed=" .. ctx.show(st.followed) .. " text=" .. ctx.show(text)
        .. (" graph=%d blocks, %d lines, zoom %d%%, lit %s, own window %s, expanded %s, width %d, screen %dx%d"):format(
            st.graph.blocks, st.graph.lines, st.graph.zoom * 100 + 0.5, tostring(st.graph.lit),
            tostring(st.graphOut), tostring(st.expanded), st.width, st.screen[1], st.screen[2])
        .. " editing=" .. tostring(st.editing) .. " undo=" .. tostring(st.undo) .. " redo=" .. tostring(st.redo)
end

add({
    id = "ui.open", ticket = "#29", kind = "guided",
    question = "Does /bpm open the window, drag by its title, and close with /bpm, the X and Escape?",
    steps = "Type /bpm. Drag the window by its title bar. Close it with the X, open it again, "
        .. "close it with Escape (click outside the text box first), then open and close it with /bpm. "
        .. "Then open it and click Run.",
    run = windowState,
})

add({
    id = "ui.compartment", ticket = "#46", kind = "guided",
    question = "Does the add-on menu by the minimap open and close the window, in and out of combat?",
    steps = "Click the add-on menu by the minimap (the small button with a number). Blueprint Macro is listed "
        .. "with a note icon, and hovering it shows a tooltip. Click it: the window opens. Click it again: it "
        .. "closes. Repeat both in combat: no \"blocked\" message. Open the window and click Run.",
    run = windowState,
})

add({
    id = "ui.panes", ticket = "#37", kind = "guided",
    question = "Is the code box always on top, with What it does and Graph next to each other below it?",
    steps = "Open the window. Both checkboxes are ticked the first time. Paste a long macro (8 lines, or one near "
        .. "255 characters): it fits in the code box without scrolling. Untick one pane: the other takes all the "
        .. "room. Try to untick the last one: it stays. Give the graph its own window and untick What it does: the "
        .. "code box gets the room. The count sits in the code box's corner: orange near 255, red over it. "
        .. "/reload: your choice is still there. Click Run.",
    run = windowState,
})

add({
    id = "ui.paste", ticket = "#29", kind = "guided",
    question = "Does a pasted macro explain itself, with the counter and problems updating as you type?",
    steps = "Paste /cast [comabt] Flash Heal into the box. The right pane should explain it, the counter show "
        .. "28 / 255, and Problems (1) suggest combat. Click Run.",
    run = windowState,
})

add({
    id = "ui.pipe", ticket = "#29", kind = "guided",
    question = "How does a typed | arrive: as | or as || ? (Decides what the counter counts, #26.)",
    steps = "Clear the box and type exactly a|b. Click Run. Note whether text shows \"a|b\" (3 bytes) or \"a||b\" (4).",
    run = windowState,
})

add({
    id = "ui.long", ticket = "#29", kind = "guided",
    question = "Does a paste longer than 255 characters arrive whole, with the counter turning red?",
    steps = "In this debug window, click Report: its text is long and already selected. Press Ctrl+C, "
        .. "close it, paste into our box with Ctrl+V. The counter should show far over 255 in red. Click Run.",
    run = windowState,
})

add({
    id = "ui.combat", ticket = "#29", kind = "guided",
    question = "In combat, do /bpm, the X and Escape still open and close the window, "
        .. "and can you drag it?",
    steps = "Attack a target dummy or a weak mob. While in combat, open the window with /bpm, drag it, "
        .. "close it with the X, open it, close it with Escape. Note anything that says "
        .. "\"Interface action blocked\". Click Run.",
    run = windowState,
})

---------------------------------------------------------------- in-game lookups (#28)

add({
    id = "lookup.real", ticket = "#28", kind = "auto",
    question = "Do the Validator's lookups find your spells and items in game, with icons?",
    run = function(ctx)
        local picks = ns.DebugSpells.Pick()
        local spell = ns.Lookups.spell(picks.harm1.name)
        local other = ns.Lookups.spell(C_Spell.GetSpellName(133) or "Fireball") -- another class's spell
        local stone = ns.Lookups.item("item:6948")                              -- Hearthstone
        local function show(r)
            return r and ctx.show(r.id, r.known, r.icon) or "nil"
        end
        return picks.harm1.name .. "=" .. show(spell) .. " // Fireball=" .. show(other)
            .. " // item:6948=" .. show(stone) .. " // typo=" .. show(ns.Lookups.spell("Flsh Heal"))
    end,
})

---------------------------------------------------------------- explanation with links and icons (#30)

add({
    id = "ui.links", ticket = "#30", kind = "guided",
    question = "Does hovering a coloured word in What it does highlight its text in the code box, "
        .. "and clicking it put the cursor there?",
    steps = "Paste /cast [@mouseover,help,nodead][] Flash Heal; Smite (use one of your heals). Hover your "
        .. "mouseover target, then is friendly, then the spell name: does the matching text light up in "
        .. "the code box even though you aren't typing there? Then click a word. Note what you see.",
    run = windowState,
})

add({
    id = "ui.icons", ticket = "#30", kind = "guided",
    question = "Do your spells show their icon in What it does, and a misspelled one show orange "
        .. "with no icon?",
    steps = "Paste two lines: /cast <one of your spells> and /cast Flsh Heal. The first should show the spell's "
        .. "icon before its gold name; the second should be orange with no icon. Note how the icons look "
        .. "(size, spacing).",
    run = windowState,
})

---------------------------------------------------------------- your macros (#32)

add({
    id = "ui.macros", ticket = "#32", kind = "guided",
    question = "Do the General and Character tabs show your macros as icons, with the right counts, "
        .. "and does clicking one open it?",
    steps = "Open the window. Compare the General tab with Blizzard's macro window (/macro): same icons, same "
        .. "count (n/120)? Hover an icon: its name shows. Click one: its text appears in the code box and its "
        .. "name in the title. Switch to Character and do the same. Click Run.",
    run = windowState,
})

add({
    id = "ui.drag", ticket = "#32", kind = "guided",
    question = "Can you drag a macro's icon from our window onto an action bar, and is it refused in combat?",
    steps = "Out of combat, drag an icon from our window onto an empty action bar slot: it should land there "
        .. "and work. Then, in combat, try again: you should get a chat message instead. Click Run.",
    run = windowState,
})

add({
    id = "ui.macros_update", ticket = "#32", kind = "guided",
    question = "When you create or delete a macro in Blizzard's window, does ours update by itself?",
    steps = "Keep our window open. In /macro, create a new macro, then delete it. Our grid and its count "
        .. "should follow each change without reopening. Click Run.",
    run = windowState,
})

---------------------------------------------------------------- typing shortcuts in the code box

add({
    id = "ui.keys", ticket = "#29", kind = "guided",
    question = "Do Ctrl+Left/Right jump word by word, Ctrl+Shift+Left/Right select by word, "
        .. "and Ctrl+Z / Ctrl+Y undo and redo?",
    steps = "Paste: #showtooltip, a line break, then /castsequence reset=5,target Sinister Strike, Sinister Strike, "
        .. "Eviscerate. Put the cursor at the end. Ctrl+Left repeatedly: it should stop at each word, comma, = "
        .. "and the line break, never jumping to the start. Ctrl+Shift+Left selects word by word. Type a word, "
        .. "then Ctrl+Z (it goes) and Ctrl+Y (it comes back). Click Run and note anything odd.",
    run = windowState,
})

---------------------------------------------------------------- macro actions (#33)

add({
    id = "ui.save_new", ticket = "#33", kind = "guided",
    question = "Do New and Save create a macro in the chosen tab, refusing a duplicate name?",
    steps = "Pick the General tab, click New, type the name BPM_NEW and the text /say hi, click Save. It should "
        .. "appear in the grid and in /macro. Click New again, use the name BPM_NEW again: Save should refuse "
        .. "it with a message. Click Run.",
    run = windowState,
})

add({
    id = "ui.save_edit", ticket = "#33", kind = "guided",
    question = "Does editing and renaming an open macro save in place, with * marking unsaved changes and Revert "
        .. "undoing them?",
    steps = "Click BPM_NEW in the grid. Change the text: the title gets a *. Click Revert: the text comes back. "
        .. "Change it again, rename it to BPM_RENAMED, click Save. /macro shows the new name and text, and the "
        .. "icon on any action bar stays. Click Run.",
    run = windowState,
})

add({
    id = "ui.save_pipe", ticket = "#36", kind = "guided",
    question = "After saving a | from our box, what does the macro hold, and does it still run?",
    steps = "Open BPM_RENAMED, replace its text with /run print(\"a|b\"), Save. Click Run here, then press "
        .. "the macro: does chat show a|b? Note what you see.",
    run = function(ctx)
        local index = GetMacroIndexByName("BPM_RENAMED")
        local body = index > 0 and GetMacroBody(index) or nil
        return "body=" .. ctx.show(body) .. " bytes=" .. ctx.show(body and #body)
    end,
})

add({
    id = "ui.delete", ticket = "#33", kind = "guided",
    question = "Does Delete ask in a popup first, and then remove the macro?",
    steps = "Open a BPM_ test macro and click Delete: a small popup (not the whole window) asks \"Delete "
        .. "the macro …?\". No (or Escape) "
        .. "keeps it. Delete again, Yes: it is gone from the grid and /macro. Delete another BPM_ macro "
        .. "and press Enter: it is deleted too, and chat stays closed. Click Run.",
    run = windowState,
})

add({
    id = "ui.save_combat", ticket = "#33", kind = "guided",
    question = "In combat, is a save queued and done when combat ends?",
    steps = "Create a macro BPM_COMBAT. Start a fight, change its text and click Save: you should be told it "
        .. "happens when you leave combat. After the fight, /macro shows the new text. Delete it afterwards. "
        .. "Click Run.",
    run = windowState,
})

---------------------------------------------------------------- name and icon (#38)

add({
    id = "ui.icon", ticket = "#38", kind = "guided",
    question = "Does the icon button open the picker, with the question mark and this macro's spells first, "
        .. "and does Save keep the chosen icon?",
    steps = "Click New, name it BPM_ICON, text /cast <one of your spells>. Click the icon next to the name: "
        .. "the question mark comes first, then your spell's icon, then all icons (scroll down a long way: it "
        .. "should stay smooth). Pick one, Use icon, Save. The grid and /macro show it. Delete BPM_ICON "
        .. "afterwards. Click Run.",
    run = windowState,
})

add({
    id = "icons.named", ticket = "#38", kind = "auto",
    question = "How many picker icons come with a file name (searchable) and how many as bare file IDs?",
    run = function(ctx)
        local out = {}
        for _, fn in ipairs({ "GetLooseMacroIcons", "GetLooseMacroItemIcons", "GetMacroIcons", "GetMacroItemIcons" }) do
            local t, named = {}, 0
            if _G[fn] then
                _G[fn](t)
            end
            for _, icon in ipairs(t) do
                if tonumber(icon) == nil then
                    named = named + 1
                end
            end
            out[#out + 1] = fn .. "=" .. #t .. " (" .. named .. " named, e.g. " .. ctx.show(t[1]) .. ")"
        end
        return table.concat(out, " // ")
    end,
})

---------------------------------------------------------------- problems, fixes and Shorten (#31)

add({
    id = "ui.problems", ticket = "#31", kind = "guided",
    question = "Do problems show with a severity colour, highlight their text when clicked, and fix with one "
        .. "click (undoable with Ctrl+Z)?",
    steps = "Paste /cast [mouseover,harm][comabt] Smite. Problems shows two rows (orange). Click a row: its text "
        .. "lights up in the code box. Click Fix on the first: @ is inserted and the row goes away. Ctrl+Z "
        .. "brings it back. Click Run.",
    run = windowState,
})

add({
    id = "ui.rank", ticket = "#82", kind = "guided",
    question = "Are spell ranks explained, and is removing one a choice?",
    steps = "On a character with several ranks of a spell, such as Renew, paste /cast [mod:shift] Renew(Rank 1); "
        .. "Renew. What it does and the graph name the rank. Problems says it always uses Rank 1, with the button "
        .. "Use highest rank; its text fits. Click it: the rank is gone, and Undo brings it back. Change it to a "
        .. "rank you don't have, such as (Rank 20): an orange warning says so. Click Run.",
    run = windowState,
})

add({
    id = "ui.typo", ticket = "#64", kind = "guided",
    question = "Are misspelled spells recognised, and spells of other classes left alone?",
    steps = "Type /cast and one of your spells with a typo. While you type, Problems stays quiet about it; a second "
        .. "after you stop it asks \"Did you mean ...?\". Click Fix: only the name changes, and Undo takes it back. "
        .. "Type /cast Frostbolt (or, as a mage, /cast Smite): a note says whose spell it is, with its icon in the "
        .. "graph and no Fix. Misspell it: the suggestion names the class. Type /cast Qwerty: no suggestion. Typing "
        .. "stays smooth. Click Run.",
    run = windowState,
})

add({
    id = "ui.sides", ticket = "#77", kind = "guided",
    question = "Does the add-on know which spells are for friends and which for enemies?",
    steps = "Type /cast [help] and an attack of yours: the If block gets an orange edge, and Problems says the "
        .. "spell is for enemies. Click Change condition: it becomes [harm], and Undo takes it back. In the "
        .. "graph, spells have a small tag, friend or enemy. Click the spell: those that fit the condition "
        .. "are listed first. Look through the list for a wrong tag; spells without a target, such as Fade, "
        .. "have none. Click Run: it saves the list. Other classes have other spells, so a run on a hunter, "
        .. "warlock or mage helps too.",
    run = function(ctx)
        local out = { friend = {}, enemy = {}, none = {} }
        for _, spell in ipairs(ns.Lookups.spells()) do
            if not spell.passive then
                local list = out[spell.side or "none"]
                list[#list + 1] = spell.name
            end
        end
        return "friend: " .. table.concat(out.friend, ", ") .. " // enemy: " .. table.concat(out.enemy, ", ")
            .. " // no tag: " .. table.concat(out.none, ", ") .. " // " .. ctx.show(#ns.UI.DebugState().text)
    end,
})

add({
    id = "ui.colours", ticket = "#62", kind = "guided",
    question = "Can you change the colours, and does everything open change at once?",
    steps = "Paste a macro with a problem, such as /cast [comabt] Smite; Renew, put the graph in its own window and "
        .. "click a block. Click Colours above the macros and pick each one (the menu stays "
        .. "open): the code, What it does, Problems, the "
        .. "graph and the panel next to the block change at once, and the text, the cursor and the zoom stay. Does "
        .. "each look good, and can you read everything? Pick one, /reload: it's still there. Change it in the "
        .. "game's settings under AddOns, Blueprint Macro (our window closes), then open the window again. Try it in "
        .. "combat too. Then pick Automatic, and turn on Colorblind Mode in the game's settings under Accessibility: "
        .. "the colours become Easy to tell apart. Turn it off: Blizzard's again. The same with the "
        .. "Colorblind Filter for "
        .. "red or green; with the one for blue, the colours stay Blizzard's. "
        .. "Put both back as you like them. Click Run.",
    run = function(ctx)
        return "colours=" .. tostring(ns.UI.Theme.current) .. " saved=" .. tostring(ns.db.theme) .. " "
            .. windowState(ctx)
    end,
})

add({
    id = "ui.examples", ticket = "#94", kind = "guided",
    question = "Can you find a ready-made macro, look at it and add it?",
    steps = "Change a macro without saving, then click Ready-made next to New: a window opens next to the main one, "
        .. "clear of the graph's own window. Every class has its icon, and pointing at one shows its name. Click a "
        .. "macro: it asks about your changes once. Say Yes: its code, graph and What it does are in the main window, "
        .. "and the list stays. Click through some more, also of other classes and Everyone, with the graph in its "
        .. "own window and not. Can you read every description in full? Click Back to my macro: yours is there with "
        .. "its changes. Do it again, but save the ready-made one and /reload before going back: yours is still there. "
        .. "Change a ready-made one, then click another: it asks again. Click Sources, then an address "
        .. "and Ctrl+C: it's copied, and typing doesn't change it. Drag the window around: it stays on the screen, "
        .. "and opens there again after /reload. Choose an icon while it's open. Escape, the X and Ready-made close "
        .. "only this window. Save adds a macro. Click Run.",
    run = function(ctx)
        local out = {}
        for _, choice in ipairs(ns.UI.ExamplePicker.classes()) do
            for _, row in ipairs(ns.UI.ExamplePicker.rows(choice.class)) do
                if not row.text then
                    out[#out + 1] = choice.name .. ": " .. row.name
                end
            end
        end
        return "not loaded: " .. (out[1] and table.concat(out, ", ") or "none") .. " // "
            .. ctx.show(ns.UI.DebugState().text)
    end,
})

add({
    id = "ui.search", ticket = "#99", kind = "guided",
    question = "Can you find a macro by typing part of its name or its text?",
    steps = "Type part of a macro's name in Search your macros, next to Colours: the macros with it in their name "
        .. "come first, then those with it in their text, and the rest stay after them, greyed out. Both tabs say "
        .. "how many match, such as General (3 of 18). Click the other tab: it's searched too. Click a greyed-out "
        .. "macro: it opens. Drag a match onto an action bar: it's the right macro. Click Hide macros, then type: "
        .. "the icons come back. The X in the box and Escape clear it, and every macro is back in its slot. Search "
        .. "again, close the window and open it: the search is gone. Try it in combat too. Search for something, "
        .. "then click Run.",
    run = function(ctx)
        local ML, MacroBar = ns.UI.MacroList, ns.UI.MacroBar
        local query = ns.UI.DebugState and ns.UI.DebugState().search or ""
        local out = {}
        for _, tab in ipairs(ML.TABS) do
            local arranged, found = MacroBar.arrange(ML.entries(tab), query)
            local names = {}
            for i = 1, math.min(5, #arranged) do
                names[i] = arranged[i].entry.name .. (arranged[i].dim and " (grey)" or "")
            end
            out[#out + 1] = tab .. ": " .. ctx.show(found) .. " of " .. #arranged .. ", first "
                .. table.concat(names, ", ")
        end
        return "search=" .. ctx.show(query) .. " // " .. table.concat(out, " // ")
    end,
})

add({
    id = "ui.keys", ticket = "#101", kind = "guided",
    question = "Can you find your way around the window with the keyboard?",
    steps = "Click into the name. Tab goes on to the code, then to Search your macros, then to the name again; "
        .. "Shift+Tab goes back. Ctrl+F in the name or the code goes to the search. Type part of a name there and "
        .. "press Enter: the first match opens, the keyboard is in the code, and no empty line was added. Search "
        .. "again and press Down: the first match lights up. The other arrows move through the matches and stop "
        .. "before the greyed-out ones. Clear the search and go down with the arrows: the grid scrolls along. Change "
        .. "the code, then open another macro with Enter: it asks first, and Enter says Yes. Click the macro's icon: "
        .. "you can type at once, arrows and Enter pick an icon, Escape clears the search and then closes the "
        .. "window. Do the same in the spell list of a Then block: "
        .. "the right spell is in the code, with no line added. Your character never moves meanwhile, and "
        .. "walks again once you've left the boxes with Escape. Try it in combat too: there you click Yes. Click Run.",
    run = windowState,
})

add({
    id = "ui.drop", ticket = "#50", kind = "guided",
    question = "Do drops and Shift-clicks from the spellbook and bags write the right text in the code?",
    steps = "Empty the code box and drag a spell with ranks onto it: /cast Name(Rank N) and a new line. Type "
        .. "/cast and a space, then Shift-click a spell: only the name is added. Undo takes each one back in one "
        .. "step. Click a spell onto the cursor, then click the box: it's written once. Try a potion (/use) and "
        .. "gear without a use (/equip). Click a spell "
        .. "onto the cursor and put it down in the middle of a line: note where it lands. Click a spell's block in "
        .. "the graph, then Shift-click another: it's swapped. Shift-click a profession, and a pet's spell if you "
        .. "have one. A passive spell is refused, with a message that fits. With chat open, "
        .. "Shift-click goes to chat only. Drop one in combat too. Click Run.",
    run = windowState,
})

add({
    id = "ui.graph_drop", ticket = "#83", kind = "guided",
    question = "Can you drop spells and items into the graph, and does it light up where they can go?",
    steps = "Hold a spell from the spellbook over the graph: spell blocks, + option and + command light up, "
        .. "conditions don't. Drop it on a spell block: it's swapped, and Undo takes that back. Drop one on + option: "
        .. "the panel asks when to use it. Drop a potion on + command. Drop a spell in an empty graph. Try it also by "
        .. "picking up with a click, in combat, and in the graph's own window, where a passive spell is refused in "
        .. "chat too. Click a spell block and Shift-click a spell in the spellbook: it's picked. Click Run.",
    run = windowState,
})

add({
    id = "ui.graph_move", ticket = "#75", kind = "guided",
    question = "Can you drag options and commands to another place, and does it feel smooth?",
    steps = "Paste a macro with three options and two commands. Blocks that can move have three short lines on their "
        .. "title bar. Drag an option by its title bar: it turns pale, a line shows where it will land, and letting go "
        .. "puts it there, the same as Up and Down. Drag a Start block: the whole command moves. Undo takes each back "
        .. "in one step. Dragging anywhere else still moves the graph, and a click on a title bar still opens the "
        .. "panel. Try it zoomed out, in the graph's own window, with a macro taller than the pane (hold the block "
        .. "near the edge: it scrolls), and let go outside the graph: nothing changes. Click Run.",
    run = windowState,
})

add({
    id = "ui.graph_above", ticket = "#83", kind = "guided",
    question = "Does the graph's own window lie wholly above the main window?",
    steps = "Click Own window and drag the graph's window over the main one: all of it is on top, with nothing of "
        .. "the main window showing through. Click the main window, then the graph's: that stays so. Click a block: "
        .. "its panel is above both. Click Run.",
    run = windowState,
})

add({
    id = "ui.icon_window", ticket = "#91", kind = "guided",
    question = "Is choosing an icon a small window that stays out of your way?",
    steps = "Put the graph in its own window. Click the macro's icon: a small window opens under it, above everything "
        .. "else, with the graph still visible next to it. Can you read all of it, and do the icons stay inside? Drag "
        .. "it to every edge of the screen: it stays on it. Close it and open it again: same place, also after "
        .. "/reload. Search, scroll, try the three filters. Escape, the X and Cancel close only this window. Open "
        .. "it, then click another macro: it closes. Choose an icon and Save. Click Run.",
    run = windowState,
})

add({
    id = "ui.shorten", ticket = "#31", kind = "guided",
    question = "Over 255, does Shorten show a before/after preview and bring the macro under the limit?",
    steps = "Paste a long macro with lots of spaces (for example a guide macro written as [ @mouseover , help , "
        .. "nodead ] on several lines) until the counter is red. Problems offers Shorten…: the preview shows both "
        .. "texts and counts. Use shortened text: the counter drops and Save works again. Click Run.",
    run = windowState,
})

---------------------------------------------------------------- drafts and window position (#34)

add({
    id = "ui.drafts", ticket = "#34", kind = "guided",
    question = "Do unsaved text, the open macro and the window position survive /reload and a logout?",
    steps = "Open one of your macros, change its text without saving (the title shows *), and drag the window "
        .. "somewhere new. /reload, then /bpm: the same macro, your unsaved text, the * and the position should "
        .. "all be back. Log out and in on the same character: same again. On another character the draft "
        .. "should not appear. Revert or Save afterwards. Click Run.",
    run = windowState,
})

add({
    id = "ui.layers", ticket = "#38", kind = "guided",
    question = "Does Escape close the icon picker (or Shorten preview) first and the window second, does the "
        .. "window never reopen into the picker, and do the native open/close sounds play?",
    steps = "Out of combat: open the window (open sound), click the icon button (open sound), press Escape: only "
        .. "the picker closes. Escape again: the window closes (close sound). Open the picker again, then close "
        .. "the window with the X and reopen it with /bpm: no picker. Switching tabs, Save and Revert click like "
        .. "the native window. Click Run.",
    run = windowState,
})

add({
    id = "ui.typing", ticket = "#33", kind = "guided",
    question = "Does clicking anywhere in the code area start typing, Tab move from the name to the code "
        .. "(Shift+Tab back), Ctrl+S save, and Ctrl+Backspace stay on its own line?",
    steps = "Click the empty part of the code area, below the text: the cursor appears at the end. Click the "
        .. "name, press Tab: you are in the code. Shift+Tab: back in the name. Change something and press "
        .. "Ctrl+S: it saves. Then type \"/cast A\" on line 1 and \"/cast B\" on line 2, put the cursor at "
        .. "the start of line 2 and press Ctrl+Backspace: only the line break goes (the lines join); Ctrl+Z "
        .. "brings it back. At the end of \"/cast B\", Ctrl+Backspace deletes only \"B\". Ctrl+Left and "
        .. "Ctrl+Right stop at each line's start and end. Click Run.",
    run = windowState,
})

---------------------------------------------------------------- Code view (#43)

add({
    id = "ui.colour", ticket = "#43", kind = "guided",
    question = "Does the code stay coloured while typing, pasting, deleting and undoing, with the cursor and "
        .. "selection always where you expect?",
    steps = "Open a macro: commands purple, conditions green, @units blue, spells gold. Type in the middle of a "
        .. "spell name and at the end. Paste a macro. Drag from the start of a line to the middle of a spell "
        .. "and press Backspace: only the selected text goes. Ctrl+Z and Ctrl+Y: text and colours come back. "
        .. "Ctrl+Left and Ctrl+Right stop at line ends; Ctrl+Shift+Left selects whole words. Hover a phrase in "
        .. "What it does: exactly its text is highlighted. Save, then look at the macro in Blizzard's macro "
        .. "window: no colour codes. Click Run.",
    run = windowState,
})

add({
    id = "ui.marks", ticket = "#44", kind = "guided",
    question = "Are problems marked in the code itself (errors red, warnings orange), and does clicking one in "
        .. "Problems select its text?",
    steps = "Paste /cast [comabt] Flsh Heal: comabt and Flsh Heal are orange. Click each row in Problems: "
        .. "exactly that text is selected in the code, and typing replaces it. Type combat and a spell you "
        .. "know: the orange goes away. Put two spaces before /cast: it turns red. Make the macro longer than "
        .. "255 characters: the part over the limit is red. Click Run.",
    run = windowState,
})

add({
    id = "ui.follow", ticket = "#45", kind = "guided",
    question = "Does What it does follow the cursor: the right sentence and phrase stand out, and it scrolls "
        .. "into view?",
    steps = "Open or paste a macro with conditions and several lines. Click a spell, a condition and an @unit in "
        .. "the code: its sentence gets a band, its phrase keeps its colour and the rest is dimmed. Click /cast: "
        .. "the line's sentences get a band, nothing is dimmed. Move with the arrows and Ctrl+arrows: it keeps "
        .. "up without flicker, also while typing. With a macro too long for the pane, go from the first line "
        .. "to the last: the pane scrolls. Click a phrase in What it does: the same phrase stays marked. Click "
        .. "the name box: the marks go away. Put the cursor back in a spell, then click Run.",
    run = windowState,
})

---------------------------------------------------------------- M4: the graph

add({
    id = "graph.draw", ticket = "#59", kind = "guided",
    question = "Does the graph show your macros correctly: the right spells, icons and conditions, with wires that "
        .. "go to the right blocks?",
    steps = "Open several of your own macros, with conditions and a /castsequence. Compare the graph with What it "
        .. "does. Open one without conditions, one with /say, and a new empty one: it shows a hint. Type in the "
        .. "middle of a macro: the graph follows without a hitch. Hover a block: the tooltip shows its exact code. "
        .. "Click Run.",
    run = windowState,
})

add({
    id = "graph.move", ticket = "#59", kind = "guided",
    question = "Can you move around in the graph without the window moving, and are all block edges always there?",
    steps = "Open a macro that doesn't fit the pane. Drag the background, then drag from a block. Wheel scrolls, "
        .. "Shift+wheel goes sideways, Ctrl+wheel zooms to the mouse, Fit shows everything. Try to drag the graph "
        .. "away completely: a piece always stays. At about 60%, 80% and 130%, drag slowly: every block keeps all "
        .. "four edges, also orange and blue ones, and text stays inside its block. Nothing shows outside the pane. "
        .. "Open another macro: it starts at the top, at the zoom you picked. Click Run.",
    run = windowState,
})

add({
    id = "graph.link", ticket = "#60", kind = "guided",
    question = "Do the code, the graph and What it does point at the same thing?",
    steps = "Paste /cast [@mouseover,help][help] A; [comabt] Flsh Heal and some lines of your own. Move the cursor "
        .. "through the code: the matching block gets a blue edge, and in a block with several brackets or steps the "
        .. "right one lights up. If its block is out of sight, the graph moves to it; otherwise it stays still. "
        .. "Click blocks, brackets and sequence steps: their code is selected and their sentence gets a band. The "
        .. "blocks for comabt and Flsh Heal have an orange edge. Make the macro longer than 255 characters: the "
        .. "blocks past the limit get a red edge. Click Run.",
    run = windowState,
})

add({
    id = "graph.room", ticket = "#58", kind = "guided",
    question = "Do Hide macros and a wider window make room, and are they remembered?",
    steps = "Click Hide macros at the top right: the icons hide, the panes grow and the tabs stay. Show macros, or "
        .. "clicking a tab, brings them back. Drag the bottom "
        .. "right corner: the window gets wider, never taller and never wider than the screen. Close the window and "
        .. "/reload: width, hidden macros and the graph's zoom are still the same. Click Run.",
    run = windowState,
})

add({
    id = "graph.window", ticket = "#58", kind = "guided",
    question = "Does the graph's own window show the whole graph and always stay inside the game screen?",
    steps = "Click Own window: the graph opens next to the main window and everything fits. Both windows are inside "
        .. "the screen. Drag it into each corner and resize it as big as it goes: it never leaves the screen. Click "
        .. "in the code and in the graph: they still follow each other. Untick and tick Graph; close and open with "
        .. "/bpm; /reload: it comes back where it was. Click Bring back, then Own window again and its X. Change the "
        .. "UI scale with the graph in its own window and open /bpm again. Click Run.",
    run = windowState,
})

add({
    id = "edit.panel", ticket = "#69", kind = "guided",
    question = "Can you change conditions and the target from the panel next to a block, without touching the code?",
    steps = "Paste /cast [@mouseover,help][help] A; B. Click a block with a condition: a panel opens next to "
        .. "it, inside the window, and its text fits its buttons. Switch a condition to its opposite, remove "
        .. "one with its x, add one with + condition, pick another target: the code and the graph follow at "
        .. "once, and the rest of the code stays as it was. Drag and zoom the graph: the panel stays with "
        .. "its block. Close it with Escape (the window stays), with its x, and with a click next to the "
        .. "blocks. Paste /cast A and click its block: you can add a condition there too. Paste /say hi: its "
        .. "panel takes you to the code. Click Run.",
    run = windowState,
})

add({
    id = "edit.spell", ticket = "#70", kind = "guided",
    question = "Can you change the spell from the panel, with your own spells and with any other name?",
    steps = "Paste /cast [help] Heal; Smite and click a Then block: your spells are listed with their icons, without "
        .. "passive ones, and the current one is marked. Type a part of a name: the list follows and the search box "
        .. "stays in sight while you scroll. Press Enter: the first match is in the macro and the panel closes. Do it "
        .. "again by clicking a spell. Type a spell of another class and press Enter: it's used as typed. Type A; B: "
        .. "the panel says why not. Escape closes only the panel. Paste /cast Heal, click its Then block and use When "
        .. "and on whom. Paste /use Hearthstone and change the item. Try one change in combat. Click Run.",
    run = windowState,
})

add({
    id = "edit.build", ticket = "#71", kind = "guided",
    question = "Can you build a macro from nothing in the graph, without touching the code box?",
    steps = "Click New, then Cast a spell in the empty graph, and pick a spell. Use + when... to add a condition. "
        .. "Use + option: pick a condition and a target, then Next, then a spell; nothing is written before the "
        .. "spell is picked. Use + condition inside a block. Use + command for Stop casting and for Use an item. "
        .. "Click a block: Up, Down and Delete move and remove the option, and on a Start block the whole command; "
        .. "Up and Down are grey at the ends. Undo takes it all back. The + buttons never cover a block or a wire, "
        .. "also after zooming, and you can drag the graph from one. Try it once in the graph's own window. "
        .. "Click Run.",
    run = windowState,
})

add({
    id = "edit.sequence", ticket = "#87", kind = "guided",
    question = "Can you build and change a /castsequence in the graph, and does it cast as it says?",
    steps = "In Advanced, use + command and pick Cast several spells, one per press. Add two more with + step: the "
        .. "panel stays open for the next, and Escape closes it. Click a step: pick another spell, set it to 3 times "
        .. "in a row, move it with Up and Down, delete it. Drag a step by the three lines on its right: only that step "
        .. "turns pale, and the line shows where it goes. Click the heading: let it start over after 5 seconds and "
        .. "when you change target. Drop a spell on a step, on the heading and on + step. Undo takes each back. Save "
        .. "it, put it on a bar and press it: the spells come in order, and it starts over when it should. Click "
        .. "/stopcasting in a macro: it offers no target without a condition. Click Run.",
    run = windowState,
})

add({
    id = "edit.modes", ticket = "#72", kind = "guided",
    question = "Does Advanced only change what you're offered?",
    steps = "Paste /cast [@mouseover,help] Heal; [stealth] Smite; Renew. Tick and untick Advanced: the text stays the "
        .. "same and every block stays; only + or comes and goes. With it off, + condition offers the everyday "
        .. "ones, and More (Advanced) shows the rest. With it on: add Item type equipped with Shield, add an "
        .. "or with + or, and find a command by typing in + command. The new labels fit on their buttons. Do "
        .. "it once in the graph's own window. Type /reload: Advanced is still as you left it. Click Run.",
    run = windowState,
})

add({
    id = "edit.undo", ticket = "#69", kind = "guided",
    question = "Do Undo and Redo, and the 255 limit, work for changes from the panel?",
    steps = "Make a few quick changes in the panel and type something in the code. Undo takes them back one "
        .. "by one, Redo brings them back, and Ctrl+Z in the code box uses the same steps. The buttons are "
        .. "grey when there's nothing to undo or redo. Fill a macro up to about 250 characters and add a "
        .. "condition: nothing changes, and the panel says why. If it offers Shorten, use it and add the "
        .. "condition again. Click Run.",
    run = windowState,
})

add({
    id = "edit.window", ticket = "#69", kind = "guided",
    question = "Does the panel stay inside the graph's own window, and does it work in combat?",
    steps = "Click Own window, make that window as small as it goes and click blocks at its edges: the panel "
        .. "stays inside it, and scrolls when it doesn't fit. Then, in combat: open the panel, change a "
        .. "condition, undo it, and close it with its x. No error and no blocked action. Click Run while "
        .. "still in combat.",
    run = windowState,
})

add({
    id = "graph.combat", ticket = "#59", kind = "guided",
    question = "Does the graph work in combat without an error or a blocked action?",
    steps = "In combat: open the window, open a macro, type in it, drag, zoom, click a block, use Own window, Bring "
        .. "back and Hide macros. Click Run while still in combat.",
    run = windowState,
})

add({
    id = "perf.cost", ticket = "#88", kind = "guided",
    question = "What do the slow parts cost in the real game: memory, typing, the spellbook and the icon list?",
    steps = "Type /reload. Open the window, type /cast [help] Flash Haal; Smite letter by letter, wait two seconds, "
        .. "open the icon picker, search for fire, and close the picker. Click Run while out of combat.",
    run = function(ctx)
        local profiler, metric = C_AddOnProfiler, Enum.AddOnProfilerMetric
        local function memory()
            collectgarbage() -- dev case only: a full round, so nothing thrown away is counted
            UpdateAddOnMemoryUsage()
            return GetAddOnMemoryUsage(ns.name)
        end
        local out = { ("memory %.0f KB"):format(memory()),
            ("slowest frame %.1f ms, frames over 5 ms %d, over 10 ms %d"):format(
                profiler.GetAddOnMetric(ns.name, metric.PeakTime),
                profiler.GetAddOnMetric(ns.name, metric.CountTimeOver5Ms),
                profiler.GetAddOnMetric(ns.name, metric.CountTimeOver10Ms)) }
        local function measure(name, fn)
            local r = profiler.MeasureCall(fn)
            out[#out + 1] = ("%s %.2f ms %.0f KB"):format(name, r.elapsedMilliseconds, r.allocatedBytes / 1024)
        end
        local doc = ns.UI.Document.new(ns.Lookups)
        local text = "#showtooltip\n/cast [@mouseover,help,nodead][help] Flash Heal; [harm] Smite; Renew\n/use 13"
        ns.Lookups.forget() -- both are kept from the typing before this
        ns.SpellNames.forget()
        measure("spellbook", ns.Lookups.spells)
        measure("spellbook again", ns.Lookups.spells)
        measure("first names", ns.Lookups.names)
        measure("names again", ns.Lookups.names)
        measure("one letter, without the window", function() doc:setText(text) end)
        measure("one letter, unknown name", function() doc:setText(text .. "\n/cast Flash Haal") end)
        for _, name in ipairs({ "GetLooseMacroIcons", "GetLooseMacroItemIcons", "GetMacroIcons",
            "GetMacroItemIcons" }) do
            measure(name, function() _G[name]({}) end)
        end
        measure("icon list", function() ns.UI.IconList.build({}, "all") end)
        return table.concat(out, " // ") .. " // " .. ctx.show(profiler.IsEnabled())
    end,
})
