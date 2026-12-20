-- Ready-made macros to start from (#76): our own versions of common patterns, a few for everyone and a few per class.
-- Their names and descriptions are EXAMPLE_<class>_<key> and EXAMPLE_<class>_<key>_ABOUT in Locales/. Spells are
-- IDs from Core/ClassSpells.lua, so a macro is written in the player's language. Pure data, without game calls.
-- What's in and why: docs/research/macro-guides.md.
local _, ns = ...

local Examples = {}
ns.Examples = Examples

-- Forever's class IDs.
Examples.CLASSES = { 1, 2, 3, 4, 5, 7, 8, 9, 11 }

-- { class, key, text, idea? }; class 0 is for everyone. idea: the guide whose pattern it follows (a key in GUIDES).
Examples.LIST = {
    { class = 0, key = "general_nextEnemy",
        text = "/targetenemy [noharm][dead]\n/startattack" },
    { class = 0, key = "general_focusMouse",
        text = "/focus [@mouseover,exists][]" },
    { class = 0, key = "general_assistFocus",
        text = "/assist [@focus,help,nodead][help,nodead]" },
    { class = 0, key = "general_trinkets",
        text = "/use 13\n/use 14" },
    { class = 1, key = "warrior_sunder",
        text = "#showtooltip\n/startattack\n/cast [@mouseover,harm,nodead][] {7386}" },
    { class = 1, key = "warrior_strike",
        text = "#showtooltip\n/startattack\n/cast [mod:shift] {845}; {78}" },
    { class = 1, key = "warrior_overpower",
        text = "#showtooltip {7384}\n/cast [stance:1] {7384}; {2457}" },
    { class = 1, key = "warrior_taunt",
        text = "#showtooltip {355}\n/cast [nostance:2] {71}; [@mouseover,harm,nodead][] {355}" },
    { class = 1, key = "warrior_kick", idea = "timesaver",
        text = "#showtooltip\n/cast [stance:3] {6552}; {72}" },
    { class = 1, key = "warrior_hamstring", idea = "timesaver",
        text = "#showtooltip\n/startattack\n/cast {1715}" },
    { class = 2, key = "paladin_flash",
        text = "#showtooltip\n/cast [@mouseover,help,nodead][help,nodead][@player] {19750}" },
    { class = 2, key = "paladin_cleanse",
        text = "#showtooltip\n/cast [@mouseover,help,nodead][help,nodead][@player] {4987}" },
    { class = 2, key = "paladin_stun",
        text = "#showtooltip\n/stopcasting\n/cast [@focus,harm,nodead][] {853}" },
    { class = 2, key = "paladin_judge",
        text = "#showtooltip\n/startattack\n/cast {20271}" },
    { class = 2, key = "paladin_protect", idea = "method",
        text = "#showtooltip\n/cast [@mouseover,help,nodead][help,nodead][@player] {1022}" },
    { class = 2, key = "paladin_strike", idea = "method",
        text = "#showtooltip\n/startattack\n/cast {678}" },
    { class = 2, key = "paladin_bubble", idea = "timesaver",
        text = "#showtooltip\n/stopcasting\n/cancelaura {642}\n/cast {642}" },
    { class = 3, key = "hunter_mark",
        text = "#showtooltip\n/petattack [harm,nodead]\n/cast {1130}" },
    { class = 3, key = "hunter_petcare",
        text = "#showtooltip\n/stopmacro [channeling]\n/cast [@pet,dead][mod:alt] {982}; [nopet] {883}; {136}" },
    { class = 3, key = "hunter_petmouse",
        text = "/petattack [@mouseover,harm,nodead][harm,nodead]" },
    { class = 3, key = "hunter_autoshot",
        text = "#showtooltip\n/cast !{75}" },
    { class = 3, key = "hunter_melee", idea = "method",
        text = "#showtooltip\n/startattack\n/cast {1495}\n/cast {2973}" },
    { class = 3, key = "hunter_feign", idea = "timesaver",
        text = "#showtooltip\n/stopattack\n/petfollow\n/cast {5384}" },
    { class = 4, key = "rogue_opener",
        text = "#showtooltip\n/startattack [nostealth]\n/cast [stealth] {1833}; {1752}" },
    { class = 4, key = "rogue_kick",
        text = "#showtooltip\n/cast [@focus,harm,nodead][] {1766}" },
    { class = 4, key = "rogue_distract",
        text = "#showtooltip\n/cast [@cursor] {1725}" },
    { class = 4, key = "rogue_sap",
        text = "#showtooltip {2070}\n/cast [nostealth] {1784}; [@mouseover,harm,nodead][] {2070}" },
    { class = 4, key = "rogue_pickpocket", idea = "method",
        text = "#showtooltip {1833}\n/cast [stealth] {921}\n/cast [stealth] {1833}" },
    { class = 4, key = "rogue_vanish", idea = "timesaver",
        text = "#showtooltip\n/stopattack\n/cast {1856}" },
    { class = 5, key = "priest_flash",
        text = "#showtooltip\n/cast [@mouseover,help,nodead][help,nodead][@player] {2061}" },
    { class = 5, key = "priest_shield",
        text = "#showtooltip\n/cast [mod:alt,@player][@mouseover,help,nodead][help,nodead][@player] {17}" },
    { class = 5, key = "priest_scream",
        text = "#showtooltip\n/stopcasting\n/cast {8122}" },
    { class = 5, key = "priest_wand",
        text = "#showtooltip\n/cast !{5019}" },
    { class = 5, key = "priest_dispel", idea = "elvenbane",
        text = "#showtooltip\n/cast [@mouseover,exists,nodead][] {527}" },
    { class = 5, key = "priest_pain", idea = "method",
        text = "#showtooltip\n/cast [@mouseover,harm,nodead][] {589}" },
    { class = 7, key = "shaman_chain",
        text = "#showtooltip\n/cast [@mouseover,help,nodead][help,nodead][@player] {1064}" },
    { class = 7, key = "shaman_shock",
        text = "#showtooltip\n/stopcasting\n/cast [@focus,harm,nodead][] {8042}" },
    { class = 7, key = "shaman_totems",
        text = "#showtooltip\n/cast [mod:shift] {8143}; {8177}" },
    { class = 7, key = "shaman_healorhurt",
        text = "#showtooltip\n/cast [help,nodead] {331}; [harm,nodead] {403}" },
    { class = 7, key = "shaman_purge", idea = "elvenbane",
        text = "#showtooltip\n/cast [@mouseover,help,nodead] {526}; "
            .. "[@mouseover,harm,nodead][harm,nodead] {370}; {526}" },
    { class = 8, key = "mage_sheep",
        text = "#showtooltip\n/cast [@focus,harm,nodead][] {118}" },
    { class = 8, key = "mage_counter",
        text = "#showtooltip\n/stopcasting\n/cast [@focus,harm,nodead][] {2139}" },
    { class = 8, key = "mage_ground",
        text = "#showtooltip\n/stopmacro [channeling]\n/cast [mod:shift,@cursor] {2120}; [@cursor] {10}" },
    { class = 8, key = "mage_conjure",
        text = "#showtooltip\n/cast [mod:shift] {587}; {5504}" },
    { class = 8, key = "mage_nova", idea = "timesaver",
        text = "#showtooltip\n/stopcasting\n/cast {122}" },
    { class = 9, key = "warlock_fear",
        text = "#showtooltip\n/cast [@focus,harm,nodead][] {5782}" },
    { class = 9, key = "warlock_corruption",
        text = "#showtooltip\n/cast [@mouseover,harm,nodead][] {172}" },
    { class = 9, key = "warlock_demon",
        text = "#showtooltip\n/petattack [harm,nodead]\n/cast {686}" },
    { class = 9, key = "warlock_stones",
        text = "#showtooltip\n/cast [mod:shift] {693}; {6202}" },
    { class = 9, key = "warlock_drain", idea = "elvenbane",
        text = "#showtooltip\n/stopmacro [channeling]\n/cast {689}" },
    { class = 9, key = "warlock_back", idea = "timesaver",
        text = "/petpassive\n/petfollow" },
    { class = 11, key = "druid_rejuvenation",
        text = "#showtooltip\n/cast [@mouseover,help,nodead][help,nodead][@player] {774}" },
    { class = 11, key = "druid_opener",
        text = "#showtooltip\n/cast [noform] {768}; [stealth] {6785}; {1082}\n/startattack [form,nostealth]" },
    { class = 11, key = "druid_rebirth",
        text = "#showtooltip\n/cast [@mouseover,help,dead][] {20484}" },
    { class = 11, key = "druid_roots",
        text = "#showtooltip\n/cast [@focus,harm,nodead][] {339}" },
    { class = 11, key = "druid_curse", idea = "elvenbane",
        text = "#showtooltip\n/cast [@mouseover,help,nodead][help,nodead][@player] {2782}" },
    { class = 11, key = "druid_moonfire", idea = "method",
        text = "#showtooltip\n/cast [@mouseover,harm,nodead][] {8921}" },
    { class = 11, key = "druid_prowl", idea = "timesaver",
        text = "#showtooltip {5215}\n/cast [noform] {768}; !{5215}" },
}

-- Where to read more: the Forever guides we know, with the day we last looked.
Examples.GUIDES = {
    { site = "WarcraftMaps", title = "WoW Forever Macros for Every Class",
        address = "https://warcraftmaps.com/guides/macros", checked = "2026-12-19" },
    { site = "ForeverDB", title = "WoW Forever macros", address = "https://foreverdb.net/macros",
        checked = "2026-12-19" },
    { key = "elvenbane", by = "Elvenbane", site = "Blizzard forums", title = "Useful Macro Templates, by Elvenbane",
        address = "https://us.forums.blizzard.com/en/wow/t/useful-macro-templates/42937", checked = "2026-12-20" },
    { key = "method", by = "Method", site = "Method", title = "class guides, under Interface, Addons & Macros",
        address = "https://www.method.gg/wow-forever/class-guides", checked = "2026-12-20" },
    { key = "timesaver", by = "Timesaver", site = "Timesaver", title = "macros for every class, by Sam Okonkwo",
        address = "https://timesaver.gg/guides/wow-forever", checked = "2026-12-20" },
}

-- Who an example's idea comes from, or nil.
function Examples.thanks(example)
    for _, guide in ipairs(Examples.GUIDES) do
        if example.idea and guide.key == example.idea then
            return guide.by
        end
    end
end

-- The examples for a class ID (0: for everyone), in order.
function Examples.of(class)
    local out = {}
    for _, example in ipairs(Examples.LIST) do
        if example.class == class then
            out[#out + 1] = example
        end
    end
    return out
end

-- The macro's text, or nil while the game hasn't loaded one of its spells. nameOf: spell ID → name or nil.
function Examples.text(example, nameOf)
    local complete = true
    local text = example.text:gsub("{(%d+)}", function(id)
        local name = nameOf(tonumber(id))
        complete = complete and name ~= nil
        return name or ""
    end)
    return complete and text or nil
end
