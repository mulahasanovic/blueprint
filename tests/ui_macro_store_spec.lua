-- Saving, renaming, creating and deleting macros (#33), against a fake macro store.
local wow = require("tests.helpers.wow")

-- A fake game macro store: account macros from index 1, character ones from 121. Records calls.
local function fakeStore(env, account, character)
    local store = { account = account or {}, character = character or {}, calls = {} }
    _G.Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = 120, MAX_CHARACTER_MACROS = 30 } }
    _G.GetNumMacros = function() return #store.account, #store.character end
    local function at(index)
        if index <= 120 then
            return store.account, index
        end
        return store.character, index - 120
    end
    _G.GetMacroInfo = function(index)
        local list, i = at(index)
        local m = list[i]
        if m then
            return m.name, m.icon, m.body
        end
    end
    _G.EditMacro = function(index, name, icon, body)
        assert(not env.combat, "EditMacro in combat")
        local list, i = at(index)
        local m = list[i]
        m.name, m.icon, m.body = name or m.name, icon or m.icon, body or m.body
        store.calls[#store.calls + 1] = "edit " .. index
        return index
    end
    _G.CreateMacro = function(name, icon, body, perCharacter)
        assert(not env.combat, "CreateMacro in combat")
        local list = perCharacter and store.character or store.account
        list[#list + 1] = { name = name, icon = icon, body = body }
        store.calls[#store.calls + 1] = "create " .. name .. (perCharacter and " (character)" or "")
        return #list + (perCharacter and 120 or 0)
    end
    _G.DeleteMacro = function(index)
        assert(not env.combat, "DeleteMacro in combat")
        local list, i = at(index)
        table.remove(list, i)
        store.calls[#store.calls + 1] = "delete " .. index
    end
    return store
end

local function load(account, character)
    local env = wow.install()
    local store = fakeStore(env, account, character)
    local files = { unpack(wow.CORE) }
    for _, f in ipairs({ "Core/Combat.lua", "Macro/Utf8.lua", "UI/MacroList.lua", "UI/MacroStore.lua" }) do
        files[#files + 1] = f
    end
    local ns = env.load(files)
    return ns.UI.MacroStore, store, env
end

describe("UI.MacroStore names", function()
    insulate("checkName", function()
        it("accepts a fresh name, and the macro's own name when saving it again", function()
            local S = load({ { name = "HEAL", icon = 1, body = "" } })
            assert.is_nil(S.checkName("account", "SMITE"))
            assert.is_nil(S.checkName("account", "HEAL", "HEAL"))
        end)

        it("refuses empty, too long, quoted and duplicate names", function()
            local S = load({ { name = "HEAL", icon = 1, body = "" } })
            assert.are.equal("nameEmpty", S.checkName("account", "  "))
            assert.are.equal("nameTooLong", S.checkName("account", ("x"):rep(17)))
            assert.is_nil(S.checkName("account", ("ж"):rep(16)))            -- 16 letters, 32 bytes
            assert.are.equal("nameQuote", S.checkName("account", 'A"B'))
            assert.are.equal("nameTaken", S.checkName("account", "HEAL"))    -- a new macro can't take it
            assert.are.equal("nameTaken", S.checkName("account", "HEAL", "SMITE")) -- nor a rename
            assert.is_nil(S.checkName("character", "HEAL"))                 -- other tab: fine
        end)
    end)
end)

describe("UI.MacroStore saving", function()
    insulate("overwrite", function()
        it("re-finds the open macro by name and edits it in place", function()
            local S, store = load({ { name = "AAA", icon = 1, body = "/a" },
                { name = "HEAL", icon = 7, body = "/cast Heal" } })
            assert.are.same({ status = "saved", name = "HEAL" },
                S.save({ tab = "account", original = "HEAL", name = "HEAL", body = "/cast Flash Heal" }))
            assert.are.same({ "edit 2" }, store.calls)
            assert.are.equal("/cast Flash Heal", store.account[2].body)
        end)

        it("renames, and still finds the macro after another one was deleted", function()
            local S, store = load({ { name = "AAA", icon = 1, body = "/a" }, { name = "HEAL", icon = 7, body = "/x" } })
            table.remove(store.account, 1) -- Blizzard's window deleted AAA: HEAL is now index 1
            assert.are.same({ status = "saved", name = "HEALS" },
                S.save({ tab = "account", original = "HEAL", name = "HEALS", body = "/x" }))
            assert.are.same({ "edit 1" }, store.calls)
            assert.are.equal("HEALS", store.account[1].name)
        end)

        it("says so when the open macro no longer exists", function()
            local S = load({})
            assert.are.same({ status = "error", code = "macroGone" },
                S.save({ tab = "account", original = "HEAL", name = "HEAL", body = "/x" }))
        end)
    end)

    insulate("create", function()
        it("creates a new macro in the chosen tab with the question-mark icon", function()
            local S, store = load({}, {})
            assert.are.same({ status = "saved", name = "MOUNT" },
                S.save({ tab = "character", name = "MOUNT", body = "/cast Swift Mount" }))
            assert.are.same({ "create MOUNT (character)" }, store.calls)
            assert.are.equal(S.QUESTION_MARK, store.character[1].icon)
        end)

        it("refuses a full tab, a bad name and text over 255 characters", function()
            local full = {}
            for i = 1, 30 do
                full[i] = { name = "M" .. i, icon = 1, body = "" }
            end
            local S, store = load({}, full)
            assert.are.same({ status = "error", code = "tabFull" },
                S.save({ tab = "character", name = "NEW", body = "/x" }))
            assert.are.same({ status = "error", code = "nameTaken" },
                S.save({ tab = "character", name = "M3", body = "/x" }))
            assert.are.same({ status = "error", code = "overLimit" },
                S.save({ tab = "account", name = "LONG", body = ("x"):rep(256) }))
            assert.are.same({}, store.calls)
        end)
    end)

    insulate("in combat", function()
        it("queues the save, tells the player, and runs only the latest once combat ends", function()
            local S, store, env = load({ { name = "HEAL", icon = 7, body = "/x" } })
            env.combat = true
            local function save(body)
                return S.save({ tab = "account", original = "HEAL", name = "HEAL", body = body }).status
            end
            assert.are.equal("queued", save("/one"))
            assert.are.equal("queued", save("/two"))
            assert.are.same({}, store.calls)
            assert.are.equal(1, #env.printed)
            env.combat = false
            env.fire("PLAYER_REGEN_ENABLED")
            assert.are.same({ "edit 1" }, store.calls)
            assert.are.equal("/two", store.account[1].body)
        end)
    end)
end)

describe("UI.MacroStore after combat", function()
    insulate("onDone", function()
        it("reports a queued save's result once combat ends, so the window can update (found in game)", function()
            local S, store, env = load({ { name = "HEAL", icon = 7, body = "/x" } })
            local done = {}
            env.combat = true
            S.save({ tab = "account", original = "HEAL", name = "HEAL", body = "/new" }, function(r)
                done[#done + 1] = r
            end)
            assert.are.same({}, done)
            env.combat = false
            env.fire("PLAYER_REGEN_ENABLED")
            assert.are.same({ { status = "saved", name = "HEAL" } }, done)
            assert.are.equal("/new", store.account[1].body)
        end)
    end)
end)

describe("UI.MacroStore deleting", function()
    insulate("delete", function()
        it("deletes the macro found by name, and queues in combat", function()
            local S, store, env = load({ { name = "AAA", icon = 1, body = "" },
                { name = "HEAL", icon = 7, body = "" } })
            assert.are.same({ status = "deleted", name = "HEAL" }, S.delete("account", "HEAL"))
            assert.are.same({ "delete 2" }, store.calls)
            assert.are.same({ status = "error", code = "macroGone" }, S.delete("account", "HEAL"))
            env.combat = true
            assert.are.equal("queued", S.delete("account", "AAA").status)
            env.combat = false
            env.fire("PLAYER_REGEN_ENABLED")
            assert.are.same({ "delete 2", "delete 1" }, store.calls)
        end)
    end)
end)
