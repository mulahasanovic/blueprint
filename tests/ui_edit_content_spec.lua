-- What the edit panel says and offers for a block (#69). No frames.
local M = require("tests.helpers.macro").load()
local ns = { Macro = M }
for _, path in ipairs({ "Locales/enUS.lua", "UI/Theme.lua", "UI/ExplainText.lua",
    "UI/ProblemText.lua", "UI/Document.lua",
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
    local edits = assert(M.Edits[action.edit](M.Parser.parse(text), action.id, action.value))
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
            local content = of("/cast Heal", id)
            assert.are.equal(L.GRAPH_ALWAYS, content.title)
            assert.are.equal("/cast [@focus] Heal", apply("/cast Heal", buttons(content)["Your focus"].action))
        end
        assert.are.equal("/stopcasting [@focus]",
            apply("/stopcasting", buttons(of("/stopcasting", "1.cmd"))["Your focus"].action))
    end)

    it("edits every command the graph draws without a check block", function()
        for _, text in ipairs({ "/target [@focus]", "/focus [@mouseover]", "/stopmacro [@focus]", "/cast [] Heal",
            "/cast A;", "/cast", "/cast ;", "/stopcasting" }) do
            for _, id in ipairs({ "1.cmd", "1.1.a" }) do
                local b = buttons(of(text, id, {}))
                assert.truthy(b[L.EDIT_ADD_CONDITION], text .. " " .. id)
                apply(text, b["Your pet"].action)
            end
        end
        local b = buttons(of("/target [@focus]", "1.cmd"))
        assert.is_true(b["Your focus"].on)
        assert.are.equal("/target", apply("/target [@focus]", b["Your target"].action))
    end)

    it("sends you to the code for what it can't edit", function()
        for _, case in ipairs({ { "/say hi", "1" }, { "/cast [help Heal", "1" }, { "/foo bar", "1" }, { "# note", "1" },
            { "/castsequence [help] A, B", "1.1.a" }, { "/castsequence [help] A, B", "1.1.seq.2" },
            { "/cast [help] A; B", "1.1.a" }, { "/cast [help] A; B", "1.cmd" }, { "#showtooltip", "1" } }) do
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
            local text = apply("/cast Heal; Smite", { edit = "addCondition", id = "1.1", value = c })
            for _, d in ipairs(document(text).report.diagnostics) do
                assert.are_not.equal("error", d.severity, text)
                assert.are_not.equal("warning", d.severity, text)
            end
            local row = items(of(text, "1.1.g1"), "row")[1]
            assert.is_nil(row.text, text) -- recognised, so it shows the short words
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
                    local content = Content.of(doc, n.id, { picking = picking })
                    for _, b in pairs(buttons(content)) do
                        if b.action.edit then apply(text, b.action) end
                    end
                end
            end)
        end
    end)
end)
