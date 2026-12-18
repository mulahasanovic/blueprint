-- What the edit panel shows for a block (#69), as data: no frames here.
--
-- Content.of returns { id, title, items, search?, enter? } or nil when there is no such place. search: the
-- hint of a search box on top; enter: the action Enter does in it. An item is one of
--   { kind = "heading", text }
--   { kind = "text", text, colour? }            colour: a Theme name
--   { kind = "row", text?, buttons, remove }    a condition: its two opposites, and the action of its x
--   { kind = "choices", buttons }               small buttons, as many on a line as fit
--   { kind = "buttons", buttons }               ordinary buttons
--   { kind = "spell", text, icon?, on, action } a line of the spell list
-- A button is { text, on?, action }, and an action one of
--   { edit, id, value }   a function of Macro/Edits.lua and what to call it with
--   { pick = true }       show the conditions to add
--   { code = caret }      go to the code
--   { conditions = true } show the conditions instead of the spells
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

-- The conditions that can be added to id, by group.
local function addChoices(items, id, group)
    local L, have = ns.L, {}
    for _, c in ipairs(group and group.conditions or {}) do
        local choice = UI.EditChoices.find(c)
        if choice then
            have[choice] = true
        end
    end
    for _, name in ipairs(UI.EditChoices.GROUPS) do
        local buttons = {}
        for _, choice in ipairs(UI.EditChoices.CONDITIONS) do
            if choice.group == name and not have[choice] then
                buttons[#buttons + 1] = { text = L[(choice.negated and "EDIT_COND_NO_" or "EDIT_COND_") .. choice.key],
                    action = { edit = "addCondition", id = id, value = choice } }
            end
        end
        if #buttons > 0 then
            items[#items + 1] = { kind = "heading", text = L[HEADINGS[name]] }
            items[#items + 1] = { kind = "choices", buttons = buttons }
        end
    end
end

local function unitChoices(P, id, group)
    local target = group and group.target
    local now = target and target.unit ~= "" and target.unit:lower() or "target"
    local buttons, found = {}, false
    local function add(unit, shown)
        buttons[#buttons + 1] = { text = UI.ExplainText.escape(capital(P.unit({ unit = shown }).text)),
            on = unit == now, action = { edit = "setTarget", id = id, value = unit ~= "target" and unit or nil } }
        found = found or unit == now
    end
    for _, unit in ipairs(UI.EditChoices.UNITS) do
        add(unit, unit)
    end
    if not found then
        add(now, target.unit)
        buttons[#buttons].action.value = target.unit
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
        addChoices(items, id, group)
    else
        items[#items + 1] = { kind = "buttons",
            buttons = { { text = L.EDIT_ADD_CONDITION, action = { pick = true } } } }
        local aimed = at.clause and P.aim(cmd, at.clause)
        items[#items + 1] = { kind = "heading", text = aimed and L.EDIT_ON_WHOM or L.EDIT_WHO_CHECKED }
        items[#items + 1] = unitChoices(P, id, group)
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

-- The spell list and what's typed above it. hidden: the graph has no block for the conditions.
local function picker(at, state, hidden)
    local L, items, enter = ns.L, {}, nil
    local cmd, clause = at.line.command, at.clause
    local what = takes(cmd, clause)
    local id, now = (clause or cmd).id, clause and clause.action.name
    local typed = (state.query or ""):match("^%s*(.-)%s*$")
    local function add(name, text, icon)
        local action = { edit = "setAction", id = id, value = name }
        items[#items + 1] = { kind = "spell", text = text, icon = icon, on = name == now, action = action }
        enter = enter or (typed ~= "" and action) or nil
    end
    if hidden then
        items[1] = { kind = "buttons", buttons = { { text = L.EDIT_CONDITIONS, action = { conditions = true } } } }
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
    return { id = id, title = title, items = items }
end

-- id: the block's node. state, all optional:
--   picking      the list to add a condition is open
--   refused      how many characters the last, refused change would have made
--   conditions   show the conditions where the spells would be
--   spells       your spells, from Lookups.spells(); query: what's typed in the search box
function Content.of(doc, id, state)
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
            content = picker(at, state, true)
        else
            content = conditions(doc, at, (at.group or at.clause or at.line.command).id, state)
        end
    elseif at.inner == ".a" and takes(at.line.command, at.clause) then
        content = picker(at, state, false)
    else
        content = other(doc, at, id)
    end
    if state.refused then
        refusal(content.items, doc, state.refused)
    end
    return content
end

-- The id to show after an edit of id: the same bracket, or what its option has now. nil: it's gone.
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
