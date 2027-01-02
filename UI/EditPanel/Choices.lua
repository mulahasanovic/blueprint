-- What the edit panel offers (#69, #72): conditions, targets and commands. Data only; the words are in Locales/
-- (EDIT_COND_<key>, EDIT_COND_NO_<key>).
local _, ns = ...
ns.UI = ns.UI or {}

local Choices = {}
ns.UI.EditChoices = Choices

Choices.GROUPS = { "keys", "target", "you", "bars" }

-- { key, group, name, arg?, ask?, negated?, simple? }. ask: what the player types for its value ("name",
-- "number" or "spell"); negated: adding it adds the "no" form, the useful one; simple: offered in Simple too.
-- Every one that exists; Choices.conditions() has those of the game we're in.
Choices.CONDITIONS = {}
local byKey = {}

local function add(group, name, more)
    local choice = more or {}
    choice.group, choice.name = group, name
    choice.key = (choice.ask and "ask_" or "") .. name .. (choice.arg and "_" .. choice.arg or "")
    Choices.CONDITIONS[#Choices.CONDITIONS + 1], byKey[choice.key] = choice, choice
end

add("keys", "mod", { arg = "shift", simple = true })
add("keys", "mod", { arg = "ctrl", simple = true })
add("keys", "mod", { arg = "alt", simple = true })
add("keys", "mod")
add("keys", "button", { arg = "1" })
add("keys", "button", { arg = "2" })
add("keys", "button", { arg = "3" })
add("keys", "button", { arg = "4" })
add("keys", "button", { arg = "5" })
add("target", "help", { simple = true })
add("target", "harm", { simple = true })
add("target", "dead", { negated = true, simple = true })
add("target", "exists")
add("target", "party")
add("target", "raid")
add("target", "unithasvehicleui")
add("you", "combat", { simple = true })
add("you", "stealth")
add("you", "mounted")
add("you", "swimming")
add("you", "indoors")
add("you", "outdoors")
add("you", "resting")
add("you", "flying")
add("you", "flyable")
add("you", "advflyable")
add("you", "group")
add("you", "group", { arg = "party" })
add("you", "group", { arg = "raid" })
add("you", "pet")
add("you", "pet", { ask = "name" })
add("you", "channeling")
add("you", "channeling", { ask = "spell" })
add("you", "form")
add("you", "form", { ask = "number" })
add("you", "known", { ask = "spell" })
add("you", "equipped", { ask = "name" })
add("you", "spec", { ask = "number" })
add("you", "pvpcombat")
add("you", "petbattle")
add("you", "canexitvehicle")
add("you", "house")
add("bars", "cursor")
add("bars", "actionbar", { ask = "number" })
add("bars", "bonusbar")
add("bars", "bonusbar", { ask = "number" })
add("bars", "vehicleui")
add("bars", "overridebar")
add("bars", "possessbar")
add("bars", "extrabar")
add("bars", "shapeshift")

-- What's offered here: what's of use in the game we're in (docs/spec/profiles.md).
function Choices.conditions()
    local out, Profiles = {}, ns.Macro.Profiles
    for _, choice in ipairs(Choices.CONDITIONS) do
        if Profiles.offers(Profiles.default, choice.name) then
            out[#out + 1] = choice
        end
    end
    return out
end

function Choices.commands()
    local out, Profiles = {}, ns.Macro.Profiles
    for _, choice in ipairs(Choices.COMMANDS) do
        local command = Profiles.default.commands.lookup(choice.word)
        if command and not Profiles.noEffect(Profiles.default, command.name) then
            out[#out + 1] = choice
        end
    end
    return out
end

function Choices.units(advanced)
    local out, Profiles = {}, ns.Macro.Profiles
    for _, unit in ipairs(advanced and Choices.UNITS or Choices.SIMPLE_UNITS) do
        if not Profiles.noUnit(Profiles.default, unit) then
            out[#out + 1] = unit
        end
    end
    return out
end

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

-- The commands "+ command" offers, the everyday ones first: { word, key, simple? }. The words are in
-- Locales/ (EDIT_CMD_<name>). TAKES says what the text after a command is, for those that have any: a
-- "spell" from your spellbook, an "item" or "name" you type, or something of a fixed form (FORMS).
Choices.COMMANDS, Choices.TAKES = {}, {}

-- What a value has to look like: one of these patterns.
Choices.FORMS = {
    number = { "^%d+$" },
    slot = { "^%d+%s+%S" },       -- /equipslot 13 Trinket
    pages = { "^%d+%s+%d+$" },    -- /swapactionbar 1 2
    marker = { "^[!~]?%d+$" },    -- /tm 8; ~8 marks only what has no marker
    clear = { "^%d+$", "^all$" }, -- /cwm all
}

local function command(name, takes, simple)
    Choices.COMMANDS[#Choices.COMMANDS + 1] = { word = "/" .. name, key = "EDIT_CMD_" .. name, simple = simple }
    Choices.TAKES[name] = takes
end

command("cast", "spell", true)
command("use", "item", true)
command("stopcasting", nil, true)
command("target", "name")
command("targetexact", "name")
command("targetenemy")
command("targetenemyplayer")
command("targetfriend")
command("targetfriendplayer")
command("targetparty")
command("targetraid")
command("targetlasttarget")
command("targetlastenemy")
command("targetlastfriend")
command("cleartarget")
command("assist", "name")
command("focus")
command("clearfocus")
command("startattack")
command("stopattack")
command("cancelaura", "spell")
command("cancelform")
command("cancelqueuedspell")
command("stopspelltarget")
command("stopmacro")
command("usetoy", "item")
command("userandom", "item")
command("castsequence", "spell")
command("castrandom", "spell")
command("equip", "item")
command("equipslot", "slot")
command("equipset", "name")
command("dismount")
command("leavevehicle")
command("petattack")
command("petfollow")
command("petstay")
command("petmoveto")
command("petpassive")
command("petdefensive")
command("petassist")
command("petaggressive")
command("petautocaston", "spell")
command("petautocastoff", "spell")
command("petautocasttoggle", "spell")
command("summonpet", "name")
command("randompet")
command("randomfavoritepet")
command("dismisspet")
command("targetmarker", "marker")
command("worldmarker", "number")
command("clearworldmarker", "clear")
command("ping")
command("pingspell", "spell")
command("pingitem", "item")
command("maintank")
command("maintankoff")
command("mainassist")
command("mainassistoff")
command("changeactionbar", "number")
command("swapactionbar", "pages")
command("specindex", "number")
command("specname", "name")
command("loadoutindex", "number")
command("loadoutname", "name")
command("outfit", "number")
command("settitle", "name")
command("click", "name")
command("duel")

-- Commands without a name or spell that still act on the [@unit] they're given, beyond those whose sentence
-- names one (Explainer's aim).
Choices.AIMED = { petmoveto = true, ping = true, maintank = true, maintankoff = true, mainassist = true,
    mainassistoff = true }

-- When a /castsequence starts over: { word or seconds, simple? }.
Choices.RESETS = { { word = "target", simple = true }, { word = "combat", simple = true }, { word = "shift" },
    { word = "ctrl" }, { word = "alt" }, { seconds = "3", simple = true }, { seconds = "5", simple = true },
    { seconds = "10", simple = true }, { seconds = "30" } }
Choices.MOST_TIMES = 5 -- how often a step is offered in a row

-- Conditions that can't both be true: adding one takes the other away.
Choices.OPPOSITE = { help = "harm", harm = "help" }

-- Units for the Target override. "target" stands for none: your target.
Choices.SIMPLE_UNITS = { "target", "mouseover", "focus", "player" }
Choices.UNITS = { "target", "mouseover", "focus", "player", "pet", "targettarget", "cursor", "party1", "boss1" }
