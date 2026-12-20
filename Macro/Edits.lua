-- Graph edits as text edits (#67, docs/spec/round-trip.md → Graph edits). Pure: no WoW API.
--
-- Every function takes a Parser result and returns { s, e, replacement } edits for Compiler.apply, or
-- nil and a reason when it can't be done:
--   notThere        the id names nothing this edit works on
--   inert           the command has an unclosed [ and does nothing as a whole
--   badText         a name or unit that would be read as something else (it has ; [ ] or a line break)
--   needsCondition  an option without conditions would always match and block those after it
--   always          the option has no condition, so there is nothing to add an "or" to
--   sequence        a sequence has steps, not one action: use the step edits
--   lastStep        a sequence's only step can't go; its option can
-- Edits touch only their own part of the text, and write it in house style.
local _, ns = ...
ns.Macro = ns.Macro or {}
local Macro = ns.Macro

local Edits = {}
Macro.Edits = Edits

local sub = string.sub

---------------------------------------------------------------- helpers

local function replace(s, e, text)
    return { s = s, e = e, replacement = text }
end

local function insert(at, text)
    return replace(at, at - 1, text)
end

local function textOf(result)
    local out = {}
    for i, t in ipairs(result.tokens) do
        out[i] = t.text
    end
    return table.concat(out)
end

-- The node an id names, with the ones around it: { line, cmd, clause, index, group, condition }.
local function find(result, id)
    local n, rest = tostring(id):match("^(%d+)(.*)$")
    local line = n and result.lines[tonumber(n)]
    if not line then
        return nil, "notThere"
    end
    local at = { line = line, n = tonumber(n), cmd = line.command }
    if rest == "" then
        return at
    end
    local cmd = line.command
    if not cmd or cmd.mode == "raw" then
        return nil, "notThere"
    elseif cmd.inert then
        return nil, "inert"
    elseif rest == ".cmd" then
        return at
    end
    local c, inner = rest:match("^%.(%d+)(.*)$")
    at.index = tonumber(c)
    at.clause = cmd.clauses and cmd.clauses[at.index]
    if not at.clause then
        return nil, "notThere"
    elseif inner == "" then
        return at
    end
    local g, deep = inner:match("^%.g(%d+)(.*)$")
    at.group = g and at.clause.groups[tonumber(g)]
    if not at.group then
        return nil, "notThere"
    elseif deep ~= "" then
        local k = deep:match("^%.c(%d+)$")
        at.condition = k and at.group.conditions[tonumber(k)]
        if not at.condition then
            return nil, "notThere"
        end
    end
    return at
end

-- A group's Conditions and Target overrides in source order.
local function itemsOf(group)
    local items = {}
    for _, list in ipairs({ group.conditions, group.targets }) do
        for _, item in ipairs(list) do
            items[#items + 1] = item
        end
    end
    table.sort(items, function(a, b) return a.s < b.s end)
    return items
end

local function conditionText(c)
    return (c.negated and "no" or "") .. c.name .. (c.arg and (":" .. c.arg) or "")
end

local function plain(text, forbidden)
    return type(text) == "string" and text:match("%S") and not text:find(forbidden) and text:match("^%s*(.-)%s*$")
        or nil
end

local function spellText(name)
    return plain(name, "[;%[%]\r\n]")
end

local function unitText(unit)
    return plain(unit, "[;,%[%]\r\n]")
end

-- "[@focus,combat]" for { conditions?, unit? }, "" when it has neither.
local function groupText(option)
    local parts = {}
    if option.unit then
        local unit = unitText(option.unit)
        if not unit then
            return nil
        end
        parts[1] = "@" .. unit
    end
    for _, c in ipairs(option.conditions or {}) do
        parts[#parts + 1] = conditionText(c)
    end
    return #parts > 0 and "[" .. table.concat(parts, ",") .. "]" or ""
end

-- "[combat] Flash Heal" for { conditions?, unit?, name? }, or nil and the reason.
local function optionText(option)
    local group = groupText(option)
    local name = option.name and spellText(option.name)
    if not group or (option.name and not name) then
        return nil, "badText"
    end
    return group .. (group ~= "" and name and " " or "") .. (name or "")
end

-- Puts the first text after a command word that has nothing behind it yet.
local function fillCommand(at, text)
    return { replace(at.cmd.spans.word.e + 1, at.line.e, " " .. text) }
end

-- Opens a bracket in front of an option (or a command) that has none.
local function openGroup(at, text)
    if not at.clause then
        return fillCommand(at, text)
    end
    local action = at.clause.action
    return { insert(action.s, text .. (action.e >= action.s and " " or "")) }
end

-- Where an edit of a bracket goes: the group itself, or the first one of an option or command. A
-- command with several options needs to say which.
local function groupAt(result, id)
    local at, reason = find(result, id)
    if not at then
        return nil, reason
    elseif at.condition or (not at.clause and at.cmd and at.cmd.clauses and #at.cmd.clauses > 0) or not at.cmd then
        return nil, "notThere"
    end
    at.group = at.group or (at.clause and at.clause.groups[1])
    return at
end

-- Takes a whole bracket away, with the space it leaves and any Ignored text up to its neighbour.
local function dropGroup(at)
    local clause, group = at.clause, at.group
    local groups = clause.groups
    if #groups > 1 then
        for i, g in ipairs(groups) do
            if g == group then
                if i < #groups then
                    return { replace(g.s, groups[i + 1].s - 1, "") }
                end
                return { replace(groups[i - 1].e + 1, g.e, "") }
            end
        end
    elseif #clause.ignored > 0 then
        -- "a [x] b" must not become "a b": that is another spell.
        return { replace(group.spans.lbracket.e + 1, group.spans.rbracket.s - 1, "") }
    elseif clause.action.e >= clause.action.s then
        return { replace(group.s, clause.action.s - 1, "") }
    elseif #at.cmd.clauses == 1 then
        return { replace(at.cmd.spans.word.e + 1, group.e, "") }
    end
    return { replace(group.s, group.e, "") }
end

-- Takes items out of a bracket with their commas; the bracket goes when it's the option's only one and
-- nothing is left in it.
local function dropItems(at, dropped)
    local items, kept = itemsOf(at.group), 0
    for _, item in ipairs(items) do
        kept = kept + (dropped[item] and 0 or 1)
    end
    if kept == 0 then
        if #at.clause.groups == 1 then
            return dropGroup(at)
        end
        return { replace(at.group.spans.lbracket.e + 1, at.group.spans.rbracket.s - 1, "") }
    end
    local edits, keptBefore = {}, false
    for i, item in ipairs(items) do
        if not dropped[item] then
            keptBefore = true
        elseif keptBefore then
            edits[#edits + 1] = replace(items[i - 1].e + 1, item.e, "")
        else
            edits[#edits + 1] = replace(item.s, items[i + 1].s - 1, "")
        end
    end
    return edits
end

-- Reorders texts between their places: slots are { s, e } spans, and slot `from` goes to place `to`.
local function reorder(text, slots, from, to)
    local order = {}
    for i in ipairs(slots) do
        order[i] = i
    end
    table.insert(order, to, table.remove(order, from))
    local edits = {}
    for i, was in ipairs(order) do
        if was ~= i then
            edits[#edits + 1] = replace(slots[i].s, slots[i].e, sub(text, slots[was].s, slots[was].e))
        end
    end
    return edits
end

---------------------------------------------------------------- conditions and target

-- Both can't be true, or say the same: the new one takes the old one's place.
local OPPOSITE = { help = "harm", harm = "help" }

local function sameTest(old, new)
    local args = {}
    for i, a in ipairs(old.args) do
        args[i] = a.text
    end
    return old.canonical == new.name and table.concat(args, "/") == (new.arg or "")
end

-- id: a bracket, or an option or command for its first bracket (opened when there is none).
-- condition: { name, arg?, negated? } with the canonical name, as in Conditionals.lua.
function Edits.addCondition(result, id, condition)
    local at, reason = groupAt(result, id)
    if not at then
        return nil, reason
    end
    local text = conditionText(condition)
    if not at.group then
        return openGroup(at, "[" .. text .. "]")
    end
    for _, old in ipairs(at.group.conditions) do
        if sameTest(old, condition) then
            if old.negated == (condition.negated == true) then
                return {}
            end
            return { replace(old.s, old.e, text) }
        elseif not old.negated and not condition.negated and old.canonical == OPPOSITE[condition.name]
            and old.canonical then
            return { replace(old.s, old.e, text) }
        end
    end
    local items = itemsOf(at.group)
    if #items == 0 then
        return { insert(at.group.spans.lbracket.e + 1, text) }
    end
    return { insert(items[#items].e + 1, "," .. text) }
end

function Edits.removeCondition(result, id)
    local at, reason = find(result, id)
    if not at or not at.condition then
        return nil, reason or "notThere"
    end
    return dropItems(at, { [at.condition] = true })
end

-- negated: true for "no…". Everything else keeps the player's spelling.
function Edits.negate(result, id, negated)
    local at, reason = find(result, id)
    local c = at and at.condition
    if not c then
        return nil, reason or "notThere"
    elseif c.negated == negated then
        return {}
    elseif negated then
        return { insert(c.s, "no") }
    end
    return { replace(c.spans.no.s, c.spans.no.e, "") }
end

-- id as in addCondition. unit: "focus", or nil for no Target override.
function Edits.setTarget(result, id, unit)
    local at, reason = groupAt(result, id)
    if not at then
        return nil, reason
    end
    local group = at.group
    if unit == nil then
        if not group or #group.targets == 0 then
            return {}
        end
        local dropped = {}
        for _, t in ipairs(group.targets) do
            dropped[t] = true
        end
        return dropItems(at, dropped)
    end
    unit = unitText(unit)
    if not unit then
        return nil, "badText"
    elseif not group then
        return openGroup(at, "[@" .. unit .. "]")
    elseif group.target then
        local span = group.target.spans.unit
        if span then
            return { replace(span.s, span.e, unit) }
        end
        return { replace(group.target.s, group.target.e, "@" .. unit) }
    end
    return { insert(group.spans.lbracket.e + 1, "@" .. unit .. (#group.conditions > 0 and "," or "")) }
end

---------------------------------------------------------------- the spell or item

-- id: an option, or a command that has none yet. name: literal, as the macro should have it.
function Edits.setAction(result, id, name)
    local at, reason = find(result, id)
    if not at then
        return nil, reason
    elseif at.group or not at.cmd or (not at.clause and at.cmd.clauses and #at.cmd.clauses > 0) then
        return nil, "notThere"
    end
    name = spellText(name)
    if at.cmd.mode == "list" then
        if at.clause and #Edits.stepRuns(at.clause.action) > 0 then
            return nil, "sequence"
        end
        return Edits.addStep(result, id, name)
    elseif not name then
        return nil, "badText"
    elseif not at.clause then
        return fillCommand(at, name)
    end
    local clause = at.clause
    local action = clause.action
    if action.e >= action.s then
        return { replace(action.s, action.e, name) }
    end
    local spaced = #clause.groups > 0 or at.index > 1
    return { insert(action.s, (spaced and " " or "") .. name) }
end

---------------------------------------------------------------- the steps of a sequence

-- Equal neighbours are one run, "Frostbolt x3": { first, last, text, steps = { Action, ... } }, first and last
-- being step numbers. Empty steps are in none: the game skips them.
function Edits.stepRuns(sequence)
    local runs = {}
    for i, step in ipairs(sequence.steps) do
        local last = runs[#runs]
        if step.kind ~= "empty" and last and last.text == step.text then
            last.last, last.steps[#last.steps + 1] = i, step
        elseif step.kind ~= "empty" then
            runs[#runs + 1] = { first = i, last = i, text = step.text, steps = { step } }
        end
    end
    return runs
end

-- id: a sequence ("1.1.seq"), one of its steps, or its option. Returns the sequence's place as find() does, its
-- runs, and the number of the run the step is in (nil when the id names no step).
local function sequenceAt(result, id)
    local clause, step = tostring(id):match("^(%d+%.%d+)%.seq%.?(%d*)$")
    local at, reason = find(result, clause or id)
    if not at or not at.clause or at.group or at.clause.action.type ~= "sequence" then
        return nil, reason or "notThere"
    end
    local runs, number = Edits.stepRuns(at.clause.action), tonumber(step)
    for i, run in ipairs(runs) do
        if number and number >= run.first and number <= run.last then
            return at, runs, i
        end
    end
    if number then
        return nil, "notThere"
    end
    return at, runs
end

-- A comma would make two steps of it, and reset= something else.
local function stepText(name)
    name = plain(name, "[;,%[%]\r\n]")
    return name and not name:lower():find("^reset=") and name or nil
end

-- A new last step. id: the sequence, its option, or a command that has nothing yet. The edits' step field
-- is the new step's number.
function Edits.addStep(result, id, name)
    name = stepText(name)
    if not name then
        return nil, "badText"
    end
    local command = find(result, id)
    if command and not command.clause and command.cmd and command.cmd.mode == "list"
        and #(command.cmd.clauses or {}) == 0 then
        local edits = fillCommand(command, name)
        edits.step = 1
        return edits
    end
    local at, reason = sequenceAt(result, id)
    if not at then
        return nil, reason
    end
    local sequence = at.clause.action
    local count = #sequence.steps
    local last = sequence.steps[count]
    if last.kind ~= "empty" then
        return { insert(last.e + 1, ", " .. name), step = count + 1 }
    end
    local spaced = count > 1 or sequence.reset or #at.clause.groups > 0 or at.index > 1
    return { insert(last.s, (spaced and " " or "") .. name), step = count }
end

-- Another spell or item for a step and its equal neighbours.
function Edits.setStep(result, id, name)
    local at, runs, i = sequenceAt(result, id)
    name = stepText(name)
    if not i then
        return nil, at and "notThere" or runs
    elseif not name then
        return nil, "badText"
    end
    local edits = {}
    for _, step in ipairs(runs[i].steps) do
        edits[#edits + 1] = replace(step.s, step.e, name)
    end
    return edits
end

-- How many times in a row the step is there.
function Edits.repeatStep(result, id, times)
    local at, runs, i = sequenceAt(result, id)
    if not i or times < 1 then
        return nil, at and "notThere" or runs
    end
    local steps = runs[i].steps
    if times > #steps then
        return { insert(steps[#steps].e + 1, (", " .. runs[i].text):rep(times - #steps)) }
    elseif times < #steps then
        return { replace(steps[times].e + 1, steps[#steps].e, "") }
    end
    return {}
end

-- With its equal neighbours.
function Edits.removeStep(result, id)
    local at, runs, i = sequenceAt(result, id)
    if not i then
        return nil, at and "notThere" or runs
    elseif #runs == 1 then
        return nil, "lastStep"
    end
    local steps = runs[i].steps
    if i == #runs then
        local before = runs[i - 1].steps
        return { replace(before[#before].e + 1, steps[#steps].e, "") }
    end
    return { replace(steps[1].s, runs[i + 1].steps[1].s - 1, "") }
end

-- to: the number of the run whose place it gets. Equal neighbours move together. The edits' step field is the
-- step's new number.
function Edits.moveStep(result, id, to)
    local at, runs, i = sequenceAt(result, id)
    if not i or not runs[to] then
        return nil, at and "notThere" or runs
    end
    local slots, order = {}, {}
    for k, run in ipairs(runs) do
        slots[k], order[k] = { s = run.steps[1].s, e = run.steps[#run.steps].e }, run
    end
    local edits = reorder(textOf(result), slots, i, to)
    table.insert(order, to, table.remove(order, i))
    edits.step = runs[1].first
    for k = 1, to - 1 do
        edits.step = edits.step + order[k].last - order[k].first + runs[k + 1].first - runs[k].last
    end
    return edits
end

-- When the sequence starts over: "5/target", or nil for never.
function Edits.setReset(result, id, value)
    local at, runs = sequenceAt(result, id)
    if not at then
        return nil, runs
    elseif value and (value == "" or value:find("[%s;%[%]]")) then
        return nil, "badText"
    end
    local sequence = at.clause.action
    local key, old, first = sequence.spans.resetKey, sequence.spans.resetValue, sequence.steps[1]
    if not key then
        return value and { insert(first.s, "reset=" .. value .. " ") } or {}
    elseif value then
        return { replace(key.s, (old or key).e, "reset=" .. value) }
    end
    return { replace(key.s, first.s - 1, "") }
end

---------------------------------------------------------------- options (Clauses)

function Edits.alwaysMatches(clause)
    for _, g in ipairs(clause.groups) do
        local always = true
        for _, c in ipairs(g.conditions) do -- the game ignores one it doesn't know
            always = always and not c.known and not c.negated
        end
        if always then
            return true
        end
    end
    return #clause.groups == 0
end

-- option: { conditions, unit?, name? }. Goes above the first option that always matches, or at the end.
function Edits.addOption(result, id, option)
    local at, reason = find(result, id)
    if not at or at.clause or not at.cmd then
        return nil, reason or "notThere"
    elseif #(option.conditions or {}) == 0 then
        return nil, "needsCondition"
    end
    local text, why = optionText(option)
    if not text then
        return nil, why
    end
    local clauses = at.cmd.clauses or {}
    if #clauses == 0 then
        return fillCommand(at, text)
    end
    for i, c in ipairs(clauses) do
        if c.e < c.s then -- nothing between two semicolons, or after the last one
            return { insert(c.s, (i > 1 and " " or "") .. text) }
        elseif Edits.alwaysMatches(c) then
            return { insert(c.s, text .. "; ") }
        end
    end
    return { insert(clauses[#clauses].e + 1, "; " .. text) }
end

function Edits.removeOption(result, id)
    local at, reason = find(result, id)
    if not at or not at.clause or at.group then
        return nil, reason or "notThere"
    end
    local clauses, i = at.cmd.clauses, at.index
    if #clauses == 1 then
        return Edits.removeLine(result, tostring(at.n))
    elseif i == #clauses then
        return { replace(clauses[i - 1].e + 1, clauses[i].e, "") }
    end
    return { replace(clauses[i].s, clauses[i + 1].s - 1, "") }
end

-- to: the place it gets among the command's options.
function Edits.moveOption(result, id, to)
    local at, reason = find(result, id)
    if not at or not at.clause or at.group or not at.cmd.clauses[to] then
        return nil, reason or "notThere"
    end
    return reorder(textOf(result), at.cmd.clauses, at.index, to)
end

-- Another bracket for the option: either one is enough. group: { conditions?, unit? }.
function Edits.addGroup(result, id, group)
    local at, reason = find(result, id)
    if not at or not at.clause or at.group then
        return nil, reason or "notThere"
    end
    local groups, text = at.clause.groups, groupText(group)
    if #groups == 0 then
        return nil, "always"
    elseif not text then
        return nil, "badText"
    end
    return { insert(groups[#groups].e + 1, text ~= "" and text or "[]") }
end

function Edits.removeGroup(result, id)
    local at, reason = find(result, id)
    if not at or not at.group or at.condition then
        return nil, reason or "notThere"
    end
    return dropGroup(at)
end

---------------------------------------------------------------- lines

local function isTooltip(line)
    local cmd = line.kind == "meta" and line.command.cmd
    return cmd == "showtooltip" or cmd == "show"
end

-- Commands and chat. Meta and empty lines keep their place.
local function movable(line)
    return line.kind == "command" or line.kind == "chat"
end

-- word: "/cast". option (optional): { conditions?, unit?, name? }. An empty macro also gets its tooltip.
function Edits.addCommand(result, word, option)
    local text, reason = optionText(option or {})
    if not text then
        return nil, reason
    end
    text = word .. (text ~= "" and " " or "") .. text
    local all, empty = textOf(result), true
    for _, line in ipairs(result.lines) do
        empty = empty and line.kind == "empty"
    end
    if empty then
        return { replace(1, #all, "#showtooltip\n" .. text) }
    end
    return { insert(#all + 1, (all:find("[\r\n]$") and "" or "\n") .. text) }
end

function Edits.removeLine(result, id)
    local at, reason = find(result, id)
    if not at or tostring(id) ~= tostring(at.n) then
        return nil, reason or "notThere"
    end
    local lines, last = result.lines, true
    for i, line in ipairs(lines) do
        last = last and (i == at.n or line.kind == "empty" or isTooltip(line))
    end
    if last and movable(at.line) then
        return { replace(1, #textOf(result), "") } -- a tooltip for nothing
    end
    local newline = at.line.spans.newline
    if newline then
        return { replace(at.line.s, newline.e, "") }
    end
    local before = lines[at.n - 1]
    return { replace(before and before.spans.newline.s or at.line.s, at.line.e, "") }
end

-- to: the number of the line whose place it gets.
function Edits.moveLine(result, id, to)
    local at, reason = find(result, id)
    if not at or tostring(id) ~= tostring(at.n) then
        return nil, reason or "notThere"
    end
    local slots, from, target = {}, nil, nil
    for i, line in ipairs(result.lines) do
        if movable(line) then
            slots[#slots + 1] = line
            from = i == at.n and #slots or from
            target = i == to and #slots or target
        end
    end
    if not from or not target then
        return nil, "notThere"
    end
    return reorder(textOf(result), slots, from, target)
end

-- Turns #showtooltip on, or takes every #showtooltip and #show line away.
function Edits.setTooltip(result, on)
    local edits, kept = {}, nil
    for _, line in ipairs(result.lines) do
        if not isTooltip(line) then
            kept = line
        elseif on then
            return {}
        else
            local newline = line.spans.newline
            if newline then
                edits[#edits + 1] = replace(line.s, newline.e, "")
            else -- the last line: the break before it goes
                edits[#edits + 1] = replace(kept and kept.e + 1 or line.s, line.e, "")
            end
        end
    end
    if on then
        return { insert(1, "#showtooltip" .. (#result.lines > 0 and "\n" or "")) }
    end
    return edits
end
