-- Every colour the window uses, named by what it's for. The rest of UI/ asks for a colour by name and
-- never writes one itself (tests/ui_theme_spec.lua checks that), so a theme can change them all here.
-- Frames and buttons still come from Blizzard's templates.
--
-- Ask when drawing (Theme.hex / Theme.rgba) rather than keeping a copy. A few textures are painted once,
-- when they're made (band, panel, dialog): switching themes will have to repaint those.
local _, ns = ...
ns.UI = ns.UI or {}

local Theme = {}
ns.UI.Theme = Theme

-- AARRGGBB, as in a WoW colour code.
local COLOURS = {
    -- Parts of a macro: the explanation and the code box
    command = "ffd7a6ff",   -- /cast, #showtooltip
    condition = "ff9fe870",
    unit = "ff69ccf0",
    action = "ffffd100",    -- spells and items; NORMAL_FONT_COLOR
    number = "ffffffff",
    code = "ffbbbbbb",      -- brackets, separators, anything else quoted from the macro

    -- Problems: marks, code, the counter over the limit. A spell the lookups can't find is a warning.
    error = "ffff4040",
    warning = "ffff9933",
    info = "ffa6a6a6",

    -- The explanation's own words
    text = "ffffffff",
    textSummary = "ffcccccc",   -- sentences about a whole line
    textFollowed = "ff8c8c8c",  -- around the phrase the cursor is in
    dimmed = "ff888888",        -- the other phrases of that sentence
    band = "2973a6ff",          -- behind the sentence the cursor is in

    counter = "ffb3b3b3",
    panel = "ff0f0d0a",         -- behind the icon picker and the Shorten preview
    dialog = "e6000000",        -- behind questions
}
Theme.COLOURS = COLOURS

-- "AARRGGBB", for |c colour codes.
function Theme.hex(name)
    return COLOURS[name] or error("Unknown theme colour: " .. tostring(name), 0)
end

-- r, g, b, a from 0 to 1, for SetColorTexture and SetTextColor.
function Theme.rgba(name)
    local a, r, g, b = Theme.hex(name):match("(%x%x)(%x%x)(%x%x)(%x%x)")
    return tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255, tonumber(a, 16) / 255
end
