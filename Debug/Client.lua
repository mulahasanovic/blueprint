-- In-game checks for a client we don't support yet: what it has of everything the add-on knows. Dev builds only.
-- The fields of a case are explained in Debug/Cases.lua.
local _, ns = ...

local cases = ns.DebugCases

local function add(case)
    case.ticket = "clients"
    cases[#cases + 1] = case
end

local function list(names)
    table.sort(names)
    return #names .. (names[1] and ": " .. table.concat(names, " ") or "")
end

-- Every slash command the client has, as a set of lowercase words without the slash.
local function slashWords()
    local out = {}
    for key, value in pairs(_G) do
        if type(key) == "string" and key:find("^SLASH_") and type(value) == "string" then
            out[value:lower():gsub("^/", "")] = true
        end
    end
    return out
end

add({
    id = "client.commands", kind = "auto",
    question = "Which commands from Macro/Commands.lua does this client not have?",
    run = function()
        local have, missing = slashWords(), {}
        for _, entry in ipairs(ns.Macro.Commands.ALL) do
            if not entry.meta and not have[entry.name] then
                missing[#missing + 1] = entry.name
            end
        end
        return "missing " .. list(missing)
    end,
})

-- An unknown condition counts as true and its "no" form as false (runs on all clients so far), just like a real one
-- that holds now. So one that's false is real, and one that's true is undecided; 99 as the value makes most of the
-- real ones false.
add({
    id = "client.conditions", kind = "auto",
    question = "Which conditions from Macro/Conditionals.lua may this client not know? They were true: run it again "
        .. "where they should be false.",
    run = function(ctx)
        local undecided, errors, real = {}, {}, 0
        for _, entry in ipairs(ns.Macro.Conditionals.ALL) do
            local arg = entry.args ~= "none" and ":99" or ""
            local result = ctx.parse("[" .. entry.name .. arg .. "] y; n")
            if result:find("^error") then
                errors[#errors + 1] = entry.name
            elseif result:find('"y"', 1, true) then
                undecided[#undecided + 1] = entry.name
            else
                real = real + 1
            end
        end
        return "real " .. real .. " // undecided " .. list(undecided) .. " // errors " .. list(errors)
    end,
})

add({
    id = "client.spellbook", kind = "auto",
    question = "Can the add-on read your spellbook here? (How many spells, and the first few.)",
    run = function(ctx)
        ns.Lookups.forget()
        local spells, names = ns.Lookups.spells(), {}
        for i = 1, math.min(#spells, 8) do
            names[i] = spells[i].name .. "=" .. ctx.show(spells[i].id, spells[i].side)
        end
        return #spells .. " spells // " .. table.concat(names, " // ")
    end,
})

-- A talent can put another spell in place of one: does a macro's name still find it?
add({
    id = "client.overrides", kind = "auto",
    question = "Which of your spells are replaced right now, and what do both names find?",
    run = function(ctx)
        if not (C_Spell and C_Spell.GetOverrideSpell) then
            return "no GetOverrideSpell"
        end
        local out = {}
        for _, spell in ipairs(ns.Lookups.spells()) do
            local base = spell.id and C_Spell.GetBaseSpell(spell.id) or 0
            local now = spell.id and C_Spell.GetOverrideSpell(spell.id) or 0
            for _, other in ipairs({ base, now }) do
                local name = other ~= 0 and C_Spell.GetSpellName(other)
                if name and name ~= spell.name then
                    local a, b = ns.Lookups.spell(spell.name), ns.Lookups.spell(name)
                    out[#out + 1] = ("%s=%s / %s=%s"):format(spell.name, ctx.show(a and a.id, a and a.known), name,
                        ctx.show(b and b.id, b and b.known))
                end
            end
        end
        return #out .. " // " .. table.concat(out, " // ", 1, math.min(#out, 12))
    end,
})

-- The spells every class has, from the client's tables (scripts/spell-ids.py): do they exist, and is yours complete?
add({
    id = "client.class_list", kind = "auto",
    question = "Does the game know every spell on our list, and which of yours aren't on it?",
    run = function(ctx)
        local total, gone, listed = 0, {}, {}
        for _, ids in pairs(ns.ClassSpells) do
            for _, id in ipairs(ids) do
                total = total + 1
                local name = C_Spell.GetSpellName(id)
                if name then
                    listed[name] = true
                else
                    gone[#gone + 1] = id
                end
            end
        end
        local missing = {}
        for _, spell in ipairs(ns.Lookups.spells()) do
            if spell.id and not spell.passive and not listed[spell.name] then
                missing[#missing + 1] = spell.name .. "=" .. ctx.show(spell.id)
            end
        end
        return ("%d spells // without a name %d: %s // yours, not listed %d: %s"):format(total, #gone,
            table.concat(gone, " ", 1, math.min(#gone, 20)), #missing,
            table.concat(missing, ", ", 1, math.min(#missing, 30)))
    end,
})

add({
    id = "client.macros", kind = "auto",
    question = "How many macros does the add-on list, and with which limits?",
    run = function(ctx)
        local macros = ns.UI.MacroList
        return "account " .. ctx.show(#macros.entries("account")) .. " // character "
            .. ctx.show(#macros.entries("character")) .. " // limits "
            .. ctx.show(macros.slots("account").max, macros.slots("character").max)
    end,
})

-- /focus is a command in every client, so only trying it says whether it does anything.
add({
    id = "client.focus", kind = "guided",
    question = "Does /focus work in this game?",
    steps = "Target yourself, type /focus in chat and press Enter. Click Run. Answer Yes if it shows exists y.",
    run = function(ctx)
        return "exists " .. ctx.parse("[@focus,exists] y; n") .. " // unit " .. ctx.show(UnitExists("focus"))
            .. " // command " .. ctx.show(FocusUnit ~= nil)
    end,
})

add({
    id = "client.flying", kind = "guided",
    question = "In the air on a flying mount: is [flying] true?",
    steps = "Mount up where flying is allowed and take off. In the air, click Run. Answer Yes if it shows flying y.",
    run = function(ctx)
        return "flying " .. ctx.parse("[flying] y; n") .. " // flyable " .. ctx.parse("[flyable] y; n")
            .. " // advflyable " .. ctx.parse("[advflyable] y; n")
    end,
})
