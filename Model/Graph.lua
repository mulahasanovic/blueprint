-- Macro → the graph's blocks and wires, one group per line (docs/spec/graph.md). Pure Lua: no frames
-- and no WoW calls. Wording comes from the Explainer, facts ("never runs") from the Validator.
local _, ns = ...
ns.Model = ns.Model or {}

local Graph = {}
ns.Model.Graph = Graph

local NOT_FOUND = { spellUnknown = true, spellTypo = true, itemNotFound = true }

-- A #showtooltip or #show line the game reads: shown as a label, not as a group.
local function isLabel(line)
    local cmd = line.command
    return line.kind == "meta" and cmd and cmd.cmd ~= nil and cmd.word == "#" .. cmd.cmd and not cmd.inert
        and not line.spans.indent
end

-- A line that means one thing as a whole: chat, scripts, unknown and broken commands, # notes.
local function isNote(line)
    local cmd = line.command
    return line.chat ~= nil or cmd ~= nil
        and (line.kind == "meta" or cmd.inert or cmd.mode == "raw" or line.spans.indent ~= nil)
end

-- The icon of a spell or item, or unknown = true when the lookups couldn't find it.
local function addSpell(ctx, out, action)
    local found = ctx.report.resolved[action]
    if found then
        out.icon = found.icon
    elseif ctx.notFound[action.s] or (action.spans.name and ctx.notFound[action.spans.name.s]) then
        out.unknown = true
    end
    return out
end

local function has(ctx, node, key)
    local facts = ctx.report.analysis[node]
    return facts ~= nil and facts[key] == true
end

---------------------------------------------------------------- blocks

