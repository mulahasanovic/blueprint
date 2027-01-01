-- What the edit panel shows for a block (#69), as data: no frames here.
--
-- The id is a node's, or that of a "+" button: "+command", "+option.<line>", "+or.<bracket>" or
-- "+step.<sequence>".
-- Content.of returns { id, title, items, search?, enter?, pick?, asksSpell? } or nil when there is no such
-- place. search: the hint of a search box on top; enter: the action Enter does in it; pick(entry): the action
-- for a Shift-clicked spell or item (Core/Lookups.lua), nil when it can't go here; asksSpell: no pick, but a
-- spell's name can be typed. An item is one of
--   { kind = "heading", text }
--   { kind = "text", text, colour? }            colour: a Theme name
--   { kind = "row", text?, buttons, remove }    a condition: its two opposites, and the action of its x
--   { kind = "choices", buttons }               small buttons, as many on a line as fit
--   { kind = "buttons", buttons }               ordinary buttons
--   { kind = "spell", text, icon?, on, action } a line of the spell list
-- A button is { text, on?, disabled?, action }, and an action one of
--   { edit, id, value }   a function of Macro/Edits.lua and what to call it with
--   { pick = true }       show the conditions to add
--   { code = caret }      go to the code
--   { conditions = true } show the conditions instead of the spells
--   { draft, naming? }    the new option so far, and whether to ask for its spell
--   { command = word }    ask for the new command's spell or name
--   { ask, draft? }       ask for the value of this choice of Choices.CONDITIONS
--   { advanced = true }   switch to Advanced
--   { shorten = true }    open the Shorten preview
--   { open = id }         show another place's panel
--   { seconds = true }    ask after how many seconds a sequence starts over
local _, ns = ...
ns.UI = ns.UI or {}
local UI = ns.UI

local Content = {}
UI.EditContent = Content

-- "2.1.g1.c2" → line, clause, group and the rest of the id.
local function locate(doc, id)
    local n, rest = tostring(id):match("^(%d+)(.*)$")
    local line = n and doc.result.lines[tonumber(n)]
    if not line then
        return nil
    end
    local c, inner = rest:match("^%.(%d+)(.*)$")
    local clause = c and line.command and line.command.clauses and line.command.clauses[tonumber(c)]
    if c and not clause then
        return { line = line }
    end
    local g = inner and inner:match("^%.g(%d+)")
    return { line = line, clause = clause, group = g and clause.groups[tonumber(g)], inner = inner }
end

-- Can the graph change this line? The rest (chat, scripts, broken commands, # lines) is left to the code.
local function editable(line)
    local cmd = line.command
    return line.kind == "command" and not cmd.inert and cmd.mode ~= "raw" and not line.spans.indent
end

local function phrases(doc)
    if doc.phrasesFor ~= doc.report then -- one set per check of the macro, not one per block
        doc.phrases, doc.phrasesFor = ns.Macro.Explainer.phrases(doc.result, doc.report, ns.L), doc.report
    end
    return doc.phrases
end

local function coloured(segments)
    local Theme, out = UI.Theme, {}
    for i, s in ipairs(segments) do
        local text = UI.ExplainText.escape(s.text)
        local name = Theme.COLOURS[s.kind] and s.kind or "code"
        out[i] = s.kind == "text" and text or "|c" .. Theme.hex(name) .. text .. "|r"
    end
    return table.concat(out)
end

local function capital(text)
    return (text:gsub("^%l", string.upper))
end

---------------------------------------------------------------- pieces

local function conditionRow(P, c, target)
    local L = ns.L
    local choice = UI.EditChoices.find(c)
    local row = { kind = "row", buttons = {}, remove = { edit = "removeCondition", id = c.id } }
    if not c.known then
        row.text = coloured(P.condition(c, target, target ~= nil))
        return row
    end
    if not choice then -- its sentence, as if it weren't negated
        local positive = setmetatable({ negated = false }, { __index = c })
        row.text = coloured(P.condition(positive, target, target ~= nil))
    end
    local yes = choice and L["EDIT_COND_" .. choice.key] or L.UI_YES
    local no = choice and L["EDIT_COND_NO_" .. choice.key] or L.UI_NO
    row.buttons[1] = { text = yes, on = not c.negated, action = { edit = "negate", id = c.id, value = false } }
    row.buttons[2] = { text = no, on = c.negated, action = { edit = "negate", id = c.id, value = true } }
    return row
end

local HEADINGS = { keys = "EDIT_GROUP_KEYS", target = "EDIT_GROUP_TARGET", you = "EDIT_GROUP_YOU",
    bars = "EDIT_GROUP_BARS" }

-- In Simple, the way to everything else.
local function more(items, state)
    if not state.advanced then
        items[#items + 1] = { kind = "buttons", buttons = { { text = ns.L.EDIT_MORE, action = { advanced = true } } } }
    end
end

-- The conditions that can be added, by group, without those in have. act(choice) → a button's action.
-- One that needs a value asks for it first; draft: the new option it's for, if any.
local function addChoices(items, have, state, act, draft)
    local L, offered = ns.L, UI.EditChoices.conditions()
    for _, name in ipairs(UI.EditChoices.GROUPS) do
        local buttons = {}
        for _, choice in ipairs(offered) do
            local here = choice.group == name and (choice.simple or state.advanced)
            if here and choice.ask then
                buttons[#buttons + 1] = { text = L["EDIT_ASK_" .. choice.name],
                    action = { ask = choice, draft = draft } }
            elseif here and not have[choice] then
                buttons[#buttons + 1] = { text = L[(choice.negated and "EDIT_COND_NO_" or "EDIT_COND_") .. choice.key],
                    action = act(choice) }
            end
        end
        if #buttons > 0 then
            items[#items + 1] = { kind = "heading", text = L[HEADINGS[name]] }
            items[#items + 1] = { kind = "choices", buttons = buttons }
        end
    end
    more(items, state)
end

-- Who it's cast on. target: the Target override now, or nil. act(unit or nil) → a button's action.
local function unitChoices(P, target, state, act)
    local now = target and target.unit ~= "" and target.unit:lower() or "target"
    local buttons, found = {}, false
    local function add(unit, shown)
        buttons[#buttons + 1] = { text = UI.ExplainText.escape(capital(P.unit({ unit = shown }).text)),
            on = unit == now, action = act(unit ~= "target" and unit or nil) }
        found = found or unit == now
    end
    for _, unit in ipairs(state.advanced and UI.EditChoices.UNITS or UI.EditChoices.SIMPLE_UNITS) do
        add(unit, unit)
    end
    if not found then
        add(now, target.unit)
        buttons[#buttons].action = act(target.unit)
    end
    return { kind = "choices", buttons = buttons }
end

-- "That would make 270 characters" on top, with a way to make room if there is one.
local function refusal(items, doc, count)
    local L = ns.L
    local saved = doc.count - UI.ProblemText.shortened(doc).after
    local helps = count - saved <= doc.limit
    table.insert(items, 1, { kind = "text", colour = "warning",
        text = (helps and L.EDIT_TOO_LONG_SHORTEN or L.EDIT_TOO_LONG):format(count, doc.limit) })
    if helps then
        table.insert(items, 2, { kind = "buttons",
            buttons = { { text = L.UI_SHORTEN, action = { shorten = true } } } })
    end
end

-- A step's run (Edits.stepRuns) and its number, from a step's id; a sequence's own id gives only the runs.
local function stepOf(at)
    local number = tonumber(at.inner:match("^%.seq%.(%d+)$"))
    local runs = ns.Macro.Edits.stepRuns(at.clause.action)
    for i, run in ipairs(runs) do
        if number and number >= run.first and number <= run.last then
            return runs, run, i
        end
    end
    return runs
end

local function isSequence(clause)
    return clause ~= nil and clause.action.type == "sequence"
end

local function isStep(at)
    return isSequence(at.clause) and at.inner:find("^%.seq%.%d+$") ~= nil
end

-- What Up, Down and dragging do with the block of a node, or with a step: { edit = "moveOption" | "moveLine" |
-- "moveStep", id, place (where it is), places (where it can be, in order) }, or nil when it has nowhere to go. A
-- command's only option moves with its line; the order of a random list says nothing, so its steps stay.
function Content.moves(doc, id)
    local at = locate(doc, id)
    if not at then
        return nil
    end
    local out = { places = {} }
    if isStep(at) then
        local runs, run, i = stepOf(at)
        if not run or #runs < 2 or not editable(at.line) or phrases(doc).isRandom(at.line.command) then
            return nil
        end
        for k in ipairs(runs) do
            out.places[k] = k
        end
        out.edit, out.id, out.place = "moveStep", id, i
        return out
    end
    local options = ns.Model.Graph.options(phrases(doc), at.line.command)
    if at.clause and #options > 1 then
        out.edit, out.id, out.place = "moveOption", at.clause.id, tonumber(at.clause.id:match("%d+$"))
        for i, clause in ipairs(options) do
            out.places[i] = tonumber(clause.id:match("%d+$"))
        end
    else
        for i, line in ipairs(doc.result.lines) do
            if line.kind == "command" or line.kind == "chat" then
                out.places[#out.places + 1] = i
                if line == at.line then
                    out.edit, out.id, out.place = "moveLine", line.id, i
                end
            end
        end
    end
    return out.place and #out.places > 1 and out or nil
end

-- Up and Down, or nothing when it has nowhere to go.
local function upDown(moves)
    if not moves then
        return {}
    end
    local L, before, after = ns.L, nil, nil
    for i, place in ipairs(moves.places) do
        if place == moves.place then
            before, after = moves.places[i - 1], moves.places[i + 1]
        end
    end
    return {
        { text = L.EDIT_UP, disabled = not before, action = { edit = moves.edit, id = moves.id, value = before } },
        { text = L.EDIT_DOWN, disabled = not after, action = { edit = moves.edit, id = moves.id, value = after } },
    }
end

-- Up, Down and Delete, for an option or for the whole line when it has only one.
local function foot(doc, at)
    local L, line = ns.L, at.line
    local moves = Content.moves(doc, (at.clause or line).id)
    local buttons = upDown(moves)
    if moves and moves.edit == "moveOption" then
        buttons[3] = { text = L.EDIT_DELETE_OPTION, action = { edit = "removeOption", id = at.clause.id } }
    else
        buttons[#buttons + 1] = { text = editable(line) and L.EDIT_DELETE_COMMAND or L.EDIT_DELETE_LINE,
            action = { edit = "removeLine", id = line.id } }
    end
    if at.group and #at.clause.groups > 1 then
        buttons[#buttons + 1] = { text = L.EDIT_DELETE_OR, action = { edit = "removeGroup", id = at.group.id } }
    end
    return { kind = "buttons", buttons = buttons }
end

---------------------------------------------------------------- the panels

local PICK = { spell = { "EDIT_PICK_SPELL", "EDIT_SEARCH_SPELL" }, item = { "EDIT_PICK_ITEM", "EDIT_TYPE_ITEM" },
    name = { "EDIT_PICK_NAME", "EDIT_TYPE_NAME" }, number = { "EDIT_PICK_NUMBER", "EDIT_TYPE_NUMBER" },
    slot = { "EDIT_PICK_SLOT", "EDIT_LIKE_slot" }, pages = { "EDIT_PICK_PAGES", "EDIT_LIKE_pages" },
    marker = { "EDIT_PICK_MARKER", "EDIT_LIKE_marker" }, clear = { "EDIT_PICK_CLEAR", "EDIT_LIKE_clear" } }

-- What can be picked for an option's action: a kind of Choices.TAKES, or nil for nothing.
local function takes(cmd, clause)
    local action = clause and clause.action
    return UI.EditChoices.TAKES[cmd.cmd] or (action and action.kind ~= "empty" and "name") or nil
end

-- What's wrong with a typed step, or nil.
local function wrongStep(typed)
    return (typed:find("[,;%[%]]") or typed:lower():find("^reset=")) and ns.L.EDIT_BAD_STEP or nil
end

-- Can this command take the spell or item? /cast, /use and sequences take both, but a step's name has no comma.
local SEQUENCES = { castsequence = true, castrandom = true }

local function accepts(word, entry)
    local what = UI.EditChoices.TAKES[word]
    if SEQUENCES[word] then
        return wrongStep(entry.name) == nil
    elseif word == "cast" or word == "use" then
        return true
    elseif entry.command == "/cast" then
        return what == "spell"
    end
    return what == "item"
end

-- What's wrong with a name or value typed for a command, or nil.
local function wrongFor(what, typed)
    local L, forms = ns.L, UI.EditChoices.FORMS[what]
    for _, form in ipairs(forms or {}) do
        if typed:find(form) and not typed:find("[;%[%]]") then
            return nil
        end
    end
    if forms then
        return L.EDIT_BAD_FORM:format(L["EDIT_LIKE_" .. what])
    end
    return typed:find("[;%[%]]") and L.EDIT_BAD_NAME or nil
end

-- The side an option is for: "friend" when its brackets ask for [help], "enemy" for [harm], nil for both or
-- neither. A bracket that asks for nothing, such as [@player], doesn't count. They're lists of { name, negated }.
local SIDES = { help = "friend", harm = "enemy" }

local function sideOf(brackets)
    local side
    for _, conditions in ipairs(brackets) do
        for _, c in ipairs(conditions) do
            local asks = not c.negated and SIDES[c.canonical or c.name] or nil
            if asks and side and side ~= asks then
                return nil
            end
            side = side or asks
        end
    end
    return side
end

local function sideOfClause(clause)
    local brackets = {}
    for i, g in ipairs(clause and clause.groups or {}) do
        brackets[i] = g.conditions
    end
    return sideOf(brackets)
end

-- The spell list and what's typed above it. what: as in Choices.TAKES; now: the name it has; act(name)
-- → the action to pick it; first: items above the list, while nothing is typed; wrong, optional: says what's
-- wrong with what was typed, or nil (wrongFor does it otherwise); side: the one the option is for, whose spells
-- come first.
local function picker(id, what, now, state, act, first, wrong, side)
    local L, items, enter = ns.L, {}, nil
    local typed = (state.query or ""):match("^%s*(.-)%s*$")
    local passives = state.asking and state.asking.name == "known" -- "you know" is often about a passive one
    local function add(name, text, icon)
        local action = act(name)
        items[#items + 1] = { kind = "spell", text = text, icon = icon, on = name == now, action = action }
        enter = enter or (typed ~= "" and action) or nil
    end
    if typed == "" then
        for _, item in ipairs(first) do
            items[#items + 1] = item
        end
    end
    local problem
    if typed ~= "" and wrong then
        problem = wrong(typed)
    elseif typed ~= "" then
        problem = wrongFor(what, typed)
    end
    if problem then
        items[#items + 1] = { kind = "text", colour = "warning", text = problem }
    else
        local known = false
        local function rank(spell) return spell.side == side and 0 or spell.side and 2 or 1 end
        local spells = what == "spell" and UI.Search.filter(state.spells or {}, typed, side and rank) or {}
        for _, spell in ipairs(spells) do
            if not spell.passive or passives then
                known = known or spell.name:lower() == typed:lower()
                add(spell.name, UI.ExplainText.escape(spell.name) .. UI.ExplainText.side(spell.side), spell.icon)
            end
        end
        if typed ~= "" and not known then
            add(typed, L.EDIT_USE_TYPED:format(UI.ExplainText.escape(typed)))
        end
    end
    return { id = id, title = L[PICK[what][1]], search = L[PICK[what][2]], enter = enter, items = items }
end

-- The value of a condition that needs one. act(condition) → the action that adds it; back: the action to
-- leave it.
local function asker(id, state, act, back)
    local L, choice = ns.L, state.asking
    local content = picker(id, choice.ask, nil, state, function(value)
        return act({ key = choice.key, name = choice.name, arg = value })
    end, { { kind = "buttons", buttons = { { text = L.EDIT_BACK, action = back } } } }, function(typed)
        local slash = typed:find("^/") or typed:find("/$") or typed:find("//", 1, true) -- nothing before or after it
        if choice.ask == "number" and (slash or typed:find("[^%d/]")) then
            return L.EDIT_BAD_NUMBER
        end
        return (slash or typed:find("[;,%[%]]")) and L.EDIT_BAD_VALUE or nil
    end)
    content.title = L["EDIT_ASK_" .. choice.name]
    content.asksSpell = choice.ask == "spell"
    return content
end

-- The conditions and target of a bracket, or of an option or command that has none yet.
local function conditions(doc, at, id, state)
    local L, P, items = ns.L, phrases(doc), {}
    local cmd, group = at.line.command, at.group
    local list = group and group.conditions or {}
    if state.asking then
        return asker(id, state, function(c) return { edit = "addCondition", id = id, value = c } end, { pick = true })
    end
    for _, c in ipairs(list) do
        items[#items + 1] = conditionRow(P, c, group.target)
    end
    if state.picking then
        local have = {}
        for _, c in ipairs(list) do
            have[UI.EditChoices.find(c) or c] = true
        end
        addChoices(items, have, state, function(choice) return { edit = "addCondition", id = id, value = choice } end)
    else
        items[#items + 1] = { kind = "buttons",
            buttons = { { text = L.EDIT_ADD_CONDITION, action = { pick = true } } } }
        local aimed = P.aim(cmd, at.clause or P.emptyClause())
        if aimed or takes(cmd, at.clause) or UI.EditChoices.AIMED[cmd.cmd] or #list > 0 or (group and group.target) then
            items[#items + 1] = { kind = "heading", text = aimed and L.EDIT_ON_WHOM or L.EDIT_WHO_CHECKED }
            items[#items + 1] = unitChoices(P, group and group.target, state,
                function(unit) return { edit = "setTarget", id = id, value = unit } end)
        end
        items[#items + 1] = foot(doc, at)
    end
    local title = L.EDIT_WHEN_ALL
    if #list == 1 then
        title = L.EDIT_WHEN_ONE
    elseif #list == 0 then
        local first = not at.clause or (at.clause == cmd.clauses[1] and (not group or group == at.clause.groups[1]))
        title = first and L.GRAPH_ALWAYS or L.GRAPH_OTHERWISE
    end
    return { id = id, title = title, items = items }
end

-- Another spell for an option or command that's there. hidden: the graph has no block for the conditions.
local function actionPicker(doc, at, state, hidden)
    local id, clause = (at.clause or at.line.command).id, at.clause
    local first = { foot(doc, at) }
    if hidden then
        table.insert(first, 1, { kind = "buttons",
            buttons = { { text = ns.L.EDIT_CONDITIONS, action = { conditions = true } } } })
    end
    local function set(name) return { edit = "setAction", id = id, value = name } end
    local content = picker(id, takes(at.line.command, clause), clause and clause.action.name, state, set, first,
        at.line.command.mode == "list" and wrongStep or nil, sideOfClause(clause))
    content.pick = function(entry) return accepts(at.line.command.cmd, entry) and set(entry.name) or nil end
    return content
end

---------------------------------------------------------------- sequences

-- Picks a spell for a step. edit: "setStep" or "addStep"; first: items above the list.
local function stepPicker(at, id, target, edit, now, state, first)
    local word = at.line.command.cmd
    local function act(name) return { edit = edit, id = target, value = name } end
    local content = picker(id, UI.EditChoices.TAKES[word], now, state, act, first, wrongStep,
        sideOfClause(at.clause))
    content.pick = function(entry)
        return accepts(word, entry) and act(entry.name) or nil
    end
    return content
end

-- A step: another spell, how often it's there, its place.
local function step(doc, at, id, state)
    local L, runs, run = ns.L, stepOf(at)
    if not run then
        return nil
    end
    local random = phrases(doc).isRandom(at.line.command)
    local buttons = upDown(Content.moves(doc, id))
    if #runs > 1 then
        buttons[#buttons + 1] = { text = L.EDIT_DELETE_STEP, action = { edit = "removeStep", id = id } }
    end
    local times = {}
    for n = 1, math.max(UI.EditChoices.MOST_TIMES, #run.steps) do
        if n <= UI.EditChoices.MOST_TIMES or n == #run.steps then
            times[#times + 1] = { text = tostring(n), on = n == #run.steps,
                action = { edit = "repeatStep", id = id, value = n } }
        end
    end
    local first = { { kind = "heading", text = random and L.EDIT_STEP_TIMES_RANDOM or L.EDIT_STEP_TIMES },
        { kind = "choices", buttons = times } }
    if #buttons > 0 then
        table.insert(first, 1, { kind = "buttons", buttons = buttons })
    end
    local content = stepPicker(at, id, id, "setStep", run.steps[1].name, state, first)
    content.title = L.EDIT_CHANGE_STEP
    return content
end

-- "+ step": stays open, for the one after it.
local function newStep(doc, id, state)
    local target = id:match("^%+step%.(.+)$")
    local at = locate(doc, target)
    if not at or not at.clause or at.clause.action.type ~= "sequence" or not editable(at.line) then
        return nil
    end
    local content = stepPicker(at, id, target, "addStep", nil, state, {})
    content.title = ns.L.EDIT_NEW_STEP
    return content
end

-- The words of reset=, e.g. { "5", "target" }, and its seconds. The game takes any separator and any case, and only
-- the whole part of the first number.
local function resetWords(sequence)
    local words, seconds = {}, nil
    for word in (sequence.reset or ""):lower():gmatch("[%w.]+") do
        words[#words + 1] = word
        seconds = seconds or word:match("^%d+")
    end
    return words, seconds
end

-- reset= with one thing more or less. seconds take the place of the ones there are.
local function resetWith(words, word, seconds)
    local out, had = {}, false
    for _, w in ipairs(words) do
        if w == word or (seconds and w:match("^%d+") == seconds) then
            had = true
        elseif not (seconds and w:find("^%d")) then
            out[#out + 1] = w
        end
    end
    if not had then
        table.insert(out, seconds and 1 or #out + 1, word or seconds)
    end
    return #out > 0 and table.concat(out, "/") or nil
end

-- The sequence itself: when it starts over.
local function sequence(doc, at, id, state, hidden)
    local L, items, action = ns.L, {}, at.clause.action
    local words, seconds = resetWords(action)
    local function set(value) return { edit = "setReset", id = id, value = value } end
    if state.seconds then
        local content = picker(id, "number", seconds, state, function(typed)
            return set(typed == seconds and action.reset or resetWith(words, nil, typed))
        end, { { kind = "buttons", buttons = { { text = L.EDIT_BACK, action = { open = id } } } } }, function(typed)
            return not typed:find("^[1-9]%d*$") and L.EDIT_BAD_FORM:format("8") or nil
        end)
        content.title = L.EDIT_RESET_ASK
        return content
    end
    local random = phrases(doc).isRandom(at.line.command)
    local first = { { text = L.EDIT_STEP, action = { open = "+step." .. id } } }
    if hidden then
        first[2] = { text = L.EDIT_CONDITIONS, action = { conditions = true } }
    end
    items[1] = { kind = "buttons", buttons = first }
    if not random then
        local has, buttons, shown = {}, {}, false
        for _, word in ipairs(words) do
            has[word] = true
        end
        buttons[1] = { text = L.EDIT_RESET_never, on = #words == 0, action = set(nil) }
        for _, choice in ipairs(UI.EditChoices.RESETS) do
            local on = has[choice.word] or (choice.seconds ~= nil and choice.seconds == seconds)
            shown = shown or (choice.seconds ~= nil and on)
            if choice.simple or on or state.advanced then
                buttons[#buttons + 1] = { on = on or false, action = set(resetWith(words, choice.word, choice.seconds)),
                    text = choice.word and L["EDIT_RESET_" .. choice.word]
                        or L.EDIT_RESET_SECONDS:format(choice.seconds) }
            end
        end
        if seconds and not shown then
            buttons[#buttons + 1] = { text = L.EDIT_RESET_SECONDS:format(seconds), on = true,
                action = set(resetWith(words, nil, seconds)) }
        end
        buttons[#buttons + 1] = { text = L.EDIT_RESET_OTHER, action = { seconds = true } }
        items[2] = { kind = "heading", text = L.EDIT_RESET }
        items[3] = { kind = "choices", buttons = buttons }
        more(items, state)
    end
    items[#items + 1] = foot(doc, at)
    return { id = id, title = random and L.EDIT_STEPS_RANDOM or L.EDIT_STEPS, items = items,
        pick = function(entry) -- dropped on the heading: one more step
            return accepts(at.line.command.cmd, entry) and { edit = "addStep", id = id, value = entry.name } or nil
        end }
end

---------------------------------------------------------------- something new

-- A draft with some fields changed.
local function with(draft, changes)
    local out = { conditions = draft.conditions, unit = draft.unit, name = draft.name }
    for k, v in pairs(changes) do
        out[k] = v
    end
    return out
end

local function draftRow(draft, i)
    local L, c = ns.L, draft.conditions[i]
    local function change(negated) -- nil: take it out
        local list = { unpack(draft.conditions) }
        if negated == nil then
            table.remove(list, i)
        else
            list[i] = { key = c.key, name = c.name, arg = c.arg, negated = negated }
        end
        return { draft = with(draft, { conditions = list }) }
    end
    local function words(prefix)
        return (L[prefix .. c.key]:gsub("%%s", function() return UI.ExplainText.escape(c.arg) end))
    end
    return { kind = "row", remove = change(nil), buttons = {
        { text = words("EDIT_COND_"), on = not c.negated, action = change(false) },
        { text = words("EDIT_COND_NO_"), on = c.negated == true, action = change(true) },
    } }
end

local function draftWith(draft, choice)
    local list = {}
    local function sameTest(c)
        return c.name == choice.name and (c.arg or ""):lower() == (choice.arg or ""):lower()
    end
    for _, c in ipairs(draft.conditions) do
        local opposite = not c.negated and not choice.negated and UI.EditChoices.OPPOSITE[choice.key] == c.key
        if not opposite and not sameTest(c) then
            list[#list + 1] = c
        end
    end
    list[#list + 1] = choice
    return with(draft, { conditions = list })
end

local NEXT = { spell = "EDIT_NEXT_SPELL", item = "EDIT_NEXT_ITEM", name = "EDIT_NEXT_NAME",
    number = "EDIT_NEXT_NUMBER", marker = "EDIT_NEXT_NUMBER", clear = "EDIT_NEXT_NUMBER",
    slot = "EDIT_NEXT_VALUE", pages = "EDIT_NEXT_VALUE" }

-- The conditions and target of something new. done: the button that goes on, or nil while something's
-- missing; hint: what to say then.
local function draftContent(doc, id, at, state, title, done, hint)
    local L, P, draft = ns.L, phrases(doc), state.draft or { conditions = {} }
    local function add(choice) return { draft = draftWith(draft, choice) } end
    if state.asking then
        return asker(id, state, add, { draft = draft })
    end
    local items, have = {}, {}
    for i, c in ipairs(draft.conditions) do
        items[i] = draftRow(draft, i)
        have[UI.EditChoices.byKey(c.key)] = true
    end
    items[#items + 1] = done and { kind = "buttons", buttons = { done } } or { kind = "text", text = hint }
    addChoices(items, have, state, add, draft)
    local cmd = at.line.command
    items[#items + 1] = { kind = "heading",
        text = P.aim(cmd, at.clause or cmd.clauses[1]) and L.EDIT_ON_WHOM or L.EDIT_WHO_CHECKED }
    items[#items + 1] = unitChoices(P, draft.unit and { unit = draft.unit }, state, function(unit)
        return { draft = { conditions = draft.conditions, unit = unit, name = draft.name } }
    end)
    return { id = id, title = title, items = items }
end

-- "+ option": first when, then what. Nothing is written before both are there: half an option would always
-- match, and block the options below it.
local function newOption(doc, id, state)
    local L = ns.L
    local at = locate(doc, id:match("%d+"))
    if not at or not editable(at.line) then
        return nil
    end
    local cmd, draft = at.line.command, state.draft or { conditions = {} }
    local what = takes(cmd, cmd.clauses[1]) or "name"
    if state.naming then
        local function add(name) return { edit = "addOption", id = cmd.id, value = with(draft, { name = name }) } end
        local content = picker(id, what, nil, state, add,
            { { kind = "buttons", buttons = { { text = L.EDIT_CONDITIONS, action = { draft = draft } } } } }, nil,
            sideOf({ draft.conditions }))
        content.pick = function(entry) return accepts(cmd.cmd, entry) and add(entry.name) or nil end
        return content
    end
    local done
    if #draft.conditions > 0 then
        done = { text = L[NEXT[what]], action = { draft = draft, naming = true } }
        if draft.name or what == "name" and draft.unit and phrases(doc).aim(cmd, cmd.clauses[1]) == "names" then
            -- It was dropped here, or /target [@focus]: the unit is the name
            done = { text = L.EDIT_ADD_OPTION, action = { edit = "addOption", id = cmd.id, value = draft } }
        end
    end
    local title = draft.name and L.EDIT_NEW_OPTION_FOR:format(UI.ExplainText.escape(draft.name)) or L.EDIT_NEW_OPTION
    return draftContent(doc, id, at, state, title, done, L.EDIT_OPTION_HINT)
end

-- "+ or": another bracket for an option. Just a unit always matches, so that's only for the last option.
local function newOr(doc, id, state)
    local L, at = ns.L, locate(doc, id:match("^%+or%.(.+)$"))
    if not at or not at.group or not editable(at.line) then
        return nil
    end
    local draft = state.draft or { conditions = {} }
    local options = ns.Model.Graph.options(phrases(doc), at.line.command)
    local done
    if #draft.conditions > 0 or (draft.unit and at.clause == options[#options]) then
        done = { text = L.EDIT_ADD_OR, action = { edit = "addGroup", id = at.clause.id, value = draft } }
    end
    return draftContent(doc, id, at, state, L.EDIT_NEW_OR, done, L.EDIT_OPTION_HINT)
end

-- A command of its own for a spell or item.
local function addEntry(entry)
    return { edit = "addCommand", id = entry.command, value = { name = entry.name } }
end

-- "+ command", and the first spell of an empty macro.
local function newCommand(doc, id, state)
    local L = ns.L
    local word = state.command
    if word then
        local function add(name) return { edit = "addCommand", id = word, value = { name = name } } end
        local content = picker(id, UI.EditChoices.TAKES[word:sub(2)], nil, state, add, {})
        content.pick = function(entry) return accepts(word:sub(2), entry) and add(entry.name) or nil end
        return content
    end
    local items, matches = {}, UI.Search.matcher(state.advanced and state.query or nil)
    for _, c in ipairs(UI.EditChoices.commands()) do
        local needs = UI.EditChoices.TAKES[c.word:sub(2)]
        if (c.simple or state.advanced) and (not matches or matches(L[c.key]) or matches(c.word)) then
            items[#items + 1] = { kind = "spell", text = L[c.key], on = false,
                action = needs and { command = c.word } or { edit = "addCommand", id = c.word } }
        end
    end
    local enter = matches and items[1] and items[1].action or nil
    local tooltip = false
    for _, line in ipairs(doc.result.lines) do
        tooltip = tooltip or (line.kind == "meta" and (line.command.cmd == "showtooltip" or line.command.cmd == "show"))
    end
    if not tooltip and not matches then
        items[#items + 1] = { kind = "spell", text = L.EDIT_ADD_TOOLTIP, on = false,
            action = { edit = "setTooltip", id = true } }
    end
    more(items, state)
    return { id = id, title = L.EDIT_NEW_COMMAND, items = items, enter = enter, pick = addEntry,
        search = state.advanced and L.EDIT_SEARCH_COMMAND or nil }
end

-- What a block does, and the way to its code.
local function other(doc, at, id)
    local L, line, items = ns.L, at.line, {}
    local said = doc.explanation.lines[tonumber(tostring(id):match("^%d+"))]
    local title = L.GRAPH_HEAD_LINE
    if line.kind == "command" and editable(line) then
        title = at.clause and L.GRAPH_HEAD_THEN or L.GRAPH_HEAD_START
        if not at.clause then
            items[1] = { kind = "text", text = L.EDIT_COMMAND }
        end
    elseif said and said.summary then
        items[1] = { kind = "text", text = coloured(said.summary.segments) }
    end
    items[#items + 1] = { kind = "buttons", buttons = { { text = L.EDIT_IN_CODE, action = { code = line.e } } } }
    items[#items + 1] = foot(doc, at)
    return { id = id, title = title, items = items }
end

-- id: the block's node. state, all optional:
--   picking      the list to add a condition is open
--   refused      how many characters the last, refused change would have made
--   conditions   show the conditions where the spells would be
--   spells       your spells, from Lookups.spells(); query: what's typed in the search box
--   draft        a new option so far: { conditions, unit? }; naming: it's complete but for its spell
--   asking       the choice of Choices.CONDITIONS whose value is asked for
--   advanced     offer everything, not just the everyday things (#72)
--   command      the word of a new command that needs a spell or name
--   seconds      a sequence's seconds are asked for
local function existing(doc, id, state)
    local at = locate(doc, id)
    if not at then
        return nil
    end
    local content, hidden, only
    if editable(at.line) then
        hidden, only = ns.Model.Graph.hidesCheck(phrases(doc), at.line.command)
    end
    if not editable(at.line) then
        content = other(doc, at, id)
    elseif isStep(at) then
        content = step(doc, at, id, state)
    elseif at.inner == ".seq" and not (hidden and state.conditions) then
        content = sequence(doc, at, id, state, hidden)
    elseif at.group or (at.clause and at.inner == "") then
        content = conditions(doc, at, at.group and at.group.id or at.clause.id, state)
    elseif hidden then -- the other blocks stand in for it
        local onAction = at.inner == ".a"
        at.clause, at.group = only, only and only.groups[1]
        local what = takes(at.line.command, only)
        local empty = not only or only.action.kind == "empty"
        if empty then -- a spell or item is missing; a name isn't: /target [@focus] is whole without one
            onAction = what ~= "name"
        end
        if what and onAction and not state.conditions and not isSequence(only) then
            content = actionPicker(doc, at, state, true)
        else
            content = conditions(doc, at, (at.group or at.clause or at.line.command).id, state)
        end
    elseif at.inner == ".a" and takes(at.line.command, at.clause) and not isSequence(at.clause) then
        content = actionPicker(doc, at, state, false)
    else
        content = other(doc, at, id)
    end
    return content
end

function Content.of(doc, id, state)
    local make = id == "+command" and newCommand or id:match("^%+option") and newOption
        or id:match("^%+or") and newOr or id:match("^%+step") and newStep or existing
    local content = make(doc, id, state)
    if content and state.refused then
        refusal(content.items, doc, state.refused)
    end
    return content
end

-- What a spell or item dropped on a block or "+" button does (#83): an edit, the state to open the panel
-- with ({ draft }, for a new option), or nil where it can't go. entry: from Core/Lookups.lua.
function Content.dropped(doc, id, entry)
    if id == "+command" then
        return addEntry(entry)
    elseif id:find("^%+step%.") then
        local content = newStep(doc, id, {})
        return content and content.pick(entry) or nil
    end
    local at = locate(doc, id:match("^%+option%.(%d+)$") or id)
    if not at or not editable(at.line) or not accepts(at.line.command.cmd, entry) then
        return nil
    elseif id:sub(1, 1) == "+" then
        return { draft = { conditions = {}, name = entry.name } }
    end
    local content = existing(doc, id, {})
    return content and content.pick and content.pick(entry) or nil
end

-- The "+" buttons the graph should have ("+ or" in Advanced only, step: in a sequence), for Model/Layout.lua's plan.
function Content.adds(doc, advanced)
    local out, P = { command = true }, phrases(doc)
    for _, line in ipairs(doc.result.lines) do
        if editable(line) then
            local cmd = line.command
            local hidden, only = ns.Model.Graph.hidesCheck(P, cmd)
            local first = only or cmd.clauses[1]
            local filled = first ~= nil and (first.action.type == "action" and first.action.kind ~= "empty"
                or first.action.type == "sequence" and #ns.Macro.Edits.stepRuns(first.action) > 0)
            local group = first and first.groups[1]
            local named = group ~= nil and group.target ~= nil and P.aim(cmd, first) == "names" -- /target [@focus]
            local ors = advanced and not hidden and {} or nil
            for _, clause in ipairs(ors and ns.Model.Graph.options(P, cmd) or {}) do
                if #clause.groups > 0 and not ns.Macro.Edits.alwaysMatches(clause) then
                    ors[clause.groups[#clause.groups].id] = true
                end
            end
            out[line.id] = { ors = ors, step = cmd.mode == "list" or nil, condition = true, when = hidden,
                option = named or (filled and takes(cmd, first) ~= nil) }
        end
    end
    return out
end

-- The first of a step's equal neighbours: that one stays the same step when there are fewer of them.
local function firstOfRun(doc, id)
    local _, run = stepOf(locate(doc, id))
    return run and run.steps[1].id or id
end

-- The id to show after an action with edits on the panel for id, and whether the panel stays open.
function Content.next(doc, id, action, edits)
    local edit, to = action.edit, action.value
    if edit == "moveLine" then
        return (id:gsub("^%d+", to)), true
    elseif edit == "moveOption" then
        return (id:gsub("^(%d+%.)%d+", "%1" .. to)), true
    elseif edit == "moveStep" then
        return firstOfRun(doc, (id:gsub("%d+$", edits.step))), true
    elseif edit == "addStep" then -- from "+ step": the next one
        local stays = id:find("^%+step") ~= nil
        local at = locate(doc, action.id)
        return stays and id or (at.clause or at.line.command.clauses[1]).id .. ".seq." .. edits.step, stays
    elseif edit == "setStep" then
        return id, false
    elseif edit == "repeatStep" then
        return firstOfRun(doc, id), true
    elseif edit == "setReset" then
        return id, true
    elseif edit == "setAction" then
        local clause = locate(doc, Content.after(doc, id)).clause
        return clause.action.id, false
    elseif edit == "addCommand" then
        local line = doc.result.lines[#doc.result.lines]
        local clause = line.command.clauses and line.command.clauses[1]
        return clause and clause.action.id or line.command.id, false
    elseif edit == "addOption" then
        for _, clause in ipairs(locate(doc, action.id:match("^%d+")).line.command.clauses) do
            local made = clause.action.steps and clause.action.steps[1] or clause.action
            if clause.e >= edits[1].s and made.text == (to.name or "") then
                return to.name and clause.action.id or clause.groups[1].id, false
            end
        end
    elseif edit == "addGroup" then
        local groups = locate(doc, action.id).clause.groups
        return groups[#groups].id, false
    elseif edit:match("^remove") and edit ~= "removeCondition" or edit == "setTooltip" then
        return nil, false
    end
    return Content.after(doc, id), true
end

-- The id of the same bracket after a change, or what its option has now. nil: it's gone.
function Content.after(doc, id)
    local at = locate(doc, id)
    if not at or not at.line.command then
        return nil
    elseif at.group then
        return at.group.id
    end
    local clause = at.clause or (at.line.command.clauses or {})[1]
    if not clause then
        return at.line.command.id
    end
    return clause.groups[1] and clause.groups[1].id or clause.id
end
