-- AST + Validator report → plain-English sentences, in priority order. Spec: docs/spec/explainer.md.
-- Stock Lua 5.1, no WoW globals. The locale table L is passed in; Macro/ never reads ns.L.
local _, ns = ...
local Macro = ns.Macro

local Explainer = {}
Macro.Explainer = Explainer

local sub, find, lower, upper = string.sub, string.find, string.lower, string.upper

local SEQUENCE_RANDOM = { castrandom = true, userandom = true }

-- Commands where a plain number is an equipment slot (/use 13). Elsewhere it's just a number (/tm 3).
local SLOT_COMMANDS = { cast = true, use = true, userandom = true, equip = true, equipslot = true,
    showtooltip = true, show = true }

-- Diagnostics whose meaning the line's own sentences already state, so they aren't repeated as notes.
local SAID_IN_SENTENCES = { unreachableClause = true, emptyClause = true, unclosedGroup = true,
    indentedLine = true, metaCase = true, chatLine = true, luaComment = true, unknownMeta = true }

---------------------------------------------------------------- segments

-- Segment constructors. A "piece" passed to fill() is a string (plain text), one segment, or an
-- array of segments.
local function seg(kind, text, node)
    return { kind = kind, text = text, node = node }
end

local function append(out, piece)
    if piece == nil then
        return
    end
    if type(piece) == "string" then
        piece = seg("text", piece)
    end
    if piece.kind then
        if piece.text == "" then
            return
        end
        local last = out[#out]
        if last and last.kind == piece.kind and last.node == piece.node then
            last.text = last.text .. piece.text
        else
            out[#out + 1] = seg(piece.kind, piece.text, piece.node)
        end
        return
    end
    for _, p in ipairs(piece) do
        append(out, p)
    end
end

-- Fills {name} placeholders in template with pieces. Literal text takes `kind` (default "text").
local function fill(template, values, kind)
    local out, pos = {}, 1
    while true do
        local s, e, name = find(template, "{([%w_]+)}", pos)
        if not s then
            break
        end
        append(out, seg(kind or "text", sub(template, pos, s - 1)))
        append(out, values[name])
        pos = e + 1
    end
    append(out, seg(kind or "text", sub(template, pos)))
    return out
end

local function hasPlaceholder(template, name)
    return find(template, "{" .. name .. "}", 1, true) ~= nil
end

local function plain(segments)
    local parts = {}
    for i, s in ipairs(segments) do
        parts[i] = s.text
    end
    return table.concat(parts)
end

-- Our own words start with a capital; names and macro text stay as written.
local function capitalised(segments)
    local first = segments[1]
    if first and (first.kind == "text" or first.kind == "condition" or first.kind == "unit") then
        first.text = upper(sub(first.text, 1, 1)) .. sub(first.text, 2)
    end
    return segments
end

-- A finished sentence: capitalised first letter, plain text alongside the segments.
local function sentence(id, segments)
    capitalised(segments)
    return { id = id, text = plain(segments), segments = segments }
end

---------------------------------------------------------------- strings

local function newRun(result, report, L)
    local run = { result = result, report = report, L = L,
        conditionals = Macro.Profiles.default.conditionals }

    -- A required string. A missing one shows its key (in game the locale reports it once).
    function run.str(key)
        return rawget(L, key) or L[key] or key
    end

    -- An optional string, or nil.
    function run.opt(key)
        return rawget(L, key)
    end

    -- items joined with LIST_<list>_2 / _SEP / _MORE. Each item is a piece.
    function run.list(list, items)
        if #items == 0 then
            return {}
        elseif #items == 1 then
            return items[1]
        elseif #items == 2 then
            return fill(run.str("LIST_" .. list .. "_2"), { ["1"] = items[1], ["2"] = items[2] })
        end
        local rest = {}
        for i = 1, #items - 1 do
            if i > 1 then
                append(rest, run.str("LIST_" .. list .. "_SEP"))
            end
            append(rest, items[i])
        end
        return fill(run.str("LIST_" .. list .. "_MORE"), { rest = rest, last = items[#items] })
    end

    function run.fact(n, key)
        local a = report.analysis[n]
        return a ~= nil and a[key] == true
    end

    return run
end

---------------------------------------------------------------- units and conditions

-- The phrase for a unit token, as a unit segment.
local function unitPhrase(run, unit, node)
    local key = lower(unit)
    local phrase = run.opt("UNIT_" .. key)
    if not phrase then
        local base, n = key:match("^(%a-)(%d+)$")
        local pattern = base and run.opt("UNIT_" .. base .. "_N")
        if pattern then
            phrase = (pattern:gsub("{n}", n))
        end
    end
    if phrase then
        return seg("unit", phrase, node)
    end
    return seg("code", unit, node)
end

local function argWords(run, c)
    local items = {}
    for _, a in ipairs(c.args) do
        local word = run.opt("ARG_" .. c.canonical .. "_" .. lower(a.text))
        items[#items + 1] = seg("condition", word or a.text, c.id)
    end
    return run.list("OR", items)
end

-- One Condition as a phrase. unitPiece fills {unit}.
local function conditionPhrase(run, c, unitPiece)
    if not c.known then
        local key = c.negated and "EXPLAIN_UNKNOWN_COND_NO" or "EXPLAIN_UNKNOWN_COND"
        return fill(run.str(key), { name = seg("code", c.name, c.id) }, "condition")
    end
    local entry = run.conditionals.lookup(c.canonical) or {}
    local key = (c.negated and "COND_NO_" or "COND_") .. c.canonical
    if entry.args == "optional" and #c.args > 0 then
        key = key .. "_ARGS"
    end
    local out = fill(run.str(key), { unit = unitPiece, args = argWords(run, c) }, "condition")
    for _, s in ipairs(out) do
        if s.kind == "condition" and not s.node then
            s.node = c.id
        end
    end
    return out
end

-- A group's conditions joined with AND, or nil when it has none.
local function conditionsPhrase(run, g, unitPiece)
    if #g.conditions == 0 then
        return nil
    end
    local items = {}
    for _, c in ipairs(g.conditions) do
        items[#items + 1] = conditionPhrase(run, c, unitPiece)
    end
    return run.list("AND", items)
end

---------------------------------------------------------------- actions

local function valuePiece(run, a, cmd)
    if a.kind == "slot" and not SLOT_COMMANDS[cmd] then
        return seg("action", a.name, a.id)
    elseif a.kind == "spell" then
        local v = seg("action", a.rank and a.name .. " (" .. a.rank .. ")" or a.name, a.id)
        if a.bang > 0 then
            return fill(run.str("EXPLAIN_NO_TOGGLE"), { value = v })
        end
        return v
    elseif a.kind == "slot" then
        local slot = run.opt("SLOT_" .. a.name)
        if slot then
            return fill(run.str("EXPLAIN_SLOT"), { slot = seg("action", slot, a.id), n = seg("number", a.name) })
        end
        return seg("action", a.name, a.id)
    elseif a.kind == "bagSlot" then
        local bag, slot = a.name:match("^(%d+)%s+(%d+)$")
        return fill(run.str("EXPLAIN_BAG_SLOT"), { bag = seg("number", bag), n = seg("number", slot) })
    elseif a.kind == "itemId" then
        return fill(run.str("EXPLAIN_ITEM_ID"), { n = seg("number", a.name:match("%d+"), a.id) })
    end
    return nil
end

local function resetPhrase(run, seq)
    if not seq.reset or seq.reset == "" then
        return nil
    end
    local items = {}
    for word in seq.reset:gmatch("[^/,]+") do
        local n = word:match("^(%d+)")
        if n then
            items[#items + 1] = fill(run.str("EXPLAIN_RESET_SECONDS"), { n = seg("number", n) })
        elseif run.opt("RESET_" .. word) then
            items[#items + 1] = run.str("RESET_" .. word)
        end
    end
    if #items == 0 then
        return nil
    end
    return fill(run.str("EXPLAIN_RESET"), { when = run.list("OR", items) })
end

-- The verb phrase for a clause's value under its command, and whether {unit} was used in it.
-- unitPiece is the Target override's phrase, or nil.
local function actionPhrase(run, cmd, clause, unitPiece)
    local action = clause.action
    if action.type == "sequence" then
        local steps = {}
        for _, step in ipairs(action.steps) do
            steps[#steps + 1] = valuePiece(run, step, cmd.cmd)
        end
        if #steps == 0 then
            return { seg("text", run.str("EXPLAIN_DOES_NOTHING")) }, false
        end
        local key, field = "EXPLAIN_SEQUENCE", "steps"
        local list = "THEN"
        if SEQUENCE_RANDOM[cmd.cmd] then
            key, field, list = "EXPLAIN_RANDOM", "list", "OR"
        end
        if unitPiece then
            key = key .. "_ON"
        end
        local phrase = fill(run.str(key), { [field] = run.list(list, steps), unit = unitPiece })
        return phrase, unitPiece ~= nil, resetPhrase(run, action)
    end

    local value = valuePiece(run, action, cmd.cmd)
    if run.fact(clause, "doesNothing") then
        return { seg("text", run.str("EXPLAIN_DOES_NOTHING")) }, false
    end
    local template = cmd.cmd and run.opt("EXPLAIN_CMD_" .. cmd.cmd)
    if not template then
        template = value and run.str("EXPLAIN_CMD_GENERIC") or run.str("EXPLAIN_CMD_GENERIC_EMPTY")
    end
    if hasPlaceholder(template, "value") and not value then
        return { seg("text", run.str("EXPLAIN_DOES_NOTHING")) }, false
    end
    local usesUnit, usesValue = hasPlaceholder(template, "unit"), hasPlaceholder(template, "value")
    local unit = unitPiece
    if usesUnit and not unit then
        -- /target Rescue: with no value slot of its own, the value names the unit.
        unit = (not usesValue and value) or seg("unit", run.str("UNIT_target"))
    end
    local phrase = fill(template, { value = value, unit = unit, command = seg("code", cmd.word, cmd.id) })
    if unitPiece and not usesUnit and usesValue then
        phrase = fill(run.str("EXPLAIN_ON"), { phrase = phrase, unit = unitPiece })
        usesUnit = true
    end
    return phrase, usesUnit and unitPiece ~= nil
end

-- The command on its own (/stopcasting) reads like a clause with nothing in it.
local function emptyClause()
    return { groups = {}, ignored = {}, action = { type = "action", kind = "empty", bang = 0 } }
end

---------------------------------------------------------------- clauses

-- Is this clause only a ; at the very end? The trailingSemicolon note says it.
local function isTrailing(cmd, clause)
    return clause == cmd.clauses[#cmd.clauses] and #cmd.clauses > 1 and #clause.groups == 0 and #clause.ignored == 0
        and clause.action.type == "action" and clause.action.kind == "empty"
end

local function clauseSentences(run, cmd, out)
    for _, clause in ipairs(cmd.clauses) do
        if isTrailing(cmd, clause) then
            break
        elseif run.fact(clause, "unreachable") then
            out[#out + 1] = sentence(clause.id, { seg("text", run.str("EXPLAIN_UNREACHABLE")) })
        else
            local groups = #clause.groups > 0 and clause.groups or { false }
            for _, g in ipairs(groups) do
                local target = g and g.target
                local unitPiece = target and unitPhrase(run, target.unit, target.id) or nil
                local phrase, named, extra = actionPhrase(run, cmd, clause, unitPiece)
                local condUnit = named and seg("unit", run.str("UNIT_IT"), target.id)
                    or unitPiece or seg("unit", run.str("UNIT_target"))
                local conditions = g and conditionsPhrase(run, g, condUnit)
                local first = #out == 0
                local key = first and "EXPLAIN_FIRST" or "EXPLAIN_OTHERWISE"
                if conditions then
                    key = key .. "_IF"
                end
                local segments = fill(run.str(key), { action = phrase, conditions = conditions })
                if extra then
                    append(segments, " ")
                    append(segments, extra)
                end
                out[#out + 1] = sentence(g and g.id or clause.id, segments)
            end
        end
    end
end

---------------------------------------------------------------- lines

local function codeSeg(text, node)
    return seg("code", text, node)
end

-- The one-sentence summary for lines that have one meaning as a whole, or nil.
local function lineSummary(run, line)
    local id = line.id
    if line.kind == "chat" then
        if sub(line.chat.text, 1, 2) == "--" then
            return sentence(id, { seg("text", run.str("EXPLAIN_DASH_NOTE")) })
        end
        return sentence(id, fill(run.str("EXPLAIN_CHAT"), { text = codeSeg(line.chat.text, line.chat.id) }))
    end
    local cmd = line.command
    if not cmd then
        return nil
    end
    if line.spans.indent then
        local text = sub(run.text, cmd.s, cmd.e)
        return sentence(id, fill(run.str("EXPLAIN_INDENTED"), { text = codeSeg(text, cmd.id), slash = codeSeg("/") }))
    end
    if cmd.inert then
        return sentence(id, fill(run.str("EXPLAIN_INERT"), { open = codeSeg("["), close = codeSeg("]") }))
    end
    if line.kind == "meta" then
        if not cmd.cmd then
            return sentence(id, { seg("text", run.str("EXPLAIN_NOTE")) })
        elseif cmd.word ~= "#" .. cmd.cmd then
            return sentence(id, fill(run.str("EXPLAIN_META_CASE"), { word = codeSeg(cmd.word, cmd.id) }))
        end
        local base = cmd.cmd == "show" and "EXPLAIN_SHOW" or "EXPLAIN_SHOWTOOLTIP"
        if #cmd.clauses == 0 then
            return sentence(id, { seg("text", run.str(base .. "_AUTO")) })
        end
        local only = cmd.clauses[1]
        if #cmd.clauses == 1 and #only.groups == 0 and only.action.type == "action" then
            return sentence(id, fill(run.str(base), { value = valuePiece(run, only.action, cmd.cmd) }))
        end
        return nil -- explained clause by clause
    end
    if cmd.mode ~= "raw" then
        if #cmd.clauses > 0 then
            return nil
        end
        return sentence(id, fill(run.str("EXPLAIN_FIRST"), { action = (actionPhrase(run, cmd, emptyClause())) }))
    end
    local command = codeSeg(cmd.word, cmd.id)
    if not cmd.cmd then
        return sentence(id, fill(run.str("EXPLAIN_UNKNOWN_COMMAND"), { command = command }))
    elseif cmd.cmd == "run" or cmd.cmd == "script" or cmd.cmd == "dump" then
        return sentence(id, { seg("text", run.str("EXPLAIN_LUA")) })
    elseif cmd.raw then
        local text = codeSeg(cmd.raw.text, cmd.raw.id)
        return sentence(id, fill(run.str("EXPLAIN_RAW"), { command = command, text = text }))
    end
    return sentence(id, fill(run.str("EXPLAIN_FIRST"),
        { action = fill(run.str("EXPLAIN_CMD_GENERIC_EMPTY"), { command = command }) }))
end

---------------------------------------------------------------- diagnostics

local NUMBER_ARGS = { count = true, limit = true, slot = true, index = true }

local function diagnosticSentence(run, d, id)
    local key = "DIAG_" .. d.code
    if d.args.elsewhere then
        key = key .. "_elsewhere"
    end
    if (d.code == "unknownCondition" or d.code == "noFlying") and d.args.negated then
        key = key .. "_NO"
    elseif d.code == "badArg" and d.args.reason then
        key = key .. "_" .. d.args.reason
    end
    if d.code == "noFocus" and d.args.command then
        key = key .. "_command"
    end
    if d.code == "wrongSide" and d.args.side == "enemy" then
        key = key .. "_enemy"
    end
    local values = {}
    for k, v in pairs(d.args) do
        values[k] = seg(NUMBER_ARGS[k] and "number" or "code", tostring(v))
    end
    local segments = fill(run.str(key), values)
    if d.args.suggestion then
        append(segments, " ")
        append(segments, fill(run.str(d.args.class and "DIAG_DID_YOU_MEAN_CLASS" or "DIAG_DID_YOU_MEAN"),
            { suggestion = seg("code", d.args.suggestion), class = seg("code", d.args.class or "") }))
    end
    return sentence(id, segments)
end

-- The Line a diagnostic belongs to: the last one starting at or before it.
local function lineFor(result, s)
    local found = result.lines[1]
    for _, line in ipairs(result.lines) do
        if line.s <= s then
            found = line
        end
    end
    return found
end

---------------------------------------------------------------- entry point

-- Explains a Parser result with its Validator report. L is the locale table (enUS in tests).
function Explainer.explain(result, report, L)
    local run = newRun(result, report, L)
    local texts = {}
    for k, t in ipairs(result.tokens) do
        texts[k] = t.text
    end
    run.text = table.concat(texts)

    local ex = { lines = {}, diagnostics = {} }
    local byId = {}
    for i, line in ipairs(result.lines) do
        local entry = { id = line.id, clauses = {}, notes = {} }
        entry.summary = lineSummary(run, line)
        if not entry.summary and line.command and line.command.clauses then
            clauseSentences(run, line.command, entry.clauses)
        end
        ex.lines[i] = entry
        byId[line.id] = entry
    end
    for i, d in ipairs(report.diagnostics) do
        local line = lineFor(result, d.s)
        local s = diagnosticSentence(run, d, line and line.id)
        ex.diagnostics[i] = s
        if line and not SAID_IN_SENTENCES[d.code] then
            local notes = byId[line.id].notes
            notes[#notes + 1] = s
        end
    end
    return ex
end

---------------------------------------------------------------- phrases for the graph

-- The same wording in pieces, for the graph's blocks (Model/Graph.lua, docs/spec/graph.md). Every
-- function returns an array of segments.
function Explainer.phrases(result, report, L)
    local run = newRun(result, report, L)
    local P = { isTrailing = isTrailing, emptyClause = emptyClause }

    -- A locale string with pieces for its placeholders, capitalised.
    function P.text(key, values)
        return capitalised(fill(run.str(key), values or {}))
    end

    function P.code(text, node)
        return codeSeg(text, node)
    end

    function P.unit(target)
        return unitPhrase(run, target.unit, target.id)
    end

    -- One condition. target: the group's Target override, or nil. named: the block already names the
    -- target, so the condition says "it".
    function P.condition(c, target, named)
        local unit = target and P.unit(target) or seg("unit", run.str("UNIT_target"))
        if named then
            unit = seg("unit", run.str("UNIT_IT"), target.id)
        end
        return capitalised(conditionPhrase(run, c, unit))
    end

    -- How a clause's action uses a Target override: "on" (cast on it), "names" (the phrase itself says
    -- it: "targets {unit}") or nil (not aimed: /stopmacro, or nothing to do).
    function P.aim(cmd, clause)
        local a = clause.action
        if a.type == "sequence" then
            return #a.steps > 0 and "on" or nil
        end
        local template = cmd.cmd and run.opt("EXPLAIN_CMD_" .. cmd.cmd)
        if template and hasPlaceholder(template, "unit") then
            return "names"
        elseif a.kind ~= "empty" and (not template or hasPlaceholder(template, "value")) then
            return "on"
        end
        return nil
    end

    -- What the clause does. target: only for an action that names it (see aim).
    function P.action(cmd, clause, target)
        return capitalised((actionPhrase(run, cmd, clause, target and P.unit(target) or nil)))
    end

    -- One sequence step's spell or item, or nil for an empty step.
    function P.step(cmd, step)
        local piece = valuePiece(run, step, cmd.cmd)
        if piece and piece.kind then
            piece = { piece }
        end
        return piece
    end

    -- "Starts over after 5 seconds.", or nil.
    function P.reset(sequence)
        return resetPhrase(run, sequence)
    end

    function P.isRandom(cmd)
        return SEQUENCE_RANDOM[cmd.cmd] == true
    end

    return P
end
