-- Loads Macro/ files the way the game does: loadfile(path)(addonName, ns), one shared ns, in TOC
-- order (docs/spec/profiles.md → Loading). Returns ns.Macro.
--
--   local Macro = require("tests.helpers.macro").load()
local M = {}

-- Every Macro/ file in TOC order. Keep in sync with BlueprintMacro.toc.
M.FILES = {
    "Macro/Utf8.lua",
    "Macro/Typos.lua",
    "Macro/Commands.lua",
    "Macro/Conditionals.lua",
    "Macro/Profiles/Forever.lua",
    "Macro/Profiles/Retail.lua",
    "Macro/Profiles/ClassicEra.lua",
    "Macro/Lexer.lua",
    "Macro/Parser.lua",
    "Macro/Validator.lua",
    "Macro/Explainer.lua",
    "Macro/Compiler.lua",
    "Macro/Edits.lua",
}

function M.load(paths)
    local ns = {}
    for _, path in ipairs(paths or M.FILES) do
        assert(loadfile(path))("BlueprintMacro", ns)
    end
    return ns.Macro
end

return M
