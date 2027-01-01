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
        end)
    end)
end)
