local check = assert(loadfile("scripts/check-locale.lua"))().check

describe("scripts/check-locale.lua", function()
    it("reports each used locale key that enUS doesn't define, with file and line", function()
        local missing = check("tests/data/locale-check")
        assert.are.same({
            "tests/data/locale-check/Core/Use.lua:4 MISSING_ONE",
            "tests/data/locale-check/Core/Use.lua:5 MISSING_TWO",
        }, missing)
    end)

    it("finds nothing missing in the add-on itself", function()
        assert.are.same({}, check("."))
    end)
end)
