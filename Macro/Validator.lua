-- Parser result → diagnostics, resolved IDs and analysis facts. Explain, don't police: only
-- overLimit blocks saving. Spec: docs/spec/validator.md. Stock Lua 5.1, no WoW globals.
local _, ns = ...
local Macro = ns.Macro

local Validator = {}
Macro.Validator = Validator

-- Every diagnostic code the Parser and the Validator can report (docs/spec/validator.md → Catalogue).
-- The Explainer needs a DIAG_<code> string for each.
Validator.CODES = {
    "overLimit",
    "noSpaceAfterCommand", "indentedLine", "unknownCommand", "missingHash", "luaComment", "chatLine",
    "metaCase", "unknownMeta", "duplicateShow", "showtooltipMismatch",
    "unclosedGroup", "textBeforeGroup", "groupAfterAction", "unknownCondition", "conditionCase", "spacedNo",
    "unitWithoutAt", "spacedTargetEq", "removedCondition", "badArg", "duplicateTarget", "duplicateCondition",
    "contradiction", "partyUnitRange",
    "unreachableClause", "emptyClause", "trailingSemicolon", "strayBracket", "spellUnknown", "spellTypo",
    "spellNotLearned", "spellOtherClass", "spellTwoClasses", "spellElsewhere", "itemNotFound",
    "rank", "rankUnknown", "spacedRank", "noRanks", "badSlot", "wrongSide",
    "resetCase", "resetUnknownWord", "resetNumber", "emptyStep",
    "noFlying", "noFocus",
}

local sub, find, lower = string.sub, string.find, string.lower

---------------------------------------------------------------- data

-- Commands whose Action names a spell (spell lookup first) or an item (item lookup first).
local SPELL_COMMANDS = { cast = true, castsequence = true, castrandom = true, showtooltip = true, show = true }
local ITEM_COMMANDS = { use = true, userandom = true, equip = true }

-- Commands that do something with the Clause value. On the others (/focus, /stopmacro, /startattack,
-- /cancelform, ...) the conditions alone are the point, so an empty value is normal.
local VALUE_COMMANDS = { cast = true, use = true, castsequence = true, castrandom = true, userandom = true,
    usetoy = true, equip = true, equipslot = true, equipset = true, cancelaura = true, click = true }

-- Unit tokens. A Condition with one of these names is a missing @ (run 2).
local UNIT_WORDS = { player = true, target = true, focus = true, mouseover = true, pet = true, vehicle = true,
    cursor = true, none = true, targettarget = true, focustarget = true, pettarget = true }
local UNIT_PATTERNS = { "^party%d+$", "^raid%d+$", "^arena%d+$", "^boss%d+$", "^partypet%d+$", "^raidpet%d+$" }

local MODIFIER_KEYS = { shift = true, ctrl = true, alt = true, lshift = true, rshift = true, lctrl = true,
    rctrl = true, lalt = true, ralt = true }

-- Commands whose text can be a unit: /assist focus.
local UNIT_COMMANDS = { target = true, assist = true, petattack = true, startattack = true }

-- Conditions about the unit that are false when it isn't there.
local ABOUT_UNIT = { help = true, harm = true, exists = true, dead = true, party = true, raid = true,
    unithasvehicleui = true }

local RESET_WORDS = { target = true, combat = true, shift = true, ctrl = true, alt = true }

local function isUnitWord(name)
    if UNIT_WORDS[name] then
        return true
    end
    for _, p in ipairs(UNIT_PATTERNS) do
        if find(name, p) then
            return true
        end
    end
    return false
end

