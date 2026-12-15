-- Macro text → coloured spans and display text, for the Code view (#42, no frames).
local function loadUI()
    local ns = {}
    for _, path in ipairs(require("tests.helpers.macro").FILES) do
        assert(loadfile(path))("BlueprintMacro", ns)
    end
    for _, path in ipairs({ "UI/Theme.lua", "UI/ExplainText.lua", "UI/CodeView/Highlight.lua" }) do
        assert(loadfile(path))("BlueprintMacro", ns)
    end
    return ns
end

local ns = loadUI()
local H = ns.UI.Highlight

local function analyse(text, lookup)
    local result = ns.Macro.Parser.parse(text)
    return result.tokens, ns.Macro.Validator.validate(result, { lookup = lookup }).diagnostics
end

-- "class:text" for every span that has a colour class, "!severity" added when it is marked.
local function classes(text, lookup)
    local out = {}
    local tokens, diagnostics = analyse(text, lookup)
    for _, span in ipairs(H.spans(text, tokens, diagnostics)) do
        if span.class or span.severity then
            out[#out + 1] = (span.class or "plain") .. ":" .. text:sub(span.s, span.e)
                .. (span.severity and "!" .. span.severity or "")
        end
    end
    return out
end

local function display(text, lookup)
    return H.display(text, H.spans(text, analyse(text, lookup)))
end

describe("UI.Highlight.spans", function()
    it("gives commands, conditions, units, spells and separators their class", function()
        assert.are.same({
            "command:#showtooltip",
            "command:/cast", "code:[", "unit:@mouseover", "code:,", "condition:mod:shift/ctrl", "code:]",
            "action:Flash Heal", "code:;", "action:Smite",
        }, classes("#showtooltip\n/cast [@mouseover,mod:shift/ctrl] Flash Heal; Smite"))
    end)

    it("covers sequences, target= and raw script text", function()
        assert.are.same({
            "command:/castsequence", "code:[", "unit:target=focus", "code:]", "code:reset=", "number:8/target",
            "action:Smite", "code:,", "action:Holy Fire",
        }, classes("/castsequence [target=focus] reset=8/target Smite, Holy Fire"))
        assert.are.same({ "command:/run", "code:print(1)" }, classes("/run print(1)"))
    end)

    -- A problem on spaces only would be invisible: its colour goes on the word next to them.
    it("marks the next word when the problem is only spaces, or the one before at the line's end", function()
        local function marked(text)
            local out = {}
            for _, c in ipairs(classes(text)) do
                if c:find("!", 1, true) then out[#out + 1] = c end
            end
            return out
        end
        assert.are.same({ "plain:  !error", "command:/cast!error" }, marked("#showtooltip\n  /cast Smite"))
        local text = "/cast Smite  \n/cast Fade"
        local tokens = analyse(text)
        local out = {}
        for _, span in ipairs(H.spans(text, tokens, { { s = 12, e = 13, severity = "warning" } })) do
            if span.severity then out[#out + 1] = text:sub(span.s, span.e) end
        end
        assert.are.equal("Smite  ", table.concat(out))
    end)

    it("marks the separator next to an empty sequence step", function()
        for text, at in pairs({ ["/castsequence A,,B"] = 17, ["/castsequence A,"] = 16, ["/castsequence ,A"] = 15 }) do
            local tokens, diagnostics = analyse(text)
            local from, to
            for _, span in ipairs(H.spans(text, tokens, diagnostics)) do
                if span.severity then from, to = from or span.s, span.e end
            end
            assert.are.same({ at, at }, { from, to }, text)
        end
    end)

    it("makes every error and warning of every problem macro visible", function()
        for _, text in ipairs({ "/cast [comabt] X", "/cast [no combat] X", "/cast [mod shift] X", "  /cast X",
            "/castsequence A,,B", "/castsequence A, ,B", "/castsequence Reset=3 A, B", "/castsequence reset= A, B",
            "/cast X (Rank 2)", "/cast[combat] X", "#ShowTooltip", "/cast [mod:] X", "/cast X; Y; Z",
            "/cast " .. ("x"):rep(260) }) do
            local tokens, diagnostics = analyse(text)
            for _, d in ipairs(diagnostics) do
                if d.severity ~= "info" then
                    local visible = false
                    for _, span in ipairs(H.spans(text, tokens, { d })) do
                        visible = visible or (span.severity ~= nil and text:sub(span.s, span.e):find("%S") ~= nil)
                    end
                    assert.is_true(visible, d.code .. " in " .. text)
                end
            end
        end
    end)

    it("marks an unknown spell as a warning, on its name only", function()
        local book = { spell = function(name) return name == "Smite" and { id = 585, known = true } or nil end }
        assert.are.same({ "command:/cast", "code:[", "condition:combat", "code:]", "action:Flsh Heal!warning",
            "code:;", "action:Smite" }, classes("/cast [combat] Flsh Heal; Smite", book))
    end)

    it("lets an error win over a warning, and leaves info unmarked", function()
        local text = "/cast Smite"
        local tokens = analyse(text)
        local spans = H.spans(text, tokens, {
            { s = 7, e = 11, severity = "warning" },
            { s = 9, e = 10, severity = "error" },
            { s = 1, e = 5, severity = "info" },
        })
        local out = {}
        for _, span in ipairs(spans) do
            out[#out + 1] = text:sub(span.s, span.e) .. "=" .. tostring(span.severity)
        end
        assert.are.same({ "/cast=nil", " =nil", "Sm=warning", "it=error", "e=warning" }, out)
    end)
end)

describe("UI.Highlight.display", function()
    it("wraps coloured spans in our own colour codes, with the explanation's colours", function()
        assert.are.equal("|cfed7a6ff/cast|r |cfeffd100Smite|r", (display("/cast Smite")))
    end)

    it("maps the caret both ways, keeping it inside the text it follows", function()
        local shown, toDisplay = display("/cast Smite")
        assert.are.equal(0, toDisplay[0])
        assert.are.equal(15, toDisplay[5]) -- after "/cast", before its |r
        assert.are.equal(18, toDisplay[6]) -- after the space
        assert.are.equal(33, toDisplay[11])
        local _, toPlain = H.strip(shown)
        assert.are.equal(0, toPlain[3])    -- inside the first colour code
        assert.are.equal(5, toPlain[17])   -- after the first |r
        assert.are.equal(11, toPlain[#shown])
    end)

    it("leaves an item link's own colours alone", function()
        local link = "|cffa335ee|Hitem:19019::::::::60:::::|h[Thunderfury]|h|r"
        assert.are.equal("|cfed7a6ff/use|r " .. link, (display("/use " .. link)))
    end)

    it("never splits a doubled pipe or a multi-byte letter between two colours", function()
        local text = "/run a||b ü"
        local tokens = analyse(text)
        for s = 1, #text do
            local shown = H.display(text, H.spans(text, tokens, { { s = s, e = s, severity = "error" } }))
            assert.are.equal(text, (H.strip(shown)), "problem at byte " .. s)
            assert.is_nil(shown:find("[\192-\244]|"), "split letter at byte " .. s)
        end
    end)
end)

describe("UI.Highlight round trip", function()
    local function check(text, name)
        local shown, toDisplay = display(text)
        local back, toPlain = H.strip(shown)
        assert.are.equal(text, back, name)
        for p = 0, #text do
            assert.are.equal(p, toPlain[toDisplay[p]], name .. " at " .. p)
        end
    end

    it("strips back to the exact text, with exact caret positions, for every fixture", function()
        local count = 0
        for _, entry in ipairs(dofile("tests/fixtures/index.lua")) do
            local f = assert(io.open("tests/fixtures/macros/" .. entry.id .. ".macro", "rb"))
            check(f:read("*a"), entry.id)
            f:close()
            count = count + 1
        end
        assert.is_true(count > 100)
    end)

    it("holds for pipes, multi-byte letters and empty text", function()
        for _, text in ipairs({ "", "/run a||b", "/run a|", "/cast a|;b", "|||", "/cast Gebrüll",
            "/cast |cffffffffx|r; y", "/cast [|] x", "/say hi|\n/cast x" }) do
            check(text, text)
        end
    end)
end)
