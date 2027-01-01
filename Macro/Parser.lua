-- Tokens → AST. Syntax only, total, read-only result. Spec: docs/spec/ast.md.
-- Stock Lua 5.1, no WoW globals.
local _, ns = ...
local Macro = ns.Macro

local Parser = {}
Macro.Parser = Parser

local N = {
    LINE = "line", COMMAND = "command", RAW = "raw", CHAT = "chat", CLAUSE = "clause",
    GROUP = "group", CONDITION = "condition", TARGET = "target", ACTION = "action",
    SEQUENCE = "sequence", IGNORED = "ignored",
}
Parser.N = N

local sub, find = string.sub, string.find

---------------------------------------------------------------- helpers

local function span(s, e)
    return { s = s, e = e }
end

-- A node over tokens[t1..t2]. With t2 < t1 the node is empty and sits at offset `at`.
local function node(type_, id, tokens, t1, t2, at)
    local n = { type = type_, id = id, t1 = t1, t2 = t2, spans = {} }
    if t2 >= t1 then
        n.s, n.e = tokens[t1].s, tokens[t2].e
    else
        n.s, n.e = at, at - 1
    end
    return n
end

-- Narrows tokens[a..b] to drop ws at both ends. Returns a, b (b < a when nothing is left).
local function trim(tokens, a, b)
    while a <= b and tokens[a].kind == "ws" do
        a = a + 1
    end
    while b >= a and tokens[b].kind == "ws" do
        b = b - 1
    end
    return a, b
end

