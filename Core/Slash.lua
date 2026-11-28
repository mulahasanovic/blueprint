local _, ns = ...
local L = ns.L

local subcommands = {}

-- Other files add "/bpm <word>" handlers here.
function ns.RegisterSlash(word, fn)
    subcommands[word] = fn
end

SLASH_BLUEPRINTMACRO1 = "/bpm"
SLASH_BLUEPRINTMACRO2 = "/blueprintmacro"

SlashCmdList.BLUEPRINTMACRO = function(msg)
    local word, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    word = word:lower()
    if word == "" and ns.UI and ns.UI.Toggle then
        ns.UI.Toggle()
        return
    elseif word == "" or word == "version" then
        ns.Print(L.VERSION_LINE, ns.version)
        return
    end
    local fn = subcommands[word]
    if fn then
        fn(rest)
    elseif word == "debug" then
        ns.Print(L.DEBUG_NOT_INCLUDED)
    else
        ns.Print(L.UNKNOWN_SUBCOMMAND, word)
    end
end
