# Forever's spell IDs per class

Research for issue #81 (blocks #64): where can the add-on get a list of spell IDs per class for
WoW: Forever, so it can say "Frostbolt is a Mage spell"? We ship only the IDs; the game gives names
and icons.

Researched 2026-12-19, against build 1.60.1.71542. Downloads were read as data only. Counts are
our own, measured on those downloads, unless a source is cited.

## Answer in brief

- **Yes, there is a good source: the client's own tables for the Forever build**, exported as CSV
  by wago.tools (product `wowf`). `SkillLineAbility` says which spells belong to which class's
  skill lines; the `Trait*` tables hold the talents.
- **A list for all nine classes was built as a test: 604 IDs, 3.4 KB of Lua** (1.6 KB compressed).
  It covers 566 different English names; 12 of them belong to two classes.
- **It agrees with an independent list.** Every castable spell in WhatsTraining's Forever class
  files [wt] is in ours by name. All twelve known class spells we looked up are under the right class.
- **No in-game function replaces it.** The documented API covers the player's own class; talents of
  other classes might be readable, but not their trainer spells.
- **Checked in game (2026-12-19):** all 604 IDs exist and have names (see #81). Shipped as
  `Core/ClassSpells.lua` with the four mounts and 44 spells that belong to no class (racials, weapons,
  professions), by `scripts/spell-ids.py`.

## Sources

| Ref | Source | Trust |
|---|---|---|
| [ver] | Blizzard's version server, https://us.version.battle.net/v2/products/wowf/versions | Primary |
| [builds] | wago.tools build list, https://wago.tools/api/builds | Data taken from Blizzard's CDN |
| [db2] | wago.tools table exports, `https://wago.tools/db2/<Table>/csv?version=1.60.1.71542` | Blizzard's tables, exported by a third party |
| [rules] | https://wago.tools/robots.txt and https://wago.tools/llms.txt | The site's own rules: CSV exports are open to automated clients, its web pages are not |
| [ui] | Blizzard UI source, https://github.com/Gethe/wow-ui-source, branch `forever`, commit `d3c9f5a` (1.60.1.71542), `Blizzard_APIDocumentationGenerated/` | Primary, mirrored |
| [wt] | https://github.com/fusionpit/WhatsTraining, commit `572b47a`, `Classes/Camelot/`. Its changelog (11.1.0) says the Forever abilities were updated "from in-game trainers" | Community, MIT |
| [meio] | https://github.com/MeioNeiz/MeioDPS, commit `476ac48`, `addons/MeioDPS/Data.lua` | Community, MIT |
| [ledger] | https://github.com/Marantle/Spell-Ledger, commit `637e380` | Community, all rights reserved |

**Is it really Forever's data?** Yes. Blizzard's server gives `wowf` = 1.60.1.71542 with build
config `8974db19…f552`, and wago.tools lists the same version and the same config ([ver], [builds]).
The tables also match what we saw in game: 1752, 2098, 3044, 403, 19750, 1464, 2060 and 1260270
exist, 185358 and 188196 don't.

## Candidates

| Source | Forever data? | Complete? | Terms | After a patch | Verdict |
|---|---|---|---|---|---|
| **Client tables via wago.tools** [db2] | Yes, per build | Class spells, talents, all ranks, racials, pets | None stated for the data; automated CSV download allowed [rules] | Download again, run the script | **Use** |
| WhatsTraining [wt] | Yes | Trainer and quest spells with ranks. Not a talent list | MIT, keep the notice | Wait for its author | **Use as a cross-check** |
| MeioDPS [meio] | Yes (header: 1.60.1.71139) | Damage spells only | MIT | Wait for its author | Too narrow |
| Spell Ledger [ledger] | Yes | Only spells that changed | All rights reserved | n/a | Can't use |
| In-game API [ui] | Yes | Own class only, see below | n/a | Nothing to do | Not enough |
| Wowhead's Forever section | Not checked | Not checked | robots.txt refuses AI crawlers, so we didn't read it | n/a | Skip |

**In-game API.** From the documentation [ui], not tried in game:

- `C_SpellBook`: no function takes a class.
- `C_Trainer` and the trainer window's functions describe the trainer you have open.
- `C_ClassTalents.GetTraitTreeForSpec(specID)` and `C_Traits.GetTreeNodes(treeID)` take any ID, but
  `C_Traits.GetNodeInfo` also needs a `configID`. At best this gives talents.

**Licence.** Neither wago.tools nor the tables state a licence that we found. What we would ship is
a list of numbers we selected ourselves, with no names or descriptions. Add-ons such as MeioDPS
already publish data generated from the client. This is a reading of the situation, not legal advice.

## How the tables map spells to classes

| Step | Rule |
|---|---|
| 1. Class of a skill line | `SkillRaceClassInfo.ClassMask` has one class bit (`2^(classID-1)`) and `SkillLine.CategoryID` is 7. Add by hand: Poisons 40, Lockpicking 633, Comprehension 3012 (Mage) |
| 2. Class spells | `SkillLineAbility` rows of those lines. Keep rows with `ClassMask` 0 too: Aimed Shot, Evocation and Innervate are among them |
| 3. Talents | `SkillLineXTraitTree` → `TraitNode` → `TraitNodeXTraitNodeEntry` → `TraitNodeEntry` → `TraitDefinition.SpellID` |
| 4. Pets | Lines named `Pet - …`. Warlock: 188, 189, 204, 205, 206, 207, 2887. All others on Forever: Hunter; retail has more, see below |
| 5. Leave out leftovers | Rows with `AcquireMethod` 3, and line 2851 (Engraving) |
| 6. Leave out what can't be cast | Not in `SpellName`, or `SpellMisc.Attributes_0` has `0x40` (passive) or `0x80` (hidden) |
| 7. One ID per name | Take the lowest ID, class spells first. Add another ID when a rank has a different name in some language |
| 8. Class mounts, by hand | Paladin 13819, 23214. Warlock 5784, 23161. They are in the shared Mounts line. *Not in the counts below* |

- **Don't use `Talent` and `TalentTab`.** They still hold old three-tab Classic talents; the nine
  live trees are in the `Trait*` tables.
- **Step 5 is our inference.** `AcquireMethod` 3 marks 285 castable spells, among them Season of Discovery
  rune spells such as Living Flame, Frozen Orb and Shuriken Toss. No trainer spell in [wt] is lost
  by leaving them out.
- **Step 7 matters for translations.** English has one name for all ranks of Smite, German has two.
  Ten languages were compared (Italian has no translations yet); this adds 26 IDs.

## The sample

| Class | Class ID | IDs, all ranks | Names | IDs to ship | Bytes |
|---|---|---|---|---|---|
| Warrior | 1 | 119 | 44 | 46 | 242 |
| Paladin | 2 | 165 | 52 | 52 | 297 |
| Hunter | 3 | 438 | 103 | 107 | 639 |
| Rogue | 4 | 132 | 63 | 64 | 360 |
| Priest | 5 | 259 | 59 | 61 | 332 |
| Shaman | 7 | 189 | 58 | 61 | 324 |
| Mage | 8 | 211 | 68 | 70 | 384 |
| Warlock | 9 | 242 | 74 | 84 | 440 |
| Druid | 11 | 209 | 57 | 59 | 314 |
| **Total** | | **1,964** | **578** (566 different) | **604** | **3,426** with the Lua around it |

Class IDs are from `ChrClasses` in the same build. There is no 6 or 10, so never loop 1 to 9.

Rogue and Mage, as they would ship:

```lua
[4]={53,408,703,921,1725,1752,1766,1776,1784,1804,1833,1842,1856,1943,1966,2070,2094,2098,
2835,2837,2842,2983,3420,3421,5171,5277,5763,6510,8647,8676,8681,8687,8691,8694,11341,11342,
11343,11357,11358,11400,13220,13228,13229,13230,13750,13877,13977,14177,14183,14185,14251,
14278,16511,25347,399956,438040,439500,439503,439505,458822,1214168,1316709,1325756,1329283},
[8]={10,116,118,120,122,130,133,168,475,543,587,604,759,1008,1449,1459,1460,1463,1953,2120,
2136,2139,2948,3552,3561,3562,3563,3565,3566,3567,5143,5504,6117,6143,7302,10053,10054,10059,
11113,11129,11366,11416,11417,11418,11419,11420,11426,11958,12042,12043,12051,12355,12472,
12484,12494,12536,22959,23028,24530,28270,29077,29442,400574,400640,401502,468766,1296017,
1297659,1302508,1326079},
```

**Checks made**

- **Known IDs:** 1752, 2098 (Rogue), 3044 (Hunter), 403 (Shaman), 19750 (Paladin), 1464, 12294
  (Warrior), 2060, 585 (Priest), 116, 133 (Mage) and 5176 (Druid) are all under the right class.
- **Against [wt]'s nine class files:** the only names we lack are passive ones (Parry, Dual Wield,
  Mail, ...). Its quest spells showed the four class mounts (step 8). Its Mutilate rank 1, 1310706,
  isn't in this build's tables; ours is 399956.
