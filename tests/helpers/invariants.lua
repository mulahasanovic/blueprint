-- The token contract's invariants (docs/spec/token-contract.md → Invariants), as one assertion.
local assert = require("luassert")

local M = {}

function M.assertTokens(Lexer, input)
    local ok, tokens = pcall(Lexer.lex, input)
    assert.is_true(ok, "lex threw on " .. ("%q"):format(input))
    local texts, pos = {}, 1
    for i, t in ipairs(tokens) do
        assert.is_true(#t.text > 0, "empty token")
        assert.are.equal(pos, t.s, "gap or overlap")
        assert.are.equal(t.text, input:sub(t.s, t.e), "text matches span")
        local prev = tokens[i - 1]
        assert.is_false(prev ~= nil and prev.kind == "ws" and t.kind == "ws", "ws not merged")
        texts[#texts + 1] = t.text
        pos = t.e + 1
    end
    assert.are.equal(input, table.concat(texts), "lossless")
    assert.are.equal(#input + 1, pos, "covers the input")
    return tokens
end

return M
