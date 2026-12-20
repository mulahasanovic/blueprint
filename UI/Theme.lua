-- Every colour the window uses, named by what it's for. The rest of UI/ asks for a colour by name and
-- never writes one itself (tests/ui_theme_spec.lua checks that), so a preset can change them all (#62).
-- Frames and buttons still come from Blizzard's templates.
--
-- Ask when drawing (Theme.hex / Theme.rgba) rather than keeping a copy. A texture that's painted once, when
-- it's made, goes through Theme.fill, which paints it again for another preset.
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

    -- The graph: blocks with a coloured title bar (left to right), and the wires
    canvas = "ff0a0908",
    block = "ff191b20",
    blockEdge = "ff000000",
    blockLit = "ff8fb8ff",      -- the block the cursor is in
    partLit = "4073a6ff",       -- the bracket or step the cursor is in
    headCommand = "ff6b2f8a", headCommandEnd = "ff2c1838",
    headCheck = "ff2f6a35", headCheckEnd = "ff16301a",
    headAction = "ff8a6a10", headActionEnd = "ff3a2c08",
    headNote = "ff454545", headNoteEnd = "ff333333",
    label = "ffcbbfae",         -- the #showtooltip note above the blocks
    labelEdge = "ff4a3d2a",
    reason = "ffdddddd",        -- why an option never runs
    add = "ffcbb57a",           -- the "+" buttons
    grip = "99ffffff",          -- the lines on a title bar you can drag a block by
    wireStart = "ffdddddd",
    wireYes = "ff7fd36b",
    wireNo = "ff9a8f80",

    -- The tag behind a spell: who it's for
    friend = "ff7fb88a",
    enemy = "ffd98a7a",

    -- The edit panel next to a block: small buttons, and the ones that are chosen
    edge = "ff8a6a2e",
    choice = "ff2a241c",
    choiceEdge = "ff5a4a32",
    choiceOn = "ff2f5a35",
    choiceOnEdge = "ff62a56c",

    counter = "ffb3b3b3",
    muted = "ff808080",         -- "no" and "or" in the graph, the zoom, the hint in an empty graph
    pane = "00000000",          -- over the marble of Blizzard's boxes: nothing, unless a preset needs its own
    panel = "ff0f0d0a",         -- behind the icon picker, the Shorten preview and the edit panel
    dialog = "e6000000",        -- behind questions
}
Theme.COLOURS = COLOURS