- **Between builds:** 1.60.1.71139 and 1.60.1.71542 give the same names for every class.

**What is uncertain**

- A few entries are effects, not spells a player casts (Long Daze, Clearcasting). They are harmless
  for "is this a real name?", but shouldn't appear in a spell search.
- Being in the tables doesn't prove a player can learn the spell. A few unused ones may remain.
- **12 names belong to two classes:** Charge, Cower, Growl, Claw, Track Humanoids, Dash, Prowl,
  Swipe, Lacerate, Cure Disease, Cure Poison, Nature's Swiftness. Most are Hunter pet abilities. A
  note must be able to name both.
- **Not class spells:** 19 castable racials (Blood Fury 20572, Rapid Regeneration 1260270, ...) are
  in the lines with "Racial" in their name. Shoot, Throw, Attack and professions aren't in the list
  either. #64 needs a small "any class" list, or these names still look unknown on other characters.

## Recommendation

Generate the list from the client tables, ship the 604 IDs plus the four mounts, and use
WhatsTraining only to check the result. Confidence: **high** that the data is Forever's and that
trainer spells are complete; **good** for talents and Warlock pets, which have no second source;
**unproven in game** until the check below has run.

## Retail (2027-01-01, #107)

Same source, product `wow`, build 12.1.7.71586: `scripts/spell-ids.py retail <build> <folder>` writes
`Core/ClassSpellsRetail.lua`, 1,040 IDs for 13 classes and 73 for anyone. Checked in game on a paladin
(2027-01-02): every ID has a name, and no class spell of theirs was missing. What differs from Forever:

