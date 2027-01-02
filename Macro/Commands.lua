-- Slash and meta commands: name, aliases, Command mode, meta flag. Data from research #2
-- (docs/research/conditionals-12x.md). The Lexer picks a Command mode from here
-- (docs/spec/token-contract.md). Unknown commands are not listed: the Lexer treats them as raw.
local _, ns = ...
ns.Macro = ns.Macro or {}

local Commands = {}
ns.Macro.Commands = Commands

local ALL = {}
Commands.ALL = ALL

local function add(mode, list, flags)
    for _, spec in ipairs(list) do
        local name, aliases = spec, {}
        if type(spec) == "table" then
            name, aliases = spec[1], { unpack(spec, 2) }
        end
        ALL[#ALL + 1] = {
            name = name,
            aliases = aliases,
            mode = mode,
            meta = flags and flags.meta or nil,
            secure = flags and flags.secure or nil,
        }
    end
end

-- Secure commands that parse conditionals (56).
add("options", {
    -- casting (/castsequence and /castrandom are below, in list mode)
    { "cast", "spell" }, "use", "userandom", "usetoy", "stopcasting", "stopspelltarget",
    { "cancelqueuedspell", "cqs" }, "cancelaura", "cancelform", "stopmacro",
    -- attack
    "startattack", "stopattack",
    -- targeting
    { "target", "tar" }, "targetexact", "targetenemy", "targetenemyplayer", "targetfriend",
    "targetfriendplayer", "targetparty", "targetraid", "targetlasttarget", "targetlastenemy",
    "targetlastfriend", "cleartarget", { "assist", "a" }, "focus", "clearfocus",
    -- equipment
    { "equip", "eq" }, "equipslot", "equipset",
    -- action bars
    "changeactionbar", "swapactionbar",
    -- pet
    "petattack", "petfollow", "petmoveto", "petstay", "petpassive", "petdefensive", "petassist",
    "petaggressive", "petautocaston", "petautocastoff", "petautocasttoggle",
    -- raid roles
    { "maintank", "mt" }, { "maintankoff", "mtoff" }, { "mainassist", "ma" }, { "mainassistoff", "maoff" },
    -- markers and pings
    { "worldmarker", "wm" }, { "clearworldmarker", "cwm" }, "ping", "pingspell", "pingitem",
    -- other
    "click", "duel",
}, { secure = true })
add("list", { "castsequence", "castrandom" }, { secure = true })

-- Ordinary commands that also parse conditionals (13).
add("options", {
    { "targetmarker", "tm" }, "dismount", "leavevehicle", { "summonpet", "sp" }, "randompet",
    { "randomfavoritepet", "rfp" }, "dismisspet", "outfit", "settitle", { "loadoutname", "lon" },
    { "loadoutindex", "loi" }, { "specname", "spn" }, { "specindex", "spi" },
})

-- Secure commands that take no conditions: a [...] is plain text to them.
add("raw", {
    { "forfeit", "concede", "yield" }, "petdismiss", "abandon", { "logout", "camp" },
    { "quit", "exit" }, "gpromote", "gdemote", "gremove", "gleader", "gquit", "gdisband",
}, { secure = true })

-- Lua and chat commands, and a few common ones: the rest of the line is one raw piece.
add("raw", {
    "run", "script", "dump",
    { "say", "s" }, { "yell", "y" }, { "emote", "e", "em", "me" }, { "party", "p" },
    { "raid", "ra" }, { "guild", "g" }, { "officer", "o" }, { "whisper", "w", "tell", "t" },
    { "instance", "i" }, { "raidwarning", "rw" },
    "reload", "console", { "roll", "random", "rnd" }, "afk", "dnd",
})

-- Meta commands (lines starting with #). Handled by the client in C; they take conditionals.
add("options", { "showtooltip", "show" }, { meta = true })

-- The ones that need a client with a focus (profile fact noFocus).
Commands.NEEDS_FOCUS = { focus = true, clearfocus = true }

-- Gives a table with a list ALL its lookup.
local function indexed(commands)
    -- word → entry. Slash commands are keyed by their bare name, meta commands by "#name".
    local index = {}
    for _, entry in ipairs(commands.ALL) do
        local prefix = entry.meta and "#" or ""
        index[prefix .. entry.name] = entry
        for _, alias in ipairs(entry.aliases) do
            index[prefix .. alias] = entry
        end
    end

    -- Finds a command by its typed word, case-insensitively: "/cast", "cast", "/TAR", "#showtooltip".
    -- Meta commands need their "#". Returns the entry or nil.
    function commands.lookup(word)
        word = word:lower()
        if word:sub(1, 1) == "/" then
            word = word:sub(2)
        end
        if word == "" or word == "#" then
            return nil
        end
        return index[word]
    end
    return commands
end
indexed(Commands)

-- The same commands without the ones named, for a client that doesn't have them (Profiles/).
function Commands.without(names)
    local left, gone = {}, {}
    for _, name in ipairs(names) do
        gone[name] = true
    end
    for _, entry in ipairs(ALL) do
        if entry.meta or not gone[entry.name] then
            left[#left + 1] = entry
        end
    end
    return indexed({ ALL = left })
end
