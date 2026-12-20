-- The ready-made macros (#76): every one works as it is, and has its words.
local M = require("tests.helpers.macro").load()
local ns = { Macro = M }
for _, path in ipairs({ "Locales/enUS.lua", "Core/ClassSpells.lua", "Core/Examples.lua" }) do
    assert(loadfile(path))("BlueprintMacro", ns)
end
local L, Examples = ns.L, ns.Examples
local NAMES = dofile("tests/fixtures/example_names.lua")

local function nameOf(id) return NAMES[id] end

describe("Examples", function()
    it("has some for everyone and for each class", function()
        assert.is_true(#Examples.of(0) >= 4)
        for _, class in ipairs(Examples.CLASSES) do assert.is_true(#Examples.of(class) >= 4, "class " .. class) end
        assert.are.same({}, Examples.of(6))
    end)

    it("uses only spells of that class, or anyone's", function()
        for _, example in ipairs(Examples.LIST) do
            local theirs = {}
            for _, class in ipairs({ 0, example.class }) do
                for _, id in ipairs(ns.ClassSpells[class]) do theirs[id] = true end
            end
            for id in example.text:gmatch("{(%d+)}") do
                assert.is_true(theirs[tonumber(id)], example.key .. " " .. id)
            end
        end
    end)

    it("fits and gives no warnings, even as another class", function()
        for _, example in ipairs(Examples.LIST) do
            local text = assert(Examples.text(example, nameOf), example.key)
            local known = {}
            for _, name in pairs(NAMES) do known[name] = { id = 1, known = true, icon = 1 } end
            local report = M.Validator.validate(M.Parser.parse(text), { lookup = { spell = function(name)
                return known[name]
            end } })
            assert.are.same({}, report.diagnostics, example.key)
            assert.is_true(M.Compiler.charCount(text) <= 255, example.key)
            assert.is_nil(text:find("[{}]"), example.key)
        end
    end)

    it("has a unique key, a name and a description for each", function()
        local seen = {}
        for _, example in ipairs(Examples.LIST) do
            assert.is_nil(seen[example.key], example.key)
            seen[example.key] = true
            local name = rawget(L, "EXAMPLE_" .. example.key)
            assert.is_true(type(name) == "string" and #name <= 16, example.key)
            assert.is_string(rawget(L, "EXAMPLE_" .. example.key .. "_ABOUT"), example.key)
        end
    end)

    it("credits the guide whose pattern an example follows", function()
        local count = 0
        for _, example in ipairs(Examples.LIST) do
            local by = Examples.thanks(example)
            assert.are.equal(example.idea ~= nil, by ~= nil, example.key)
            count = count + (by and 1 or 0)
        end
        assert.are.equal(18, count)
    end)

    it("links guides to read more, with the day they were checked", function()
        assert.is_true(#Examples.GUIDES > 0)
        for _, guide in ipairs(Examples.GUIDES) do
            assert.truthy(guide.address:match("^https://%S+$"))
            assert.truthy(guide.checked:match("^%d%d%d%d%-%d%d%-%d%d$"))
            assert.is_string(guide.site)
            assert.is_string(guide.title)
        end
    end)

    it("has no text while the game hasn't loaded a spell", function()
        local example = Examples.of(1)[1]
        assert.is_nil(Examples.text(example, function() return nil end))
        assert.truthy(Examples.text(Examples.of(0)[1], function() return nil end))
    end)
end)
