local Macro = require("tests.helpers.macro").load()

local function read(path)
    local f = assert(io.open(path, "rb"))
    local text = f:read("*a")
    f:close()
    return text
end

describe("Utf8.len", function()
    it("counts characters, not bytes", function()
        assert.are.equal(0, Macro.Utf8.len(""))
        assert.are.equal(5, Macro.Utf8.len("/cast"))
        assert.are.equal(2, Macro.Utf8.len("üü"))           -- 4 bytes
        assert.are.equal(3, Macro.Utf8.len("a’b"))          -- curly apostrophe, 3 bytes
        assert.are.equal(1, Macro.Utf8.len("\240\159\152\128")) -- 4-byte emoji
    end)

    it("counts the 255 and 256 character fixtures", function()
        assert.are.equal(255, Macro.Utf8.len(read("tests/fixtures/macros/edge-utf8-at-limit.macro")))
        assert.are.equal(256, Macro.Utf8.len(read("tests/fixtures/macros/edge-utf8-over-limit.macro")))
    end)

    it("counts each invalid byte as one character and never throws", function()
        assert.are.equal(1, Macro.Utf8.len("\255"))
        assert.are.equal(1, Macro.Utf8.len("\208"))       -- lead byte with nothing after it
        assert.are.equal(3, Macro.Utf8.len("a\128b"))     -- stray continuation byte
        assert.are.equal(3, Macro.Utf8.len("\208a\182"))  -- broken sequence
    end)
end)
