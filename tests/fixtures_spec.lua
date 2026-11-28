-- Runs every check in docs/spec/fixtures.md over every fixture. Each module adds its own checks and
-- snapshot section as it lands; sections for modules that don't exist yet are left out.
local Macro = require("tests.helpers.macro").load()
local invariants = require("tests.helpers.invariants")
local snapshot = require("tests.helpers.snapshot")
local tree = require("tests.helpers.tree")

local index = dofile("tests/fixtures/index.lua")

local function readMacro(id)
    local f = assert(io.open("tests/fixtures/macros/" .. id .. ".macro", "rb"))
    local text = f:read("*a")
    f:close()
    return text
end

local function tokensSection(tokens)
    local lines = { "== tokens" }
    for _, t in ipairs(tokens) do
        lines[#lines + 1] = t.kind .. " " .. snapshot.quote(t.text) .. (t.cmd and (" cmd=" .. t.cmd) or "")
    end
    return table.concat(lines, "\n")
end

local function render(text)
    local sections = { tokensSection(Macro.Lexer.lex(text)) }
    return table.concat(sections, "\n") .. "\n"
end

describe("fixtures", function()
    it("1. every index entry has a file, and every file has an entry", function()
        local listed = {}
        for _, entry in ipairs(index) do
            assert.is_nil(listed[entry.id], "duplicate id " .. entry.id)
            listed[entry.id] = true
            assert.truthy(io.open("tests/fixtures/macros/" .. entry.id .. ".macro", "rb"), "no file for " .. entry.id)
        end
        local p = io.popen("ls tests/fixtures/macros")
        for name in p:lines() do
            assert.truthy(listed[(name:gsub("%.macro$", ""))], "no index entry for " .. name)
        end
        p:close()
    end)

    for _, entry in ipairs(index) do
        local text = readMacro(entry.id)
        local expected = snapshot.read(entry.id)
        local actual = render(text)
        if snapshot.UPDATE or not expected then
            snapshot.write(entry.id, actual)
        end
        if not expected and not snapshot.UPDATE then
            pending(entry.id .. ": snapshot written, review it in git diff")
        else
            it(entry.id, function()
                invariants.assertTokens(Macro.Lexer, text) -- 2. token invariants
                local ok, result = pcall(Macro.Parser.parse, text) -- 3. the Parser doesn't throw
                assert.is_true(ok, tostring(result))
                tree.assertWellFormed(result)
                assert.are.equal(expected or actual, actual) -- 6. snapshot
            end)
        end
    end
end)
