-- Which versions of the game a release is for (#111): the numbers after "## Interface:" in the TOC. The packager tells
-- CurseForge and Wago, and scripts/game-versions.sh writes them out for WoWInterface and for the check before a tag.
local Macro = require("tests.helpers.macro").load()

local function sh(command)
    local p = assert(io.popen(command .. " 2>&1; echo \"exit $?\""))
    local out = p:read("*a")
    p:close()
    local text, code = out:match("^(.-)exit (%d+)\n$")
    return (text:gsub("\n$", "")), tonumber(code)
end

local function file(text)
    local path = os.tmpname()
    local f = assert(io.open(path, "w"))
    f:write(text)
    f:close()
    return path
end

local function versions(toc)
    local path = file(toc)
    local out, code = sh("sh scripts/game-versions.sh " .. path)
    os.remove(path)
    return out, code
end

describe("the versions of the game in the TOC", function()
    it("are the ones that have rules of their own", function()
        -- The first digits of an interface number, and WOW_PROJECT_ID in that game.
        local projects = { ["1.60"] = 18, ["1.15"] = 2, ["12.1"] = 1 }
        local found = {}
        for version in sh("sh scripts/game-versions.sh BlueprintMacro.toc"):gmatch("[^,]+") do
            local project = projects[version:match("^%d+%.%d+")]
            assert.is_truthy(project, version .. " has no rules (Macro/Profiles)")
            assert.are.equal(project, Macro.Profiles.forProject(project).project)
            found[project] = true
        end
        for name, profile in pairs(Macro.Profiles) do
            if type(profile) == "table" and profile.project then
                assert.is_true(found[profile.project], name .. " isn't in the TOC")
            end
        end
    end)
end)

describe("scripts/game-versions.sh", function()
    it("turns interface numbers into versions", function()
        assert.are.equal("1.60.1", (versions("## Interface: 16001\n## Title: X\n")))
        assert.are.equal("1.60.1,12.1.7,1.15.9,5.5.4,2.5.6,12.2.0",
            (versions("## Interface: 16001, 120107,11509 , 50504, 20506, 120200\r\n## Title: X\r\n")))
    end)

    it("stops when there's no number, or something else between them", function()
        for _, toc in ipairs({ "## Title: X\n", "## Interface:\n", "## Interface: 16001, retail\n",
            "## Interface: 16001 120107\n" }) do
            local out, code = versions(toc)
            assert.are.equal(1, code, toc)
            assert.is_truthy(out:find("Interface", 1, true))
        end
    end)
end)

describe("scripts/check-stores.sh", function()
    -- Parts of the stores' public lists, as they were on 2027-01-02.
    local WOWI = '[{"id":"12.1.7","name":"Midnight Patch","game":"Retail"},{"id":"1.60.1","game":"Forever"}]'
    local WAGO = '{"patches":{"retail":["12.1.7","12.1.5"],"forever":["1.60.1"]}}'

    local function check(toc, wowi, wago)
        local t, a, b = file(toc), file(wowi), file(wago)
        local out, code = sh(("WOWI_VERSIONS_URL=file://%s WAGO_VERSIONS_URL=file://%s sh scripts/check-stores.sh %s")
            :format(a, b, t))
        for _, path in ipairs({ t, a, b }) do os.remove(path) end
        return out, code
    end

    if select(2, sh("command -v curl")) ~= 0 then
        pending("needs curl")
        return
    end

    it("passes when both stores know every version", function()
        local out, code = check("## Interface: 16001, 120107\n", WOWI, WAGO)
        assert.are.equal(0, code, out)
        assert.is_truthy(out:find("1.60.1,12.1.7", 1, true))
    end)

    it("names the store and the version it doesn't know", function()
        local out, code = check("## Interface: 16001, 120105\n", WOWI, WAGO)
        assert.are.equal(1, code)
        assert.is_truthy(out:find("WoWInterface doesn't know 12.1.5", 1, true))
        assert.is_nil(out:find("Wago doesn't", 1, true))
    end)

    it("doesn't take part of a version for the whole", function()
        local _, code = check("## Interface: 20107\n", WOWI, WAGO) -- 2.1.7 is in "12.1.7"
        assert.are.equal(1, code)
    end)

    it("fails when a store sends something else", function()
        local out, code = check("## Interface: 16001\n", "", WAGO)
        assert.are.equal(1, code)
        assert.is_truthy(out:find("WoWInterface", 1, true))
    end)
end)
