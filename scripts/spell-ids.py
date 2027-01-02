#!/usr/bin/env python3
"""Writes the spell IDs of every class, from the game's own client tables, to Core/ClassSpells.lua (Forever),
Core/ClassSpellsRetail.lua or Core/ClassSpellsClassic.lua (Classic Era).

    python3 scripts/spell-ids.py <forever | retail | classicEra> <build, e.g. 1.60.1.71542> <folder for the downloads>

Downloads what isn't in the folder yet from wago.tools. Why these rules, and what to check after a patch:
docs/research/spell-ids.md. Read the difference before committing: a class that loses many names means the
tables changed.
"""
import collections
import csv
import os
import sys
import urllib.parse
import urllib.request

LOCALES = "deDE esES esMX frFR koKR ptBR ruRU zhCN zhTW".split()
CORE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Core")
# game (ns.spellSet, from Core/Client.lua) → its file
GAMES = {"forever": "ClassSpells.lua", "retail": "ClassSpellsRetail.lua", "classicEra": "ClassSpellsClassic.lua"}

CLASS_CATEGORY = "7"
EXTRA_CLASS_LINES = (40, 633, 3012)  # Poisons, Lockpicking, Comprehension
ENGRAVING = 2851
HUNTER = 3
PETS = {line: c for c, found in {  # the lines named "Pet - ..." that aren't a hunter's
    6: (782, 2216, 2719), 7: (962, 963, 1748), 8: (805, 1777),
    9: (188, 189, 204, 205, 206, 207, 761, 1981, 1982, 2887)}.items() for line in found}
NOT_PETS = {758}  # Event - Remote Control
NOT_CLASSES = {14, 15}  # Adventurer and Traveler, on retail
LEFTOVER = "3"  # AcquireMethod of spells Forever's build has but nobody learns. Retail has real ones with it, and in
#                 Classic Era they're Season of Discovery's rune spells
MOUNTS = {2: (13819, 23214), 9: (5784, 23161)}  # in the shared Mounts line
# Season of Discovery's rune spells that are in no class line, only as "Engrave ... - Name" (line 2851). By hand, because
# most names there are passive effects, and nothing in the tables tells them apart.
RUNES = {1: (412513, 426940, 426972),  # Gladiator Stance, Rampage, Vigilance
         2: (407624, 407632, 462853),  # Aura Mastery, Hammer of the Righteous, Hand of Sacrifice
         3: (409593, 428726, 437123, 458436),  # Kill Shot, Focus Fire, Steady Shot, Wyvern Strike
         4: (400029, 409240, 412096, 436564),  # Shadowstep, Fan of Knives, Crimson Tempest, Blunderbuss
         5: (425284, 431681),  # Spirit of the Redeemer, Void Zone
         7: (440580,),  # Feral Spirit
         8: (428739, 428741, 428861, 428885, 436516),  # Deep Freeze, Molten Armor, Displacement, Temporal Anomaly,
         #                                               Chronostatic Preservation
         9: (427717, 427725, 427733),  # Unstable Affliction, Immolation Aura, Summon Felguard
         11: (439733,)}  # Tree of Life
# Not a class's: every racial, and these by name.
ANYONE = {"Attack", "Shoot", "Throw", "Shoot Bow", "Shoot Gun", "Shoot Crossbow", "Cooking", "First Aid", "Fishing",
          "Alchemy", "Blacksmithing", "Enchanting", "Engineering", "Leatherworking", "Tailoring", "Skinning",
          "Smelting", "Disenchant", "Find Herbs", "Find Minerals", "Basic Campfire", "Single-Button Assistant"}


def table(folder, build, name, locale=None):
    path = os.path.join(folder, locale or build, name + ".csv")
    if not os.path.exists(path):
        query = {"version": build}
        if locale:
            query["locale"] = locale
        url = "https://wago.tools/db2/%s/csv?%s" % (name, urllib.parse.urlencode(query))
        request = urllib.request.Request(url, headers={"User-Agent": "spell-ids script"})
        with urllib.request.urlopen(request) as answer:
            data = answer.read()
        if data.lstrip()[:1] in (b"{", b""):  # a missing table answers with a JSON error
            sys.exit("no table at " + url)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "wb") as f:
            f.write(data)
    with open(path, encoding="utf8", newline="") as f:
        return list(csv.DictReader(f))


def old_talents(get, _class_of, bits, castable, _names, groups, _anyone):
    """Classic Era's three tabs per class."""
    tab = {int(r["ID"]): bits.get(int(r["ClassMask"])) for r in get("TalentTab")}
    for r in get("Talent"):
        c = tab.get(int(r["TabID"]))
        for rank in range(9):
            spell = int(r["SpellRank_%d" % rank])
            if c and castable(spell):
                groups[c]["talent"].add(spell)


def talent_trees(get, class_of, _bits, castable, names, groups, anyone):
    """Forever's and retail's trees, and retail's spells of a specialization."""
    tree = {int(r["TraitTreeID"]): class_of[int(r["SkillLineID"])] for r in get("SkillLineXTraitTree")
            if int(r["SkillLineID"]) in class_of}  # the others are professions
    node = {int(r["ID"]): int(r["TraitTreeID"]) for r in get("TraitNode")}
    definition = {int(r["ID"]): int(r["TraitDefinitionID"]) for r in get("TraitNodeEntry")}
    talent = {int(r["ID"]): [int(r["SpellID"]), int(r["VisibleSpellID"])] for r in get("TraitDefinition")}
    teaches = collections.defaultdict(list)  # a hidden spell can give a real one: Demonic Circle, Shadowstep
    for r in get("SpellLearnSpell"):
        teaches[int(r["SpellID"])].append(int(r["LearnSpellID"]))
    for r in get("TraitNodeXTraitNodeEntry"):
        c = tree.get(node.get(int(r["TraitNodeID"])))
        shown = talent.get(definition.get(int(r["TraitNodeEntryID"])), [])
        for spell in shown + [taught for s in shown for taught in teaches[s]]:
            if c and castable(spell):
                groups[c]["talent"].add(spell)

    spec_class = {int(r["ID"]): int(r["ClassID"]) for r in get("ChrSpecialization")}
    for r in get("SpecializationSpells"):
        c, listed = spec_class.get(int(r["SpecID"])), int(r["SpellID"])
        for spell in [listed] + teaches[listed]:
            if c in groups and castable(spell):
                (anyone if names[spell] in ANYONE else groups[c]["spec"]).add(spell)