- **`SpecializationSpells`** has spells that are in no class line: Penance, Silence, Cleanse, Fan of Knives. On Forever
  it adds nothing that wasn't there.
- **`SpellLearnSpell`**: a hidden spell can teach the real one (Shadowstep, both Demonic Circle spells).
  `TraitDefinition.VisibleSpellID` is the one a talent shows.
- **`AcquireMethod` 3 is kept**: Devotion Aura and Hammer of Wrath have it. So do old artifact abilities; for those we
  say whose spell it was, and that you don't have it.
- **Talents come first** when a name has several IDs: the class lines can hold a variant before the real one (Hex).
- **Pets** of death knights, shamans and mages have `Pet - …` lines too. Line 758 (Event - Remote Control) is left out in
  both games: its two spells belong to a turret, and Forever's list had them as a hunter's.
- `ChrClasses` also has Adventurer (14) and Traveler (15), which no player can be.

## Classic Era (2027-01-02, #108)

Same source, product `wow_classic_era`, build 1.15.9.71313: `scripts/spell-ids.py classicEra <build> <folder>` writes
`Core/ClassSpellsClassic.lua`, 739 IDs for nine classes and 31 for anyone. Hardcore and Season of Discovery use the same
client and so the same tables. Checked in
game on a warrior (2027-01-02): every ID has a name, and no spell of theirs was missing. What differs from Forever:

