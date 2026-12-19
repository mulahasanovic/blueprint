-- The Problems strip (#31): one row per diagnostic, fixes, and Shorten's result. No frames.
local function loadUI()
    local ns = {}
    for _, path in ipairs(require("tests.helpers.macro").FILES) do
        assert(loadfile(path))("BlueprintMacro", ns)
    end
    assert(loadfile("Locales/enUS.lua"))("BlueprintMacro", ns)
    for _, path in ipairs({ "UI/Theme.lua", "UI/Panes.lua", "UI/Document.lua",
        "UI/ExplainText.lua", "UI/ProblemText.lua" }) do
        assert(loadfile(path))("BlueprintMacro", ns)
    end
    return ns
end

local function docFor(text)
    local ns = loadUI()
    local doc = ns.UI.Document.new()
    doc:setText(text)
    return ns, doc
end

describe("UI.ProblemText.rows", function()
    it("gives one row per diagnostic with severity, message, span and fix", function()
        local ns, doc = docFor("/cast [mouseover,harm] X")
        local rows = ns.UI.ProblemText.rows(doc)
        assert.are.equal(1, #rows)
        local r = rows[1]
        assert.are.equal("warning", r.severity)
        assert.are.equal("unitWithoutAt", r.code)
        assert.are.same({ s = 8, e = 16 }, r.span)
        assert.are.same({ s = 8, e = 7, replacement = "@" }, r.fix)
        assert.truthy(r.text:find("mouseover", 1, true))
        assert.truthy(r.text:find("|cff", 1, true)) -- code segments are coloured
    end)

    it("orders rows by position and marks the one that offers Shorten", function()
        local ns, doc = docFor("/cast [comabt] " .. ("x"):rep(250))
        local rows = ns.UI.ProblemText.rows(doc)
        local codes = {}
        for _, r in ipairs(rows) do
            codes[#codes + 1] = r.code .. (r.shorten and "+shorten" or "")
        end
        assert.are.same({ "unknownCondition", "overLimit+shorten" }, codes)
    end)

    it("offers the highest rank as a choice, not as a fix", function()
        local ns, doc = docFor("/cast Smite(Rank 2)")
        local rows = ns.UI.ProblemText.rows(doc)
        assert.are.equal("info", rows[1].severity)
        assert.are.equal("Use highest rank", rows[1].fixText)
        assert.are.equal("/cast Smite", ns.UI.ProblemText.applyFix(doc.text, rows[1].fix))
        ns, doc = docFor("/cast [mouseover] X")
        assert.are.equal("Fix", ns.UI.ProblemText.rows(doc)[1].fixText)
    end)

    it("gives no rows for a clean macro", function()
        local ns, doc = docFor("/cast [combat] X; Y")
        assert.are.same({}, ns.UI.ProblemText.rows(doc))
    end)
end)

describe("UI.ProblemText.applyFix", function()
    it("applies a fix edit to the text", function()
        local ns, doc = docFor("/cast [mouseover,harm] X")
        local fixed = ns.UI.ProblemText.applyFix(doc.text, ns.UI.ProblemText.rows(doc)[1].fix)
        assert.are.equal("/cast [@mouseover,harm] X", fixed)
    end)
end)

describe("UI.ProblemText.shortened", function()
    it("gives the shortened text with the counts before and after", function()
        local long = "#showtooltip\n/cast [ @mouseover , help , nodead ] [ @target , help , nodead ] Flash Heal ; "
            .. "[ @mouseover , harm , nodead ] [ @target , harm , nodead ] Smite\n"
            .. "/cast [ modifier : shift , @focus , harm , nodead ] [ modifier : shift ] Shadow Word: Pain\n"
            .. "/use [ combat ] 13 ; [ nocombat ] 14\n/startattack [ harm , nodead ]"
        local ns, doc = docFor(long)
        local s = ns.UI.ProblemText.shortened(doc)
        assert.are.equal(doc.count, s.before)
        assert.is_true(s.after < s.before)
        assert.is_true(s.after <= 255)
        assert.is_true(s.fits)
        assert.truthy(s.text:find("[@mouseover,help,nodead][@target,help,nodead]Flash Heal;", 1, true))
    end)
end)

describe("UI.ProblemText.shortened, when it isn't enough", function()
    it("says the shortened text still doesn't fit", function()
        local ns, doc = docFor("/cast " .. ("x"):rep(260))
        local s = ns.UI.ProblemText.shortened(doc)
        assert.is_false(s.fits)
    end)
end)
