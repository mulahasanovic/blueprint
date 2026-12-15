local wow = require("tests.helpers.wow")

-- The entry in the game's add-on menu by the minimap (#46).
describe("Core/Compartment", function()
    local function load(frame)
        local env = wow.install()
        _G.AddonCompartmentFrame = frame
        local files = { unpack(wow.CORE) }
        files[#files + 1] = "Core/Compartment.lua"
        return env.load(files), env
    end

    insulate("with the add-on menu", function()
        it("adds one entry that opens and closes the window, with a tooltip", function()
            local entries = {}
            local ns = load({ RegisterAddon = function(_, entry) entries[#entries + 1] = entry end })
            local toggled = 0
            ns.UI = { Toggle = function() toggled = toggled + 1 end }
            assert.are.equal(1, #entries)
            assert.are.equal("Blueprint Macro", entries[1].text)
            entries[1].func()
            assert.are.equal(1, toggled)

            local shown = {}
            _G.GameTooltip = {
                SetOwner = function(_, owner) shown.owner = owner end,
                SetText = function(_, text) shown.title = text end,
                AddLine = function(_, text) shown.line = text end,
                Show = function() shown.visible = true end,
                Hide = function() shown.visible = false end,
            }
            entries[1].funcOnEnter("the button")
            assert.are.same({ owner = "the button", title = "Blueprint Macro",
                line = "Click to open or close the window.", visible = true }, shown)
            entries[1].funcOnLeave()
            assert.is_false(shown.visible)
        end)
    end)

    insulate("without it", function()
        it("loads without an error", function()
            local _, env = load(nil)
            assert.are.equal(0, #env.errors)
        end)
    end)
end)
