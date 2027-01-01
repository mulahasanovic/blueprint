-- What a spell or item becomes when it's dropped or Shift-clicked into the code (#50): the same text as in
-- Blizzard's macro window. Entries come from Core/Lookups.lua: { name, command, passive }. No frames.
local _, ns = ...
ns.UI = ns.UI or {}

local Insert = {}
ns.UI.Insert = Insert

-- A name can follow these directly.
local ROOM = "[;,:=@!/%[%](]$"

-- Can a name follow this word, "/cast" or "#showtooltip"?
local function takesName(word)
    local command = ns.Macro.Profiles.default.commands.lookup(word)
    local takes = command and ns.UI.EditChoices.TAKES[command.name]
    return command ~= nil and (command.meta or command.mode == "list" or takes == "spell" or takes == "item")
end

-- text with the entry written at a plain position (0-based). At the start of a line it's a whole command
-- and a new line; inside a line only the name. Returns the text and where the caret goes.
function Insert.at(text, at, entry)
    local before, after = text:sub(1, at), text:sub(at + 1)
    local line = before:match("[^\n]*$")
    local lineEnds = after == "" or after:sub(1, 1) == "\n"
    local content = line:match("^(.-)%s*$")
    if content == "" and lineEnds then -- only spaces: they'd make the command a chat line
        before, line = before:sub(1, #before - #line), ""
    end
    local whole = entry.command .. " " .. entry.name
    local added
    if line == "" then
        added = whole
    elseif lineEnds and content:match("^[/#]%a+$") and takesName(content) then
        added = (line == content and " " or "") .. entry.name -- right after a command it needs the space
    elseif lineEnds and not content:match(ROOM) then
        -- The end of a finished line, where the caret is when a macro has just been opened. Blizzard's
        -- window would glue the two names together here.
        added, line = "\n" .. whole, ""
    else
        added = entry.name
    end
    if line == "" then
        if after:sub(1, 1) == "\n" then
            after = after:sub(2) -- that line break does it
        end
        added = added .. "\n"
    end
    return before .. added .. after, #before + #added
end

-- With code selected, from and to (0-based, to exclusive): text with the one spell or item in it swapped for
-- the entry. Nil when there is none, or more than one.
function Insert.swap(text, tokens, from, to, entry)
    local found
    for _, t in ipairs(tokens) do
        if t.kind == "action" and t.s > from and t.e <= to then
            if found then
                return nil
            end
            found = t
        end
    end
    if found then
        return text:sub(1, found.s - 1) .. entry.name .. text:sub(found.e + 1), found.s - 1 + #entry.name
    end
end
