-- Text snapshots for fixtures (docs/spec/fixtures.md → Snapshots).
-- UPDATE_SNAPSHOTS=1 busted rewrites them; review the result in git diff.
local M = {}

M.DIR = "tests/fixtures/snapshots/"
M.UPDATE = os.getenv("UPDATE_SNAPSHOTS") == "1"

-- A token text as it appears in a snapshot: quoted, with \ " \r \n \t and control bytes escaped.
function M.quote(text)
    return '"' .. text:gsub('[\\"%c]', function(c)
        local named = { ["\\"] = "\\\\", ['"'] = '\\"', ["\r"] = "\\r", ["\n"] = "\\n", ["\t"] = "\\t" }
        return named[c] or ("\\%03d"):format(c:byte())
    end) .. '"'
end

function M.read(id)
    local f = io.open(M.DIR .. id .. ".txt", "rb")
    if not f then
        return nil
    end
    local text = f:read("*a")
    f:close()
    return text
end

function M.write(id, text)
    local f = assert(io.open(M.DIR .. id .. ".txt", "wb"))
    f:write(text)
    f:close()
end

return M