-- The bracket (or the missing one: group is nil) that decides whether an option runs.
local function checkBlock(ctx, clause, group, isFirst, aim)
    local P = ctx.phrases
    local target = group and group.target
    local named = target ~= nil and aim == "on"
    local block = { key = group and group.id or clause.id .. ".always", node = group and group.id or clause.id,
        kind = "check", items = {} }
    if named then
        block.target = { node = target.id, segments = P.text("GRAPH_ON", { unit = P.unit(target) }) }
    end
    for _, c in ipairs(group and group.conditions or {}) do
        block.items[#block.items + 1] = { node = c.id, segments = P.condition(c, target, named) }
    end
    if #block.items == 0 then
        block.always = true
        if not (named and isFirst) then -- a first bracket with only a target says enough
            block.items[1] = { node = block.node, segments = P.text(isFirst and "GRAPH_ALWAYS" or "GRAPH_OTHERWISE") }
        end
    end
    if has(ctx, clause, "unreachable") then
        block.faded, block.unreachable = true, true
    elseif group and has(ctx, group, "neverMatches") then
        block.faded, block.reason = true, P.text("GRAPH_NEVER_TRUE")
    end
    return block
end

-- Equal neighbours become one step with a count and every step's node.
local function steps(ctx, cmd, sequence)
    local out = {}
    for _, step in ipairs(sequence.steps) do
        local segments = ctx.phrases.step(cmd, step)
        local last = out[#out]
        if segments and last and last.text == step.text then
            last.count = last.count + 1
            last.nodes[last.count] = step.id
        elseif segments then
            local entry = { text = step.text, count = 1, nodes = { step.id }, segments = segments }
            out[#out + 1] = addSpell(ctx, entry, step)
        end
    end
    return out
end

local function actionBlock(ctx, cmd, clause, target)
    local P, action = ctx.phrases, clause.action
    local block = { key = action.id or cmd.id .. ".action", node = action.id or cmd.id, kind = "action" }
    if action.type == "sequence" and #action.steps > 0 then
        block.kind = "sequence"
        block.segments = P.text(P.isRandom(cmd) and "GRAPH_RANDOM" or "GRAPH_SEQUENCE")
        block.steps, block.reset = steps(ctx, cmd, action), P.reset(action)
    else
        block.segments = P.action(cmd, clause, target)
        if action.type == "action" and action.kind ~= "empty" then
            addSpell(ctx, block, action)
        end
    end
    for i, text in ipairs(clause.ignored) do
        block.ignored = block.ignored or {}
        block.ignored[i] = { node = text.id,
            segments = P.text("EXPLAIN_IGNORED_TEXT", { text = P.code(text.text, text.id) }) }
    end
    return block
end

---------------------------------------------------------------- a command's ladder

-- One option: its checks, then what it does. Brackets share one action, unless the action's own words
-- name the target ("targets your focus") and the brackets' targets differ.
local function addOption(ctx, cmd, clause, add, ladder)
    local aim = ctx.phrases.aim(cmd, clause)
    local groups = #clause.groups > 0 and clause.groups or { false }
    local pending = {} -- target text → { checks, target }, in order of first use
    local order = {}
    for i, g in ipairs(groups) do
        local target = g and g.target or nil
        local which = aim == "names" and target and target.unit or ""
        if not pending[which] then
            pending[which] = { checks = {}, target = aim == "names" and target or nil }
            order[#order + 1] = which
        end
        pending[which].last = i
    end
    for i, g in ipairs(groups) do
        local target = g and g.target or nil
        local which = aim == "names" and target and target.unit or ""
        local check = add(checkBlock(ctx, clause, g or nil, ladder.previous == nil, aim))
        if check.unreachable and i == 1 then
            check.reason = ctx.phrases.text("EXPLAIN_UNREACHABLE")
        end
        ladder.link(check)
        local shared = pending[which]
        shared.checks[#shared.checks + 1] = check
        if shared.last == i then
            local action = actionBlock(ctx, cmd, clause, shared.target)
            if #order > 1 then
                action.key = action.key .. "@" .. shared.checks[1].key
            end
            action.faded = true
            for _, c in ipairs(shared.checks) do
                action.faded = action.faded and c.faded
            end
            action.faded = action.faded or nil
            add(action)
            shared.action = action
        end
    end
    for _, which in ipairs(order) do
        for _, check in ipairs(pending[which].checks) do
            ladder.yes[check.key] = pending[which].action
        end
    end
end

-- Is a check worth showing for a command's only option? Not without a bracket, nor for a bracket with
-- no conditions, unless it says who the spell is cast on.
local function decidesNothing(phrases, cmd, clause)
    local only = clause.groups[1]
    return only == nil or (#clause.groups == 1 and #only.conditions == 0
        and not (only.target and phrases.aim(cmd, clause) == "on"))
end

-- The Clauses of a command the graph shows: not an empty one after the last semicolon.
function Graph.options(phrases, cmd)
    local options = {}
    for _, clause in ipairs(cmd and cmd.clauses or {}) do
        if not phrases.isTrailing(cmd, clause) then
            options[#options + 1] = clause
        end
    end
    return options
end

-- Does the graph leave out the check block of this command's only option? Also returns that option, or
-- nil when the command has none. phrases: Explainer.phrases(...).
function Graph.hidesCheck(phrases, cmd)
    local options = Graph.options(phrases, cmd)
    local only = options[1] or (cmd.clauses or {})[1]
    return #options == 0 or (#options == 1 and decidesNothing(phrases, cmd, only)), only
end

local function commandGroup(ctx, line)
    local cmd = line.command
    local blocks, wires = {}, {}
    local function add(block)
        blocks[#blocks + 1] = block
        return block
    end
    local function wire(from, to, kind, faded)
        wires[#wires + 1] = { from = from.key, to = to.key, kind = kind, faded = faded or nil }
    end

    local start = add({ key = cmd.id, node = cmd.id, kind = "command",
        segments = { ctx.phrases.code(cmd.word, cmd.id) } })
    local options = Graph.options(ctx.phrases, cmd)
    if #options == 0 then
        options[1] = ctx.phrases.emptyClause()
    end
    if #options == 1 and decidesNothing(ctx.phrases, cmd, options[1]) then
        local only = options[1].groups[1]
        wire(start, add(actionBlock(ctx, cmd, options[1], only and only.target)), "start")
        return { node = line.id, blocks = blocks, wires = wires }
    end

    local checks, ladder = {}, { yes = {} }
    function ladder.link(check)
        checks[#checks + 1] = check
        ladder.previous = check
    end
    for _, clause in ipairs(options) do
        addOption(ctx, cmd, clause, add, ladder)
    end
    wire(start, checks[1], "start")
    for i, check in ipairs(checks) do
        wire(check, ladder.yes[check.key], "yes", check.faded)
        local below = checks[i + 1]
        if below then
            wire(check, below, "no", below.unreachable)
        end
    end
    return { node = line.id, blocks = blocks, wires = wires }
end

---------------------------------------------------------------- entry point

-- explanation: Explainer.explain(result, report, L). Returns:
--   labels = { { node, lines = { segments, ... } } }          #showtooltip and #show
--   groups = { { node, blocks = { block, ... }, wires = { { from, to, kind, faded }, ... } } }
-- Block fields: docs/spec/graph.md.
function Graph.build(result, report, explanation, L)
    local ctx = { report = report, phrases = ns.Macro.Explainer.phrases(result, report, L), notFound = {} }
    for _, d in ipairs(report.diagnostics) do
        if NOT_FOUND[d.code] then
            ctx.notFound[d.s] = true
        end
    end

    local out = { labels = {}, groups = {} }
    for i, line in ipairs(result.lines) do
        local said = explanation.lines[i]
        if isLabel(line) then
            local label = { node = line.id, lines = { said.summary and said.summary.segments } }
            for _, s in ipairs(said.clauses) do
                label.lines[#label.lines + 1] = s.segments
            end
            out.labels[#out.labels + 1] = label
        elseif isNote(line) then
            out.groups[#out.groups + 1] = { node = line.id, wires = {},
                blocks = { { key = line.id, node = line.id, kind = "note", segments = said.summary.segments } } }
        elseif line.command then
            out.groups[#out.groups + 1] = commandGroup(ctx, line)
        end
    end
    return out
end
