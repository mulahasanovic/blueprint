-- Structural checks on a Parser result (docs/spec/ast.md → Every node), shared by specs.
local assert = require("luassert")

local M = {}

-- Calls fn(node, parent) for every node, depth first, in source order.
function M.walk(result, fn)
    local function visit(n, parent)
        fn(n, parent)
        local kids = {}
        for _, k in ipairs({ "command", "chat", "raw" }) do
            if n[k] then
                kids[#kids + 1] = n[k]
            end
        end
        for _, list in ipairs({ n.clauses or {}, n.ignored or {}, n.groups or {}, n.conditions or {},
            n.targets or {}, n.steps or {} }) do
            for _, x in ipairs(list) do
                kids[#kids + 1] = x
            end
        end
        if n.type == "clause" then
            kids[#kids + 1] = n.action
        end
        for _, k in ipairs(kids) do
            visit(k, n)
        end
    end
    for _, line in ipairs(result.lines) do
        visit(line, nil)
    end
end

-- Ids are unique, spans match token ranges, and children sit inside their parent.
function M.assertWellFormed(result)
    local ids = {}
    M.walk(result, function(n, parent)
        assert.is_string(n.id)
        assert.is_nil(ids[n.id], "duplicate id " .. n.id)
        ids[n.id] = true
        assert.is_table(n.spans)
        if n.t2 >= n.t1 then
            assert.are.equal(result.tokens[n.t1].s, n.s, n.id .. " s")
            assert.are.equal(result.tokens[n.t2].e, n.e, n.id .. " e")
        else
            assert.are.equal(n.s - 1, n.e, n.id .. " empty span")
        end
        if parent and n.e >= n.s then
            assert.is_true(parent.s <= n.s and n.e <= parent.e, n.id .. " inside " .. parent.id)
        end
    end)
end

return M