local function diag(result, s, e, severity, code, args, fix)
    result.diagnostics[#result.diagnostics + 1] =
        { s = s, e = e, severity = severity, code = code, args = args or {}, fix = fix }
end

---------------------------------------------------------------- actions and sequences

local function actionKind(name)
    if name == "" then
        return "empty"
    elseif find(name, "^item:%d+$") then
        return "itemId"
    elseif find(name, "^%d+$") then
        return "slot"
    elseif find(name, "^%d+[ \t]+%d+$") then
        return "bagSlot"
    end
    return "spell"
end

-- A name and the rank in the brackets at its end, or nil. Every language has its own word, before or after the number:
-- "Rank 2", "Rang 2", "2 등급" (found in a German client).
local function splitRank(name)
    local before, inside = name:match("^(.-)%(([^%(%)]+)%)$")
    if before and (inside:find("^[^%s%d]+[ \t]*%d+$") or inside:find("^%d+[^%s%d]*[ \t]+[^%s%d]+$")) then
        return before, inside
    end
end

-- An Action over tokens[a..b] (already trimmed). Empty when b < a.
local function parseAction(ctx, id, a, b, at)
    local tokens, text = ctx.tokens, ctx.text
    local n = node(N.ACTION, id, tokens, a, b, at)
    n.text = sub(text, n.s, n.e)
    n.bang = 0
    local nameS = n.s
    if b >= a and tokens[a].kind == "bang" then
        n.bang = #tokens[a].text
        n.spans.bang = span(tokens[a].s, tokens[a].e)
        nameS = tokens[a].e + 1
    end
    local name = sub(text, nameS, n.e)
    local nameE = n.e
    local before, rank = splitRank(name)
    if before then
        n.rank = rank
        local rankS = nameS + #before + 1
        n.spans.rank = span(rankS, rankS + #rank - 1)
        local trimmed = before:match("^(.-)[ \t]*$")
        name, nameE = trimmed, nameS + #trimmed - 1
    end
    n.name = name
    if nameE >= nameS then
        n.spans.name = span(nameS, nameE)
    end
    n.kind = actionKind(name)
    return n
end

-- A Sequence over tokens[a..b] (trimmed): optional reset=, then steps split on stepSep.
local function parseSequence(ctx, id, a, b, at)
    local tokens = ctx.tokens
    local n = node(N.SEQUENCE, id, tokens, a, b, at)
    n.steps = {}
    local i = a
    if i <= b and tokens[i].kind == "resetKey" then
        n.spans.resetKey = span(tokens[i].s, tokens[i].e)
        n.reset = ""
        i = i + 1
        if i <= b and tokens[i].kind == "resetValue" then
            n.spans.resetValue = span(tokens[i].s, tokens[i].e)
            n.reset = tokens[i].text
            i = i + 1
        end
    end
    local stepStart, stepAt = i, (i <= b) and tokens[i].s or n.e + 1
    for j = i, b + 1 do
        if j > b or tokens[j].kind == "stepSep" then
            local sa, sb = trim(tokens, stepStart, j - 1)
            n.steps[#n.steps + 1] = parseAction(ctx, id .. "." .. (#n.steps + 1), sa, sb, stepAt)
            if j <= b then
                stepStart, stepAt = j + 1, tokens[j].e + 1
            end
        end
    end
    return n
end

---------------------------------------------------------------- groups and conditions

local function parseCondition(ctx, id, tok, index)
    local n = { type = N.CONDITION, id = id, s = tok.s, e = tok.e, t1 = index, t2 = index, spans = {}, args = {} }
    local typed = tok.text
    if sub(typed, 1, 2) == "no" and #typed > 2 then
        n.negated = true
        n.name = sub(typed, 3)
        n.spans.no = span(tok.s, tok.s + 1)
        n.spans.name = span(tok.s + 2, tok.e)
    else
        n.negated = false
        n.name = typed
        n.spans.name = span(tok.s, tok.e)
    end
    local entry = ctx.conditionals.lookup(n.name)
    n.canonical = entry and entry.name or nil
    n.known = entry ~= nil
    return n
end

-- A Condition group starting at the lbracket token index a, ending at its rbracket or at b.
-- Returns the group and the index of its last token.
local function parseGroup(ctx, id, a, b)
    local tokens = ctx.tokens
    local close = b
    for j = a + 1, b do
        if tokens[j].kind == "rbracket" then
            close = j
            break
        end
    end
    local g = node(N.GROUP, id, tokens, a, close, 0)
    g.conditions, g.targets = {}, {}
    g.closed = tokens[close].kind == "rbracket" and close > a
    g.spans.lbracket = span(tokens[a].s, tokens[a].e)
    if g.closed then
        g.spans.rbracket = span(tokens[close].s, tokens[close].e)
    end
    local current -- the Condition or Target override being built
    for j = a + 1, g.closed and close - 1 or close do
        local t = tokens[j]
        local kind = t.kind
        if kind == "cond" then
            current = parseCondition(ctx, id .. ".c" .. (#g.conditions + 1), t, j)
            g.conditions[#g.conditions + 1] = current
        elseif kind == "at" or kind == "targetEq" then
            current = { type = N.TARGET, id = id .. ".t" .. (#g.targets + 1), s = t.s, e = t.e, t1 = j, t2 = j,
                form = kind == "at" and "@" or "target=", unit = "", spans = { marker = span(t.s, t.e) } }
            g.targets[#g.targets + 1] = current
        elseif kind == "unit" and current and current.type == N.TARGET then
            current.unit = t.text
            current.spans.unit = span(t.s, t.e)
            current.e, current.t2 = t.e, j
        elseif kind == "colon" then
            if not (current and current.type == N.CONDITION) then
                current = { type = N.CONDITION, id = id .. ".c" .. (#g.conditions + 1), s = t.s, e = t.e,
                    t1 = j, t2 = j, spans = {}, args = {}, name = "", negated = false, known = false }
                g.conditions[#g.conditions + 1] = current
            end
            current.spans.colon = span(t.s, t.e)
            current.e, current.t2 = t.e, j
        elseif kind == "arg" and current and current.type == N.CONDITION then
            current.args[#current.args + 1] = { text = t.text, s = t.s, e = t.e }
            current.e, current.t2 = t.e, j
        elseif kind == "argSep" and current and current.type == N.CONDITION then
            current.e, current.t2 = t.e, j
        elseif kind == "comma" then
            current = nil
        end
    end
    g.target = g.targets[#g.targets]
    return g, close
end

---------------------------------------------------------------- clauses

-- One Clause over tokens[a..b] (may be empty; at = its offset when empty).
local function parseClause(ctx, command, id, a, b, at)
    local tokens, result = ctx.tokens, ctx.result
    local c = node(N.CLAUSE, id, tokens, a, b, at)
    c.groups, c.ignored = {}, {}
    -- Split into groups and the text between them. Text before a group becomes Ignored text, and
    -- the text after the last group is the clause value.
    local runStart = a
    local j = a
    while j <= b do
        if tokens[j].kind == "lbracket" then
            local ra, rb = trim(tokens, runStart, j - 1)
            if rb >= ra then
                c.ignored[#c.ignored + 1] = { a = ra, b = rb }
            end
            local g, last = parseGroup(ctx, id .. ".g" .. (#c.groups + 1), j, b)
            c.groups[#c.groups + 1] = g
            if not g.closed then
                command.inert = true
                diag(result, g.spans.lbracket.s, g.spans.lbracket.e, "error", "unclosedGroup")
            end
            j = last + 1
            runStart = j
        else
            j = j + 1
        end
    end
    local va, vb = trim(tokens, runStart, b)
    local valueAt = (runStart <= b) and tokens[runStart].s or (c.e + 1)
    if vb >= va then
        valueAt = tokens[va].s
    end
    if command.mode == "list" then
        c.action = parseSequence(ctx, id .. ".seq", va, vb, valueAt)
    else
        c.action = parseAction(ctx, id .. ".a", va, vb, valueAt)
    end
    -- Text before a group is Ignored text (runs 1 and 3).
    local empty = vb < va
    for k, r in ipairs(c.ignored) do
        local ig = node(N.IGNORED, id .. ".i" .. k, tokens, r.a, r.b, 0)
        ig.text = sub(ctx.text, ig.s, ig.e)
        ig.reason = "beforeGroup"
        c.ignored[k] = ig
        local lastOne = k == #c.ignored
        if empty and lastOne then
            diag(result, ig.s, ig.e, "error", "groupAfterAction", { text = ig.text })
        else
            local stop = ig.e
            local nextTok = tokens[r.b + 1]
            if nextTok and nextTok.kind == "ws" then
                stop = nextTok.e
            end
            diag(result, ig.s, ig.e, "warning", "textBeforeGroup", { text = ig.text },
                { s = ig.s, e = stop, replacement = "" })
        end
    end
    return c
end

---------------------------------------------------------------- lines

local function parseCommand(ctx, line, a, b)
    local tokens = ctx.tokens
    local word = tokens[a]
    local cmd = node(N.COMMAND, line.id .. ".cmd", tokens, a, b, 0)
    cmd.word, cmd.cmd = word.text, word.cmd
    cmd.spans.word = span(word.s, word.e)
    cmd.inert = false
    local entry = word.cmd and ctx.commands.lookup(word.text)
    cmd.mode = entry and entry.mode or "raw"
    if cmd.mode == "raw" then
        local ra, rb = trim(tokens, a + 1, b)
        if rb >= ra then
            local r = node(N.RAW, line.id .. ".raw", tokens, ra, rb, 0)
            r.text = sub(ctx.text, r.s, r.e)
            cmd.raw = r
        end
        return cmd
    end
    cmd.clauses = {}
    local ra, rb = trim(tokens, a + 1, b)
    if rb < ra then
        return cmd
    end
    local start, at = ra, tokens[ra].s
    for j = ra, rb + 1 do
        if j > rb or tokens[j].kind == "semicolon" then
            local ca, cb = trim(tokens, start, j - 1)
            local clauseAt = (cb >= ca) and tokens[ca].s or at
            local clause = parseClause(ctx, cmd, line.id .. "." .. (#cmd.clauses + 1), ca, cb, clauseAt)
            if j <= rb then
                clause.spans.semicolon = span(tokens[j].s, tokens[j].e)
                start, at = j + 1, tokens[j].e + 1
            end
            cmd.clauses[#cmd.clauses + 1] = clause
        end
    end
    return cmd
end

-- One Line over tokens[a..b] (no newline token). at = the line's first byte.
local function parseLine(ctx, number, a, b, at)
    local tokens = ctx.tokens
    local line = node(N.LINE, tostring(number), tokens, a, b, at)
    local i = a
    if i <= b and tokens[i].kind == "ws" then
        line.spans.indent = span(tokens[i].s, tokens[i].e)
        i = i + 1
    end
    if i > b then
        line.kind = "empty"
        return line
    end
    local first = tokens[i]
    if first.kind == "command" or first.kind == "meta" then
        line.kind = first.kind
        line.command = parseCommand(ctx, line, i, b)
    else
        line.kind = "chat"
        local ch = node(N.CHAT, line.id .. ".chat", tokens, i, b, 0)
        ch.text = sub(ctx.text, ch.s, ch.e)
        line.chat = ch
    end
    return line
end

---------------------------------------------------------------- entry points

-- Parses macro text. Never nil, never throws. opts.profile defaults to the Forever profile.
function Parser.parse(text, opts)
    local profile = (opts and opts.profile) or Macro.Profiles.default
    local tokens = Macro.Lexer.lex(text, profile)
    local result = { lines = {}, tokens = tokens, diagnostics = {} }
    local ctx = { text = text, tokens = tokens, result = result,
        commands = profile.commands, conditionals = profile.conditionals }
    if text == "" then
        return result
    end
    local start, at = 1, 1
    for j = 1, #tokens + 1 do
        local t = tokens[j]
        if not t or t.kind == "newline" then
            local line = parseLine(ctx, #result.lines + 1, start, j - 1, at)
            if t then
                line.spans.newline = span(t.s, t.e)
                start, at = j + 1, t.e + 1
            end
            result.lines[#result.lines + 1] = line
        end
    end
    table.sort(result.diagnostics, function(x, y)
        if x.s ~= y.s then
            return x.s < y.s
        end
        return x.e < y.e
    end)
    return result
end

-- The nodes from the Line down to the deepest one whose span contains offset.
local function children(n)
    local out = {}
    local function add(x)
        if x then
            out[#out + 1] = x
        end
    end
    add(n.command)
    add(n.chat)
    add(n.raw)
    for _, list in ipairs({ n.clauses or {}, n.ignored or {}, n.groups or {}, n.conditions or {},
        n.targets or {}, n.steps or {} }) do
        for _, x in ipairs(list) do
            add(x)
        end
    end
    if n.type == N.CLAUSE then
        add(n.action)
    end
    return out
end

function Parser.nodeAt(result, offset)
    local path = {}
    local list = result.lines
    while list do
        local found
        for _, n in ipairs(list) do
            if n.s <= offset and offset <= n.e then
                found = n
                break
            end
        end
        if not found then
            break
        end
        path[#path + 1] = found
        list = children(found)
    end
    return path
end

-- Calls fn(node, parent) for every node, depth first in source order (Line first, parent nil).
function Parser.walk(result, fn)
    local function visit(n, parent)
        fn(n, parent)
        for _, child in ipairs(children(n)) do
            visit(child, n)
        end
    end
    for _, line in ipairs(result.lines) do
        visit(line, nil)
    end
end
