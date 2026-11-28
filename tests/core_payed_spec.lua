local wow = require("tests.helpers.wow")

-- The /payed easter egg (user: misspell /played and see what your play time would cost): this
-- character's played time as months nonstop, priced at a basic monthly subscription.
describe("Core/Payed", function()
    local HOUR = 3600

    local function load()
        local env = wow.install()
        env.asked = 0
        _G.RequestTimePlayed = function() env.asked = env.asked + 1 end
        local ns = env.load({ "Locales/enUS.lua", "Core/Init.lua", "Core/Events.lua", "Core/Payed.lua" })
        return env, ns
    end

    insulate("the maths", function()
        it("turns seconds played into hours, 30-day months and the subscription price", function()
            local _, ns = load()
            assert.are.same({ hours = 720, months = 1, cost = 14.99 }, ns.Payed.summary(720 * HOUR))
            local s = ns.Payed.summary(1234 * HOUR + 1800) -- half an hour more is still 1,234 hours
            assert.are.equal(1234, s.hours)
            assert.are.equal(1234 / 720, s.months)
        end)
    end)

    insulate("/payed", function()
        it("asks for the played time and prints the cost when it arrives", function()
            local env, ns = load()
            SlashCmdList.BLUEPRINTPAYED("")
            assert.are.equal(1, env.asked)
            env.fire("TIME_PLAYED_MSG", 1234 * HOUR, 10 * HOUR)
            local line = env.printed[#env.printed]
            assert.truthy(line:find("1,234 hours played: 1.7 months nonstop. At $14.99 a month, that's "
                .. "$25.69 of subscription.", 1, true), line)
            assert.is_not_nil(ns.Payed)
        end)

        it("stays quiet when the played time comes from /played", function()
            local env = load()
            local before = #env.printed
            env.fire("TIME_PLAYED_MSG", 1234 * HOUR, 10 * HOUR)
            assert.are.equal(before, #env.printed)
        end)
    end)
end)
