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

local function argsText(args)
    local keys = {}
    for k in pairs(args) do
        keys[#keys + 1] = k
    end
    table.sort(keys)
    local parts = {}
    for _, k in ipairs(keys) do
        parts[#parts + 1] = k .. "=" .. snapshot.quote(tostring(args[k]))
    end
    return table.concat(parts, " ")
end

local function diagnosticsSection(report)
    local lines = { "== diagnostics" }
    for _, d in ipairs(report.diagnostics) do
        local line = d.s .. "-" .. d.e .. " " .. d.severity .. " " .. d.code
        local args = argsText(d.args)
        if args ~= "" then
            line = line .. " " .. args
        end
        if d.fix then
            line = line .. " fix=" .. d.fix.s .. "-" .. d.fix.e .. ":" .. snapshot.quote(d.fix.replacement)
        end
        lines[#lines + 1] = line
    end
    return table.concat(lines, "\n")
end

-- Fixtures run without lookups, and with the enUS table for the Explainer (docs/spec/fixtures.md).
local function analyse(text)
    local result = Macro.Parser.parse(text)
    return result, Macro.Validator.validate(result)
end

local localeNs = {}
assert(loadfile("Locales/enUS.lua"))("BlueprintMacro", localeNs)

local function explanationSection(result, report)
    local ex = Macro.Explainer.explain(result, report, localeNs.L)
    local lines = { "== explanation" }
    for _, line in ipairs(ex.lines) do
        if line.summary then
            lines[#lines + 1] = line.id .. " summary: " .. line.summary.text
        end
        for _, s in ipairs(line.clauses) do
            lines[#lines + 1] = s.id .. ": " .. s.text
        end
        for _, s in ipairs(line.notes) do
            lines[#lines + 1] = line.id .. " note: " .. s.text
        end
    end
    return table.concat(lines, "\n")
end

-- A compact, deterministic dump of a meaning key: keys sorted, arrays in order.
local function dump(v)
    if type(v) == "string" then
        return snapshot.quote(v)
    elseif type(v) ~= "table" then
        return tostring(v)
    end
    local parts = {}
    for i = 1, #v do
        parts[#parts + 1] = dump(v[i])
    end
    local keys = {}
    for k in pairs(v) do
        if type(k) ~= "number" then
            keys[#keys + 1] = k
        end
    end
    table.sort(keys)
    for _, k in ipairs(keys) do
        parts[#parts + 1] = k .. "=" .. dump(v[k])
    end
    return "{" .. table.concat(parts, ",") .. "}"
end

local function meaningSection(result)
    local lines = { "== meaning" }
    for i, line in ipairs(Macro.Compiler.meaningKey(result).lines) do
        lines[#lines + 1] = i .. " " .. dump(line)
    end
    return table.concat(lines, "\n")
end

-- Fixture check 4 (docs/spec/round-trip.md → Tests).
local function assertRoundTrip(text, result)
    local C, P = Macro.Compiler, Macro.Parser
    local key = C.meaningKey(result)
    local tidied = assert(C.apply(text, C.tidy(result)))
    assert.are.same(key, C.meaningKey(P.parse(tidied)), "Tidy changed the meaning")
    assert.are.same({}, C.tidy(P.parse(tidied)), "Tidy isn't idempotent")
    local short = assert(C.apply(text, C.shorten(result)))
    assert.are.same(key, C.meaningKey(P.parse(short)), "Shorten changed the meaning")
    assert.is_true(C.charCount(short) <= C.charCount(text), "Shorten made it longer")
    assert.are.same({}, C.shorten(P.parse(short)), "Shorten isn't idempotent")
end

local function render(text)
    local result, report = analyse(text)
    local sections = { tokensSection(Macro.Lexer.lex(text)), diagnosticsSection(report),
        explanationSection(result, report), meaningSection(result) }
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
                assertRoundTrip(text, result) -- 4. Tidy and Shorten keep the meaning
                local okV, report = pcall(Macro.Validator.validate, result) -- 3. nor the Validator
                assert.is_true(okV, tostring(report))
                local found = {}
                for _, d in ipairs(report.diagnostics) do
                    found[d.code] = true
                end
                for _, code in ipairs(entry.expect and entry.expect.codes or {}) do -- 5. expected codes
                    assert.is_true(found[code] == true, entry.id .. " should report " .. code)
                end
                assert.are.equal(expected or actual, actual) -- 6. snapshot
            end)
        end
    end
end)
