-- What the edit panel offers (#69): conditions and targets. Data only; the words are in Locales/
-- (EDIT_COND_<key>, EDIT_COND_NO_<key>).
local _, ns = ...
ns.UI = ns.UI or {}

local Choices = {}
ns.UI.EditChoices = Choices

Choices.GROUPS = { "keys", "target", "you" }

-- { key, group, name, arg?, negated? }: negated when adding it adds the "no" form, the useful one.
Choices.CONDITIONS = {}
local byKey = {}

local function add(group, name, arg, negated)
    local key = name .. (arg and "_" .. arg or "")
    local choice = { key = key, group = group, name = name, arg = arg, negated = negated }
    Choices.CONDITIONS[#Choices.CONDITIONS + 1], byKey[key] = choice, choice
end

add("keys", "mod", "shift")
add("keys", "mod", "ctrl")
add("keys", "mod", "alt")
add("keys", "button", "2")
add("target", "help")
add("target", "harm")
add("target", "dead", nil, true)
add("target", "exists")
add("target", "party")
add("target", "raid")
add("you", "combat")
add("you", "stealth")
add("you", "mounted")
add("you", "flying")
add("you", "swimming")
add("you", "indoors")
add("you", "group")
add("you", "pet")
add("you", "channeling")
add("you", "form")

function Choices.byKey(key)
    return byKey[key]
end

-- The choice a Condition of the AST is, or nil when it isn't one of them.
function Choices.find(condition)
    local key = condition.canonical
    for _, a in ipairs(condition.args) do
        key = key .. "_" .. a.text:lower()
    end
    return condition.known and byKey[key] or nil
end

-- What the text after a command is, for those the panel can fill in: a spell from your spellbook, or an
-- item or name you type.
Choices.TAKES = {
    cast = "spell", cancelaura = "spell", petautocaston = "spell", petautocastoff = "spell",
    petautocasttoggle = "spell", pingspell = "spell",
    use = "item", usetoy = "item", equip = "item", pingitem = "item",
    target = "name", targetexact = "name", assist = "name",
}

-- The commands "+ command" offers: the word, and the locale key of what it does.
Choices.COMMANDS = {
    { word = "/cast", key = "EDIT_CMD_cast" }, { word = "/use", key = "EDIT_CMD_use" },
    { word = "/stopcasting", key = "EDIT_CMD_stopcasting" }, { word = "/target", key = "EDIT_CMD_target" },
    { word = "/focus", key = "EDIT_CMD_focus" }, { word = "/cancelaura", key = "EDIT_CMD_cancelaura" },
    { word = "/startattack", key = "EDIT_CMD_startattack" }, { word = "/petattack", key = "EDIT_CMD_petattack" },
    { word = "/dismount", key = "EDIT_CMD_dismount" },
}

-- Conditions that can't both be true: adding one takes the other away.
Choices.OPPOSITE = { help = "harm", harm = "help" }

-- Units for the Target override. "target" stands for none: your target.
Choices.UNITS = { "target", "mouseover", "focus", "player", "pet", "targettarget", "cursor", "party1", "boss1" }
