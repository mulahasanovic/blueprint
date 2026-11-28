-- Text edits that keep a macro's meaning: the meaning key, Tidy, Shorten, apply and charCount.
-- Text is the source of truth; nothing here prints a whole tree. Spec: docs/spec/round-trip.md.
-- Stock Lua 5.1, no WoW globals.
local _, ns = ...
local Macro = ns.Macro

local Compiler = {}
Macro.Compiler = Compiler

local sub = string.sub

function Compiler.charCount(text)
    return Macro.Utf8.len(text)
end

-- Applies { s, e, replacement } edits (e = s - 1 inserts). Returns the new text, or nil and a
-- message when edits overlap.
function Compiler.apply(text, edits)
    local sorted = {}
    for i, edit in ipairs(edits) do
        sorted[i] = edit
    end
    table.sort(sorted, function(a, b)
        return a.s < b.s or (a.s == b.s and a.e < b.e)
    end)
    for i = 2, #sorted do
        local prev, cur = sorted[i - 1], sorted[i]
        local bothInsert = prev.e < prev.s and cur.e < cur.s
        if cur.s <= prev.e or (bothInsert and cur.s == prev.s) then
            return nil, "overlapping edits at " .. cur.s
        end
    end
    for i = #sorted, 1, -1 do
        local edit = sorted[i]
        text = sub(text, 1, edit.s - 1) .. edit.replacement .. sub(text, edit.e + 1)
    end
    return text
end

---------------------------------------------------------------- group items in source order

