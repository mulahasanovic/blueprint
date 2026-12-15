-- How explanation segments become WoW text: colours, icons, hidden links (#30).
local function loadUI()
    local ns = {}
    for _, path in ipairs(require("tests.helpers.macro").FILES) do
        assert(loadfile(path))("BlueprintMacro", ns)
    end
    assert(loadfile("Locales/enUS.lua"))("BlueprintMacro", ns)
    for _, path in ipairs({ "UI/Theme.lua", "UI/Panes.lua", "UI/Document.lua", "UI/ExplainText.lua" }) do
        assert(loadfile(path))("BlueprintMacro", ns)
    end
    return ns
end

local book = {
    spell = function(name)
        if name == "Flash Heal" then
            return { id = 2061, known = true, icon = 135907 }
        end
    end,
}

local function rows(text, lookup)
    local ns = loadUI()
    local doc = ns.UI.Document.new(lookup)
    doc:setText(text)
    return ns.UI.ExplainText.rows(doc)
end

describe("UI.ExplainText", function()
    it("colours each segment kind and links nodes, with the resolved spell's icon", function()
        local r = rows("/cast [@focus,help] Flash Heal", book)
        assert.are.equal(1, #r)
        assert.are.equal("1.1.g1", r[1].id)
        assert.are.equal("Casts |Hbpm:1.1.a|h|T135907:0|t |cffffd100Flash Heal|r|h on "
            .. "|Hbpm:1.1.g1.t1|h|cff69ccf0your focus|r|h if |Hbpm:1.1.g1.t1|h|cff69ccf0it|r|h"
            .. "|Hbpm:1.1.g1.c1|h|cff9fe870 is friendly|r|h.", r[1].text)
    end)

    it("shows a spell the lookups can't find in the warning colour, with no icon", function()
        local r = rows("/cast Flsh Heal", book)
        assert.are.equal("Casts |Hbpm:1.1.a|h|cffff9933Flsh Heal|r|h.", r[1].text)
    end)

    it("uses the normal colour when there are no lookups (nothing to check against)", function()
        local r = rows("/cast Flsh Heal")
        assert.are.equal("Casts |Hbpm:1.1.a|h|cffffd100Flsh Heal|r|h.", r[1].text)
    end)

    it("escapes a lone | so it can't start a WoW escape, and leaves a typed || alone", function()
        local r = rows("hi|cffff0000 there")
        assert.are.equal("summary", r[1].kind)
        assert.truthy(r[1].text:find("hi||cffff0000 there", 1, true))
        -- The box returns a typed | as || (in game, #29), which the game already shows as one |.
        assert.truthy(rows("say a||b")[1].text:find("a||b", 1, true))
        assert.is_nil(rows("say a||b")[1].text:find("a||||b", 1, true))
    end)

    it("gives line summaries and clause sentences in order, with the line number", function()
        local r = rows("#showtooltip\n/cast [mod:shift] A; B")
        local kinds = {}
        for _, row in ipairs(r) do
            kinds[#kinds + 1] = row.kind .. "@" .. row.line
        end
        assert.are.same({ "summary@1", "clause@2", "clause@2" }, kinds)
    end)

    it("dims everything but the followed phrase, which keeps its colour", function()
        local ns = loadUI()
        local doc = ns.UI.Document.new(book)
        doc:setText("/cast [@focus,help] Flash Heal")
        local row = ns.UI.ExplainText.rows(doc)[1]
        assert.are.equal("Casts |Hbpm:1.1.a|h|T135907:0|t |cff888888Flash Heal|r|h on "
            .. "|Hbpm:1.1.g1.t1|h|cff888888your focus|r|h if |Hbpm:1.1.g1.t1|h|cff888888it|r|h"
            .. "|Hbpm:1.1.g1.c1|h|cff9fe870 is friendly|r|h.",
            ns.UI.ExplainText.render(doc, row.sentence, "1.1.g1.c1"))
    end)

    it("maps a link back to the node's byte span", function()
        local ns = loadUI()
        local doc = ns.UI.Document.new()
        doc:setText("/cast [@focus] Polymorph")
        assert.are.same({ s = 16, e = 24 }, ns.UI.ExplainText.span(doc, "bpm:1.1.a"))
        assert.is_nil(ns.UI.ExplainText.span(doc, "bpm:9.9"))
        assert.is_nil(ns.UI.ExplainText.span(doc, "item:123"))
    end)
end)
