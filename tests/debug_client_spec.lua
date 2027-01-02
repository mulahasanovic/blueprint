-- The checks for a client we don't support yet (Debug/Client.lua): what they report.
local wow = require("tests.helpers.wow")

describe("Debug/Client", function()
    insulate("the automatic checks", function()
        it("name the commands and conditions the client lacks", function()
            local env = wow.install()
            local files = { unpack(wow.CORE) }
            for _, path in ipairs(require("tests.helpers.macro").FILES) do
                files[#files + 1] = path
            end
            local ns = env.load(files)
            ns.DebugCases = {}
            assert(loadfile("Debug/Client.lua"))("BlueprintMacro", ns)
            local run = {}
            for _, case in ipairs(ns.DebugCases) do
                run[case.id] = case.run
            end

            for _, entry in ipairs(ns.Macro.Commands.ALL) do
                if entry.name ~= "focus" then
                    _G["SLASH_TEST_" .. entry.name:upper() .. "1"] = "/" .. entry.name:upper()
                end
            end
            assert.are.equal("missing 1: focus", run["client.commands"]())

            -- It doesn't know [flying], so that's true. [outdoors] is true now, [spec:99] is false.
            local ctx = { parse = function(options)
                local yes = options:find("[flying]", 1, true) or options:find("[outdoors]", 1, true)
                return yes and 'result="y" target=nil' or 'result="n" target=nil'
            end }
            local real = #ns.Macro.Conditionals.ALL - 2
            assert.are.equal("real " .. real .. " // undecided 2: flying outdoors // errors 0",
                run["client.conditions"](ctx))

            -- Templar's Verdict (1) is Final Verdict (2) now; Smite (3) isn't on the list, and 9 is gone.
            local names = { "Templar's Verdict", "Final Verdict", "Smite" }
            _G.C_Spell = { GetSpellName = function(id) return names[id] end,
                GetBaseSpell = function(id) return id == 2 and 1 or id end,
                GetOverrideSpell = function(id) return id == 1 and 2 or id end }
            ns.Lookups = { spells = function() return { { name = names[2], id = 2 }, { name = names[3], id = 3 } } end,
                spell = function(name) return name == names[2] and { id = 2, known = true } or nil end }
            ns.ClassSpells = { [2] = { 1, 2, 9 } }
            local show = function(...) return (tostring((...)) .. " " .. tostring((select(2, ...)))) end
            assert.are.equal("1 // Final Verdict=2 true / Templar's Verdict=nil nil",
                run["client.overrides"]({ show = show }))
            assert.are.equal("3 spells // without a name 1: 9 // yours, not listed 1: Smite=3",
                run["client.class_list"]({ show = tostring }))
            _G.C_Spell = nil

            -- Classic Era has FocusUnit, but no focus after it.
            _G.UnitExists, _G.FocusUnit = function() return false end, function() end
            assert.are.equal("exists n // unit false // command true", run["client.focus"]({ show = tostring,
                parse = function(options) return options == "[@focus,exists] y; n" and "n" or "?" end }))
            _G.UnitExists, _G.FocusUnit = nil, nil
        end)
    end)
end)
