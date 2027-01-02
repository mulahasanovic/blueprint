-- The user guide and the README (#96) say what players really see: the words on the buttons, and the explanations.
local Macro = require("tests.helpers.macro").load()

local ns = {}
assert(loadfile("Locales/enUS.lua"))("BlueprintMacro", ns)

local function read(path)
    local f = assert(io.open(path))
    local text = f:read("*a")
    f:close()
    return text
end

describe("the user guide", function()
    it("only puts words in bold that are on the screen", function()
        local shown = {}
        for _, text in pairs(ns.L) do shown[text], shown[(text:gsub("^%l", string.upper))] = true, true end
        local emphasis = { ["bold"] = true, ["first one that fits"] = true, ["Drag a spell"] = true,
            ["Change the order"] = true, ["In combat"] = true, ["Unsaved work"] = true, ["Your game"] = true }
        local count = 0
        for text in read("docs/guide.md"):gmatch("%*%*(.-)%*%*") do
            assert.is_true(shown[text] or emphasis[text] or false, text)
            count = count + 1
        end
        assert.is_true(count > 30)
    end)

    it("quotes what the add-on says about a macro", function()
        for path, quotes in pairs({ ["docs/guide.md"] = 1, ["README.md"] = 1 }) do
            local found = 0
            for code, rest in read(path):gmatch("\n```\n(.-)\n```\n(.-)\n\n[^>\n]") do
                local said = {}
                for line in rest:gmatch("> ([^\n]+)") do said[#said + 1] = line end
                if #said > 0 then
                    local result = Macro.Parser.parse(code)
                    local lines = Macro.Explainer.explain(result, Macro.Validator.validate(result), ns.L).lines
                    local clauses = {}
                    for _, s in ipairs(lines[#lines].clauses) do clauses[#clauses + 1] = s.text end
                    assert.are.same(clauses, said)
                    found = found + 1
                end
            end
            assert.are.equal(quotes, found, path)
        end
    end)

    it("counts the ready-made macros right", function()
        assert(loadfile("Core/Examples.lua"))("BlueprintMacro", ns)
        assert.are.equal(#ns.Examples.LIST, tonumber(read("README.md"):match("(%d+) ready%-made macros on Forever")))
        -- The other games' lists load only there.
        for path, game in pairs({ ExamplesRetail = "retail", ExamplesClassic = "Classic Era" }) do
            local other = { L = ns.L, spellSet = path == "ExamplesRetail" and "retail" or "classicEra" }
            for _, file in ipairs({ "Core/Examples.lua", "Core/" .. path .. ".lua" }) do
                assert(loadfile(file))("BlueprintMacro", other)
            end
            assert.are.equal(#other.Examples.LIST, tonumber(read("README.md"):match("(%d+) on " .. game)))
        end
    end)
end)