- **Talents are in `Talent` and `TalentTab`**, three tabs per class. There are no `Trait*` tables for classes, and no
  `ChrSpecialization`, `SpecializationSpells` or `SpellLearnSpell`.
- **`AcquireMethod` 3 is kept: it marks Season of Discovery's rune spells** (Living Flame, Mutilate, Penance). Without the
  season nobody can learn them. A macro with one is still told whose spell it is.
- **26 more rune spells are in no class line** (Steady Shot, Shadowstep, Immolation Aura): only their "Engrave ... - Name" in
  line 2851 says the class. They're a list by hand in the script (`RUNES`), because most names there are passive effects
  and the tables don't tell them apart. Check it when the season gets new runes.

## Regenerate after a patch

1. Read the newest `wowf` version (retail: `wow`, Classic Era: `wow_classic_era`) from [builds]. Check that it matches [ver].
2. Download once, with the full version in the URL: `SpellName`, `SpellMisc`, `SkillLine`,
   `SkillLineAbility`, `SkillRaceClassInfo`, `ChrClasses`, `SkillLineXTraitTree`, `TraitNode`,
   `TraitNodeXTraitNodeEntry`, `TraitNodeEntry`, `TraitDefinition`, `ChrSpecialization`,
   `SpecializationSpells`, `SpellLearnSpell`. The script does this. Add `SpellName` with
   `&locale=deDE` and so on for step 7. Stop if a download isn't a CSV: a missing table answers with
   a JSON error.
3. Apply the eight rules, sort the IDs, and write the build number into the file header.
4. Review the difference in names per class. Stop if a class loses many names, or if a new skill line
   has no class.
5. Run the in-game check.

The script should live in `scripts/` and its output be committed, so CI stays offline.

## Suggested in-game check (`/bpm debug`)

An auto case, e.g. `spell5.class_list`, with the full list in a Debug file:

1. For each ID, call `C_Spell.DoesSpellExist(id)` and `C_Spell.GetSpellName(id)`, once while the
   add-on loads and once when the case runs.
2. Report per class: `exist / named / total`, then the missing IDs (first 20).
3. Compare with the spellbook: count the player's own non-passive class spells whose name isn't in
   their class's list, and print those names. This finds gaps, which step 1 can't.
4. Ask for 1310706 and 399956, to settle Mutilate.
5. Call `C_Spell.DoesSpellExist("Frostbolt")` on a class that isn't a mage, and the same with a
   made-up name. The documentation says "regardless of whether the player has learned it" [ui]. If
   that works by name, #64 can tell a typo from a real spell even when the list has a gap.

Pass if every ID exists and has a name, and step 3 prints nothing unexpected. Run it on at least two
classes.

[ver]: https://us.version.battle.net/v2/products/wowf/versions
[builds]: https://wago.tools/api/builds
[db2]: https://wago.tools/llms.txt
[rules]: https://wago.tools/robots.txt
[ui]: https://github.com/Gethe/wow-ui-source/tree/d3c9f5a2632e742b0314bd01ac547abf30d4b8f5/Interface/AddOns/Blizzard_APIDocumentationGenerated
[wt]: https://github.com/fusionpit/WhatsTraining/tree/572b47a9d84b5252317140ca0844645e70fd8185/Classes/Camelot
[meio]: https://github.com/MeioNeiz/MeioDPS/blob/476ac48782f7ef5929abfc9dd5a13b68f97b4eb4/addons/MeioDPS/Data.lua
[ledger]: https://github.com/Marantle/Spell-Ledger
