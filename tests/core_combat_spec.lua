local wow = require("tests.helpers.wow")

local function setup()
    local env = wow.install()
    local files = { unpack(wow.CORE) }
    files[#files + 1] = "Core/Combat.lua"
    return env, env.load(files)
end

describe("Core/Combat", function()
    insulate("out of combat", function()
        it("runs at once and returns true", function()
            local env, ns = setup()
            local ran = false
            assert.is_true(ns.RunOutOfCombat("save", function() ran = true end, "Saving"))
            assert.is_true(ran)
            assert.are.equal(0, ns.PendingOutOfCombat())
            assert.are.equal(0, #env.printed)
        end)
    end)

    insulate("in combat", function()
        it("queues, tells the player once per key, and runs the latest request once", function()
            local env, ns = setup()
            env.combat = true
            local runs = {}
            for i = 1, 3 do
                assert.is_false(ns.RunOutOfCombat("save:Heal", function() runs[#runs + 1] = i end, "Heal"))
            end
            assert.are.same({}, runs)
            assert.are.equal(1, ns.PendingOutOfCombat())
            assert.are.equal(1, #env.printed)

            env.combat = false
            env.fire("PLAYER_REGEN_ENABLED")

            assert.are.same({ 3 }, runs)
            assert.are.equal(0, ns.PendingOutOfCombat())
        end)

        it("keeps the order of first request across keys", function()
            local env, ns = setup()
            env.combat = true
            local runs = {}
            ns.RunOutOfCombat("a", function() runs[#runs + 1] = "a1" end)
            ns.RunOutOfCombat("b", function() runs[#runs + 1] = "b" end)
            ns.RunOutOfCombat("a", function() runs[#runs + 1] = "a2" end)
            env.combat = false
            env.fire("PLAYER_REGEN_ENABLED")
            assert.are.same({ "a2", "b" }, runs)
        end)

        it("runs the rest of the queue when one entry errors", function()
            local env, ns = setup()
            env.combat = true
            local ran = false
            ns.RunOutOfCombat("bad", function() error("edit failed") end)
            ns.RunOutOfCombat("good", function() ran = true end)
            env.combat = false
            env.fire("PLAYER_REGEN_ENABLED")
            assert.is_true(ran)
            assert.are.equal(1, #env.errors)
            assert.are.equal(0, ns.PendingOutOfCombat())
        end)

        it("stops draining if combat starts again and keeps what didn't run", function()
            local env, ns = setup()
            env.combat = true
            local runs = {}
            ns.RunOutOfCombat("a", function()
                runs[#runs + 1] = "a"
                env.combat = true -- pulled into combat by the time the next entry would run
            end)
            ns.RunOutOfCombat("b", function() runs[#runs + 1] = "b" end)
            env.combat = false
            env.fire("PLAYER_REGEN_ENABLED")
            assert.are.same({ "a" }, runs)
            assert.are.equal(1, ns.PendingOutOfCombat())

            env.combat = false
            env.fire("PLAYER_REGEN_ENABLED")
            assert.are.same({ "a", "b" }, runs)
        end)
    end)
end)
