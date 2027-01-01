-- Shared WoW stub for busted specs of Core/ and UI/ (CLAUDE.md → Tests outside Macro/).
-- Use inside an `insulate` block: install() writes globals, and insulate restores them.
--
--   local wow = require("tests.helpers.wow")
--   local env = wow.install()
--   local ns = env.load({ "Locales/enUS.lua", "Core/Init.lua", "Core/Events.lua" })
--   env.fire("PLAYER_REGEN_ENABLED")
local M = {}

M.ADDON_NAME = "BlueprintMacro"

function M.install()
    local env = { frames = {}, errors = {}, printed = {}, combat = false }

    -- Frames: only what Core uses. Events are delivered by env.fire.
    _G.CreateFrame = function()
        local frame = { events = {}, scripts = {} }
        function frame:RegisterEvent(event) self.events[event] = true end
        function frame:UnregisterEvent(event) self.events[event] = nil end
        function frame:IsEventRegistered(event) return self.events[event] == true end
        function frame:SetScript(name, fn) self.scripts[name] = fn end
        env.frames[#env.frames + 1] = frame
        return frame
    end

    function env.fire(event, ...)
        for _, frame in ipairs(env.frames) do
            if frame.events[event] and frame.scripts.OnEvent then
                frame.scripts.OnEvent(frame, event, ...)
            end
        end
    end

    function env.isRegistered(event)
        for _, frame in ipairs(env.frames) do
            if frame.events[event] then
                return true
            end
        end
        return false
    end

    -- Combat lockdown, switchable from the spec: env.combat = true.
    _G.InCombatLockdown = function() return env.combat end

    -- Errors go to env.errors, like the default handler would show them.
    local function handler(msg) env.errors[#env.errors + 1] = tostring(msg) end
    _G.geterrorhandler = function() return handler end
    _G.securecallfunction = function(fn, ...)
        local results = { pcall(fn, ...) }
        if not results[1] then
            handler(results[2])
            return
        end
        return unpack(results, 2)
    end

    _G.WOW_PROJECT_ID = 18 -- Forever

    _G.print = function(...)
        env.printed[#env.printed + 1] = table.concat({ ... }, " ")
    end

    _G.C_AddOns = { GetAddOnMetadata = function() return "@project-version@" end }
    _G.SlashCmdList = {}

    -- Loads add-on files in TOC order with the same (addonName, ns) the client passes.
    function env.load(paths, ns)
        ns = ns or {}
        for _, path in ipairs(paths) do
            assert(loadfile(path))(M.ADDON_NAME, ns)
        end
        return ns
    end

    return env
end

-- The files every Core spec needs, in TOC order.
M.CORE = { "Locales/enUS.lua", "Core/Init.lua", "Core/Events.lua" }

return M
