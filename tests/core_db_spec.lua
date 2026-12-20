local wow = require("tests.helpers.wow")

local function setup()
    local env = wow.install()
    local files = { unpack(wow.CORE) }
    files[#files + 1] = "Core/DB.lua"
    return env, env.load(files)
end

describe("Core/DB", function()
    insulate("a fresh install", function()
        it("creates the current schema", function()
            local env, ns = setup()
            _G.BlueprintMacroDB = nil
            env.fire("ADDON_LOADED", wow.ADDON_NAME)
            assert.are.same({ schemaVersion = ns.SCHEMA_VERSION, debug = { results = {} }, drafts = {}, window = {},
                theme = "blizzard" }, ns.db)
        end)
    end)

    insulate("ADDON_LOADED", function()
        it("ignores other add-ons and stops listening after ours", function()
            local env, ns = setup()
            env.fire("ADDON_LOADED", "SomeOtherAddon")
            assert.is_nil(ns.db)
            assert.is_true(env.isRegistered("ADDON_LOADED"))
            env.fire("ADDON_LOADED", wow.ADDON_NAME)
            assert.is_table(ns.db)
            assert.is_false(env.isRegistered("ADDON_LOADED"))
        end)
    end)

    insulate("migration 1", function()
        it("keeps existing debug results", function()
            local env, ns = setup()
            local results = { case1 = { status = "yes" } }
            _G.BlueprintMacroDB = { debug = { results = results } }
            env.fire("ADDON_LOADED", wow.ADDON_NAME)
            assert.are.equal(results, ns.db.debug.results)
            assert.are.equal(ns.SCHEMA_VERSION, ns.db.schemaVersion)
        end)

        it("is safe to run twice", function()
            local env = wow.install()
            local first = { schemaVersion = 0 }
            _G.BlueprintMacroDB = first
            local files = { unpack(wow.CORE) }
            files[#files + 1] = "Core/DB.lua"
            env.load(files)
            env.fire("ADDON_LOADED", wow.ADDON_NAME)
            local snapshot = { schemaVersion = first.schemaVersion, debug = first.debug, drafts = first.drafts,
                window = first.window, theme = first.theme }
            first.schemaVersion = 0 -- force the migration to run again on the same data
            local env2 = wow.install()
            env2.load(files)
            env2.fire("ADDON_LOADED", wow.ADDON_NAME)
            assert.are.same(snapshot, first)
        end)
    end)

    insulate("a newer schema", function()
        it("is left untouched and the player is told", function()
            local env, ns = setup()
            local saved = { schemaVersion = 999, future = true }
            _G.BlueprintMacroDB = saved
            env.fire("ADDON_LOADED", wow.ADDON_NAME)
            assert.are.same({ schemaVersion = 999, future = true }, ns.db)
            assert.are.equal(1, #env.printed)
        end)
    end)
end)

describe("Core/DB schema 2 (#34)", function()
    insulate("from schema 1", function()
        it("keeps the debug results and adds drafts and window settings", function()
            local env, ns = setup()
            local results = { ["ui.open"] = { status = "yes" } }
            _G.BlueprintMacroDB = { schemaVersion = 1, debug = { results = results } }
            env.fire("ADDON_LOADED", wow.ADDON_NAME)
            assert.are.equal(ns.SCHEMA_VERSION, ns.db.schemaVersion)
            assert.are.equal(results, ns.db.debug.results)
            assert.are.same({}, ns.db.drafts)
            assert.are.same({}, ns.db.window)
        end)
    end)

    insulate("defaults", function()
        it("only fill keys that are missing, never overwriting saved values", function()
            local env, ns = setup()
            local drafts = { ["Bob-Realm"] = { text = "/cast X" } }
            _G.BlueprintMacroDB = { schemaVersion = 2, debug = { results = {} }, drafts = drafts,
                window = { point = "TOPLEFT", x = 10, y = -20 } }
            env.fire("ADDON_LOADED", wow.ADDON_NAME)
            assert.are.equal(drafts, ns.db.drafts)
            assert.are.same({ point = "TOPLEFT", x = 10, y = -20 }, ns.db.window)
        end)
    end)

    insulate("running twice", function()
        it("gives the same table", function()
            local files = { unpack(wow.CORE) }
            files[#files + 1] = "Core/DB.lua"
            local saved = { schemaVersion = 1, debug = { results = {} } }
            local env = wow.install()
            _G.BlueprintMacroDB = saved
            env.load(files)
            env.fire("ADDON_LOADED", wow.ADDON_NAME)
            local first = { drafts = saved.drafts, window = saved.window, schemaVersion = saved.schemaVersion }
            saved.schemaVersion = 1 -- run migration 2 again on the same data
            local env2 = wow.install()
            env2.load(files)
            env2.fire("ADDON_LOADED", wow.ADDON_NAME)
            assert.are.same(first,
                { drafts = saved.drafts, window = saved.window, schemaVersion = saved.schemaVersion })
        end)
    end)
end)

describe("Core/DB schema 3 (#62)", function()
    insulate("from schema 2", function()
        it("adds the default colours, keeps a saved choice, and is safe to run twice", function()
            for _, saved in ipairs({ "blizzard", "soft" }) do
                local db = { schemaVersion = 2, debug = { results = {} }, drafts = {}, window = { x = 1 },
                    theme = saved ~= "blizzard" and saved or nil }
                for _ = 1, 2 do
                    db.schemaVersion = 2
                    local env = setup()
                    _G.BlueprintMacroDB = db
                    env.fire("ADDON_LOADED", wow.ADDON_NAME)
                    assert.are.same({ schemaVersion = 3, debug = { results = {} }, drafts = {}, window = { x = 1 },
                        theme = saved }, db)
                end
            end
        end)
    end)
end)
