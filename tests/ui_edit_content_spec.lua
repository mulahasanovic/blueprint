-- What the edit panel says and offers for a block (#69). No frames.
local M = require("tests.helpers.macro").load()
local ns = { Macro = M }
for _, path in ipairs({ "Locales/enUS.lua", "UI/Theme.lua", "UI/ExplainText.lua",
    "UI/ProblemText.lua", "UI/Document.lua", "UI/Search.lua",
    "Model/Graph.lua", "UI/EditPanel/Choices.lua", "UI/EditPanel/Content.lua" }) do
    assert(loadfile(path))("BlueprintMacro", ns)
end
local L = assert(ns.L)
local Content, Choices = ns.UI.EditContent, ns.UI.EditChoices

local function document(text)
    local doc = ns.UI.Document.new({})
    doc:setText(text)
    return doc
end

local function plain(text)
    return (text:gsub("|H.-|h", ""):gsub("|h", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

local function of(text, id, state)
    return Content.of(document(text), id, state or {})
end

local function items(content, kind)
    local out = {}
    for _, item in ipairs(content.items) do
        if item.kind == kind then out[#out + 1] = item end
    end
    return out
end

-- Every button of the panel: text → { on, action }.
local function buttons(content)
    local out = {}
    for _, item in ipairs(content.items) do
        for _, b in ipairs(item.buttons or {}) do out[plain(b.text)] = b end
    end
    return out
end

local function apply(text, action)
    local edits, why = M.Edits[action.edit](M.Parser.parse(text), action.id, action.value)
    assert(edits, ("%s on %q: %s"):format(action.edit, text, tostring(why)))
    return assert(M.Compiler.apply(text, edits))
end

describe("EditPanel content: a bracket", function()
    local TEXT = "/cast [@mouseover,help,nodead] Heal; [mod:shift] Renew; Smite"

    it("has a title that says what its conditions mean", function()
        assert.are.equal(L.EDIT_WHEN_ALL, of(TEXT, "1.1.g1").title)
        assert.are.equal(L.EDIT_WHEN_ONE, of(TEXT, "1.2.g1").title)
        assert.are.equal(L.GRAPH_OTHERWISE, of(TEXT, "1.3").title)
        assert.are.equal(L.GRAPH_ALWAYS, of("/cast [] Heal; Smite", "1.1.g1").title)
    end)

    it("has a row per condition: the two opposites and a way to remove it", function()
        local rows = items(of(TEXT, "1.1.g1"), "row")
        assert.are.equal(2, #rows)
        local is, isnt = rows[1].buttons[1], rows[1].buttons[2]
        assert.are.same({ L.EDIT_COND_help, true, L.EDIT_COND_NO_help, false }, { is.text, is.on, isnt.text, isnt.on })
        assert.are.equal("/cast [@mouseover,nohelp,nodead] Heal; [mod:shift] Renew; Smite", apply(TEXT, isnt.action))
        assert.is_true(rows[2].buttons[2].on) -- nodead
        assert.are.equal("/cast [@mouseover,nodead] Heal; [mod:shift] Renew; Smite", apply(TEXT, rows[1].remove))
    end)

    it("shows one that isn't in the list as a sentence with Yes and No", function()
        local row = items(of("/cast [nomod:lshift] Heal; Smite", "1.1.g1"), "row")[1]
        assert.are.equal("You're holding left Shift", plain(row.text))
        assert.are.same({ L.UI_YES, false, L.UI_NO, true },
            { row.buttons[1].text, row.buttons[1].on, row.buttons[2].text, row.buttons[2].on })
    end)

    it("only offers to remove one that isn't real", function()
        local row = items(of("/cast [comabt] Heal; Smite", "1.1.g1"), "row")[1]
        assert.truthy(plain(row.text):find("comabt", 1, true))
        assert.are.equal(0, #row.buttons)
        assert.are.equal("/cast Heal; Smite", apply("/cast [comabt] Heal; Smite", row.remove))
    end)

    it("marks who it's cast on, and changes it", function()
        local b = buttons(of(TEXT, "1.1.g1"))
        assert.is_true(b["Your mouseover target"].on)
        assert.is_false(b["Your focus"].on)
        assert.are.equal("/cast [@focus,help,nodead] Heal; [mod:shift] Renew; Smite",
            apply(TEXT, b["Your focus"].action))
        assert.are.equal("/cast [help,nodead] Heal; [mod:shift] Renew; Smite", apply(TEXT, b["Your target"].action))
        assert.is_true(buttons(of(TEXT, "1.2.g1"))["Your target"].on)
        assert.is_true(buttons(of("/cast [@target] X; Y", "1.1.g1"))["Your target"].on)
    end)

    it("keeps a unit that isn't in the list visible", function()
        assert.is_true(buttons(of("/cast [@raid7] X; Y", "1.1.g1"))["Raid member 7"].on)
        assert.is_true(buttons(of("/cast [@Bob] X; Y", "1.1.g1"))["Bob"].on)
    end)

    it("says who is checked when nothing is cast on anyone", function()
        local function headings(text, id)
            local out = {}
            for _, h in ipairs(items(of(text, id), "heading")) do out[h.text] = true end
            return out
        end
        assert.is_true(headings(TEXT, "1.1.g1")[L.EDIT_ON_WHOM])
        assert.is_true(headings("/stopmacro [@focus,dead]", "1.1.g1")[L.EDIT_WHO_CHECKED])
    end)

    it("lists conditions to add when asked, without those it has", function()
        local closed = buttons(of(TEXT, "1.1.g1"))
        assert.is_true(closed[L.EDIT_ADD_CONDITION].action.pick)
        assert.is_nil(closed[L.EDIT_COND_combat])
        local open = of(TEXT, "1.1.g1", { picking = true })
        local choices = items(open, "choices")
        local offered = {}
        for _, c in ipairs(choices) do
            for _, b in ipairs(c.buttons) do offered[b.text] = b end
        end
        assert.is_nil(offered[L.EDIT_COND_help])
        assert.is_nil(offered[L.EDIT_COND_NO_dead])
        assert.are.equal("/cast [@mouseover,help,nodead,combat] Heal; [mod:shift] Renew; Smite",
            apply(TEXT, offered[L.EDIT_COND_combat].action))
        assert.are.equal("/cast [@mouseover,harm,nodead] Heal; [mod:shift] Renew; Smite",
            apply(TEXT, offered[L.EDIT_COND_harm].action))
    end)
end)

describe("EditPanel content: other blocks", function()
    it("edits the conditions from the spell or the command when there's no check block", function()
        for _, id in ipairs({ "1.1.a", "1.cmd" }) do
            local content = of("/cast Heal", id, { conditions = true })
            assert.are.equal(L.GRAPH_ALWAYS, content.title)
            assert.are.equal("/cast [@focus] Heal", apply("/cast Heal", buttons(content)["Your focus"].action))
        end
    end)

    it("offers a target only where it means something", function()
        assert.is_nil(buttons(of("/stopcasting", "1.cmd"))["Your focus"]) -- a target alone does nothing
        local checked = "/stopcasting [help]" -- here it says who is checked
        assert.are.equal("/stopcasting [@focus,help]",
            apply(checked, buttons(of(checked, "1.1.g1"))["Your focus"].action))
        local useless = "/stopcasting [@focus]" -- it can be taken back
        assert.is_true(buttons(of(useless, "1.cmd"))["Your focus"].on)
        for _, text in ipairs({ "/petattack", "/petmoveto", "/ping", "/maintank", "/mainassistoff" }) do
            assert.truthy(buttons(of(text, "1.cmd"))["Your focus"], text)
        end
        assert.truthy(buttons(of("/cast", "1.cmd", { conditions = true }))["Your focus"])
    end)

    it("edits every command the graph draws without a check block", function()
        for _, text in ipairs({ "/target [@focus]", "/focus [@mouseover]", "/stopmacro [@focus]", "/cast [] Heal",
            "/cast A;", "/cast", "/cast ;", "/stopcasting" }) do
            for _, id in ipairs({ "1.cmd", "1.1.a" }) do
                local b = buttons(of(text, id, { conditions = true }))
                assert.truthy(b[L.EDIT_ADD_CONDITION], text .. " " .. id)
                if text ~= "/stopcasting" then
                    apply(text, b["Yourself"].action)
                end
            end
        end
        local b = buttons(of("/target [@focus]", "1.1.a")) -- needs no name
        assert.is_true(b["Your focus"].on)
        assert.are.equal("/target", apply("/target [@focus]", b["Your target"].action))
    end)

    it("sends you to the code for what it can't edit", function()
        for _, case in ipairs({ { "/say hi", "1" }, { "/cast [help Heal", "1" }, { "/foo bar", "1" }, { "# note", "1" },
            { "/stopcasting [help]", "1.1.a" }, { "/cast [help] A; B", "1.cmd" }, { "#showtooltip", "1" } }) do
            local b = buttons(of(case[1], case[2]))
            assert.are.equal(#case[1], assert(b[L.EDIT_IN_CODE], case[1]).action.code, case[1])
            assert.is_nil(b[L.EDIT_ADD_CONDITION], case[1])
        end
    end)

    it("has nothing for a place that isn't there", function()
        assert.is_nil(of("/cast A", "7.1"))
    end)

    it("says why a longer macro was refused, and offers Shorten only when it helps", function()
        local long = of("/cast [target=focus] Heal; Smite", "1.1.g1", { refused = 258 })
        assert.truthy(items(long, "text")[1].text:find("258", 1, true))
        assert.is_true(buttons(long)[L.UI_SHORTEN].action.shorten)
        local tight = of("/cast [@focus]Heal;Smite", "1.1.g1", { refused = 270 })
        assert.truthy(items(tight, "text")[1].text:find("270", 1, true))
        assert.is_nil(buttons(tight)[L.UI_SHORTEN])
        -- Shortening saves a few characters here, but not enough for this change.
        assert.is_nil(buttons(of("/cast [target=focus] Heal; Smite", "1.1.g1", { refused = 290 }))[L.UI_SHORTEN])
    end)
end)

describe("EditPanel content: picking a spell", function()
    local SPELLS = { { name = "Smite", icon = 1 }, { name = "Meditation", icon = 2, passive = true },
        { name = "Flash Heal", icon = 3 }, { name = "Heal", icon = 4 } }
    local TEXT = "/cast [help] Heal; Smite"

    local function pick(text, id, query, more)
        local state = { spells = SPELLS, query = query }
        for k, v in pairs(more or {}) do state[k] = v end
        return of(text, id, state)
    end
    local function names(content)
        local out = {}
        for i, item in ipairs(items(content, "spell")) do out[i] = item.text end
        return out
    end

    it("lists your castable spells with their icons, and marks the one it casts now", function()
        local content = pick(TEXT, "1.1.a")
        assert.are.same({ "Flash Heal", "Heal", "Smite" }, names(content))
        local rows = items(content, "spell")
        assert.are.same({ 3, false, true, false }, { rows[1].icon, rows[1].on, rows[2].on, rows[3].on })
        assert.are.equal("/cast [help] Flash Heal; Smite", apply(TEXT, rows[1].action))
        assert.are.equal(L.EDIT_PICK_SPELL, content.title)
        assert.truthy(content.search)
        assert.is_nil(content.enter)
    end)

    it("searches, best match first, and Enter takes it", function()
        local content = pick(TEXT, "1.2.a", " heal ")
        assert.are.same({ "Heal", "Flash Heal" }, names(content))
        assert.are.equal("/cast [help] Heal; Heal", apply(TEXT, content.enter))
    end)

    it("takes any other name as typed, for other classes and ranks", function()
        local content = pick(TEXT, "1.2.a", " Frostbolt(Rank 2) ")
        assert.are.same({ L.EDIT_USE_TYPED:format("Frostbolt(Rank 2)") }, names(content))
        assert.are.equal("/cast [help] Heal; Frostbolt(Rank 2)", apply(TEXT, content.enter))
        -- Part of one of your spells: that one first, your text below it.
        assert.are.same({ "Smite", L.EDIT_USE_TYPED:format("Smit") }, names(pick(TEXT, "1.2.a", "Smit")))
    end)

    it("refuses a name that would change the macro's structure", function()
        for _, bad in ipairs({ "A; B", "[combat] A", "A]" }) do
            local content = pick(TEXT, "1.2.a", bad)
            assert.are.same({}, names(content))
            assert.is_nil(content.enter)
            assert.are.equal(L.EDIT_BAD_NAME, items(content, "text")[1].text)
        end
    end)

    it("lets you type items and names", function()
        local item = pick("/use [combat] Mana Potion; 13", "1.1.a")
        assert.are.equal(L.EDIT_PICK_ITEM, item.title)
        assert.are.same({}, names(item))
        assert.are.equal("/use [combat] Hearthstone; 13",
            apply("/use [combat] Mana Potion; 13", pick("/use [combat] Mana Potion; 13", "1.1.a", "Hearthstone").enter))
        assert.are.equal(L.EDIT_PICK_NAME, pick("/target [combat] Bob; Al", "1.1.a").title)
    end)

    it("fills in a command that has no spell yet", function()
        for text, id in pairs({ ["/cast"] = "1.cmd", ["/cast [help]"] = "1.1.a", ["/cast [help] ; A"] = "1.1.a" }) do
            local done = M.Parser.parse(apply(text, pick(text, id, "Heal").enter))
            assert.are.equal("Heal", done.lines[1].command.clauses[1].action.name)
        end
    end)

    it("leads to the conditions when the graph has no block for them", function()
        assert.is_true(buttons(pick("/cast Heal", "1.1.a"))[L.EDIT_CONDITIONS].action.conditions)
        assert.is_nil(buttons(pick(TEXT, "1.1.a"))[L.EDIT_CONDITIONS])
        local content = pick("/cast Heal", "1.1.a", nil, { conditions = true })
        assert.truthy(buttons(content)[L.EDIT_ADD_CONDITION])
        assert.is_nil(content.search)
        assert.is_nil(pick("/cast Heal", "1.cmd").search) -- the command block is about when
    end)
end)

describe("EditPanel content: moving and deleting", function()
    local TEXT = "/cast [help] A; [harm] B; C\n/say hi\n/stopcasting"

    local function foot(text, id, state) return buttons(of(text, id, state)) end

    it("moves an option among the options, and stops at the ends", function()
        local b = foot(TEXT, "1.2.g1")
        assert.are.equal("/cast [harm] B; [help] A; C\n/say hi\n/stopcasting", apply(TEXT, b[L.EDIT_UP].action))
        assert.are.equal("/cast [help] A; C; [harm] B\n/say hi\n/stopcasting", apply(TEXT, b[L.EDIT_DOWN].action))
        assert.is_true(foot(TEXT, "1.1.a")[L.EDIT_UP].disabled)
        assert.is_true(foot(TEXT, "1.3")[L.EDIT_DOWN].disabled)
        assert.is_true(foot("/cast [help] A; B;", "1.2")[L.EDIT_DOWN].disabled) -- nothing after the last ;
    end)

    it("moves a whole line from its command, its note or its only option", function()
        assert.are.equal("/say hi\n/cast [help] A; [harm] B; C\n/stopcasting",
            apply(TEXT, foot(TEXT, "1.cmd")[L.EDIT_DOWN].action))
        assert.are.equal("/cast [help] A; [harm] B; C\n/stopcasting\n/say hi",
            apply(TEXT, foot(TEXT, "2")[L.EDIT_DOWN].action))
        assert.are.equal("/cast [help] A; [harm] B; C\n/stopcasting\n/say hi",
            apply(TEXT, foot(TEXT, "3.cmd")[L.EDIT_UP].action))
        assert.is_nil(foot("#showtooltip\n/cast A", "2.1.a")[L.EDIT_UP]) -- nowhere to go
    end)

    it("deletes an option, an \"or\", a line, and the tooltip", function()
        assert.are.equal("/cast [help] A; C\n/say hi\n/stopcasting",
            apply(TEXT, foot(TEXT, "1.2.a")[L.EDIT_DELETE_OPTION].action))
        assert.are.equal("/cast [help] A; [harm] B; C\n/stopcasting",
            apply(TEXT, foot(TEXT, "2")[L.EDIT_DELETE_LINE].action))
        assert.are.equal("", apply("#showtooltip\n/cast A", foot("#showtooltip\n/cast A", "2.cmd",
            { conditions = true })[L.EDIT_DELETE_COMMAND].action))
        assert.are.equal("/cast A", apply("#showtooltip\n/cast A", foot("#showtooltip\n/cast A", "1")[
            L.EDIT_DELETE_LINE].action))
        assert.are.equal("/cast [harm] A; B", apply("/cast [help][harm] A; B",
            foot("/cast [help][harm] A; B", "1.1.g1")[L.EDIT_DELETE_OR].action))
        assert.is_nil(foot(TEXT, "1.1.g1")[L.EDIT_DELETE_OR])
    end)
end)

describe("EditPanel content: sequences", function()
    local TEXT = "/castsequence [harm] reset=5/target Smite, Smite, Heal; Renew"

    it("changes a step, how often it's there, its place, or takes it away", function()
        local content = of(TEXT, "1.1.seq.2", { spells = { { name = "Fade", icon = 1 } } })
        local b = buttons(content)
        assert.is_true(b["2"].on)
        assert.are.equal("/castsequence [harm] reset=5/target Smite, Heal; Renew", apply(TEXT, b["1"].action))
        assert.are.equal("/castsequence [harm] reset=5/target Heal, Smite, Smite; Renew",
            apply(TEXT, b[L.EDIT_DOWN].action))
        assert.is_true(b[L.EDIT_UP].disabled)
        assert.are.equal("/castsequence [harm] reset=5/target Heal; Renew", apply(TEXT, b[L.EDIT_DELETE_STEP].action))
        assert.are.equal("/castsequence [harm] reset=5/target Fade, Fade, Heal; Renew",
            apply(TEXT, items(content, "spell")[1].action))
    end)

    it("has no Delete for the only step, and no order for a random list", function()
        local only = buttons(of("/castsequence A, A", "1.1.seq.1"))
        assert.is_nil(only[L.EDIT_DELETE_STEP])
        assert.is_nil(only[L.EDIT_UP])
        local random = buttons(of("/castrandom A, B", "1.1.seq.1"))
        assert.is_nil(random[L.EDIT_UP])
        assert.truthy(random[L.EDIT_DELETE_STEP])
        assert.is_nil(Content.moves(document("/castrandom A, B"), "1.1.seq.1"))
    end)

    it("shows a count above the offered ones", function()
        local b = buttons(of("/castsequence A, A, A, A, A, A, A", "1.1.seq.3"))
        assert.is_true(b["7"].on)
        assert.is_nil(b["6"])
    end)

    it("adds steps, without commas or anything that would be read as more", function()
        local content = of(TEXT, "+step.1.1.seq", { query = "Fade" })
        assert.are.equal("/castsequence [harm] reset=5/target Smite, Smite, Heal, Fade; Renew",
            apply(TEXT, content.enter))
        for _, typed in ipairs({ "Fade, Heal", "reset=5", "A; B", "[help]" }) do
            local wrong = of(TEXT, "+step.1.1.seq", { query = typed })
            assert.is_nil(wrong.enter, typed)
            assert.are.equal(L.EDIT_BAD_STEP, items(wrong, "text")[1].text)
        end
        assert.is_nil(of("/cast A", "+step.1.1.seq"))
    end)

    it("says when the sequence starts over", function()
        local b = buttons(of(TEXT, "1.1.seq", { advanced = true }))
        local function after(label) return apply(TEXT, b[label].action):match("%] (.-) ?Smite") end
        assert.is_true(b[L.EDIT_RESET_target].on)
        assert.is_true(b[L.EDIT_RESET_SECONDS:format(5)].on)
        assert.is_false(b[L.EDIT_RESET_combat].on)
        assert.are.equal("", after(L.EDIT_RESET_never))
        assert.are.equal("reset=5", after(L.EDIT_RESET_target))
        assert.are.equal("reset=target", after(L.EDIT_RESET_SECONDS:format(5)))
        assert.are.equal("reset=10/target", after(L.EDIT_RESET_SECONDS:format(10)))
        assert.are.equal("reset=5/target/combat", after(L.EDIT_RESET_combat))
        assert.are.equal("reset=5/target/shift", after(L.EDIT_RESET_shift))
        assert.is_nil(buttons(of(TEXT, "1.1.seq"))[L.EDIT_RESET_shift]) -- Simple
        local none = buttons(of("/castsequence A, B", "1.1.seq"))
        assert.is_true(none[L.EDIT_RESET_never].on)
        assert.are.equal("/castsequence reset=3 A, B",
            apply("/castsequence A, B", none[L.EDIT_RESET_SECONDS:format(3)].action))
        assert.is_true(buttons(of("/castsequence reset=8 A, B", "1.1.seq"))[L.EDIT_RESET_SECONDS:format(8)].on)
    end)

    it("reads reset= as the game does: any separator and case, and whole seconds", function()
        local function reset(value, label)
            local text = "/castsequence reset=" .. value .. " A, B"
            local b = buttons(of(text, "1.1.seq", { advanced = true }))[label]
            return b.on, apply(text, b.action):match("reset=(%S+)")
        end
        for _, c in ipairs({ { "5-target", L.EDIT_RESET_target, true, "5" },
            { "shift+target", L.EDIT_RESET_combat, false, "shift/target/combat" },
            { "Target", L.EDIT_RESET_target, true, nil }, { "5.5", L.EDIT_RESET_SECONDS:format(5), true, nil },
            { "5.5/target", L.EDIT_RESET_SECONDS:format(10), false, "10/target" } }) do
            local on, after = reset(c[1], c[2])
            assert.are.equal(c[3], on, c[1])
            assert.are.equal(c[4], after, c[1])
        end
    end)

    it("follows the macro: nothing is left from the text before", function()
        local doc = document("/cast Smite")
        Content.of(doc, "1.1.a", {})
        for _, text in ipairs({ "/userandom [combat] Apple, Bread; Cheese", "/use [@focus,help] 13; 14",
            "/castsequence reset=5 A, B", "/click [mod] Button1; Button2" }) do
            doc:setText(text)
            for _, id in ipairs({ "1.1", "1.1.a", "1.1.seq", "1.2", "1.2.a" }) do
                local fresh, again = Content.of(document(text), id, {}), Content.of(doc, id, {})
                assert.are.same(fresh and { fresh.title, fresh.items }, again and { again.title, again.items },
                    text .. " " .. id)
            end
        end
    end)

    it("takes any number of seconds", function()
        local function typed(query) return of(TEXT, "1.1.seq", { seconds = true, query = query }) end
        assert.are.equal("/castsequence [harm] reset=8/target Smite, Smite, Heal; Renew",
            apply(TEXT, typed("8").enter))
        assert.are.equal(TEXT, apply(TEXT, typed("5").enter))
        for _, wrong in ipairs({ "0", "5/10", "abc", "1.5" }) do
            assert.is_nil(typed(wrong).enter, wrong)
        end
    end)

    it("leads to the conditions when the graph leaves them out, and a random list never starts over", function()
        local text = "/castsequence A, B"
        assert.are.same({ conditions = true }, buttons(of(text, "1.1.seq"))[L.EDIT_CONDITIONS].action)
        assert.are.equal("/castsequence [@focus] A, B",
            apply(text, buttons(of(text, "1.1.seq", { conditions = true }))["Your focus"].action))
        assert.is_nil(buttons(of(TEXT, "1.1.seq"))[L.EDIT_CONDITIONS])
        local random = buttons(of("/castrandom A, B", "1.1.seq"))
        assert.is_nil(random[L.EDIT_RESET_never])
        assert.truthy(random[L.EDIT_STEP])
    end)

    it("takes a dropped spell: on a step it's swapped, on the heading or + step it's one more", function()
        local entry = { name = "Renew(Rank 8)", command = "/cast" }
        local text = "/castsequence A, B"
        local function drop(id) return apply(text, Content.dropped(document(text), id, entry)) end
        assert.are.equal("/castsequence A, Renew(Rank 8)", drop("1.1.seq.2"))
        assert.are.equal("/castsequence A, B, Renew(Rank 8)", drop("1.1.seq"))
        assert.are.equal("/castsequence A, B, Renew(Rank 8)", drop("+step.1.1.seq"))
        local comma = { name = "A, B", command = "/use" }
        assert.is_nil(Content.dropped(document(text), "1.1.seq.1", comma))
    end)

    it("starts a new one from nothing", function()
        assert.are.equal("#showtooltip\n/castsequence Heal",
            apply("", of("", "+command", { command = "/castsequence", query = "Heal" }).enter))
        assert.are.equal("/castsequence Heal",
            apply("/castsequence", of("/castsequence", "1.cmd", { query = "Heal" }).enter))
        local two = of("/castsequence", "1.cmd", { query = "Heal, Smite" })
        assert.is_nil(two.enter)
        assert.are.equal(L.EDIT_BAD_STEP, items(two, "text")[1].text)
    end)

    it("tags spells, and lists those that fit the conditions first (#77)", function()
        local spells = { { name = "Vanish" }, { name = "Renew", side = "friend" }, { name = "Smite", side = "enemy" } }
        local function listed(text, id, more)
            local out, state = {}, more or {}
            state.spells = spells
            for i, item in ipairs(items(of(text, id, state), "spell")) do out[i] = plain(item.text) end
            return table.concat(out, ", ")
        end
        local friends, enemies = "Renew  friend, Vanish, Smite  enemy", "Smite  enemy, Vanish, Renew  friend"
        local neither = "Renew  friend, Smite  enemy, Vanish"
        assert.are.equal(friends, listed("/cast [help] A; B", "1.1.a"))
        assert.are.equal(friends, listed("/cast [@mouseover,help][help][@player] A", "1.1.a"))
        assert.are.equal(enemies, listed("/cast [@mouseover,harm][harm,combat] A; B", "1.1.a"))
        for _, when in ipairs({ "[help][harm]", "[help,harm]", "[nohelp]", "[combat]", "" }) do
            assert.are.equal(neither, listed("/cast " .. when .. " A; B", "1.1.a"), when)
        end
        assert.are.equal(enemies, listed("/castsequence [harm] A, B", "1.1.seq.1"))
        assert.are.equal(enemies, listed("/castsequence [harm] A, B", "+step.1.1.seq"))
        assert.are.equal(friends, listed("/cast [combat] A; B", "+option.1",
            { naming = true, draft = { conditions = { Choices.byKey("help") } } }))
    end)

    it("refuses a name with a comma wherever it's dropped", function()
        local sword = { name = "Thunderfury, Blessed Blade", command = "/equip" }
        for _, id in ipairs({ "1.1.seq.1", "1.1.seq", "+step.1.1.seq", "+option.1" }) do
            assert.is_nil(Content.dropped(document("/castsequence A, B"), id, sword), id)
        end
        assert.is_nil(Content.dropped(document("/castsequence"), "1.cmd", sword))
        assert.truthy(Content.dropped(document("/cast A"), "1.1.a", sword))
    end)
end)

describe("EditPanel content: something new", function()
    local TEXT = "/cast [help] Heal; Smite"

    local function step(text, id, label, state)
        local b = assert(buttons(of(text, id, state))[label], "no " .. label)
        return b.action
    end

    it("asks when, then what, and writes the option above the one that always matches", function()
        local first = of(TEXT, "+option.1")
        assert.are.equal(L.EDIT_NEW_OPTION, first.title)
        assert.is_nil(buttons(first)[L.EDIT_NEXT_SPELL]) -- not without a condition
        local state = step(TEXT, "+option.1", L.EDIT_COND_combat, {})
        state = step(TEXT, "+option.1", L.EDIT_COND_NO_combat, state)
        state = step(TEXT, "+option.1", "Your focus", state)
        assert.is_true(buttons(of(TEXT, "+option.1", state))["Your focus"].on)
        state = step(TEXT, "+option.1", L.EDIT_NEXT_SPELL, state)
        state.query = "Renew"
        assert.are.equal("/cast [help] Heal; [@focus,nocombat] Renew; Smite",
            apply(TEXT, of(TEXT, "+option.1", state).enter))
        state.query = nil
        assert.is_false(buttons(of(TEXT, "+option.1", step(TEXT, "+option.1", L.EDIT_CONDITIONS, state)))[
            L.EDIT_COND_combat].on) -- and back
    end)

    it("asks for a name or a unit, not both, where the unit is the name", function()
        local text = "/target Bob"
        local state = step(text, "+option.1", L.EDIT_COND_combat, {})
        assert.truthy(buttons(of(text, "+option.1", state))[L.EDIT_NEXT_NAME])
        state = step(text, "+option.1", "Your focus", state)
        assert.is_nil(buttons(of(text, "+option.1", state))[L.EDIT_NEXT_NAME])
        assert.are.equal("/target [@focus,combat]; Bob",
            apply(text, step(text, "+option.1", L.EDIT_ADD_OPTION, state)))
        for _, whole in ipairs({ "/target [@focus,harm]", "/focus [@mouseover,help]" }) do
            assert.is_true(Content.adds(document(whole))["1"].option, whole)
            state = step(whole, "+option.1", L.EDIT_COND_combat, {})
            state.advanced = true
            state = step(whole, "+option.1", "Your pet", state)
            assert.are.equal(whole .. "; [@pet,combat]",
                apply(whole, step(whole, "+option.1", L.EDIT_ADD_OPTION, state)))
        end
    end)

    it("doesn't offer the tooltip when #show is there", function()
        for _, item in ipairs(items(of("#show Heal\n/cast Heal", "+command"), "spell")) do
            assert.are_not.equal(L.EDIT_ADD_TOOLTIP, item.text)
        end
    end)

    it("lets friend and enemy replace each other, and takes conditions out again", function()
        local state = step(TEXT, "+option.1", L.EDIT_COND_help, {})
        state = step(TEXT, "+option.1", L.EDIT_COND_harm, state)
        assert.are.equal(1, #state.draft.conditions)
        local row = items(of(TEXT, "+option.1", state), "row")[1]
        assert.are.equal(0, #row.remove.draft.conditions)
    end)

    it("adds commands: at once, or after picking what they need", function()
        local function row(text, label)
            for _, item in ipairs(items(of(text, "+command"), "spell")) do
                if item.text == label then return item.action end
            end
        end
        assert.are.equal("/cast A\n/stopcasting", apply("/cast A", row("/cast A", L.EDIT_CMD_stopcasting)))
        local state = row("/cast A", L.EDIT_CMD_use)
        state.query = "Hearthstone"
        assert.are.equal("/cast A\n/use Hearthstone", apply("/cast A", of("/cast A", "+command", state).enter))
        assert.are.equal("#showtooltip\n/cast A", apply("/cast A", row("/cast A", L.EDIT_ADD_TOOLTIP)))
        assert.is_nil(row("#showtooltip\n/cast A", L.EDIT_ADD_TOOLTIP))
        assert.are.equal("#showtooltip\n/cast Heal",
            apply("", of("", "+command", { command = "/cast", query = "Heal" }).enter))
    end)

    it("offers only commands the game knows, with no problems in the result", function()
        for _, c in ipairs(Choices.COMMANDS) do
            local text = apply("", { edit = "addCommand", id = c.word, value = Choices.TAKES[c.word:sub(2)]
                and { name = "Heal" } or nil })
            for _, d in ipairs(document(text).report.diagnostics) do
                assert.are_not.equal("error", d.severity, text)
                assert.are_not.equal("warning", d.severity, text)
            end
            assert.truthy(rawget(L, c.key))
        end
    end)

    it("says where the graph gets its + buttons", function()
        local adds = Content.adds(document(
            "/cast [help] A; B\n/stopcasting\n/cast A\n/cast\n/say hi\n/castsequence [help] A, B"))
        assert.is_true(adds.command)
        assert.are.same({ condition = true, when = false, option = true }, adds["1"])
        assert.are.same({ condition = true, when = true, option = false }, adds["2"])
        assert.are.same({ condition = true, when = true, option = true }, adds["3"])
        assert.are.same({ condition = true, when = true, option = false }, adds["4"]) -- first its own spell
        assert.is_nil(adds["5"])
        assert.are.same({ condition = true, when = false, option = true, step = true }, adds["6"])
    end)
end)

describe("EditPanel content: Simple and Advanced", function()
    local TEXT = "/cast [help] Heal; Smite"
    local ADVANCED = { advanced = true }
    local SAMPLE = { number = "1", spell = "Heal", item = "Shield", name = "Shield" }

    local function offered(content)
        local out = {}
        for _, item in ipairs(content.items) do
            for _, b in ipairs(item.buttons or { item.kind == "spell" and item or nil }) do
                out[plain(b.text)] = b.action
            end
        end
        return out
    end

    local function severities(text)
        local out = {}
        for _, d in ipairs(document(text).report.diagnostics) do
            if d.severity ~= "info" then out[#out + 1] = d.code end
        end
        return out
    end

    it("starts Simple: the everyday conditions, targets and commands, and the way to the rest", function()
        local list = offered(of(TEXT, "1.2", { picking = true }))
        for _, key in ipairs({ "mod_shift", "mod_ctrl", "mod_alt", "help", "harm", "NO_dead", "combat" }) do
            assert.truthy(list[L["EDIT_COND_" .. key]], key)
        end
        assert.is_nil(list[L.EDIT_COND_stealth])
        assert.are.same({ advanced = true }, list[L.EDIT_MORE])
        assert.is_nil(offered(of(TEXT, "1.2", { picking = true, advanced = true }))[L.EDIT_MORE])
        local units = items(of(TEXT, "1.2"), "choices")[1]
        assert.are.equal(4, #units.buttons)
        local commands = items(of(TEXT, "+command"), "spell")
        assert.are.equal(4, #commands) -- cast, use, stop casting and the tooltip
    end)

    it("still shows and changes what Simple doesn't offer", function()
        local content = of("/cast [@boss1,stealth] A; B", "1.1.g1")
        assert.is_true(buttons(content)[L.EDIT_COND_stealth].on)
        assert.is_true(buttons(content)["Boss 1"].on)
    end)

    it("offers what the game has: flying and /outfit not everywhere", function()
        local P = M.Profiles
        local function has(profile)
            P.default = profile
            local flying = buttons(of(TEXT, "1.1.g1", { picking = true, advanced = true }))[L.EDIT_COND_flying]
            local outfit = false
            for _, item in ipairs(items(of(TEXT, "+command", { advanced = true }), "spell")) do
                outfit = outfit or item.text == L.EDIT_CMD_outfit
            end
            P.default = P.forever
            return flying ~= nil, outfit
        end
        assert.are.same({ false, true }, { has(P.forever) })
        assert.are.same({ true, true }, { has(P.retail) })
        assert.are.same({ false, false }, { has(P.classicEra) })
    end)

    it("still shows a condition it doesn't offer, and can take it out", function()
        local row = items(of("/cast [flying] A; B", "1.1.g1"), "row")[1]
        assert.are.equal(L.EDIT_COND_flying, row.buttons[1].text)
        assert.is_true(row.buttons[1].on)
        assert.are.equal("/cast A; B", apply("/cast [flying] A; B", row.remove))
    end)

    it("offers no focus where the game has none", function()
        M.Profiles.default = M.Profiles.classicEra
        local simple, all = Choices.units(false), Choices.units(true)
        local b = buttons(of("/cast Heal", "1.cmd", { conditions = true }))
        M.Profiles.default = M.Profiles.forever
        assert.are.same({ "target", "mouseover", "player" }, simple)
        assert.are.equal(#Choices.UNITS - 1, #all)
        assert.is_nil(b["Your focus"])
        assert.are.same(Choices.SIMPLE_UNITS, Choices.units(false))
    end)

    it("covers every condition and every command with options in Advanced", function()
        local names, words = {}, {}
        for _, c in ipairs(Choices.conditions()) do names[c.name] = true end
        for _, entry in ipairs(M.Conditionals.ALL) do
            -- Not offered: never true on Forever, or about something it doesn't have.
            local forever = M.Profiles.forever
            local never = forever.absent[entry.name] or M.Profiles.neverTrue(forever, entry.name)
            assert.are.equal(not never, names[entry.name] == true, entry.name)
        end
        for _, c in ipairs(Choices.commands()) do words[c.word:sub(2)] = true end
        for _, entry in ipairs(M.Commands.ALL) do
            local listed = (entry.mode == "options" or entry.mode == "list") and not entry.meta
            assert.are.equal(listed, words[entry.name] == true, entry.name)
        end
    end)

    it("makes a macro without warnings from every condition, both ways", function()
        for _, choice in ipairs(Choices.conditions()) do
            for _, negated in ipairs({ false, true }) do
                local value = { name = choice.name, arg = choice.arg or SAMPLE[choice.ask], negated = negated }
                local text = apply("/cast Heal", { edit = "addOption", id = "1.cmd",
                    value = { conditions = { value }, name = "Smite" } })
                assert.are.same({}, severities(text), text)
                assert.truthy(rawget(L, (negated and "EDIT_COND_NO_" or "EDIT_COND_") .. choice.key), choice.key)
            end
            assert.truthy(not choice.ask or rawget(L, "EDIT_ASK_" .. choice.name), choice.key)
        end
    end)

    it("asks for the value of a condition that needs one", function()
        local id = "1.1.g1"
        local action = offered(of(TEXT, id, { picking = true, advanced = true }))[L.EDIT_ASK_equipped]
        local state = { asking = action.ask, conditions = true, query = "Shield", advanced = true }
        assert.are.equal("/cast [help,equipped:Shield] Heal; Smite", apply(TEXT, of(TEXT, id, state).enter))
        state.query = "A, B"
        assert.is_nil(of(TEXT, id, state).enter) -- a comma would start another condition
        action = offered(of(TEXT, id, { picking = true, advanced = true }))[L.EDIT_ASK_form]
        state = { asking = action.ask, query = "x" }
        assert.is_nil(of(TEXT, id, state).enter) -- not a number
        state.query = "1/2"
        assert.are.equal("/cast [help,form:1/2] Heal; Smite", apply(TEXT, of(TEXT, id, state).enter))
    end)

    it("takes only values that mean something", function()
        local function asks(name, query)
            local action = offered(of(TEXT, "1.1.g1", { picking = true, advanced = true }))[L["EDIT_ASK_" .. name]]
            return of(TEXT, "1.1.g1", { asking = action.ask, query = query }).enter ~= nil
        end
        for _, bad in ipairs({ "/", "//", "1/", "/1", "1//2", "a" }) do assert.is_false(asks("form", bad), bad) end
        for _, good in ipairs({ "1", "1/2/3" }) do assert.is_true(asks("form", good), good) end
        for _, name in ipairs({ "known", "equipped", "pet", "channeling" }) do
            assert.is_false(asks(name, "/"), name)
            assert.is_true(asks(name, "A/B"), name)
        end
    end)

    it("checks what a command needs, and shows an example", function()
        local function takes(word, query)
            return of("/cast A", "+command", { command = word, query = query }).enter ~= nil
        end
        local cases = {
            { "/equipslot", "13 Carrot on a Stick", "Shield" }, { "/equipslot", "17 0 16", "13" },
            { "/swapactionbar", "1 2", "1" }, { "/changeactionbar", "2", "x" }, { "/targetmarker", "8", "abc" },
            { "/targetmarker", "!3", "!" }, { "/targetmarker", "~3", "3 4" }, { "/clearworldmarker", "all", "some" },
            { "/worldmarker", "1", "all" }, { "/outfit", "2", "Party clothes" }, { "/specindex", "1", "Holy" },
        }
        for _, c in ipairs(cases) do
            assert.is_true(takes(c[1], c[2]), c[1] .. " " .. c[2])
            assert.is_false(takes(c[1], c[3]), c[1] .. " " .. c[3])
        end
        local text = items(of("/cast A", "+command", { command = "/equipslot", query = "Shield" }), "text")[1].text
        assert.truthy(text:find(L.EDIT_LIKE_slot, 1, true))
        for _, what in pairs(Choices.TAKES) do -- every kind has its words
            assert.truthy(of("/cast A", "+command", { command = "/cast" }).title)
            assert.truthy(rawget(L, "EDIT_PICK_" .. what:upper()), what)
            if Choices.FORMS[what] then assert.truthy(rawget(L, "EDIT_LIKE_" .. what), what) end
        end
    end)

    it("replaces a condition with the same value instead of adding it twice", function()
        local state = { draft = { conditions = {} }, advanced = true }
        local ask = offered(of(TEXT, "+option.1", state))[L.EDIT_ASK_form]
        local function add(draft, value)
            return of(TEXT, "+option.1", { asking = ask.ask, draft = draft, query = value }).enter.draft
        end
        local draft = add(state.draft, "1")
        draft = buttons(of(TEXT, "+option.1", { draft = draft }))[L.EDIT_COND_NO_ask_form:format("1")].action.draft
        draft = add(draft, "1")
        assert.are.equal(1, #draft.conditions)
        assert.is_falsy(draft.conditions[1].negated)
        assert.are.equal(2, #add(draft, "2").conditions)
    end)

    it("lists passive spells for \"you know\", not for casting", function()
        local spells = { { name = "Shadow Focus", icon = 1, passive = true } }
        local ask = offered(of(TEXT, "1.1.g1", { picking = true, advanced = true }))
        local known = of(TEXT, "1.1.g1", { asking = ask[L.EDIT_ASK_known].ask, spells = spells })
        assert.are.equal(1, #items(known, "spell"))
        local channeling = of(TEXT, "1.1.g1", { asking = ask[L.EDIT_ASK_channeling].ask, spells = spells })
        assert.are.equal(0, #items(channeling, "spell"))
    end)

    it("asks for it in a new option too", function()
        local action = offered(of(TEXT, "+option.1", ADVANCED))[L.EDIT_ASK_known]
        local content = of(TEXT, "+option.1", { asking = action.ask, draft = action.draft, query = "Renew" })
        local draft = content.enter.draft
        assert.truthy(buttons(of(TEXT, "+option.1", { draft = draft }))[L.EDIT_COND_ask_known:format("Renew")].on)
        assert.are.equal("/cast [help] Heal; [known:Renew] Smite; Smite", apply(TEXT,
            { edit = "addOption", id = "1.cmd", value = { conditions = draft.conditions, name = "Smite" } }))
    end)

    it("finds commands by what they do or by their word", function()
        local content = of(TEXT, "+command", { advanced = true, query = "cleartar" })
        assert.are.equal("/cast [help] Heal; Smite\n/cleartarget", apply(TEXT, content.enter))
        assert.are.equal(L.EDIT_CMD_cleartarget, items(of(TEXT, "+command",
            { advanced = true, query = "clear your target" }), "spell")[1].text)
        assert.are.same({}, items(of(TEXT, "+command", { advanced = true, query = "zzz" }), "spell"))
        assert.is_nil(of(TEXT, "+command").search)
    end)

    it("keeps asking for the number of a marker, whoever gets it", function()
        local text = "/targetmarker 8"
        local draft = { conditions = { { key = "combat", name = "combat" } }, unit = "focus" }
        local b = buttons(of(text, "+option.1", { draft = draft }))
        assert.is_nil(b[L.EDIT_ADD_OPTION])
        assert.truthy(b[L.EDIT_NEXT_NUMBER])
    end)

    it("adds an \"or\" in Advanced only, and only where it can matter", function()
        local text = "/cast [help] A; [harm][combat] B; C"
        assert.is_nil(Content.adds(document(text))["1"].ors)
        assert.are.same({ ["1.1.g1"] = true, ["1.2.g2"] = true }, Content.adds(document(text), true)["1"].ors)
        assert.are.same({}, Content.adds(document("/cast [help][] A"), true)["1"].ors)
        local id = "+or.1.2.g2"
        local first = of(text, id)
        assert.are.equal(L.EDIT_NEW_OR, first.title)
        assert.is_nil(buttons(first)[L.EDIT_ADD_OR])
        local state = offered(first)[L.EDIT_COND_mod_shift]
        assert.are.equal("/cast [help] A; [harm][combat][mod:shift] B; C",
            apply(text, offered(of(text, id, state))[L.EDIT_ADD_OR]))
    end)

    it("lets an \"or\" be just a unit when nothing comes after it", function()
        local last, notLast = "/cast [@mouseover,help] A", "/cast [@mouseover,help] A; B"
        local state = { draft = { conditions = {}, unit = "player" } }
        assert.are.equal("/cast [@mouseover,help][@player] A",
            apply(last, offered(of(last, "+or.1.1.g1", state))[L.EDIT_ADD_OR]))
        assert.is_nil(offered(of(notLast, "+or.1.1.g1", state))[L.EDIT_ADD_OR])
    end)

    for _, entry in ipairs(dofile("tests/fixtures/index.lua")) do
        it("makes an \"or\" that works in " .. entry.id, function()
            local f = assert(io.open("tests/fixtures/macros/" .. entry.id .. ".macro", "rb"))
            local text = f:read("*a")
            f:close()
            for _, wanted in pairs(Content.adds(document(text), true)) do
                for group in pairs(type(wanted) == "table" and wanted.ors or {}) do
                    local clause = group:match("^%d+%.%d+")
                    local after = apply(text, { edit = "addGroup", id = clause,
                        value = { conditions = { { name = "combat" } } } })
                    local was, now = document(text), document(after)
                    assert.are.equal(#was.report.diagnostics, #now.report.diagnostics, after)
                    assert.are.equal(#was.result.lines, #now.result.lines)
                end
            end
        end)
    end
end)

describe("EditPanel content: after an edit", function()
    it("stays with the same option", function()
        local function after(text, id) return Content.after(document(text), id) end
        assert.are.equal("1.1.g2", after("/cast [help][harm] A", "1.1.g2"))
        assert.are.equal("1.1.g1", after("/cast [@focus] A", "1.1.a"))
        assert.are.equal("1.1.g1", after("/stopcasting [combat]", "1.cmd"))
        assert.are.equal("1.2", after("/cast [help] A; B", "1.2.g1"))
        assert.are.equal("1.cmd", after("/stopcasting", "1.1.g1"))
        assert.is_nil(after("/cast A", "3.1"))
    end)
end)

describe("EditPanel choices", function()
    it("are all real conditions with words for both ways, and make macros without problems", function()
        for _, c in ipairs(Choices.CONDITIONS) do
            assert.truthy(M.Conditionals.lookup(c.name), c.key)
            assert.truthy(rawget(L, "EDIT_COND_" .. c.key), c.key)
            assert.truthy(rawget(L, "EDIT_COND_NO_" .. c.key), c.key)
            local value = { name = c.name, negated = c.negated, arg = c.arg or (c.ask and "1") }
            local text = apply("/cast Heal; Smite", { edit = "addCondition", id = "1.1", value = value })
            for _, d in ipairs(document(text).report.diagnostics) do
                assert.are_not.equal("error", d.severity, text)
                assert.are_not.equal("warning", d.severity, text)
            end
            local row = items(of(text, "1.1.g1"), "row")[1]
            assert.are.equal(c.ask ~= nil, row.text ~= nil, text) -- recognised: it shows the short words
        end
    end)

    it("open for every block of every fixture", function()
        for _, entry in ipairs(dofile("tests/fixtures/index.lua")) do
            local f = assert(io.open("tests/fixtures/macros/" .. entry.id .. ".macro", "rb"))
            local text = f:read("*a")
            f:close()
            local doc = document(text)
            M.Parser.walk(doc.result, function(n)
                for _, picking in ipairs({ true, false }) do
                    local content = Content.of(doc, n.id, { picking = picking, advanced = true })
                    for _, b in pairs(buttons(content)) do
                        if b.action.edit and not b.disabled then apply(text, b.action) end
                    end
                end
            end)
        end
    end)
end)

describe("EditPanel content: a dropped spell or item (#83)", function()
    local RENEW = { name = "Renew(Rank 8)", command = "/cast" }
    local POTION, STAFF = { name = "Potion", command = "/use" }, { name = "Old Staff", command = "/equip" }

    local function drop(text, id, entry)
        local action = Content.dropped(document(text), id, entry or RENEW)
        return action and action.edit and apply(text, action) or action
    end

    it("swaps the spell of a block", function()
        assert.are.equal("/cast [help] Renew(Rank 8); Smite", drop("/cast [help] Heal(Rank 2); Smite", "1.1.a"))
        assert.are.equal("/cast [help] Heal; Renew(Rank 8)", drop("/cast [help] Heal; Smite", "1.2.a"))
        assert.are.equal("/cast Renew(Rank 8)", drop("/cast Smite", "1.1.a"))
        assert.are.equal("/use Potion", drop("/use 13", "1.1.a", POTION))
    end)

    it("starts an option with it, and asks when to use it", function()
        local state = drop("/cast [help] Heal", "+option.1")
        assert.are.same({ draft = { conditions = {}, name = "Renew(Rank 8)" } }, state)
        local content = of("/cast [help] Heal", "+option.1", state)
        assert.are.equal(L.EDIT_NEW_OPTION_FOR:format("Renew(Rank 8)"), content.title)
        assert.is_nil(buttons(content)[L.EDIT_ADD_OPTION])
        local focus = buttons(content)[ns.L.EDIT_COND_harm]
        state = { draft = focus.action.draft }
        content = of("/cast [help] Heal", "+option.1", state)
        assert.are.equal("/cast [help] Heal; [harm] Renew(Rank 8)",
            apply("/cast [help] Heal", buttons(content)[L.EDIT_ADD_OPTION].action))
        for _, b in pairs(buttons(content)) do -- whatever is picked next, the spell stays
            if b.action.draft then assert.are.equal("Renew(Rank 8)", b.action.draft.name) end
        end
    end)

    it("adds a command, with the one that fits", function()
        assert.are.equal("/cast Smite\n/cast Renew(Rank 8)", drop("/cast Smite", "+command"))
        assert.are.equal("/cast Smite\n/equip Old Staff", drop("/cast Smite", "+command", STAFF))
        assert.are.equal("#showtooltip\n/use Potion", drop("", "+command", POTION))
    end)

    it("does nothing where it can't go", function()
        local text = "#showtooltip\n/cast [help] Heal; Smite\n/castsequence A, B\n/target Bob\n/say hi\n/equip Hat\n"
            .. "/cancelaura Shield"
        for _, id in ipairs({ "1", "2", "2.1.g1", "2.1", "3.1.a", "3.1.a.1", "3.1.seq.5", "4.1.a", "5", "6.1.a",
            "+option.4", "+step.2.1.a", "+condition.2.1.g1", "+or.2.1.g1", "+when.2", "9" }) do
            assert.is_nil(drop(text, id), id)
        end
        assert.is_nil(drop(text, "7.1.a", POTION))
        assert.truthy(drop(text, "7.1.a"))
        assert.truthy(drop(text, "6.1.a", STAFF))
        assert.truthy(drop(text, "2.1.a", POTION))
    end)

    it("is picked by a Shift-click in the spell search", function()
        local function pick(text, id, state, entry)
            local content = of(text, id, state)
            return content.pick and content.pick(entry or RENEW)
        end
        assert.are.equal("/cast Renew(Rank 8)", apply("/cast Smite", pick("/cast Smite", "1.1.a")))
        local draft = { conditions = { { key = "harm", name = "harm" } } }
        assert.are.equal("/cast [help] A; [harm] Renew(Rank 8)", apply("/cast [help] A",
            pick("/cast [help] A", "+option.1", { draft = draft, naming = true })))
        assert.are.equal("/cast A\n/cast Renew(Rank 8)",
            apply("/cast A", pick("/cast A", "+command", { command = "/cast" })))
        assert.are.equal("/cast A\n/use Potion",
            apply("/cast A", pick("/cast A", "+command", { advanced = true }, POTION)))
        assert.is_nil(pick("/equip Hat", "1.1.a"))
        assert.is_nil(pick("/cast [help] A", "1.1.g1"))
    end)
end)