-- A group's Conditions and Target overrides in source order, each with the separator before it:
-- "," when a comma comes between it and the previous item, " " otherwise (run 2: [no combat] is
-- one name to the client, so a space is not a comma).
local function groupItems(tokens, g)
    local items = {}
    for _, c in ipairs(g.conditions) do
        items[#items + 1] = c
    end
    for _, t in ipairs(g.targets) do
        items[#items + 1] = t
    end
    table.sort(items, function(a, b)
        return a.s < b.s
    end)
    local out = {}
    for i, item in ipairs(items) do
        local sep = ""
        if i > 1 then
            sep = " "
            for j = items[i - 1].t2 + 1, item.t1 - 1 do
                if tokens[j].kind == "comma" then
                    sep = ","
                    break
                end
            end
        end
        out[i] = { node = item, sep = sep }
    end
    return out
end

---------------------------------------------------------------- meaning key

local function argTexts(c)
    local out = {}
    for i, a in ipairs(c.args) do
        out[i] = a.text
    end
    return out
end

local function actionKey(a)
    -- The literal text, so ranks, !, links and a space before (Rank N) all count.
    return { text = a.text, kind = a.kind }
end

local function clauseKey(tokens, c)
    local k = { groups = {}, ignored = {} }
    for _, g in ipairs(c.groups) do
        local gk = { closed = g.closed, items = {} }
        for _, it in ipairs(groupItems(tokens, g)) do
            local n = it.node
            if n.type == "target" then
                gk.items[#gk.items + 1] = { sep = it.sep, unit = n.unit }
            else
                gk.items[#gk.items + 1] = { sep = it.sep, name = n.known and n.canonical or n.name,
                    negated = n.negated, colon = n.spans.colon ~= nil, args = argTexts(n) }
            end
        end
        k.groups[#k.groups + 1] = gk
    end
    for _, ig in ipairs(c.ignored) do
        k.ignored[#k.ignored + 1] = ig.text
    end
    if c.action.type == "sequence" then
        local steps = {}
        for i, step in ipairs(c.action.steps) do
            steps[i] = actionKey(step)
        end
        k.sequence = { reset = c.action.reset, steps = steps }
    else
        k.action = actionKey(c.action)
    end
    return k
end

-- A plain value two macros share exactly when Tidy or Shorten could turn one into the other
-- without changing what it does (docs/spec/round-trip.md → Meaning key).
function Compiler.meaningKey(result)
    local tokens = result.tokens
    local lines = {}
    for i, line in ipairs(result.lines) do
        local lk = { kind = line.kind, indent = line.spans.indent ~= nil }
        if line.chat then
            lk.chat = line.chat.text:match("^(.-)[ \t]*$")
        end
        local cmd = line.command
        if cmd then
            -- Slash commands are case-insensitive; meta commands are not (run 3).
            lk.command = (line.kind == "command" and cmd.cmd) or cmd.word
            lk.inert = cmd.inert
            if cmd.raw then
                lk.raw = cmd.raw.text
            end
            if cmd.clauses then
                lk.clauses = {}
                for k, c in ipairs(cmd.clauses) do
                    lk.clauses[k] = clauseKey(tokens, c)
                end
            end
        end
        lines[i] = lk
    end
    return { lines = lines }
end

---------------------------------------------------------------- house style rendering

-- How Tidy and Shorten spell things.
local TIDY = { afterGroups = " ", afterSemicolon = " ", stepSep = ", " }
local SHORT = { afterGroups = "", afterSemicolon = "", stepSep = "," }

local function conditionName(c, style, conditionals)
    if not c.known then
        return c.name
    end
    if not style.shortest then
        return c.canonical
    end
    local entry = conditionals.lookup(c.canonical)
    local best = entry.name
    for _, alias in ipairs(entry.aliases) do
        if #alias < #best then
            best = alias
        end
    end
    return best
end

local function renderGroup(tokens, g, style, conditionals)
    local parts = { "[" }
    for _, it in ipairs(groupItems(tokens, g)) do
        local n = it.node
        parts[#parts + 1] = it.sep
        if n.type == "target" then
            parts[#parts + 1] = "@" .. n.unit
        else
            parts[#parts + 1] = (n.negated and "no" or "") .. conditionName(n, style, conditionals)
            if n.spans.colon then
                parts[#parts + 1] = ":" .. table.concat(argTexts(n), "/")
            end
        end
    end
    parts[#parts + 1] = "]"
    return table.concat(parts)
end

local function renderValue(action, style)
    if action.type == "sequence" then
        local steps = {}
        for i, step in ipairs(action.steps) do
            steps[i] = step.text
        end
        local list = table.concat(steps, style.stepSep)
        if action.reset then
            return "reset=" .. action.reset .. (list ~= "" and (" " .. list) or "")
        end
        return list
    end
    return action.text
end

local function renderClause(tokens, c, style, conditionals)
    -- Groups and Ignored text in source order.
    local items = {}
    for _, g in ipairs(c.groups) do
        items[#items + 1] = g
    end
    for _, ig in ipairs(c.ignored) do
        items[#items + 1] = ig
    end
    table.sort(items, function(a, b)
        return a.s < b.s
    end)
    local out = ""
    for _, item in ipairs(items) do
        if item.type == "ignored" then
            out = out .. (out ~= "" and " " or "") .. item.text .. " "
        else
            out = out .. renderGroup(tokens, item, style, conditionals)
        end
    end
    local value = renderValue(c.action, style)
    if value ~= "" then
        out = out .. ((#c.groups > 0) and style.afterGroups or "") .. value
    end
    return out
end

-- The house-style text of a command or meta line's content (after any indent), or nil when the
-- line is left alone.
local function renderLine(tokens, line, style, conditionals)
    local cmd = line.command
    if not cmd or cmd.inert or not cmd.clauses then
        return nil
    end
    local parts = {}
    for k, c in ipairs(cmd.clauses) do
        local text = renderClause(tokens, c, style, conditionals)
        if k == 1 then
            parts[#parts + 1] = text
        else
            parts[#parts + 1] = ";" .. ((text ~= "") and (style.afterSemicolon .. text) or "")
        end
    end
    local body = table.concat(parts)
    return cmd.word .. (body ~= "" and (" " .. body) or "")
end

local function styleEdits(result, style, profile)
    profile = profile or Macro.Profiles.default
    local tokens, edits = result.tokens, {}
    for _, line in ipairs(result.lines) do
        local cmd = line.command
        local rendered = renderLine(tokens, line, style, profile.conditionals)
        if rendered then
            local s, e = cmd.s, line.e
            local current = ""
            for j = cmd.t1, line.t2 do
                current = current .. tokens[j].text
            end
            if rendered ~= current then
                edits[#edits + 1] = { s = s, e = e, replacement = rendered }
            end
        end
        local nl = line.spans.newline
        if nl and tokens[line.t2 + 1].text ~= "\n" then -- \r\n and a lone \r become \n
            edits[#edits + 1] = { s = nl.s, e = nl.e, replacement = "\n" }
        end
    end
    return edits
end

-- Edits that put the macro in house style, keeping its meaning key.
function Compiler.tidy(result, profile)
    return styleEdits(result, TIDY, profile)
end

-- Tidy, plus the shortest spelling of each condition and compact separators (run 2).
function Compiler.shorten(result, profile)
    local style = {}
    for k, v in pairs(SHORT) do
        style[k] = v
    end
    style.shortest = true
    return styleEdits(result, style, profile)
end
