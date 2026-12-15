-- The explanation follows the cursor (#45): which rows and which phrase belong to a caret position.
local ns = {}
for _, path in ipairs(require("tests.helpers.macro").FILES) do
    assert(loadfile(path))("BlueprintMacro", ns)
end
for _, path in ipairs({ "Locales/enUS.lua", "UI/Document.lua", "UI/Theme.lua",
    "UI/ExplainText.lua", "UI/CodeView/Follow.lua" }) do
    assert(loadfile(path))("BlueprintMacro", ns)
end
local Follow = ns.UI.Follow

-- The macro with a ^ where the caret is → "phrase id or - : row numbers".
local function at(marked)
    local caret = marked:find("^", 1, true) - 1
    local doc = ns.UI.Document.new()
    doc:setText((marked:gsub("%^", "")))
    local f = Follow.at(doc, ns.UI.ExplainText.rows(doc), caret)
    if not f then
        return nil
    end
    local rows = {}
    for i = f.first, f.last do
        if f.rows[i] then rows[#rows + 1] = i end
    end
    return (f.id or "-") .. ":" .. table.concat(rows, ",")
end

describe("UI.Follow.at", function()
    it("finds the spell, condition or target the caret is in or next to", function()
        assert.are.equal("1.1.a:1", at("/cast [@focus,help] Pol^ymorph"))
        assert.are.equal("1.1.a:1", at("/cast [@focus,help] Polymorph^"))
        assert.are.equal("1.1.a:1", at("/cast [@focus,help] ^Polymorph"))
        assert.are.equal("1.1.g1.c1:1", at("/cast [@focus,he^lp] Polymorph"))
        assert.are.equal("1.1.g1.t1:1", at("/cast [^@focus,help] Polymorph"))
        assert.are.equal("1.1.seq.2:1", at("/castsequence reset=8 A, B^"))
    end)

    it("finds a spell in every sentence that casts it, and only the group's own sentence", function()
        assert.are.equal("1.1.a:1,2", at("/cast [@focus,help][mod:shift] Heal^; Smite"))
        assert.are.equal("1.1.g2.c1:2", at("/cast [@focus,help][mod^:shift] Heal; Smite"))
        assert.are.equal("1.2.a:3", at("/cast [@focus,help][mod:shift] Heal; Sm^ite"))
        assert.are.equal("-:2", at("/cast [@focus,help][mod:shift]^ Heal; Smite"))
    end)

    it("gives the line's sentences, without a phrase, on the command itself", function()
        assert.are.equal("-:2,3", at("#showtooltip\n/ca^st [mod:shift] A; B"))
        assert.are.equal("-:1", at("#show^tooltip\n/cast A"))
    end)

    it("gives nothing on an empty line or in an empty macro", function()
        assert.is_nil(at("/cast A\n^\n/cast B"))
        assert.is_nil(at("^"))
    end)

    it("never fails and only names rows that exist, at any caret in any fixture", function()
        for _, text in ipairs({ "/cast [@mouseover,help,nodead][mod:shift] Flash Heal; Smite\n/say hi",
            "/cast [comabt X",
            "/cast A;;B", "  /cast X", "/castsequence A,,B", "/run print(1)\n\n#show", "/use 13\n/stopcasting" }) do
            local doc = ns.UI.Document.new()
            doc:setText(text)
            local rows = ns.UI.ExplainText.rows(doc)
            for caret = 0, #text do
                local f = Follow.at(doc, rows, caret)
                if f then
                    assert.truthy(rows[f.first] and rows[f.last], text .. " at " .. caret)
                end
            end
        end
    end)
end)

describe("UI.Follow.scrollTo", function()
    it("moves only as far as needed, and shows the top of something too tall", function()
        --                                     now, view, content, top, bottom
        assert.are.equal(20, Follow.scrollTo(20, 100, 300, 30, 60))   -- already visible
        assert.are.equal(10, Follow.scrollTo(20, 100, 300, 10, 40))   -- above
        assert.are.equal(60, Follow.scrollTo(20, 100, 300, 130, 160)) -- below
        assert.are.equal(50, Follow.scrollTo(20, 100, 300, 50, 250))  -- taller than the view
        assert.are.equal(0, Follow.scrollTo(0, 100, 80, 60, 80))      -- everything fits
    end)
end)
