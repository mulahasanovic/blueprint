local wow = require("tests.helpers.wow")

describe("Core/Events", function()
    insulate("an error in one handler", function()
        it("reaches the error handler and the next handler still runs", function()
            local env = wow.install()
            local ns = env.load(wow.CORE)
            local ran = {}
            ns.On("TEST_EVENT", function() error("boom") end)
            ns.On("TEST_EVENT", function(event, a) ran[#ran + 1] = event .. ":" .. a end)

            env.fire("TEST_EVENT", "x")

            assert.are.same({ "TEST_EVENT:x" }, ran)
            assert.are.equal(1, #env.errors)
            assert.truthy(env.errors[1]:find("boom", 1, true))
        end)
    end)

    insulate("ns.Off", function()
        it("removes the handler and unregisters the event once none are left", function()
            local env = wow.install()
            local ns = env.load(wow.CORE)
            local calls = 0
            local function once(event)
                calls = calls + 1
                ns.Off(event, once)
            end
            local other = 0
            ns.On("TEST_EVENT", once)
            ns.On("TEST_EVENT", function() other = other + 1 end)

            env.fire("TEST_EVENT")
            env.fire("TEST_EVENT")

            assert.are.equal(1, calls)
            assert.are.equal(2, other) -- removing `once` mid-loop didn't skip its neighbour
            assert.is_true(env.isRegistered("TEST_EVENT"))
        end)

        it("unregisters an event with no handlers left", function()
            local env = wow.install()
            local ns = env.load(wow.CORE)
            local function fn() end
            ns.On("TEST_EVENT", fn)
            ns.Off("TEST_EVENT", fn)
            assert.is_false(env.isRegistered("TEST_EVENT"))
        end)
    end)
end)

describe("Core/Slash", function()
    insulate("a bare /bpm", function()
        it("toggles the main window, and /bpm version still prints the version", function()
            local env = wow.install()
            local files = { unpack(wow.CORE) }
            files[#files + 1] = "Core/Slash.lua"
            local ns = env.load(files)
            local toggled = 0
            ns.UI = { Toggle = function() toggled = toggled + 1 end }
            _G.SlashCmdList.BLUEPRINTMACRO("")
            assert.are.equal(1, toggled)
            _G.SlashCmdList.BLUEPRINTMACRO("version")
            assert.are.equal(1, toggled)
            assert.truthy(env.printed[#env.printed]:find("version", 1, true))
        end)
    end)
end)
