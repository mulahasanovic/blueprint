-- WoWInterface keeps one Change Log per add-on, replaced on every upload, and shows BBCode, not Markdown.
-- scripts/wowi-changelog.sh <notes> <changelog> writes what we send there: every version, newest first, in BBCode.

local function write(text)
    local path = os.tmpname()
    local f = assert(io.open(path, "w"))
    f:write(text)
    f:close()
    return path
end

local function run(notes, changelog)
    local n, c = write(notes), write(changelog)
    local p = assert(io.popen("sh scripts/wowi-changelog.sh " .. n .. " " .. c))
    local out = p:read("*a")
    p:close()
    os.remove(n)
    os.remove(c)
    return out
end

local CHANGELOG = table.concat({
    "# Changelog", "", "",
    "## v1.1.0 (2026-12-20)", "",
    "The first release on the stores.", "",
    "### New", "",
    "- Ready-made macros open in a window of their own.",
    "- Its own **icon**.", "",
    "Earlier versions: [the full changelog](https://example.com/CHANGELOG.md).", "", "",
    "## v1.0.0 (2026-12-01)", "",
    "### Fixed", "",
    "- Spell ranks are explained correctly.", "",
}, "\n")

describe("the WoWInterface changelog", function()
    it("sends every version of a committed release, in BBCode", function()
        local notes = CHANGELOG:match("(## v1%.1%.0.-)\n## ")
        assert.are.equal(table.concat({
            '[size="5"]v1.1.0 (2026-12-20)[/size]', "",
            "The first release on the stores.", "",
            '[size="4"]New[/size]',
            "[list]",
            "[*]Ready-made macros open in a window of their own.",
            "[*]Its own [b]icon[/b].",
            "[/list]", "",
            '[size="5"]v1.0.0 (2026-12-01)[/size]', "",
            '[size="4"]Fixed[/size]',
            "[list]",
            "[*]Spell ranks are explained correctly.",
            "[/list]", "",
        }, "\n"), run(notes, CHANGELOG))
    end)

    it("puts a beta's generated notes above the versions already in the changelog", function()
        local out = run("## v1.2.0-beta.1 (2026-12-24)\n\n### New\n\n- Search your macros.\n", CHANGELOG)
        assert.are.equal(1, out:find('[size="5"]v1.2.0-beta.1 (2026-12-24)[/size]', 1, true))
        assert.truthy(out:find("[*]Search your macros.", 1, true))
        assert.truthy(out:find('[size="5"]v1.1.0 (2026-12-20)[/size]', 1, true))
        assert.truthy(out:find('[size="5"]v1.0.0 (2026-12-01)[/size]', 1, true))
    end)

    it("turns links into BBCode links", function()
        local notes = "## v2.0.0 (2027-01-01)\n\nSee [the guide](https://example.com/guide.md) first.\n"
        local out = run(notes, "# Changelog\n")
        assert.truthy(out:find('See [url="https://example.com/guide.md"]the guide[/url] first.', 1, true))
    end)

    it("leaves no Markdown in our real changelog", function()
        local f = assert(io.open("CHANGELOG.md"))
        local real = f:read("*a")
        f:close()
        local out = run(real:match("(## .-)\n## "), real)
        assert.falsy(out:find("\n#", 1, true))
        assert.falsy(out:find("\n%- "))
        assert.falsy(out:find("](", 1, true))
        assert.falsy(out:find("**", 1, true))
        assert.falsy(out:find("Earlier versions", 1, true))
        local versions = select(2, real:gsub("\n## v", ""))
        assert.are.equal(versions, select(2, out:gsub('%[size="5"%]v', "")))
    end)
end)