-- shift, ctrl, alt and their combinations (ctrlalt, altshift, ctrlaltshift), any case.
local function isModifierCombo(value)
    value = lower(value)
    if MODIFIER_KEYS[value] then
        return true
    end
    local rest, seen = value, {}
    while rest ~= "" do
        local matched
        for _, key in ipairs({ "shift", "ctrl", "alt" }) do
            if sub(rest, 1, #key) == key and not seen[key] then
                matched, seen[key], rest = true, true, sub(rest, #key + 1)
                break
            end
        end
        if not matched then
            return false
        end
    end
    return true
end

local ARG_CHECKS = {
    number = function(v) return find(v, "^%d+$") ~= nil end,
    modifier = function(v) return isModifierCombo(v) or find(v, "^[A-Z][A-Z_]+$") ~= nil end,
    group = function(v) return v == "party" or v == "raid" end,
    house = function(v) return v == "inside" or v == "plot" or v == "editor" or v == "neighborhood" end,
}

-- Levenshtein distance, stopping early once it exceeds limit.
local function distance(a, b, limit)
    if math.abs(#a - #b) > limit then
        return limit + 1
    end
    local prev = {}
    for j = 0, #b do
        prev[j] = j
    end
    for i = 1, #a do
        local cur, best = { [0] = i }, i
        for j = 1, #b do
            local cost = sub(a, i, i) == sub(b, j, j) and 0 or 1
            cur[j] = math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost)
            if cur[j] < best then
                best = cur[j]
            end
        end
        if best > limit then
            return limit + 1
        end
        prev = cur
    end
    return prev[#b]
end

---------------------------------------------------------------- report helpers

local function newReport(result)
    local report = { diagnostics = {}, resolved = {}, analysis = {} }
    for _, d in ipairs(result.diagnostics) do
        report.diagnostics[#report.diagnostics + 1] = d
    end
    return report
end

local function add(ctx, s, e, severity, code, args, fix)
    local list = ctx.report.diagnostics
    list[#list + 1] = { s = s, e = e, severity = severity, code = code, args = args or {}, fix = fix }
end

local function fact(ctx, n, key)
    local a = ctx.report.analysis[n]
    if not a then
        a = {}
        ctx.report.analysis[n] = a
    end
    a[key] = true
end

local function has(ctx, n, key)
    local a = ctx.report.analysis[n]
    return a ~= nil and a[key] == true
end

local function edit(s, e, replacement)
    return { s = s, e = e, replacement = replacement }
end

-- The span to delete to remove item (a Condition or Target override) and one comma next to it.
local function removalSpan(ctx, item)
    local tokens = ctx.result.tokens
    local j = item.t2 + 1
    while tokens[j] and tokens[j].kind == "ws" do
        j = j + 1
    end
    if tokens[j] and tokens[j].kind == "comma" then
        local k = j + 1
        while tokens[k] and tokens[k].kind == "ws" do
            k = k + 1
        end
        return item.s, tokens[k - 1].e
    end
    j = item.t1 - 1
    while tokens[j] and tokens[j].kind == "ws" do
        j = j - 1
    end
    if tokens[j] and tokens[j].kind == "comma" then
        return tokens[j].s, item.e
    end
    return item.s, item.e
end

-- True when a comma token sits between two nodes in the same group.
local function commaBetween(ctx, a, b)
    local tokens = ctx.result.tokens
    for j = a.t2 + 1, b.t1 - 1 do
        if tokens[j].kind == "comma" then
            return true
        end
    end
    return false
end

---------------------------------------------------------------- conditions and groups

local function suggestName(ctx, name)
    local found, count = nil, 0
    for _, entry in ipairs(ctx.conditionals.ALL) do
        local best = distance(name, entry.name, 2)
        for _, alias in ipairs(entry.aliases) do
            best = math.min(best, distance(name, alias, 2))
        end
        if best <= 2 then
            found, count = entry.name, count + 1
        end
    end
    return count == 1 and found or nil
end

local function checkArgs(ctx, c, entry)
    if entry.args == "none" and #c.args > 0 then
        add(ctx, c.args[1].s, c.args[#c.args].e, "warning", "badArg", { name = c.name, reason = "none" })
    elseif entry.args == "required" and #c.args == 0 then
        add(ctx, c.s, c.e, "warning", "badArg", { name = c.name, reason = "missing" })
    end
    local check = ARG_CHECKS[entry.argKind]
    if check then
        for _, arg in ipairs(c.args) do
            if not check(arg.text) then
                add(ctx, arg.s, arg.e, "warning", "badArg", { name = c.name, value = arg.text })
            end
        end
    end
end

local function checkGroup(ctx, g)
    local conds, facts = g.conditions, ctx.facts
    local consumed = {}
    for i, c in ipairs(conds) do
        local nextC = conds[i + 1]
        if consumed[i] then -- luacheck: ignore 542
            -- part of a mistake already reported
        elseif c.name == "no" and not c.negated and nextC and not commaBetween(ctx, c, nextC) then
            consumed[i + 1] = true
            add(ctx, c.s, nextC.e, "warning", "spacedNo", { name = nextC.name },
                edit(c.e + 1, nextC.s - 1, ""))
        elseif c.name == "target" and not c.negated and nextC and sub(nextC.name, 1, 1) == "=" then
            consumed[i + 1] = true
            local unitNode, unit = nextC, sub(nextC.name, 2)
            if unit == "" and conds[i + 2] then
                consumed[i + 2] = true
                unitNode, unit = conds[i + 2], conds[i + 2].name
            end
            add(ctx, c.s, unitNode.e, "warning", "spacedTargetEq", { unit = unit },
                edit(c.s, unitNode.e, "@" .. unit))
        elseif not c.known and c.name ~= "" then
            local removed = ctx.conditionals.REMOVED and ctx.conditionals.REMOVED[c.name]
            local nameSpan = c.spans.name or c
            if ctx.conditionals.lookup(lower(c.name)) and facts.conditionsCaseSensitive ~= false then
                add(ctx, nameSpan.s, nameSpan.e, "warning", "conditionCase", { name = c.name },
                    edit(nameSpan.s, nameSpan.e, lower(c.name)))
            elseif removed then
                add(ctx, c.s, c.e, "warning", "removedCondition",
                    { name = c.name, removed = removed.removed, suggest = removed.suggest })
            elseif isUnitWord(c.name) and not c.negated then
                add(ctx, c.s, c.e, "warning", "unitWithoutAt", { unit = c.name }, edit(c.s, c.s - 1, "@"))
            elseif ctx.conditionals.ELSEWHERE and ctx.conditionals.ELSEWHERE[c.name] then
                add(ctx, nameSpan.s, nameSpan.e, "warning", "unknownCondition",
                    { name = c.name, negated = c.negated, elsewhere = true })
            else
                local suggestion = suggestName(ctx, c.name)
                add(ctx, nameSpan.s, nameSpan.e, "warning", "unknownCondition",
                    { name = c.name, negated = c.negated, suggestion = suggestion },
                    suggestion and edit(nameSpan.s, nameSpan.e, suggestion) or nil)
            end
        elseif c.known then
            checkArgs(ctx, c, ctx.conditionals.lookup(c.name))
            if Macro.Profiles.neverTrue(ctx.profile, c.canonical) then
                add(ctx, c.s, c.e, "info", "noFlying", { name = c.canonical, negated = c.negated })
            end
        end
    end

    -- Analysis: unknown conditions count as true, negated unknown ones as false (run 1).
    local always, never = true, false
    local gone = g.target ~= nil and Macro.Profiles.noUnit(ctx.profile, g.target.unit)
    for _, c in ipairs(conds) do
        if gone and c.known and ABOUT_UNIT[c.canonical] then
            fact(ctx, c, c.negated and "alwaysTrue" or "alwaysFalse")
            never = never or not c.negated
        elseif not c.known and facts.unknownConditionTrue ~= false then
            fact(ctx, c, c.negated and "alwaysFalse" or "alwaysTrue")
            if c.negated then
                never = true
            end
        elseif c.known and Macro.Profiles.neverTrue(ctx.profile, c.canonical) then
            fact(ctx, c, c.negated and "alwaysTrue" or "alwaysFalse")
            if not c.negated then
                never = true
            end
        else
            always = false
        end
    end

    -- Duplicates and contradictions among known conditions.
    local seen = {}
    for _, c in ipairs(conds) do
        if c.known then
            local argText = {}
            for k, a in ipairs(c.args) do
                argText[k] = a.text
            end
            local key = c.canonical .. ":" .. table.concat(argText, "/")
            local prior = seen[key]
            if prior and prior.negated == c.negated then
                local s, e = removalSpan(ctx, c)
                add(ctx, c.s, c.e, "info", "duplicateCondition", { name = c.name }, edit(s, e, ""))
            elseif prior then
                never = true
                add(ctx, g.s, g.e, "warning", "contradiction", { name = c.canonical })
            else
                seen[key] = c
            end
        end
    end

    -- Target overrides: only the last one counts (run 2).
    for k, t in ipairs(g.targets) do
        if k < #g.targets then
            local s, e = removalSpan(ctx, t)
            add(ctx, t.s, t.e, "warning", "duplicateTarget", { unit = t.unit }, edit(s, e, ""))
        end
        local n = tonumber(t.unit:match("^party(%d+)$"))
        if n and (n < 1 or n > 4) then
            add(ctx, t.spans.unit.s, t.spans.unit.e, "info", "partyUnitRange", { unit = t.unit })
        end
    end

    if gone then
        add(ctx, g.target.s, g.target.e, "warning", "noFocus", { unit = g.target.unit })
    end

    if never then
        fact(ctx, g, "neverMatches")
    elseif always then
        fact(ctx, g, "alwaysMatches")
    end
end

---------------------------------------------------------------- actions

-- The spell an Action names: the rank that's written, if there is one. Ranks count (#80). The second
-- result is true when the spell exists but that rank of it doesn't; then it's the spell without it.
local function findSpell(ctx, a)
    local spell = ctx.lookup.spell
    local found = spell and spell(a.name)
    if not (found and a.rank) then
        return found, false
    end
    local ranked = spell(a.name .. "(" .. a.rank .. ")")
    return ranked or found, not ranked
end

-- Is the player still typing this name? Then it's too soon to say anything about it.
local function isBeingTyped(ctx, name)
    local at = ctx.typingAt
    return at ~= nil and at >= name.s
        and (at <= name.e or find(sub(ctx.text, name.e + 1, at), "^ +$") ~= nil) -- "Flash |": another word comes
end

-- The names of an entry's classes: those to say, or none when the player's class is one of them.
local function classNamesOf(names, entry)
    local out = {}
    for _, c in ipairs(entry.classes or {}) do
        if c == names.class then
            return {}, true
        end
        out[#out + 1] = names.classNames[c]
    end
    return out, false
end

-- A name the lookups can't find. A real spell of someone else is only a fact; returns that spell.
-- Others wait for nameTypos. code: what to say when there's nothing better.
local function notFound(ctx, a, code)
    local name = a.spans.name
    ctx.names = ctx.names or ctx.lookup.names and ctx.lookup.names()
    local names = ctx.names
    local theirs = names and names.index[Macro.Typos.key(a.name)]
    if theirs and theirs.own then -- the lookup couldn't say more (a secret value, in combat)
        return { id = theirs.id, known = true, icon = theirs.icon }
    elseif theirs then
        local classes, yours = classNamesOf(names, theirs)
        add(ctx, name.s, name.e, "info", yours and "spellNotLearned" or classes[2] and "spellTwoClasses"
            or classes[1] and "spellOtherClass" or "spellElsewhere",
            { name = a.name, class = classes[1], other = classes[2] })
        ctx.classesOf[#ctx.classesOf + 1] = theirs.classes or {}
        return { id = theirs.id, known = false, icon = theirs.icon }
    elseif isBeingTyped(ctx, name) then
        ctx.report.pending = true
    elseif names and code == "spellUnknown" then
        ctx.unknown[#ctx.unknown + 1] = a
    else
        add(ctx, name.s, name.e, "warning", code, { name = a.name })
    end
end

-- The class most of the macro's spells belong to, or nil.
local function mainClass(ctx, names)
    local counts, total = {}, 0
    local function count(classes)
        total = total + 1
        for _, c in ipairs(classes) do
            counts[c] = (counts[c] or 0) + 1
        end
    end
    for _, name in ipairs(ctx.found) do
        local entry = names.index[Macro.Typos.key(name)]
        if entry then
            count(entry.classes or {})
        end
    end
    for _, classes in ipairs(ctx.classesOf) do
        count(classes)
    end
    local main
    for c, n in pairs(counts) do
        if n * 2 > total then
            if main then
                return nil -- only spells that two classes have
            end
            main = c
        end
    end
    return main
end

-- The unknown names, once all others are: which spell was probably meant?
local function nameTypos(ctx)
    if #ctx.unknown == 0 then
        return
    end
    local names = ctx.names
    local class = mainClass(ctx, names)
    for _, a in ipairs(ctx.unknown) do
        local span, asked = a.spans.name, (class or "") .. ":" .. a.name
        if names.meant[asked] == nil then -- kept: this runs at every letter typed
            names.meant[asked] = Macro.Typos.closest(a.name, names.list, class) or false
        end
        local meant = names.meant[asked]
        if meant then
            local classes = not meant.own and classNamesOf(names, meant) or {}
            add(ctx, span.s, span.e, "warning", "spellTypo", { name = a.name, suggestion = meant.name,
                class = classes[1] and table.concat(classes, "/") or nil }, edit(span.s, span.e, meant.name))
        else
            add(ctx, span.s, span.e, "warning", "spellUnknown", { name = a.name })
        end
    end
end

-- Fills in report.resolved. Returns true when the spell is there but not the rank that's written.
local function lookupAction(ctx, cmd, a)
    if a.kind ~= "spell" and a.kind ~= "itemId" then
        return
    end
    local spell, item = ctx.lookup.spell, ctx.lookup.item
    local found, noRank
    if a.kind == "itemId" then
        found = item and item(a.name)
        if item and not found then
            add(ctx, a.s, a.e, "warning", "itemNotFound", { name = a.name })
        end
    elseif ITEM_COMMANDS[cmd] then
        found = item and item(a.name)
        if not found then
            found, noRank = findSpell(ctx, a)
        end
        if item and not found then
            found = notFound(ctx, a, "itemNotFound")
        end
    elseif SPELL_COMMANDS[cmd] then
        found, noRank = findSpell(ctx, a)
        found = found or (item and item(a.name))
        if spell and not found then
            found = notFound(ctx, a, "spellUnknown")
        elseif found then
            ctx.found[#ctx.found + 1] = a.name
        end
    end
    if found then
        ctx.report.resolved[a] = { id = found.id, known = found.known, icon = found.icon, side = found.side }
    end
    return noRank
end

local function checkAction(ctx, cmd, a)
    if a.kind == "empty" then
        return
    end
    for j = a.t1, a.t2 do -- plain action text only: a chat link's [Name] is not a stray ]
        local t = ctx.result.tokens[j]
        if t.kind == "action" and find(t.text, "]", 1, true) then
            add(ctx, a.s, a.e, "warning", "strayBracket", { text = a.text })
            break
        end
    end
    local noRank = lookupAction(ctx, cmd, a)
    if a.rank then
        local nameEnd = a.spans.name and a.spans.name.e or a.s - 1
        local parenS = a.spans.rank.s - 1
        if ctx.facts.noRanks then
            add(ctx, nameEnd + 1, a.e, "warning", "noRanks", { name = a.name, rank = a.rank },
                edit(nameEnd + 1, a.e, ""))
        elseif parenS > nameEnd + 1 then
            add(ctx, nameEnd + 1, parenS - 1, "warning", "spacedRank", { name = a.name },
                edit(nameEnd + 1, parenS - 1, ""))
        else -- with the space, the rank does nothing yet, so there's nothing to say about it
            add(ctx, parenS, a.e, noRank and "warning" or "info", noRank and "rankUnknown" or "rank",
                { name = a.name, rank = a.rank }, edit(nameEnd + 1, a.e, ""))
        end
    end
    if a.kind == "slot" then
        local n = tonumber(a.name)
        if n < 1 or n > 19 then
            add(ctx, a.s, a.e, "warning", "badSlot", { slot = n })
        end
    end
end

local function checkSequence(ctx, cmd, seq)
    local first = seq.steps[1]
    if not seq.reset and first and first.kind ~= "empty" and lower(sub(first.name, 1, 6)) == "reset=" then
        local s = first.spans.name.s
        add(ctx, s, s + 5, "warning", "resetCase", { text = sub(first.name, 1, 6) }, edit(s, s + 5, "reset="))
    end
    if seq.reset and seq.reset ~= "" then
        local numbers = 0
        for word in seq.reset:gmatch("[^/,]+") do
            if find(word, "^%d+$") then
                numbers = numbers + 1
            elseif find(word, "^[%d.]+$") then
                numbers = numbers + 2 -- a decimal: only the whole part counts
            elseif not RESET_WORDS[word] then
                add(ctx, seq.spans.resetValue.s, seq.spans.resetValue.e, "warning", "resetUnknownWord", { word = word })
            end
        end
        if numbers > 1 then
            add(ctx, seq.spans.resetValue.s, seq.spans.resetValue.e, "warning", "resetNumber", { value = seq.reset })
        end
    end
    for k, step in ipairs(seq.steps) do
        if step.kind == "empty" and #seq.steps > 1 then
            add(ctx, step.s, step.e, "warning", "emptyStep", { index = k })
        end
        checkAction(ctx, cmd, step)
    end
end

---------------------------------------------------------------- friends and enemies

-- The side a bracket asks for: [help] a friend, [harm] an enemy. nil when it asks for neither, or for both.
-- The second result is the Condition, and the third whether it's the bracket's only word on sides.
local SIDES = { help = "friend", harm = "enemy" }

local function sideOfGroup(g)
    local side, condition, count = nil, nil, 0
    for _, c in ipairs(g.conditions) do
        local asks = c.known and SIDES[c.canonical]
        if asks then
            count = count + 1
        end
        if asks and not c.negated then
            if side and side ~= asks then
                return nil
            end
            side, condition = asks, condition or c
        end
    end
    return side, condition, count == 1
end

-- The first step or action of a clause for each side.
local function spellsBySide(ctx, action)
    local first = {}
    for _, step in ipairs(action.type == "sequence" and action.steps or { action }) do
        local found = ctx.report.resolved[step]
        if found and found.side then
            first[found.side] = first[found.side] or step
        end
    end
    return first
end

local function unitOf(g)
    local unit = g.target and g.target.unit or ""
    return unit ~= "" and lower(unit) or "target"
end

-- [help] Smite: the option only runs on a friend, but the spell is for enemies. @player and @cursor say nothing:
-- [@player] Blizzard is fine. The fix swaps the condition, but only when that can't be the wrong half: not when
-- another step needs it, when the bracket says more about sides, or when another bracket already has the other
-- side of the same unit (then one of the two would never run).
local function checkSides(ctx, cmd)
    local groups = {}
    for _, clause in ipairs(cmd.clauses) do
        local spells = spellsBySide(ctx, clause.action)
        for _, g in ipairs(clause.groups) do
            local side, c, only = sideOfGroup(g)
            local other = side == "friend" and "enemy" or "friend"
            groups[#groups + 1] = { side = side, other = other, unit = unitOf(g), condition = c,
                wrong = side and spells[other], swappable = only and not spells[side] }
        end
    end
    for _, g in ipairs(groups) do
        if g.wrong then
            local free, c = g.swappable, g.condition
            for _, o in ipairs(groups) do
                if o.side == g.other and o.unit == g.unit and not (o.wrong and o.swappable) then
                    free = false
                end
            end
            local name = c.spans.name or c
            add(ctx, c.s, c.e, "warning", "wrongSide", { name = g.wrong.name, side = g.side },
                free and edit(name.s, name.e, g.side == "friend" and "harm" or "help") or nil)
        end
    end
end

---------------------------------------------------------------- clauses and commands

local function actionIsEmpty(action)
    if action.type == "sequence" then
        return #action.steps == 1 and action.steps[1].kind == "empty" and not action.reset
    end
    return action.kind == "empty"
end

-- Can this Clause never be chosen?
local function isDead(ctx, c)
    for _, g in ipairs(c.groups) do
        if not has(ctx, g, "neverMatches") then
            return false
        end
    end
    return #c.groups > 0
end

-- A group for a focus that's never there is no trouble when something else in the command gets its turn.
local function softenNoFocus(ctx, cmd)
    local dead = true
    for _, c in ipairs(cmd.clauses) do
        dead = dead and isDead(ctx, c)
    end
    for _, c in ipairs(dead and {} or cmd.clauses) do
        for _, g in ipairs(c.groups) do
            for _, d in ipairs(has(ctx, g, "neverMatches") and ctx.report.diagnostics or {}) do
                if d.code == "noFocus" and g.target and d.s == g.target.s then
                    d.severity = "info"
                end
            end
        end
    end
end

local function checkCommand(ctx, cmd)
    if cmd.inert then
        fact(ctx, cmd, "inert")
        return
    end
    if Macro.Profiles.noEffect(ctx.profile, cmd.cmd) then
        add(ctx, cmd.spans.word.s, cmd.spans.word.e, "warning", "noFocus", { command = cmd.word })
    end
    if not cmd.clauses then
        return
    end
    local unconditionalSeen = false
    local count = #cmd.clauses
    for k, c in ipairs(cmd.clauses) do
        for _, g in ipairs(c.groups) do
            checkGroup(ctx, g)
        end
        local unconditional = #c.groups == 0
        for _, g in ipairs(c.groups) do
            if has(ctx, g, "alwaysMatches") then
                unconditional = true
            end
        end
        if unconditional then
            fact(ctx, c, "unconditional")
        end
        local empty = actionIsEmpty(c.action)
        local trailing = k == count and k > 1 and empty and #c.groups == 0 and #c.ignored == 0
        if trailing then
            local semi = cmd.clauses[k - 1].spans.semicolon
            add(ctx, semi.s, semi.e, "info", "trailingSemicolon", {}, edit(semi.s, semi.e, ""))
        elseif unconditionalSeen then
            fact(ctx, c, "unreachable")
            local prev = cmd.clauses[k - 1].spans.semicolon
            add(ctx, c.s, c.e, "warning", "unreachableClause", {}, prev and edit(prev.s, c.e, "") or nil)
        elseif empty and VALUE_COMMANDS[cmd.cmd] then
            fact(ctx, c, "doesNothing")
            if #c.groups > 0 and #c.ignored == 0 then -- with Ignored text, groupAfterAction says it
                add(ctx, c.groups[1].s, c.groups[#c.groups].e, "info", "emptyClause", {})
            end
        end
        if unconditional then
            unconditionalSeen = true
        end
        if c.action.type == "sequence" then
            checkSequence(ctx, cmd.cmd, c.action)
        else
            checkAction(ctx, cmd.cmd, c.action)
        end
        if UNIT_COMMANDS[cmd.cmd] and c.action.name and Macro.Profiles.noUnit(ctx.profile, c.action.name) then
            add(ctx, c.action.s, c.action.e, "warning", "noFocus", { unit = c.action.name })
        end
    end
    if SPELL_COMMANDS[cmd.cmd] and VALUE_COMMANDS[cmd.cmd] or ITEM_COMMANDS[cmd.cmd] then
        checkSides(ctx, cmd)
    end
    softenNoFocus(ctx, cmd)
end

local function checkLine(ctx, line, state)
    local facts = ctx.facts
    if line.kind == "chat" then
        local text = line.chat.text
        local s = line.chat.s
        local word = lower(text:match("^(%a+)") or "")
        if word == "showtooltip" or word == "show" then
            add(ctx, s, line.chat.e, "warning", "missingHash", { word = word }, edit(s, s - 1, "#"))
        elseif sub(text, 1, 2) == "--" then
            add(ctx, s, line.chat.e, facts.dashLineSkipped ~= false and "info" or "warning", "luaComment", {},
                edit(s, s + 1, "#"))
        else
            add(ctx, s, line.chat.e, "info", "chatLine", { text = text })
        end
        return
    end
    local cmd = line.command
    if not cmd then
        return
    end
    if cmd.inert then
        checkCommand(ctx, cmd)
        return
    end
    local word = cmd.spans.word
    if line.spans.indent and facts.indentSendsChat ~= false then
        local ind = line.spans.indent
        add(ctx, ind.s, ind.e, "error", "indentedLine", {}, edit(ind.s, ind.e, ""))
    end
    if line.kind == "meta" then
        if not cmd.cmd then
            add(ctx, word.s, word.e, "info", "unknownMeta", { word = cmd.word })
        elseif cmd.word ~= "#" .. cmd.cmd and facts.metaCaseSensitive ~= false then
            add(ctx, word.s, word.e, "error", "metaCase", { word = cmd.word },
                edit(word.s, word.e, "#" .. cmd.cmd))
        elseif state.shown then
            local nl = line.spans.newline
            add(ctx, line.s, line.e, "warning", "duplicateShow", { word = cmd.word },
                edit(line.s, nl and nl.e or line.e, ""))
        else
            state.shown = line
        end
    elseif not cmd.cmd then
        local prefix = cmd.word:match("^(/%a+)[^%a]")
        local entry = prefix and ctx.commands.lookup(prefix)
        if entry and not entry.meta then
            local at = word.s + #prefix
            add(ctx, word.s, word.e, "error", "noSpaceAfterCommand", { command = prefix }, edit(at, at - 1, " "))
        else
            add(ctx, word.s, word.e, "warning", "unknownCommand", { word = cmd.word })
        end
    end
    checkCommand(ctx, cmd)
end

-- Every spell or item name a command (not a meta line) casts or uses.
local function castNames(result)
    local names = {}
    for _, line in ipairs(result.lines) do
        if line.kind == "command" and line.command.clauses then
            for _, c in ipairs(line.command.clauses) do
                local actions = c.action.type == "sequence" and c.action.steps or { c.action }
                for _, a in ipairs(actions) do
                    names[a.name] = true
                end
            end
        end
    end
    return names
end

local function checkShowtooltip(ctx, state)
    local line = state.shown
    if not (line and line.command.clauses) then
        return
    end
    local names = castNames(ctx.result)
    for _, c in ipairs(line.command.clauses) do
        local a = c.action
        if a.type == "action" and a.kind == "spell" and not names[a.name] then
            add(ctx, a.s, a.e, "info", "showtooltipMismatch", { name = a.name })
        end
    end
end

local function checkLength(ctx, text)
    local limit = ctx.profile.limit or 255
    local count = Macro.Utf8.len(text)
    if count <= limit then
        return
    end
    -- Byte offset of the first character over the limit.
    local chars, i = 0, 1
    while i <= #text and chars < limit do
        local rest = sub(text, i)
        local _, e = find(rest, "^[\192-\244][\128-\191]+")
        i = i + (e or 1)
        chars = chars + 1
    end
    add(ctx, i, #text, "error", "overLimit", { count = count, limit = limit })
end

---------------------------------------------------------------- entry point

local function sortDiagnostics(list)
    for k, d in ipairs(list) do
        d.order = k
    end
    table.sort(list, function(x, y)
        if x.s ~= y.s then
            return x.s < y.s
        elseif x.e ~= y.e then
            return x.e < y.e
        end
        return x.order < y.order
    end)
    for _, d in ipairs(list) do
        d.order = nil
    end
end

-- Validates a Parser result. ctx is optional: { profile, lookup = { spell, item } }. Never throws.
function Validator.validate(result, ctx)
    ctx = ctx or {}
    local profile = ctx.profile or Macro.Profiles.default
    local run = {
        result = result, report = newReport(result), profile = profile,
        commands = profile.commands, conditionals = profile.conditionals, facts = profile.facts or {},
        lookup = ctx.lookup or {}, typingAt = ctx.typingAt,
        found = {}, classesOf = {}, unknown = {}, -- for nameTypos
    }
    local text = {}
    for k, t in ipairs(result.tokens) do
        text[k] = t.text
    end
    run.text = table.concat(text)
    checkLength(run, run.text)
    local state = {}
    for _, line in ipairs(result.lines) do
        checkLine(run, line, state)
    end
    checkShowtooltip(run, state)
    nameTypos(run)
    sortDiagnostics(run.report.diagnostics)
    return run.report
end
