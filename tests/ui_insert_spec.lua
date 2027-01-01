-- What a dropped or Shift-clicked spell or item becomes in the code (#50). | marks the cursor.
describe("UI.Insert", function()
    local ns = { L = {} }
    for _, path in ipairs({ "Macro/Commands.lua", "Macro/Conditionals.lua", "Macro/Profiles/Forever.lua",
        "UI/EditPanel/Choices.lua", "UI/Insert.lua" }) do
        assert(loadfile(path))("BlueprintMacro", ns)
    end
    local SPELL = { name = "Renew(Rank 8)", command = "/cast" }

    local function insert(marked, entry)
        local at = assert(marked:find("|", 1, true)) - 1
        local text, caret = ns.UI.Insert.at((marked:gsub("|", "")), at, entry or SPELL)
        return text:sub(1, caret) .. "|" .. text:sub(caret + 1)
    end

    it("writes a whole command on an empty line or at the start of one, and goes to the next line", function()
        assert.are.equal("/cast Renew(Rank 8)\n|", insert("|"))
        assert.are.equal("/cast A\n/cast Renew(Rank 8)\n|", insert("/cast A\n|"))
        assert.are.equal("/cast Renew(Rank 8)\n|/cast A", insert("|/cast A"))
        assert.are.equal("/use Healthstone\n|", insert("|", { name = "Healthstone", command = "/use" }))
        assert.are.equal("/equip Old Staff\n|", insert("|", { name = "Old Staff", command = "/equip" }))
    end)

    it("doesn't leave an empty line behind when one was there already", function()
        assert.are.equal("/cast A\n/cast Renew(Rank 8)\n|/cast B", insert("/cast A\n|\n/cast B"))
    end)

    it("writes only the name inside a line", function()
        assert.are.equal("/cast Renew(Rank 8)|", insert("/cast |"))
        assert.are.equal("/cast [help] Renew(Rank 8)|; B", insert("/cast [help] |; B"))
        assert.are.equal("/cast [help]Renew(Rank 8)|", insert("/cast [help]|"))
        assert.are.equal("/cast A;Renew(Rank 8)|", insert("/cast A;|"))
        assert.are.equal("/castsequence A,Renew(Rank 8)|", insert("/castsequence A,|"))
        assert.are.equal("/cast !Renew(Rank 8)|", insert("/cast !|"))
        assert.are.equal("/cast FlRenew(Rank 8)|ash", insert("/cast Fl|ash"))
    end)

    it("adds the space after a command that has none yet", function()
        assert.are.equal("/cast Renew(Rank 8)|", insert("/cast|"))
        assert.are.equal("/cast A\n#showtooltip Renew(Rank 8)|\n/cast B", insert("/cast A\n#showtooltip|\n/cast B"))
    end)

    -- The cursor is at the end of the text when a macro has just been opened.
    it("starts a new line instead of gluing the name onto the end of a finished one", function()
        assert.are.equal("/cast Flash Heal\n/cast Renew(Rank 8)\n|", insert("/cast Flash Heal|"))
        assert.are.equal("/cast A\n/cast Renew(Rank 8)\n|/cast B", insert("/cast A|\n/cast B"))
        assert.are.equal("/cast Süß\n/cast Renew(Rank 8)\n|", insert("/cast Süß|"))
    end)

    it("starts a new line after a command that takes no spell or item", function()
        for _, line in ipairs({ "/startattack", "/stopcasting", "/cleartarget", "/dismount", "/nonsense" }) do
            assert.are.equal(line .. "\n/cast Renew(Rank 8)\n|", insert(line .. "|"))
        end
        assert.are.equal("/use Renew(Rank 8)|", insert("/use|"))
        assert.are.equal("/CastSequence Renew(Rank 8)|", insert("/CastSequence|"))
    end)

    it("isn't fooled by spaces at the end of a line", function()
        assert.are.equal("/cast Smite \n/cast Renew(Rank 8)\n|", insert("/cast Smite |"))
        assert.are.equal("/startattack \n/cast Renew(Rank 8)\n|", insert("/startattack |"))
        assert.are.equal("/cast  Renew(Rank 8)|", insert("/cast  |"))
        assert.are.equal("/cast A; Renew(Rank 8)|", insert("/cast A; |"))
        assert.are.equal("/cast A\n/cast Renew(Rank 8)\n|", insert("/cast A\n  |")) -- an indented line is chat
    end)

    it("swaps the one name in the selected code, and nothing else", function()
        local function swap(text, selected, names)
            local s, e = text:find(selected, 1, true)
            local tokens = {}
            for _, name in ipairs(names) do
                local from, to = text:find(name, 1, true)
                tokens[#tokens + 1] = { kind = "action", s = from, e = to }
            end
            local new, caret = ns.UI.Insert.swap(text, tokens, s - 1, e, SPELL)
            return new and new:sub(1, caret) .. "|" .. new:sub(caret + 1)
        end
        assert.are.equal("/cast [help] Renew(Rank 8)|; B", swap("/cast [help] Smite; B", "Smite", { "Smite", "B" }))
        assert.are.equal("/cast [help] Renew(Rank 8)|; B",
            swap("/cast [help] Smite; B", "[help] Smite", { "Smite", "B" }))
        assert.is_nil(swap("/cast Smite; B", "/cast", { "Smite", "B" }))
        assert.is_nil(swap("/cast Smite; B", "/cast Smite; B", { "Smite", "B" }))
    end)

    it("doesn't take a command for one when the game doesn't have it", function()
        assert.are.equal("/cast Renew(Rank 8)|", insert("/cast|"))
        local P = ns.Macro.Profiles
        P.default = { commands = ns.Macro.Commands.without({ "cast" }) }
        local text = insert("/cast|")
        P.default = P.forever
        assert.are.equal("/cast\n/cast Renew(Rank 8)\n|", text)
    end)
end)