def collect(get, game="forever"):
    """class ID → the spells of its groups, best first; and the spells anyone may have."""
    names = {int(r["ID"]): r["Name_lang"] for r in get("SpellName")}
    flags = {int(r["SpellID"]): int(r["Attributes_0"]) for r in get("SpellMisc") if r["DifficultyID"] == "0"}

    def castable(spell):
        return spell in names and not flags.get(spell, 0) & 0xC0  # 0x40 passive, 0x80 hidden

    classes = {int(r["ID"]): r["Name_lang"] for r in get("ChrClasses")
               if int(r["ID"]) not in NOT_CLASSES}
    bits = {1 << (c - 1): c for c in classes}
    lines = {int(r["ID"]): r for r in get("SkillLine")}
    masks = collections.defaultdict(set)
    for r in get("SkillRaceClassInfo"):
        masks[int(r["SkillID"])].add(int(r["ClassMask"]))
    class_of = {}
    for line, found in masks.items():
        if len(found) == 1 and next(iter(found)) in bits and line in lines and (
                lines[line]["CategoryID"] == CLASS_CATEGORY or line in EXTRA_CLASS_LINES):
            class_of[line] = bits[next(iter(found))]

    groups = {c: {"class": set(), "talent": set(), "spec": set(), "unmasked": set(), "pet": set(),
                  "leftover": set()} for c in classes}
    anyone = set()
    for r in get("SkillLineAbility"):
        spell, line = int(r["Spell"]), int(r["SkillLine"])
        if line not in lines or not castable(spell):
            continue
        title = lines[line]["DisplayName_lang"]
        if title.startswith("Pet - "):
            if line not in NOT_PETS:
                groups[PETS.get(line, HUNTER)]["pet"].add(spell)
        elif line in class_of and line != ENGRAVING:
            if r["AcquireMethod"] != LEFTOVER:
                groups[class_of[line]]["class" if int(r["ClassMask"]) else "unmasked"].add(spell)
            elif game != "forever":
                groups[class_of[line]]["leftover"].add(spell)
        elif "Racial" in title or names[spell] in ANYONE:
            anyone.add(spell)

    (old_talents if game == "classicEra" else talent_trees)(get, class_of, bits, castable, names, groups, anyone)
    if game == "classicEra":
        for c, spells in RUNES.items():
            groups[c]["leftover"].update(spells)
    return names, classes, groups, anyone


def one_per_name(candidates, names, translations):
    """The first ID of each name, and another one when it has a different name in some language."""
    seen, ids = set(), []
    for spell in candidates:
        keys = {("enUS", names[spell])} | {(l, t.get(spell, names[spell]).lower()) for l, t in translations.items()}
        if not keys <= seen:
            seen |= keys
            ids.append(spell)
    return sorted(ids)


def lua_list(key, ids, comment):
    lines, line = ["    [%s] = { -- %s" % (key, comment)], "       "
    for spell in ids:
        if len(line) + len(str(spell)) + 2 > 110:
            lines.append(line)
            line = "       "
        line += " %d," % spell
    return lines + [line, "    },"]


def main():
    if len(sys.argv) != 4 or sys.argv[1] not in GAMES:
        sys.exit(__doc__)
    game, build, folder = sys.argv[1:]
    out_name = GAMES[game]
    names, classes, groups, anyone = collect(lambda name: table(folder, build, name), game)
    translations = {l: {int(r["ID"]): r["Name_lang"] for r in table(folder, build, "SpellName", l)} for l in LOCALES}
    out = ["-- Made by scripts/spell-ids.py from the client tables of build %s. Don't edit it by hand." % build,
           "-- The spell IDs of each class, by class ID, one or more per name; [0]: racials, weapons and professions.",
           "-- The game gives their names, in the player's language (docs/research/spell-ids.md).",
           "local _, ns = ...", 'if ns.spellSet ~= "%s" then return end' % game, "", "ns.ClassSpells = {"]
    out += lua_list(0, one_per_name(sorted(anyone), names, translations), "anyone")
    total = 0
    for c in sorted(classes):
        order = ("class", "talent", "spec", "unmasked", "pet", "leftover")
        if game == "retail":  # there, a class line can have a variant of the spell before the real one (Hex)
            order = ("talent", "spec", "class", "unmasked", "pet", "leftover")
        candidates = [s for group in order for s in sorted(groups[c][group])]
        ids = one_per_name(candidates + list(MOUNTS.get(c, ())), names, translations)
        total += len(ids)
        out += lua_list(c, ids, classes[c])
        print("%-8s %3d IDs, %3d names" % (classes[c], len(ids), len({names[s] for s in ids})))
    out.append("}")
    with open(os.path.join(CORE, out_name), "w", encoding="utf8", newline="\n") as f:
        f.write("\n".join(out) + "\n")
    print("total    %3d IDs, and %d for anyone" % (total, len(one_per_name(sorted(anyone), names, translations))))


if __name__ == "__main__":
    main()
