-- The window's colours live in one place (UI/Theme.lua), so a theme can change them all.
local ns = {}
assert(loadfile("UI/Theme.lua"))("BlueprintMacro", ns)
local Theme = ns.UI.Theme

-- Every UI file the TOC loads, with its code (comments removed).
local function uiFiles()
    local files = {}
    for line in io.lines("BlueprintMacro.toc") do
        local path = line:match("^(UI\\.-%.lua)%s*$")
        if path then
            path = path:gsub("\\", "/")
            local code = {}
            for l in io.lines(path) do
                code[#code + 1] = (l:gsub("%-%-.*$", ""))
            end
            files[#files + 1] = { path = path, code = code }
        end
    end
    return files
end

describe("UI.Theme", function()
    it("gives a colour as text for colour codes and as numbers for textures", function()
        assert.are.equal("ffff4040", Theme.hex("error"))
        local r, g, b, a = Theme.rgba("error")
        assert.are.equal(1, r)
        assert.is_near(0.25, g, 0.005)
        assert.is_near(0.25, b, 0.005)
        assert.are.equal(1, a)
        assert.is_near(0.16, (select(4, Theme.rgba("band"))), 0.005)
    end)

    it("writes every colour as AARRGGBB", function()
        for name, colour in pairs(Theme.COLOURS) do
            assert.is_truthy(colour:match("^%x%x%x%x%x%x%x%x$"), name)
        end
    end)

    it("reports a colour name that doesn't exist", function()
        assert.has_error(function() Theme.hex("eror") end, "Unknown theme colour: eror")
        assert.has_error(function() Theme.rgba("eror") end, "Unknown theme colour: eror")
    end)

    it("loads before every other UI file", function()
        assert.are.equal("UI/Theme.lua", uiFiles()[1].path)
    end)

    it("is the only UI file with colours in it", function()
        local found = {}
        for _, file in ipairs(uiFiles()) do
            if file.path ~= "UI/Theme.lua" then
                for i, l in ipairs(file.code) do
                    if l:match("Set%a*Colou?r%a*%(%s*[%d.]") or l:match("CreateColor%(%s*[%d.]")
                        or l:match('["c]%x%x%x%x%x%x%x%x["|]') or l:match("{%s*[%d.]+,%s*[%d.]+,%s*[%d.]+%s*[,}]") then
                        found[#found + 1] = file.path .. ":" .. i
                    end
                end
            end
        end
        assert.are.same({}, found)
    end)
end)
