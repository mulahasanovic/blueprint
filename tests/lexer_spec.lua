local Macro = require("tests.helpers.macro").load()
local Lexer = Macro.Lexer

-- "kind text" pairs, so a failure shows the whole token list at once.
local function lex(text)
    local out = {}
    for _, t in ipairs(Lexer.lex(text)) do
        out[#out + 1] = t.kind .. " " .. t.text
    end
    return out
end

describe("Lexer: lines", function()
    it("returns no tokens for an empty macro", function()
        assert.are.same({}, Lexer.lex(""))
    end)

    it("cuts lines on \\n, \\r\\n and a lone \\r, one newline token each", function()
        assert.are.same({ "chat a", "newline \n", "chat b", "newline \r\n", "chat c", "newline \r", "chat d" },
            lex("a\nb\r\nc\rd"))
        assert.are.same({ "newline \n", "newline \n" }, lex("\n\n"))
    end)

    it("reads a line that starts with neither / nor # as one chat token", function()
        assert.are.same({ "chat showtooltip" }, lex("showtooltip"))
        assert.are.same({ "chat -- heal [x]; y" }, lex("-- heal [x]; y"))
        assert.are.same({ "ws  \t", "chat hi " }, lex(" \thi "))
    end)

    it("keeps leading whitespace before a command as ws", function()
        assert.are.same({ "ws   ", "command /cast", "ws  ", "action X" }, lex("  /cast X"))
    end)
end)

describe("Lexer: command words", function()
    it("takes / plus every following non-whitespace byte, with the canonical name in cmd", function()
        local t = Lexer.lex("/TAR focus")
        assert.are.equal("command", t[1].kind)
        assert.are.equal("/TAR", t[1].text)
        assert.are.equal("target", t[1].cmd)
    end)

    it("treats an unknown command, including /cast[nocombat], as raw", function()
        local t = Lexer.lex("/cast[nocombat] X")
        assert.are.equal("/cast[nocombat]", t[1].text)
        assert.is_nil(t[1].cmd)
        assert.are.same({ "command /cast[nocombat]", "ws  ", "raw X" }, lex("/cast[nocombat] X"))
        assert.are.same({ "command /foo", "ws  ", "raw [combat] X" }, lex("/foo [combat] X"))
    end)

    it("keeps the rest of a raw-mode line as one raw token, ; , and [ included", function()
        assert.are.same({ "command /run", "ws  ", "raw print(\"a;b,c\") -- [x] " },
            lex("/run print(\"a;b,c\") -- [x] "))
        assert.are.same({ "command /say", "ws  ", "raw hi [there]; you" }, lex("/say hi [there]; you"))
        assert.are.same({ "command /stopcasting" }, lex("/stopcasting"))
        assert.are.same({ "command /run", "ws  " }, lex("/run "))
    end)
end)

describe("Lexer: meta lines", function()
    it("takes # plus following letters, matched case-insensitively", function()
        local t = Lexer.lex("#Showtooltip")
        assert.are.equal("meta", t[1].kind)
        assert.are.equal("showtooltip", t[1].cmd)
        assert.are.same({ "meta #showtooltip", "ws  ", "action Smite" }, lex("#showtooltip Smite"))
    end)

    it("treats # alone and unknown #words as raw comments", function()
        assert.are.same({ "meta #", "ws  ", "raw note" }, lex("# note"))
        assert.are.same({ "meta #foo", "ws  ", "raw bar [x]" }, lex("#foo bar [x]"))
        assert.is_nil(Lexer.lex("#foo")[1].cmd)
    end)
end)

describe("Lexer: condition groups", function()
    it("lexes conditions, colons, args and arg separators", function()
        assert.are.same({ "command /cast", "ws  ", "lbracket [", "cond nomod", "colon :", "arg shift",
            "rbracket ]", "ws  ", "action X" }, lex("/cast [nomod:shift] X"))
        assert.are.same({ "command /cast", "ws  ", "lbracket [", "cond stance", "colon :", "arg 1",
            "argSep /", "arg 2", "comma ,", "cond combat", "rbracket ]", "action X" },
            lex("/cast [stance:1/2,combat]X"))
    end)

    it("keeps inner spaces in an arg and splits whitespace around names, commas and colons", function()
        assert.are.same({ "command /cast", "ws  ", "lbracket [", "ws  ", "cond combat", "ws  ", "comma ,",
            "ws  ", "cond mod", "colon :", "ws  ", "arg shift", "ws  ", "rbracket ]", "ws  ", "action X" },
            lex("/cast [ combat , mod: shift ] X"))
        assert.are.same({ "command /cast", "ws  ", "lbracket [", "cond channeling", "colon :",
            "arg Fists of Fury", "rbracket ]" }, lex("/cast [channeling:Fists of Fury]"))
        assert.are.same({ "command /cast", "ws  ", "lbracket [", "cond mod", "ws  ", "colon :", "arg shift",
            "rbracket ]" }, lex("/cast [mod :shift]"))
    end)

    it("lexes no combat as two names", function()
        assert.are.same({ "command /cast", "ws  ", "lbracket [", "cond no", "ws  ", "cond combat", "rbracket ]",
            "ws  ", "action X" }, lex("/cast [no combat] X"))
    end)

    it("lexes Target overrides with @ or target=, any case, with optional space before the unit", function()
        assert.are.same({ "command /cast", "ws  ", "lbracket [", "at @", "unit mouseover", "comma ,",
            "cond help", "rbracket ]" }, lex("/cast [@mouseover,help]"))
        assert.are.same({ "command /cast", "ws  ", "lbracket [", "at @", "ws  ", "unit focus", "rbracket ]" },
            lex("/cast [@ focus]"))
        assert.are.same({ "command /cast", "ws  ", "lbracket [", "targetEq Target=", "unit Name-Realm",
            "rbracket ]" }, lex("/cast [Target=Name-Realm]"))
    end)

    it("doesn't treat target = focus (with spaces) as a Target override", function()
        assert.are.same({ "command /cast", "ws  ", "lbracket [", "cond target", "ws  ", "cond =", "ws  ",
            "cond focus", "rbracket ]" }, lex("/cast [target = focus]"))
    end)

    it("runs an unclosed group to the end of the line, past ;", function()
        assert.are.same({ "command /cast", "ws  ", "lbracket [", "cond combat", "ws  ", "cond X;", "ws  ",
            "cond Y" }, lex("/cast [combat X; Y"))
        assert.are.same({ "command /cast", "ws  ", "lbracket [", "rbracket ]", "lbracket [", "ws  ",
            "rbracket ]" }, lex("/cast [][ ]"))
    end)
end)

describe("Lexer: actions and clauses", function()
    it("splits clauses on ; and keeps inner spaces, quotes and ranks in the action", function()
        assert.are.same({ "command /cast", "ws  ", "lbracket [", "cond help", "rbracket ]", "ws  ",
            "action Flash Heal", "semicolon ;", "ws  ", "action Frostwyrm’s Fury" },
            lex("/cast [help] Flash Heal; Frostwyrm’s Fury"))
        assert.are.same({ "command /cast", "ws  ", "action Smite(Rank 2)", "ws  " }, lex("/cast Smite(Rank 2) "))
        assert.are.same({ "command /cast", "ws  ", "action X", "semicolon ;" }, lex("/cast X;"))
        assert.are.same({ "command /cast", "ws  ", "action a", "semicolon ;", "semicolon ;", "action b" },
            lex("/cast a;;b"))
    end)

    it("turns leading ! into one bang token", function()
        assert.are.same({ "command /cast", "ws  ", "bang !!", "action Stealth" }, lex("/cast !!Stealth"))
        assert.are.same({ "command /cast", "ws  ", "lbracket [", "cond combat", "rbracket ]", "ws  ", "bang !",
            "action X" }, lex("/cast [combat] !X"))
    end)

    it("opens a group at any [, even after action text", function()
        assert.are.same({ "command /cast", "ws  ", "action a", "ws  ", "lbracket [", "cond nocombat",
            "rbracket ]", "ws  ", "action b" }, lex("/cast a [nocombat] b"))
        assert.are.same({ "command /cast", "ws  ", "action X", "ws  ", "lbracket [", "cond combat",
            "rbracket ]" }, lex("/cast X [combat]"))
    end)

    it("keeps a stray ] as action text (in-game run 1)", function()
        assert.are.same({ "command /cast", "ws  ", "action nocombat] a", "semicolon ;", "ws  ", "action b" },
            lex("/cast nocombat] a; b"))
    end)

    it("keeps forms like 13, 0 1 and item:123 as plain actions", function()
        assert.are.same({ "command /use", "ws  ", "action 13" }, lex("/use 13"))
        assert.are.same({ "command /use", "ws  ", "action 0 1" }, lex("/use 0 1"))
        assert.are.same({ "command /use", "ws  ", "action item:5512" }, lex("/use item:5512"))
    end)

    it("reads a chat link as one link token, so its [Name] isn't a group", function()
        local link = "|cffffffff|Hitem:5512::::::::80:::::|h[Healthstone]|h|r"
        assert.are.same({ "command /use", "ws  ", "link " .. link }, lex("/use " .. link))
        assert.are.same({ "command /use", "ws  ", "lbracket [", "cond combat", "rbracket ]", "ws  ",
            "link |Hitem:1|h[Bread]|h" }, lex("/use [combat] |Hitem:1|h[Bread]|h"))
        assert.are.same({ "command /use", "ws  ", "action a||b" }, lex("/use a||b"))
    end)
end)

describe("Lexer: list mode", function()
    it("splits sequence steps on , and keeps , inside a group as comma", function()
        assert.are.same({ "command /castsequence", "ws  ", "lbracket [", "cond combat", "comma ,", "cond harm",
            "rbracket ]", "ws  ", "action A", "stepSep ,", "ws  ", "bang !", "action B", "stepSep ,",
            "stepSep ,", "action C" }, lex("/castsequence [combat,harm] A, !B,,C"))
    end)

    it("lexes a lowercase reset= at the start of a clause value", function()
        assert.are.same({ "command /castsequence", "ws  ", "resetKey reset=", "resetValue 5/target", "ws  ",
            "action A", "stepSep ,", "ws  ", "action B" }, lex("/castsequence reset=5/target A, B"))
        assert.are.same({ "command /castsequence", "ws  ", "lbracket [", "cond combat", "rbracket ]",
            "resetKey reset=", "resetValue 10", "ws  ", "action A", "semicolon ;", "ws  ", "resetKey reset=",
            "resetValue target", "ws  ", "action B" },
            lex("/castsequence [combat]reset=10 A; reset=target B"))
        assert.are.same({ "command /castsequence", "ws  ", "resetKey reset=" }, lex("/castsequence reset="))
        assert.are.same({ "command /castsequence", "ws  ", "action x", "ws  ", "lbracket [", "rbracket ]", "ws  ",
            "resetKey reset=", "resetValue 5", "ws  ", "action A" }, lex("/castsequence x [] reset=5 A"))
    end)

    it("treats Reset= (wrong case) as part of the first step, like the client", function()
        assert.are.same({ "command /castsequence", "ws  ", "action Reset=10 A", "stepSep ,", "ws  ", "action B" },
            lex("/castsequence Reset=10 A, B"))
    end)

    it("leaves , alone outside list mode", function()
        assert.are.same({ "command /cast", "ws  ", "action a,b,c" }, lex("/cast a,b,c"))
    end)
end)

describe("Lexer.lineCol", function()
    it("gives the 1-based line and byte column of an offset, counting \\r\\n as one break", function()
        local text = "ab\r\ncd\nü"
        assert.are.same({ 1, 1 }, { Lexer.lineCol(text, 1) })
        assert.are.same({ 1, 2 }, { Lexer.lineCol(text, 2) })
        assert.are.same({ 2, 1 }, { Lexer.lineCol(text, 5) })
        assert.are.same({ 3, 1 }, { Lexer.lineCol(text, 8) })
        assert.are.same({ 2, 1 }, { Lexer.lineCol("a\rb", 3) })
    end)
end)

-- The five invariants of the token contract, on random strings (fixed seed, so failures repeat).
describe("Lexer invariants on random input", function()
    local pieces = { "[", "]", "@", ";", ",", "/", ":", "!", "#", "=", "|", " ", "\t", "\r", "\n",
        "a", "b", "z", "X", "ж", "’", "\255", "\208", "/cast ", "/castsequence ", "reset=", "target=",
        "|Hitem:1|h[x]|h", "no", "mod", "#showtooltip", "/run " }

    local function check(input)
        require("tests.helpers.invariants").assertTokens(Lexer, input)
    end

    it("holds for 3000 random strings", function()
        math.randomseed(20261128)
        for _ = 1, 3000 do
            local parts = {}
            for k = 1, math.random(0, 25) do
                parts[k] = pieces[math.random(#pieces)]
            end
            check(table.concat(parts))
        end
    end)
end)
