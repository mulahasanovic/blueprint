local Report = assert(loadfile("Debug/Report.lua"))("BlueprintMacro", {})

describe("Debug report", function()
    it("keeps a value on one line and escapes pipes", function()
        assert.are.equal("a / b / c", Report.clean("a\nb\r\nc"))
        assert.are.equal("x\\124cffy", Report.clean("x|cffy"))
        assert.are.equal("", Report.clean(nil))
        assert.are.equal("false", Report.clean(false))
    end)

    it("formats a header, a summary and one row per case", function()
        local text = Report.format(
            { { "build", "1.60.1" } },
            { { id = "a" }, { id = "b" }, { id = "c" } },
            {
                a = { status = "auto", result = "x|y" },
                b = { status = "yes", result = "", note = "looked fine" },
            }
        )
        assert.are.equal(table.concat({
            "```",
            "Blueprint Macro debug report",
            "build: 1.60.1",
            "summary: auto=1, yes=1, not run=1",
            "",
            "id | status | result | note",
            "a | auto | x\\124y | ",
            "b | yes |  | looked fine",
            "c | not run |  | ",
            "```",
        }, "\n"), text)
    end)
end)
