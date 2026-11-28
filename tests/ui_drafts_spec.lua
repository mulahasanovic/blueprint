-- Drafts across /reload and logout (#34): one per character. No frames.
local function load()
    local ns = {}
    assert(loadfile("UI/Drafts.lua"))("BlueprintMacro", ns)
    return ns.UI.Drafts
end

describe("UI.Drafts", function()
    it("keys drafts by character and realm", function()
        assert.are.equal("Nergajin-Forever", load().key("Nergajin", "Forever"))
    end)

    it("saves and loads a character's draft, and forgets an empty one", function()
        local D, db = load(), { drafts = {} }
        D.save(db, "A-R", { text = "/cast X", open = { tab = "account", name = "HEAL" }, icon = 135907 })
        assert.are.same({ text = "/cast X", open = { tab = "account", name = "HEAL" }, icon = 135907 },
            D.load(db, "A-R"))
        assert.is_nil(D.load(db, "B-R"))
        D.save(db, "A-R", { text = "" })
        assert.is_nil(db.drafts["A-R"])
    end)

    it("reopens the draft's macro when it still exists, with the unsaved text", function()
        local D = load()
        local find = function(tab, name)
            if tab == "account" and name == "HEAL" then
                return { tab = tab, name = name, body = "/cast Old", icon = 1 }
            end
        end
        local r = D.resolve({ text = "/cast New", open = { tab = "account", name = "HEAL" } }, find)
        assert.are.same({ tab = "account", name = "HEAL", body = "/cast Old", icon = 1 }, r.open)
        assert.are.equal("/cast New", r.text)
    end)

    it("brings the text back as a new macro when its macro was deleted meanwhile", function()
        local D = load()
        local r = D.resolve({ text = "/cast New", open = { tab = "account", name = "GONE" }, name = "GONE" },
            function() end)
        assert.is_nil(r.open)
        assert.are.equal("/cast New", r.text)
        assert.are.equal("GONE", r.name) -- the name comes back too, ready for Save
        assert.is_nil(D.resolve(nil, function() end))
    end)
end)
