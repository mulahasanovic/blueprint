-- Coverage of the enUS strings the Explainer needs (docs/spec/explainer.md → Locale).
-- Wording is reviewed by hand; this only checks that every key exists and has the right placeholders.
local Macro = require("tests.helpers.macro").load()

local ns = {}
assert(loadfile("Locales/enUS.lua"))("BlueprintMacro", ns)
local L = ns.L

local function has(key)
    return type(rawget(L, key)) == "string"
end

local function placeholders(text)
    local out = {}
    for name in text:gmatch("{([%w_]+)}") do
        out[name] = true
    end
    return out
end

describe("Explainer strings", function()
    it("phrase every conditional, negated too, with {unit} on unit conditions", function()
        for _, c in ipairs(Macro.Conditionals.ALL) do
            local keys = { "COND_" .. c.name, "COND_NO_" .. c.name }
            if c.args == "optional" then
                keys[#keys + 1] = "COND_" .. c.name .. "_ARGS"
                keys[#keys + 1] = "COND_NO_" .. c.name .. "_ARGS"
            end
            for _, key in ipairs(keys) do
                assert.is_true(has(key), "missing " .. key)
                local p = placeholders(L[key])
                assert.are.equal(c.about == "unit", p.unit == true, key .. " {unit}")
                local wantsArgs = key:find("_ARGS$") ~= nil or c.args == "required"
                assert.are.equal(wantsArgs, p.args == true, key .. " {args}")
            end
        end
    end)

    it("have a message for every diagnostic code", function()
        for _, code in ipairs(Macro.Validator.CODES) do
            assert.is_true(has("DIAG_" .. code), "missing DIAG_" .. code)
        end
        for _, key in ipairs({ "DIAG_unknownCondition_NO", "DIAG_DID_YOU_MEAN", "DIAG_badArg_none",
            "DIAG_badArg_missing", "DIAG_wrongSide_enemy", "DIAG_noFocus_command",
            "DIAG_unknownCondition_elsewhere", "DIAG_unknownCondition_elsewhere_NO" }) do
            assert.is_true(has(key), "missing " .. key)
        end
    end)

    it("name every equipment slot and the common units", function()
        for n = 1, 19 do
            assert.is_true(has("SLOT_" .. n), "missing SLOT_" .. n)
        end
        for _, unit in ipairs({ "player", "target", "focus", "mouseover", "pet", "cursor", "none",
            "targettarget", "focustarget", "pettarget", "vehicle" }) do
            assert.is_true(has("UNIT_" .. unit), "missing UNIT_" .. unit)
        end
        for _, pattern in ipairs({ "party", "raid", "arena", "boss", "partypet" }) do
            assert.is_true(placeholders(L["UNIT_" .. pattern .. "_N"] or "").n, "UNIT_" .. pattern .. "_N {n}")
        end
    end)

    it("have list templates for and, or and then", function()
        for _, list in ipairs({ "AND", "OR", "THEN" }) do
            for _, form in ipairs({ "_2", "_SEP", "_MORE" }) do
                assert.is_true(has("LIST_" .. list .. form), "missing LIST_" .. list .. form)
            end
        end
    end)

    it("have the sentence templates the Explainer uses", function()
        for _, key in ipairs({
            "EXPLAIN_FIRST", "EXPLAIN_FIRST_IF", "EXPLAIN_OTHERWISE", "EXPLAIN_OTHERWISE_IF", "EXPLAIN_UNREACHABLE",
            "EXPLAIN_DOES_NOTHING", "EXPLAIN_ON", "EXPLAIN_NO_TOGGLE", "EXPLAIN_SLOT", "EXPLAIN_BAG_SLOT",
            "EXPLAIN_ITEM_ID", "EXPLAIN_UNKNOWN_COND", "EXPLAIN_UNKNOWN_COND_NO", "EXPLAIN_SEQUENCE",
            "EXPLAIN_RANDOM", "EXPLAIN_RESET", "EXPLAIN_RESET_SECONDS", "EXPLAIN_INERT", "EXPLAIN_INDENTED",
            "EXPLAIN_CHAT", "EXPLAIN_LUA", "EXPLAIN_RAW", "EXPLAIN_UNKNOWN_COMMAND", "EXPLAIN_SHOWTOOLTIP",
            "EXPLAIN_SHOWTOOLTIP_AUTO", "EXPLAIN_SHOW", "EXPLAIN_SHOW_AUTO", "EXPLAIN_META_CASE", "EXPLAIN_NOTE",
            "EXPLAIN_DASH_NOTE", "EXPLAIN_IGNORED_TEXT", "EXPLAIN_CMD_GENERIC", "EXPLAIN_CMD_GENERIC_EMPTY",
        }) do
            assert.is_true(has(key), "missing " .. key)
        end
        for _, word in ipairs({ "target", "combat", "shift", "ctrl", "alt" }) do
            assert.is_true(has("RESET_" .. word), "missing RESET_" .. word)
        end
    end)

    it("have a template for the common commands", function()
        for _, cmd in ipairs({ "cast", "use", "target", "focus", "assist", "startattack", "stopattack",
            "stopcasting", "stopmacro", "cancelaura", "cancelform", "equip", "petattack", "dismount",
            "click", "targetmarker", "cleartarget", "clearfocus", "targetenemy", "usetoy" }) do
            assert.is_true(has("EXPLAIN_CMD_" .. cmd), "missing EXPLAIN_CMD_" .. cmd)
        end
    end)
end)
