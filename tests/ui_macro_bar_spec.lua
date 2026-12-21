-- Searching your macros (#99): matches by name first, then by text, and the rest after them, greyed out.
local wow = require("tests.helpers.wow")

local function load()
    local env = wow.install()
    local files = { unpack(wow.CORE) }
    files[#files + 1] = "UI/Search.lua"
    files[#files + 1] = "UI/MacroList.lua"
    files[#files + 1] = "UI/MacroBar.lua"
    return env.load(files)
end

local function macro(name, body) return { name = name, body = body, tab = "account" } end

local MOUNT = macro("Mount", "/cast Swift Mount")
local HEAL = macro("heal", "/cast Flash Heal")
local FLASH = macro("Flash", "/cast Flash of Light")
local SMITE = macro("Smite", "/cast Smite")
local ALL = { MOUNT, HEAL, FLASH, SMITE }

local function shown(arranged)
    local out = {}
    for i, slot in ipairs(arranged) do
        out[i] = slot.entry.name .. (slot.dim and " (grey)" or "")
    end
    return out
end

describe("UI.MacroBar.arrange", function()
    insulate("", function()
        local MacroBar = load().UI.MacroBar

        it("keeps every macro in its slot when nothing is searched", function()
            local arranged, found = MacroBar.arrange(ALL, "")
            assert.are.same({ "Mount", "heal", "Flash", "Smite" }, shown(arranged))
            assert.is_nil(found)
            assert.are.same(shown(arranged), shown((MacroBar.arrange(ALL, "   "))))
        end)

        it("puts name matches first, then text matches, then the rest greyed out", function()
            local arranged, found = MacroBar.arrange(ALL, "flash")
            assert.are.same({ "Flash", "heal", "Mount (grey)", "Smite (grey)" }, shown(arranged))
            assert.are.equal(2, found)
        end)

        it("keeps slot order inside each group, and ignores capitals and spaces around it", function()
            local arranged, found = MacroBar.arrange(ALL, " CAST ")
            assert.are.same({ "Mount", "heal", "Flash", "Smite" }, shown(arranged))
            assert.are.equal(4, found)
            local byName = MacroBar.arrange({ SMITE, macro("Smite 2", ""), FLASH }, "smite")
            assert.are.same({ "Smite", "Smite 2", "Flash (grey)" }, shown(byName))
        end)

        it("greys out everything when nothing matches, and copes with a macro without text", function()
            local arranged, found = MacroBar.arrange({ MOUNT, macro("Empty", nil) }, "zzz")
            assert.are.same({ "Mount (grey)", "Empty (grey)" }, shown(arranged))
            assert.are.equal(0, found)
        end)
    end)
end)
