local Macro = require("tests.helpers.macro").load()
local Commands = Macro.Commands

describe("Commands.lookup", function()
    it("finds a command by name or alias, with or without the slash, in any case", function()
        assert.are.equal("cast", Commands.lookup("/cast").name)
        assert.are.equal("cast", Commands.lookup("cast").name)
        assert.are.equal("cast", Commands.lookup("/CAST").name)
        assert.are.equal("cast", Commands.lookup("/spell").name)
        assert.are.equal("target", Commands.lookup("/tar").name)
        assert.are.equal("targetmarker", Commands.lookup("/tm").name)
    end)

    it("gives each command its lexer mode", function()
        assert.are.equal("options", Commands.lookup("/cast").mode)
        assert.are.equal("options", Commands.lookup("/stopcasting").mode)
        assert.are.equal("list", Commands.lookup("/castsequence").mode)
        assert.are.equal("list", Commands.lookup("/castrandom").mode)
        assert.are.equal("raw", Commands.lookup("/run").mode)
        assert.are.equal("raw", Commands.lookup("/script").mode)
        assert.are.equal("raw", Commands.lookup("/say").mode)
        assert.are.equal("raw", Commands.lookup("/forfeit").mode) -- secure, but takes no conditions
    end)

    it("knows the meta commands, which need their #", function()
        local show = Commands.lookup("#showtooltip")
        assert.are.equal("showtooltip", show.name)
        assert.is_true(show.meta)
        assert.are.equal("options", show.mode)
        assert.are.equal("show", Commands.lookup("#Show").name)
        assert.is_nil(Commands.lookup("/showtooltip"))
        assert.is_nil(Commands.lookup("showtooltip"))
        assert.is_falsy(Commands.lookup("/cast").meta)
    end)

    it("returns nil for unknown commands", function()
        assert.is_nil(Commands.lookup("/bpmfakecommand"))
        assert.is_nil(Commands.lookup("/cast[nocombat]"))
        assert.is_nil(Commands.lookup("#note"))
        assert.is_nil(Commands.lookup(""))
        assert.is_nil(Commands.lookup("/"))
    end)

    it("has well-formed entries and no alias used twice", function()
        local seen = {}
        local modes = { options = true, list = true, raw = true }
        local takesConditions = 0
        for _, entry in ipairs(Commands.ALL) do
            assert.is_string(entry.name)
            assert.is_true(modes[entry.mode], entry.name)
            assert.is_table(entry.aliases)
            for _, word in ipairs({ entry.name, unpack(entry.aliases) }) do
                local key = (entry.meta and "#" or "/") .. word
                assert.is_nil(seen[key], "duplicate " .. key)
                seen[key] = true
                assert.are.equal(word, word:lower(), "lowercase " .. word)
            end
            if entry.mode ~= "raw" and not entry.meta then
                takesConditions = takesConditions + 1
            end
        end
        -- Research #2: 56 secure and 13 ordinary commands parse conditionals.
        assert.are.equal(69, takesConditions)
    end)
end)
