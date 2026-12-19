#!/usr/bin/env python3
"""Writes Core/ClassSpells.lua: the spell IDs of every class, from Forever's own client tables.

    python3 scripts/spell-ids.py <build, e.g. 1.60.1.71542> <folder for the downloads>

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

TABLES = ("SpellName SpellMisc SkillLine SkillLineAbility SkillRaceClassInfo ChrClasses SkillLineXTraitTree "
          "TraitNode TraitNodeXTraitNodeEntry TraitNodeEntry TraitDefinition").split()
LOCALES = "deDE esES esMX frFR koKR ptBR ruRU zhCN zhTW".split()
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Core", "ClassSpells.lua")

CLASS_CATEGORY = "7"
EXTRA_CLASS_LINES = (40, 633, 3012)  # Poisons, Lockpicking, Comprehension
ENGRAVING = 2851
WARLOCK_PETS = {188, 189, 204, 205, 206, 207, 2887}
WARLOCK, HUNTER = 9, 3
LEFTOVER = "3"  # AcquireMethod of spells this build has but nobody learns
MOUNTS = {2: (13819, 23214), 9: (5784, 23161)}  # in the shared Mounts line
# Not a class's: every racial, and these by name.
ANYONE = {"Attack", "Shoot", "Throw", "Shoot Bow", "Shoot Gun", "Shoot Crossbow", "Cooking", "First Aid", "Fishing",
          "Alchemy", "Blacksmithing", "Enchanting", "Engineering", "Leatherworking", "Tailoring", "Skinning",
          "Smelting", "Disenchant", "Find Herbs", "Find Minerals", "Basic Campfire"}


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


def collect(get):
    """class ID → the spells of its groups, best first; and the spells anyone may have."""
    names = {int(r["ID"]): r["Name_lang"] for r in get("SpellName")}
    flags = {int(r["SpellID"]): int(r["Attributes_0"]) for r in get("SpellMisc") if r["DifficultyID"] == "0"}

    def castable(spell):
        return spell in names and not flags.get(spell, 0) & 0xC0  # 0x40 passive, 0x80 hidden

    classes = {int(r["ID"]): r["Name_lang"] for r in get("ChrClasses")}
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

    groups = {c: {"class": set(), "talent": set(), "unmasked": set(), "pet": set()} for c in classes}
    anyone = set()
    for r in get("SkillLineAbility"):
        spell, line = int(r["Spell"]), int(r["SkillLine"])
        if line not in lines or not castable(spell):
            continue
        title = lines[line]["DisplayName_lang"]
        if title.startswith("Pet - "):
            groups[WARLOCK if line in WARLOCK_PETS else HUNTER]["pet"].add(spell)
        elif line in class_of and line != ENGRAVING:
            if r["AcquireMethod"] != LEFTOVER:
                groups[class_of[line]]["class" if int(r["ClassMask"]) else "unmasked"].add(spell)
        elif "Racial" in title or names[spell] in ANYONE:
            anyone.add(spell)

    tree = {int(r["TraitTreeID"]): class_of[int(r["SkillLineID"])] for r in get("SkillLineXTraitTree")}
    node = {int(r["ID"]): int(r["TraitTreeID"]) for r in get("TraitNode")}
    definition = {int(r["ID"]): int(r["TraitDefinitionID"]) for r in get("TraitNodeEntry")}
    talent = {int(r["ID"]): int(r["SpellID"]) for r in get("TraitDefinition")}
    for r in get("TraitNodeXTraitNodeEntry"):
        c = tree.get(node.get(int(r["TraitNodeID"])))
        spell = talent.get(definition.get(int(r["TraitNodeEntryID"])))
        if c and spell and castable(spell):
            groups[c]["talent"].add(spell)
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
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    build, folder = sys.argv[1:]
    names, classes, groups, anyone = collect(lambda name: table(folder, build, name))
    translations = {l: {int(r["ID"]): r["Name_lang"] for r in table(folder, build, "SpellName", l)} for l in LOCALES}
    out = ["-- Made by scripts/spell-ids.py from the client tables of build %s. Don't edit it by hand." % build,
           "-- The spell IDs of each class, by class ID, one or more per name; [0]: racials, weapons and professions.",
           "-- The game gives their names, in the player's language (docs/research/spell-ids.md).",
           "local _, ns = ...", "", "ns.ClassSpells = {"]
    out += lua_list(0, one_per_name(sorted(anyone), names, translations), "anyone")
    total = 0
    for c in sorted(classes):
        candidates = [s for group in ("class", "talent", "unmasked", "pet") for s in sorted(groups[c][group])]
        ids = one_per_name(candidates + list(MOUNTS.get(c, ())), names, translations)
        total += len(ids)
        out += lua_list(c, ids, classes[c])
        print("%-8s %3d IDs, %3d names" % (classes[c], len(ids), len({names[s] for s in ids})))
    out.append("}")
    with open(OUT, "w", encoding="utf8", newline="\n") as f:
        f.write("\n".join(out) + "\n")
    print("total    %3d IDs, and %d for anyone" % (total, len(one_per_name(sorted(anyone), names, translations))))


if __name__ == "__main__":
    main()
