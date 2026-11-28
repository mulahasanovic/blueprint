local Macro = require("tests.helpers.macro").load()
local Parser, Compiler = Macro.Parser, Macro.Compiler

local function key(text)
    return Compiler.meaningKey(Parser.parse(text))
end

describe("Compiler.apply", function()
    it("applies non-overlapping edits in any order, insertions included", function()
        assert.are.equal("/cast [combat] X", Compiler.apply("/cast[combat]X", {
            { s = 14, e = 13, replacement = " " }, { s = 6, e = 5, replacement = " " } }))
        assert.are.equal("abc", Compiler.apply("abc", {}))
        assert.are.equal("aXc", Compiler.apply("abc", { { s = 2, e = 2, replacement = "X" } }))
    end)

    it("refuses overlapping edits", function()
        local text, err = Compiler.apply("abcdef",
            { { s = 2, e = 4, replacement = "" }, { s = 3, e = 5, replacement = "" } })
        assert.is_nil(text)
        assert.is_string(err)
    end)
end)

describe("Compiler.charCount", function()
    it("counts UTF-8 characters", function()
        assert.are.equal(7, Compiler.charCount("/cast ж"))
    end)
end)

describe("Compiler.meaningKey", function()
    it("ignores whitespace, alias spelling, @ vs target= and line endings", function()
        local base = key("/cast [@focus,mod:shift] X; Y\n/use 13")
        assert.are.same(base, key("/cast  [ target=focus , modifier: shift ]X ;Y  \r\n/use 13"))
    end)

    it("keeps what changes the macro's behaviour", function()
        local base = key("/cast [combat] X")
        assert.are_not.same(base, key("/cast [combat] x"))       -- spell names are case-sensitive
        assert.are_not.same(base, key("/cast [nocombat] X"))
        assert.are_not.same(base, key("/cast [Combat] X"))       -- an unknown name keeps its case
        assert.are_not.same(base, key("/cast [combat][] X"))
        assert.are_not.same(base, key("  /cast [combat] X"))     -- indentation sends it as chat
        assert.are_not.same(key("/cast [no combat] X"), key("/cast [no,combat] X")) -- one name vs two
        assert.are_not.same(key("/cast Smite(Rank 2)"), key("/cast Smite (Rank 2)"))
        assert.are_not.same(key("#showtooltip"), key("#Showtooltip"))
        assert.are_not.same(key("/cast [@focus,@player] X"), key("/cast [@player,@focus] X"))
    end)
end)

local function tidy(text)
    return Compiler.apply(text, Compiler.tidy(Parser.parse(text)))
end

local function shorten(text)
    return Compiler.apply(text, Compiler.shorten(Parser.parse(text)))
end

describe("Compiler.tidy", function()
    it("puts the macro in house style", function()
        assert.are.equal("/cast [@focus,mod:shift,nodead][] Spell; Other Spell",
            tidy("/cast  [ target=focus , modifier: shift,nodead ][ ]Spell ;Other Spell  "))
        assert.are.equal("/castsequence reset=5 A, B, C", tidy("/castsequence reset=5  A,B ,  C"))
        assert.are.equal("#showtooltip\n/cast X", tidy("#showtooltip\r\n/cast X"))
        assert.are.equal("/cast [noform:1/2] X", tidy("/cast [nostance: 1 / 2] X")) -- alias to canonical
    end)

    it("leaves alone what would change the meaning", function()
        assert.are.equal("/cast [Help] X", tidy("/cast [Help] X"))                 -- case of a condition
        assert.are.equal("/cast [no combat] X", tidy("/cast [no combat] X"))       -- one name, not two
        assert.are.equal("/cast Smite (Rank 2)", tidy("/cast Smite (Rank 2)"))     -- spell text
        assert.are.equal("/cast [@focus,@player] X", tidy("/cast [@focus, @player] X"))
        assert.are.equal("  /cast [combat] X", tidy("  /cast [combat]  X"))       -- indent stays
        assert.are.equal("/run print( 1 )  ", tidy("/run print( 1 )  "))         -- raw lines
        assert.are.equal("hi  there ", tidy("hi  there "))                         -- chat lines
        assert.are.equal("/cast [combat X; Y", tidy("/cast [combat X; Y"))         -- inert lines
        assert.are.equal("/cast[nocombat] X", tidy("/cast[nocombat] X"))           -- unknown command
        assert.are.equal("#Showtooltip X", tidy("#Showtooltip X"))
    end)

    it("keeps empty clauses, ignored text and stray brackets", function()
        assert.are.equal("/cast a;; b;", tidy("/cast a;;b;"))
        assert.are.equal("/cast a [nocombat] b", tidy("/cast a  [nocombat]b"))
        assert.are.equal("/cast nocombat] a; b", tidy("/cast nocombat] a;b"))
    end)

    it("returns no edits for text already in house style", function()
        assert.are.same({}, Compiler.tidy(Parser.parse("/cast [@focus,mod:shift][] A; B\n/castsequence A, B")))
    end)
end)

describe("Compiler.shorten", function()
    it("uses the shortest spelling and compact separators", function()
        assert.are.equal("/cast [@focus,mod:shift,nodead][]Spell;Other Spell",
            shorten("/cast [ target=focus , modifier: shift,nodead ][ ] Spell; Other Spell"))
        assert.are.equal("/castsequence reset=5 A,B,C", shorten("/castsequence reset=5 A, B, C"))
        assert.are.equal("/cast [form:1,btn:2,bar:2]X", shorten("/cast [stance:1,button:2,actionbar:2] X"))
    end)

    it("keeps the meaning and never makes the text longer", function()
        for _, text in ipairs({ "/cast [@mouseover,help,nodead][] Flash Heal; Smite",
            "/cast [no combat] X", "/cast a [nocombat] b", "/castsequence reset=target A, , B",
            "#showtooltip [mod:alt] A; B\n/use 13" }) do
            local short = shorten(text)
            assert.are.same(key(text), key(short), text)
            assert.is_true(Compiler.charCount(short) <= Compiler.charCount(text), text)
            assert.are.same({}, Compiler.shorten(Parser.parse(short)), text)
        end
    end)
end)