-- The presets, in the order they're offered: what differs from the colours above.
Theme.DEFAULT = "blizzard"
Theme.PRESETS = {
    { key = "blizzard", colours = {} },

    -- Every pair that means something different stays apart with red-green colour blindness: they differ in
    -- brightness, or in blue against yellow. Found by search; the spec measures them.
    { key = "distinct", colours = {
        command = "ffc7adee", condition = "ff9ffa9d", unit = "ff6081ea", action = "ffffff50", code = "ffa8a8a8",
        error = "ffc36f4d", warning = "ffe29029",
        blockLit = "ffffffff",
        headCommand = "ff3b2a5c", headCommandEnd = "ff1c1430",
        headCheck = "ff2a6fae", headCheckEnd = "ff123250",
        headAction = "ff8a6a10", headActionEnd = "ff3a2c08",
        wireYes = "ff6fb0ff", wireNo = "ffa08c5a",
        friend = "ff7fb4ff", enemy = "ffe0a040",
        choiceOn = "ff1f4f86", choiceOnEdge = "ff6fb0ff",
        pane = "ff0f0d0a", band = "40304878", partLit = "80102050",
    } },

    -- Bright text on black.
    { key = "contrast", colours = {
        command = "ffe2c0ff", condition = "ffa8ff70", unit = "ff80d8ff", action = "ffffe030", code = "ffdddddd",
        error = "ffff7070", warning = "ffffb040", info = "ffd0d0d0",
        textSummary = "ffffffff", textFollowed = "ffb8b8b8", dimmed = "ffb0b0b0", band = "59283c78",
        canvas = "ff000000", block = "ff000000", blockEdge = "ffa0a0a0", blockLit = "ffffffff", partLit = "80283c78",
        pane = "ff000000", muted = "ffc0c0c0",
        headCommand = "ff5a1f78", headCommandEnd = "ff5a1f78",
        headCheck = "ff1a5a22", headCheckEnd = "ff1a5a22",
        headAction = "ff6a4c00", headActionEnd = "ff6a4c00",
        label = "ffffffff", labelEdge = "ffa0a0a0", reason = "ffffffff", add = "ffffe030", grip = "ffffffff",
        wireStart = "ffffffff", wireYes = "ff90ff70", wireNo = "ffd0c0a0",
        friend = "ff90ff90", enemy = "ffff9c8c",
        edge = "ffffffff", choice = "ff000000", choiceEdge = "ffa0a0a0", choiceOnEdge = "ffffffff",
        counter = "ffe0e0e0", panel = "ff000000",
    } },

    -- The same hues as Blizzard's, less bright.
    { key = "soft", colours = {
        command = "ffb9a3cf", condition = "ffa3bf93", unit = "ff92b4c4", action = "ffd2bc7c", number = "ffd8d4cc",
        code = "ff9c988f", error = "ffd9776f", warning = "ffd0a070", info = "ff9a968e",
        text = "ffd8d4cc", textSummary = "ffb5b1a8", band = "246f8aa8",
        canvas = "ff12110f", block = "ff1e1f22", blockLit = "ff9aaccb", partLit = "33506880",
        pane = "ff12110f", muted = "ff8f8b84",
        headCommand = "ff54405f", headCommandEnd = "ff2a2230",
        headCheck = "ff405a43", headCheckEnd = "ff212c22",
        headAction = "ff6b5a30", headActionEnd = "ff332c1a",
        reason = "ffc0bcb4", add = "ffbfae86",
        wireStart = "ffc0bcb4", wireYes = "ff8db583", wireNo = "ff8f877b",
        choiceOn = "ff3a5540", choiceOnEdge = "ff6f9376",
    } },
}

local active = {}
local filled = {}    -- { region, method, name }: painted once, so a new preset paints them again
local listeners = {}

local function presetOf(key)
    for _, preset in ipairs(Theme.PRESETS) do
        if preset.key == key then
            return preset
        end
    end
end

function Theme.has(key)
    return presetOf(key) ~= nil
end

-- "AARRGGBB", for |c colour codes.
function Theme.hex(name)
    return active[name] or COLOURS[name] or error("Unknown theme colour: " .. tostring(name), 0)
end

-- r, g, b, a from 0 to 1, for SetColorTexture and SetTextColor.
function Theme.rgba(name)
    local a, r, g, b = Theme.hex(name):match("(%x%x)(%x%x)(%x%x)(%x%x)")
    return tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255, tonumber(a, 16) / 255
end

local function keep(region, method, name)
    filled[#filled + 1] = { region = region, method = method, name = name }
    region[method](region, Theme.rgba(name))
end

-- Paints a texture that keeps its colour, now and for every preset picked later.
function Theme.fill(texture, name)
    keep(texture, "SetColorTexture", name)
end

-- The same for text: Blizzard's font objects have colours of their own.
function Theme.words(fontString, name)
    keep(fontString, "SetTextColor", name)
end

-- The background of a box from Blizzard's inset template, which has marble at sublevel -5.
function Theme.pane(frame)
    local t = frame:CreateTexture(nil, "BACKGROUND", nil, -4)
    t:SetPoint("TOPLEFT", 3, -3)
    t:SetPoint("BOTTOMRIGHT", -3, 3)
    Theme.fill(t, "pane")
end

-- fn(): draw again, the colours changed.
function Theme.onChange(fn)
    listeners[#listeners + 1] = fn
end

-- Switches to a preset. One that doesn't exist (from a newer version) becomes the default. Returns its key.
function Theme.use(key)
    local preset = presetOf(key) or presetOf(Theme.DEFAULT)
    if preset.colours ~= active then
        active, Theme.current = preset.colours, preset.key
        for _, f in ipairs(filled) do
            f.region[f.method](f.region, Theme.rgba(f.name))
        end
        for _, fn in ipairs(listeners) do
            securecallfunction(fn)
        end
    end
    return Theme.current
end
Theme.use(Theme.DEFAULT)
