-- The window's colours live in one place (UI/Theme.lua), so a theme can change them all.
local ns = {}
_G.securecallfunction = function(fn, ...) return select(2, pcall(fn, ...)) end
assert(loadfile("UI/Theme.lua"))("BlueprintMacro", ns)
local Theme = ns.UI.Theme

-- How colours look: linear light, then seen normally or with red-green colour blindness (Vienot, Brettel and
-- Mollon 1999), then as CIELAB, where the distance says how different two colours look.
local SIGHT = {
    normal = { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } },
    protanopia = { { .11238, .88762, 0 }, { .11238, .88762, 0 }, { .00401, -.00401, 1 } },
    deuteranopia = { { .29275, .70725, 0 }, { .29275, .70725, 0 }, { -.02234, .02234, 1 } },
}
local function linear(name)
    local c = { Theme.rgba(name) }
    for i = 1, 3 do
        c[i] = c[i] <= .04045 and c[i] / 12.92 or ((c[i] + .055) / 1.055) ^ 2.4
    end
    return c
end
local function lab(c, sight)
    local s = {}
    for i, row in ipairs(sight) do
        s[i] = math.max(0, math.min(1, row[1] * c[1] + row[2] * c[2] + row[3] * c[3]))
    end
    local function f(t) return t > .008856 and t ^ (1 / 3) or 7.787 * t + 16 / 116 end
    local x = f((.4124 * s[1] + .3576 * s[2] + .1805 * s[3]) / .9505)
    local y = f(.2126 * s[1] + .7152 * s[2] + .0722 * s[3])
    local z = f((.0193 * s[1] + .1192 * s[2] + .9505 * s[3]) / 1.089)
    return { 116 * y - 16, 500 * (x - y), 200 * (y - z) }
end
local function apart(a, b)
    local least = math.huge
    for _, sight in pairs(SIGHT) do
        local p, q = lab(linear(a), sight), lab(linear(b), sight)
        least = math.min(least, ((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2) ^ .5)
    end
    return least
end
-- over: a see-through colour on top of b.
local function contrast(a, b, over)
    local function bright(name)
        local c = linear(name)
        if name == b and over then
            local under, top = { Theme.rgba(b) }, { Theme.rgba(over) }
            for i = 1, 3 do
                local v = under[i] * (1 - top[4]) + top[i] * top[4]
                c[i] = v <= .04045 and v / 12.92 or ((v + .055) / 1.055) ^ 2.4
            end
        end
        return .2126 * c[1] + .7152 * c[2] + .0722 * c[3] + .05
    end
    a, b = bright(a), bright(b)
    return math.max(a, b) / math.min(a, b)
end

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

    it("has only known names in its presets, and goes back to the default for an unknown one", function()
        for _, preset in ipairs(Theme.PRESETS) do
            for name, colour in pairs(preset.colours) do
                assert.is_truthy(Theme.COLOURS[name], preset.key .. "." .. name)
                assert.is_truthy(colour:match("^%x%x%x%x%x%x%x%x$"), preset.key .. "." .. name)
            end
            assert.are.equal(preset.key, Theme.use(preset.key))
        end
        assert.are.equal("blizzard", Theme.use("from the future"))
        assert.are.equal("blizzard", Theme.use(nil))
        assert.are.equal("ffff4040", Theme.hex("error"))
    end)

    it("paints filled textures again, and tells who draws only when something changed", function()
        local painted, told = nil, 0
        Theme.fill({ SetColorTexture = function(_, r, g, b) painted = { r, g, b } end }, "canvas")
        Theme.onChange(function() told = told + 1 end)
        Theme.use("contrast")
        assert.are.same({ 0, 0, 0 }, painted)
        Theme.use("contrast")
        assert.are.equal(1, told)
        Theme.use("blizzard")
        assert.are.equal(2, told)
        assert.are_not.same({ 0, 0, 0 }, painted)
    end)

    it("still tells the others when one of them fails", function()
        local told = 0
        Theme.onChange(function() error("broken") end)
        Theme.onChange(function() told = told + 1 end)
        assert.are.equal("soft", Theme.use("soft"))
        assert.are.equal(1, told)
        Theme.use("blizzard")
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

    describe("each preset's text (#62)", function()
        local TEXT = { "command", "condition", "unit", "action", "number", "code", "error", "warning", "info",
            "text", "textSummary", "textFollowed", "dimmed", "reason", "friend", "enemy", "label", "add", "counter" }
        after_each(function() Theme.use("blizzard") end)

        it("can be read on the panels and blocks", function()
            for _, preset in ipairs(Theme.PRESETS) do
                Theme.use(preset.key)
                for _, name in ipairs(TEXT) do
                    for _, behind in ipairs({ "panel", "canvas", "block" }) do
                        local c = contrast(name, behind)
                        assert.is_true(c >= (preset.key == "contrast" and 7 or 4.5),
                            ("%s: %s on %s is %.1f"):format(preset.key, name, behind, c))
                    end
                end
                local function marked(names, behind, over)
                    for _, name in ipairs(names) do
                        local c = contrast(name, behind, over)
                        -- Blizzard's own colours came first, and stay.
                        local least = preset.key == "blizzard" and 3.9 or preset.key == "contrast" and 7 or 4.5
                        assert.is_true(c >= least, ("%s: %s on %s is %.1f"):format(preset.key, name, over, c))
                    end
                end
                marked({ "command", "condition", "unit", "action", "number", "code", "warning", "text", "friend",
                    "enemy", "reason" }, "block", "partLit")
                marked({ "command", "condition", "unit", "action", "number", "code", "warning", "textFollowed",
                    "dimmed" }, "panel", "band")
                assert.is_true(contrast("muted", "canvas") >= (preset.key == "contrast" and 7 or 4.5), preset.key)
                for _, head in ipairs({ "headCommand", "headCheck", "headAction", "headNote" }) do
                    assert.is_true(contrast("number", head) >= 4.5, preset.key .. ": title on " .. head)
                end
            end
        end)

        it("can be told apart with red-green colour blindness in the preset for it", function()
            Theme.use("distinct")
            local function check(least, names)
                for i = 1, #names do
                    for j = i + 1, #names do
                        local d = apart(names[i], names[j])
                        assert.is_true(d >= least, ("%s and %s: %.1f"):format(names[i], names[j], d))
                    end
                end
            end
            check(25, { "command", "condition", "unit", "action", "number", "code", "error", "warning" })
            check(25, { "friend", "enemy" })
            check(25, { "wireYes", "wireNo" })
            check(25, { "blockLit", "error", "warning", "blockEdge" })
            check(15, { "headCommand", "headCheck", "headAction", "headNote" })
            check(25, { "choice", "choiceOn" })
        end)
    end)
end)
