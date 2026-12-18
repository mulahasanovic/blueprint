-- What the edit panel shows for a block (#69), as data: no frames here.
--
-- The id is a node's, or that of a "+" button: "+command" or "+option.<line>".
-- Content.of returns { id, title, items, search?, enter? } or nil when there is no such place. search: the
-- hint of a search box on top; enter: the action Enter does in it. An item is one of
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
--   { shorten = true }    open the Shorten preview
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
    return ns.Macro.Explainer.phrases(doc.result, doc.report, ns.L)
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

local HEADINGS = { keys = "EDIT_GROUP_KEYS", target = "EDIT_GROUP_TARGET", you = "EDIT_GROUP_YOU" }

-- The conditions that can be added, by group, without those in have. act(choice) → a button's action.
local function addChoices(items, have, act)
    local L = ns.L
    for _, name in ipairs(UI.EditChoices.GROUPS) do
        local buttons = {}
        for _, choice in ipairs(UI.EditChoices.CONDITIONS) do
            if choice.group == name and not have[choice] then
                buttons[#buttons + 1] = { text = L[(choice.negated and "EDIT_COND_NO_" or "EDIT_COND_") .. choice.key],
                    action = act(choice) }
            end
        end
        if #buttons > 0 then
            items[#items + 1] = { kind = "heading", text = L[HEADINGS[name]] }
            items[#items + 1] = { kind = "choices", buttons = buttons }
        end
    end
end

-- Who it's cast on. target: the Target override now, or nil. act(unit or nil) → a button's action.
local function unitChoices(P, target, act)
    local now = target and target.unit ~= "" and target.unit:lower() or "target"
    local buttons, found = {}, false
    local function add(unit, shown)
        buttons[#buttons + 1] = { text = UI.ExplainText.escape(capital(P.unit({ unit = shown }).text)),
            on = unit == now, action = act(unit ~= "target" and unit or nil) }
        found = found or unit == now
    end
    for _, unit in ipairs(UI.EditChoices.UNITS) do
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

-- The places a line can move to: the commands and chat lines before and after it.
local function neighbours(doc, line)
    local before, after, seen
    if line.kind == "command" or line.kind == "chat" then
        for i, l in ipairs(doc.result.lines) do
            if l == line then
                seen = true
            elseif l.kind == "command" or l.kind == "chat" then
                if not seen then
                    before = i
                else
                    after = after or i
                end
            end
        end
    end
    return before, after
end

-- Up, Down and Delete, for an option or for the whole line when it has only one.
local function foot(doc, at)
    local L, line = ns.L, at.line
    local buttons = {}
    local function move(text, edit, id, to)
        buttons[#buttons + 1] = { text = text, disabled = to == nil, action = { edit = edit, id = id, value = to } }
    end
    local options = ns.Model.Graph.options(phrases(doc), line.command)
    if at.clause and #options > 1 then
        local i = tonumber(at.clause.id:match("%d+$"))
        local last = tonumber(options[#options].id:match("%d+$"))
        move(L.EDIT_UP, "moveOption", at.clause.id, i > 1 and i - 1 or nil)
        move(L.EDIT_DOWN, "moveOption", at.clause.id, i < last and i + 1 or nil)
        buttons[3] = { text = L.EDIT_DELETE_OPTION, action = { edit = "removeOption", id = at.clause.id } }
    else
        local before, after = neighbours(doc, line)
        if before or after then
            move(L.EDIT_UP, "moveLine", line.id, before)
            move(L.EDIT_DOWN, "moveLine", line.id, after)
        end
        buttons[#buttons + 1] = { text = editable(line) and L.EDIT_DELETE_COMMAND or L.EDIT_DELETE_LINE,
            action = { edit = "removeLine", id = line.id } }
    end
    if at.group and #at.clause.groups > 1 then
        buttons[#buttons + 1] = { text = L.EDIT_DELETE_OR, action = { edit = "removeGroup", id = at.group.id } }
    end
    return { kind = "buttons", buttons = buttons }
end

---------------------------------------------------------------- the panels

-- The conditions and target of a bracket, or of an option or command that has none yet.
local function conditions(doc, at, id, state)
    local L, P, items = ns.L, phrases(doc), {}
    local cmd, group = at.line.command, at.group
    local list = group and group.conditions or {}
    for _, c in ipairs(list) do
        items[#items + 1] = conditionRow(P, c, group.target)
    end
    if state.picking then
        local have = {}
        for _, c in ipairs(list) do
            have[UI.EditChoices.find(c) or c] = true
        end
        addChoices(items, have, function(choice) return { edit = "addCondition", id = id, value = choice } end)
    else
        items[#items + 1] = { kind = "buttons",
            buttons = { { text = L.EDIT_ADD_CONDITION, action = { pick = true } } } }
        local aimed = at.clause and P.aim(cmd, at.clause)
        items[#items + 1] = { kind = "heading", text = aimed and L.EDIT_ON_WHOM or L.EDIT_WHO_CHECKED }
        items[#items + 1] = unitChoices(P, group and group.target,
            function(unit) return { edit = "setTarget", id = id, value = unit } end)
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

local PICK = { spell = { "EDIT_PICK_SPELL", "EDIT_SEARCH_SPELL" }, item = { "EDIT_PICK_ITEM", "EDIT_TYPE_ITEM" },
    name = { "EDIT_PICK_NAME", "EDIT_TYPE_NAME" } }

-- What can be picked for an option's action: "spell", "item", "name" or nil for nothing.
local function takes(cmd, clause)
    local action = clause and clause.action
    if cmd.mode == "list" then
        return nil -- the steps of a sequence
    end
    return UI.EditChoices.TAKES[cmd.cmd] or (action and action.kind ~= "empty" and "name") or nil
end

-- The spell list and what's typed above it. what: "spell", "item" or "name"; now: the name it has; act(name)
-- → the action to pick it; first: items above the list, while nothing is typed.
local function picker(id, what, now, state, act, first)
    local L, items, enter = ns.L, {}, nil
    local typed = (state.query or ""):match("^%s*(.-)%s*$")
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
    if typed:find("[;%[%]]") then
        items[#items + 1] = { kind = "text", colour = "warning", text = L.EDIT_BAD_NAME }
    else
        local known = false
        for _, spell in ipairs(what == "spell" and UI.Search.filter(state.spells or {}, typed) or {}) do
            if not spell.passive then
                known = known or spell.name:lower() == typed:lower()
                add(spell.name, UI.ExplainText.escape(spell.name), spell.icon)
            end
        end
        if typed ~= "" and not known then
            add(typed, L.EDIT_USE_TYPED:format(UI.ExplainText.escape(typed)))
        end
    end
    return { id = id, title = L[PICK[what][1]], search = L[PICK[what][2]], enter = enter, items = items }
end

-- Another spell for an option or command that's there. hidden: the graph has no block for the conditions.
local function actionPicker(doc, at, state, hidden)
    local id, clause = (at.clause or at.line.command).id, at.clause
    local first = { foot(doc, at) }
    if hidden then
        table.insert(first, 1, { kind = "buttons",
            buttons = { { text = ns.L.EDIT_CONDITIONS, action = { conditions = true } } } })
    end
    return picker(id, takes(at.line.command, clause), clause and clause.action.name, state, function(name)
        return { edit = "setAction", id = id, value = name }
    end, first)
end

---------------------------------------------------------------- something new

-- A draft with some fields changed.
local function with(draft, changes)
    local out = { conditions = draft.conditions, unit = draft.unit }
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
    return { kind = "row", remove = change(nil), buttons = {
        { text = L["EDIT_COND_" .. c.key], on = not c.negated, action = change(false) },
        { text = L["EDIT_COND_NO_" .. c.key], on = c.negated == true, action = change(true) },
    } }
end

local function draftWith(draft, choice)
    local list = {}
    for _, c in ipairs(draft.conditions) do
        if c.negated or choice.negated or UI.EditChoices.OPPOSITE[choice.key] ~= c.key then
            list[#list + 1] = c
        end
    end
    list[#list + 1] = choice
    return with(draft, { conditions = list })
end

local NEXT = { spell = "EDIT_NEXT_SPELL", item = "EDIT_NEXT_ITEM", name = "EDIT_NEXT_NAME" }

-- "+ option": first when, then what. Nothing is written before both are there: half an option would always
-- match, and block the options below it.
local function newOption(doc, id, state)
    local L, P = ns.L, phrases(doc)
    local at = locate(doc, id:match("%d+"))
    if not at or not editable(at.line) then
        return nil
    end
    local cmd, draft = at.line.command, state.draft or { conditions = {} }
    local aim = P.aim(cmd, cmd.clauses[1])
    local what = takes(cmd, cmd.clauses[1]) or "name"
    if state.naming then
        local content = picker(id, what, nil, state, function(name)
            return { edit = "addOption", id = cmd.id, value = with(draft, { name = name }) }
        end, { { kind = "buttons", buttons = { { text = L.EDIT_CONDITIONS, action = { draft = draft } } } } })
        return content
    end
    local items, have = {}, {}
    for i, c in ipairs(draft.conditions) do
        items[i] = draftRow(draft, i)
        have[UI.EditChoices.byKey(c.key)] = true
    end
    if #items > 0 then
        local done = { text = L[NEXT[what]], action = { draft = draft, naming = true } }
        if aim == "names" and draft.unit then -- /target [@focus]: the unit is the name
            done = { text = L.EDIT_ADD_OPTION, action = { edit = "addOption", id = cmd.id, value = draft } }
        end
        items[#items + 1] = { kind = "buttons", buttons = { done } }
    else
        items[1] = { kind = "text", text = L.EDIT_OPTION_HINT }
    end
    addChoices(items, have, function(choice) return { draft = draftWith(draft, choice) } end)
    items[#items + 1] = { kind = "heading", text = aim and L.EDIT_ON_WHOM or L.EDIT_WHO_CHECKED }
    items[#items + 1] = unitChoices(P, draft.unit and { unit = draft.unit }, function(unit)
        return { draft = { conditions = draft.conditions, unit = unit } }
    end)
    return { id = id, title = L.EDIT_NEW_OPTION, items = items }
end

-- "+ command", and the first spell of an empty macro.
local function newCommand(doc, id, state)
    local L = ns.L
    local word = state.command
    if word then
        return picker(id, UI.EditChoices.TAKES[word:sub(2)], nil, state, function(name)
            return { edit = "addCommand", id = word, value = { name = name } }
        end, {})
    end
    local items = {}
    for i, c in ipairs(UI.EditChoices.COMMANDS) do
        local needs = UI.EditChoices.TAKES[c.word:sub(2)]
        items[i] = { kind = "spell", text = L[c.key], on = false,
            action = needs and { command = c.word } or { edit = "addCommand", id = c.word } }
    end
    local tooltip = false
    for _, line in ipairs(doc.result.lines) do
        tooltip = tooltip or (line.kind == "meta" and (line.command.cmd == "showtooltip" or line.command.cmd == "show"))
    end
    if not tooltip then
        items[#items + 1] = { kind = "spell", text = L.EDIT_ADD_TOOLTIP, on = false,
            action = { edit = "setTooltip", id = true } }
    end
    return { id = id, title = L.EDIT_NEW_COMMAND, items = items }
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
--   command      the word of a new command that needs a spell or name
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
        if what and onAction and not state.conditions then
            content = actionPicker(doc, at, state, true)
        else
            content = conditions(doc, at, (at.group or at.clause or at.line.command).id, state)
        end
    elseif at.inner == ".a" and takes(at.line.command, at.clause) then
        content = actionPicker(doc, at, state, false)
    else
        content = other(doc, at, id)
    end
    return content
end

function Content.of(doc, id, state)
    local make = id == "+command" and newCommand or id:match("^%+option") and newOption or existing
    local content = make(doc, id, state)
    if content and state.refused then
        refusal(content.items, doc, state.refused)
    end
    return content
end

-- The "+" buttons the graph should have, for Model/Layout.lua's plan.
function Content.adds(doc)
    local out, P = { command = true }, phrases(doc)
    for _, line in ipairs(doc.result.lines) do
        if editable(line) then
            local cmd = line.command
            local hidden, only = ns.Model.Graph.hidesCheck(P, cmd)
            local first = only or cmd.clauses[1]
            local filled = first ~= nil and first.action.type == "action" and first.action.kind ~= "empty"
            local group = first and first.groups[1]
            local named = group ~= nil and group.target ~= nil and P.aim(cmd, first) == "names" -- /target [@focus]
            out[line.id] = { condition = true, when = hidden,
                option = named or (filled and takes(cmd, first) ~= nil) }
        end
    end
    return out
end

-- The id to show after an action with edits on the panel for id, and whether the panel stays open.
function Content.next(doc, id, action, edits)
    local edit, to = action.edit, action.value
    if edit == "moveLine" then
        return (id:gsub("^%d+", to)), true
    elseif edit == "moveOption" then
        return (id:gsub("^(%d+%.)%d+", "%1" .. to)), true
    elseif edit == "setAction" then
        return Content.after(doc, id):match("^%d+%.%d+") .. ".a", false
    elseif edit == "addCommand" then
        local line = doc.result.lines[#doc.result.lines]
        return line.command.clauses and line.command.clauses[1] and line.id .. ".1.a" or line.command.id, false
    elseif edit == "addOption" then
        for _, clause in ipairs(locate(doc, action.id:match("^%d+")).line.command.clauses) do
            if clause.e >= edits[1].s and (clause.action.name or "") == (to.name or "") then
                return to.name and clause.id .. ".a" or clause.groups[1].id, false
            end
        end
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
