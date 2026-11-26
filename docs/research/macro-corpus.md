# Real-world macro corpus (draft fixtures)

Research for issue #4: what do macros that players actually paste look like? This corpus is the
draft for `tests/fixtures/`. It covers all 13 classes, current retail (Midnight, 12.1.x) guides
first, then forum posts and older Warcraft Wiki examples that show syntax variants.

## How this was collected

- **Method.gg class guides** ("Interface and Macros" page for every spec, marked Patch 12.1.5). The
  pages were downloaded and the macros pulled out of `<pre>` blocks with `<br>` turned into
  newlines, so the text is **byte-exact**, including typos, trailing spaces and curly quotes.
- **Blizzard forums** (EU German, EU English, US English). Read through Discourse's `/raw/<id>`
  endpoint, so these are also byte-exact. They include German spell names and real player mistakes.
- **Warcraft Wiki** (`warcraft.wiki.gg`). The site blocked direct downloads, so these were copied
  from a web-fetch rendering of the page. Treat them as **close but not byte-verified**. They are
  mostly old (patch 4.x–6.x spells) and are here only for syntax variants.
- **Icy Veins and Wowhead** returned HTTP 403 to every automated fetch, so none are included. Their
  macros look the same as Method's: mouseover, cursor and focus macros.

Quoted macros are short functional text, each credited to its page. Wiki content is CC BY-SA 4.0.
Placeholders like `SPELL_NAME`, `@Name` or `“Ability Name”` are kept verbatim, because people paste
guide text without replacing them.

Lengths below are UTF-8 bytes, with `\n` counted as one byte.

---

## Death Knight

### 1. Frost DK: Breath of Sindragosa burst

Source: https://www.method.gg/guides/frost-death-knight/interface-and-macros

```
#showtooltip
/cast !Breath of Sindragosa
/cast Ancestral Call
/use 13
/cast Blood Fury
/cast Berserking
/cast Pillar of Frost
/cast Frostwyrm's Fury
/cast Raise Dead
```

Exercises: `!` prefix (don't toggle off), `/use 13` (trinket slot), racial spells for other races
(only one will be known), 9 lines, 165 bytes.

### 2. Blood DK: Death and Decay at cursor or on self

Source: https://www.method.gg/guides/blood-death-knight/interface-and-macros

```
#showtooltip Death and Decay
/cast [mod:ctrl, @cursor] Death and Decay; [@player] Death and Decay
```

Exercises: modifier and target override in one group, `@` not first in the group, two clauses with
the same action.

### 3. Blood DK: focus and raid-mark the mouseover

Source: https://www.method.gg/guides/blood-death-knight/interface-and-macros

```
/focus [@mouseover]
/tm [@mouseover,exists] [] 3
```

Exercises: `/tm` short alias of `/targetmarker`, a numeric argument (marker index), a space
between groups, an empty `[]` group, `/focus` taking a unit from the group with no argument.

### 4. Frost DK: dismiss pet

Source: https://www.method.gg/guides/frost-death-knight/interface-and-macros

```
/script PetDismiss()
```

Exercises: `/script` (alias of `/run`): a Lua body the parser must keep as an opaque blob.

### 5. Unholy DK: Death Coil with queue clear

Source: https://www.method.gg/guides/unholy-death-knight/interface-and-macros

```
#showtooltip Death Coil
/cqs
/cast [@mouseover,exists,harm][@target,exists,harm] Death Coil
```

Exercises: `/cqs` (short for `/cancelqueuedspell`), two groups with an explicit `@target` fallback.

## Demon Hunter

### 6. Havoc DH: The Hunt cancel (typo in guide)

Source: https://www.method.gg/guides/havoc-demon-hunter/interface-and-macros

```
showtooltip
/cast The Hunt
/cqs
/stopcasting
```

Exercises: **a published typo**. The first line has no `#`, so WoW treats it as a line to say in
chat. The validator should flag it ("did you mean `#showtooltip`?").

### 7. Havoc DH: Blur charge guard

Source: https://www.method.gg/guides/havoc-demon-hunter/interface-and-macros

```
#showtooltip Blur
/stopcasting
/castsequence reset=2 Blur, null
```

Exercises: `/castsequence` with `reset=N`, and `null`, a made-up item name used as a "do nothing"
step. It must not be flagged as an error the player has to fix.

### 8. Devourer DH: don't clip Void Ray

Source: https://www.method.gg/guides/devourer-demon-hunter/interface-and-macros

```
#showtooltip
/stopmacro [channeling:Void Ray]
/cast [@mouseover,exists,harm][] Reap
```

Exercises: `/stopmacro`, a condition argument with a space in it (`channeling:Void Ray`).

### 9. Vengeance DH: focus mouseover or target

Source: https://www.method.gg/guides/vengeance-demon-hunter/interface-and-macros

```
/focus [@mouseover,nodead,exists]; [@target,exists]
```

Exercises: clauses with **no action**. The unit comes only from the `@` override. Two clauses split
by `;` with nothing after either group.

### 10. Vengeance DH: Torment (trailing space)

Source: https://www.method.gg/guides/vengeance-demon-hunter/interface-and-macros

```
#showtooltip Torment
/cast [@mouseover,harm,nodead][]Torment 
```

Exercises: no space between `]` and the spell, and a **trailing space** after the spell name. The
same page also has `#showtooltip ` with a trailing space (Consume Magic, Fiery Brand, Throw Glaive).

## Druid

### 11. Feral: talent-dependent crowd control

Source: https://www.method.gg/guides/feral-druid/interface-and-macros

```
/cast [known: Ursol's Vortex,@cursor] Ursol's Vortex; [known: Mass Entanglement,@mouseover] Mass Entanglement
```

Exercises: `known:` with a **space after the colon**, an argument containing an apostrophe, `@unit`
after a condition, a single 110-byte line.

### 12. Balance: Rebirth mouseover (no spaces)

Source: https://www.method.gg/guides/balance-druid/interface-and-macros

```
#showtooltip Rebirth
/cast [@mouseover,help]Rebirth;Rebirth
```

Exercises: no spaces around `]` or `;`, a redundant fallback clause.

### 13. Feral: Innervate the whole party

Source: https://www.method.gg/guides/feral-druid/interface-and-macros

```
#showtooltip
/cast [@party1] innervate
/cast [@party2] innervate
/cast [@party3] innervate
/cast [@party4] innervate
/cast [@party5] innervate
```

Exercises: lowercase spell name, numbered party units. `@party5` never exists in a 5-player group
(party1–4 plus player), which a validator could warn about. Only the first cast that works will
fire, because they share a GCD.

### 14. Balance: Innervate a named player

Source: https://www.method.gg/guides/balance-druid/interface-and-macros

```
/cast [@Name] innervate
```

Exercises: `@` followed by a **player name** (placeholder left unreplaced), lowercase spell.

### 15. German forum: Feral stealth / bear / cat helper

Source: https://eu.forums.blizzard.com/de/wow/t/problem-mit-modalt/98283

```
#showtooltip [mod:alt] Schleichen; [form:1] Demoralisierendes Gebrüll; Schleichen
/cancelform [mod:alt][noform:3] 
/cast [noform] Katzengestalt
/cast [form:1] Demoralisierendes Gebrüll; [form:3] Schleichen
```

Exercises: **German spell names** with a non-ASCII letter (`ü`), conditionals on `#showtooltip`,
`form:` / `noform:` / `noform`, `/cancelform` with conditions and a trailing space.

## Evoker

### 16. Augmentation: Rescue to a player

Source: https://www.method.gg/guides/augmentation-evoker/interface-and-macros

```
#showtooltip Rescue
/cast [@player] Rescue
/target [@mouseover,help,nodead][help,nodead][@player] Rescue
/stopspelltarget
```

Exercises: `/target` with conditions **and** a trailing word (the guide's line is odd: the word
"Rescue" becomes a target name), `/stopspelltarget`.

### 17. Augmentation: Rescue a named player

Source: https://www.method.gg/guides/augmentation-evoker/interface-and-macros

```
#showtooltip
/stopcasting
/cast [@PlayerName-Realm] Rescue
```

Exercises: `@Name-Realm` with a hyphen in the unit token.

### 18. Augmentation: stance swap before cast

Source: https://www.method.gg/guides/augmentation-evoker/interface-and-macros

```
#showtooltip Eruption
/cast [nostance:1] Black Attunement
/cast Eruption
```

Exercises: `nostance:N`. "Stance" is reused for Evoker attunements.

### 19. Preservation: mouseover heal with label in the name

Source: https://www.method.gg/guides/preservation-evoker/interface-and-macros

```
#showtooltip Emerald Blossom(Green)
/use [@mouseover,help,nodead][help,nodead][@player] Emerald Blossom(Green)
```

Exercises: `/use` for a spell, a three-step fallback group chain, and a guide annotation `(Green)`
glued onto the name. WoW reads `Name(Subtext)` as a spell rank or subtext, so this name won't
resolve.

### 20. Augmentation: Spatial Paradox (lowercase, spaced groups)

Source: https://www.method.gg/guides/augmentation-evoker/interface-and-macros

```
#showtooltip spatial paradox
/cast [@mouseover,exists,help] [] spatial paradox
/cast time spiral
```

Exercises: all-lowercase spell names, a space between groups.

## Hunter

### 21. Beast Mastery: spell plus pet attack (placeholder with smart quotes)

Source: https://www.method.gg/guides/beast-mastery-hunter/interface-and-macros

```
#showtooltip
/cast “Ability Name”
/use [@pettarget]Claw
/use [@pettarget]Bite
/use [@pettarget]Smack
```

Exercises: **curly double quotes** around a placeholder, `@pettarget`, `/use` for pet abilities,
no space after `]`. Only one of Claw/Bite/Smack exists for a given pet.

### 22. Marksmanship: guide prose inside the macro

Source: https://www.method.gg/guides/marksmanship-hunter/interface-and-macros

```
#showtooltip
/cast trueshot
/use Berserking
/use 13 or 14 (Trinket slots)
```

Exercises: **instructions mixed into macro text** (`13 or 14 (Trinket slots)`), `/use` for a
racial spell. The validator should catch "13 or 14" as not a valid slot or item.

### 23. Marksmanship: don't interrupt Rapid Fire

Source: https://www.method.gg/guides/marksmanship-hunter/interface-and-macros

```
#showtooltip Aimed Shot
/cast [nochanneling:rapid fire] Aimed Shot
```

Exercises: `nochanneling:` with a lowercase, multi-word spell argument.

### 24. Beast Mastery: Barbed Shot (mixed spacing)

Source: https://www.method.gg/guides/beast-mastery-hunter/interface-and-macros

```
#showtooltip
/cast [@mouseover,exists, harm] Barbed Shot; Barbed Shot
```

Exercises: inconsistent spacing after commas inside one group.

## Mage

### 25. Arcane / Frost: Ice Block toggle

Source: https://www.method.gg/guides/arcane-mage/interface-and-macros

```
#showtooltip
/stopcasting
/cast Ice Block
/cancelaura Ice Block
```

Exercises: `/stopcasting`, `/cancelaura`, cast-then-cancel on the same button.

### 26. Arcane: mouseover decurse (blank line, `target=`)

Source: https://www.method.gg/guides/arcane-mage/interface-and-macros

```
#showtooltip

/cast [target=mouseover,help,nodead][] Remove Curse
```

Exercises: an **empty line** inside the macro, the `target=` form of the target override.

### 27. Fire: Combustion (prose inside the macro)

Source: https://www.method.gg/guides/fire-mage/interface-and-macros

```
#showtooltip Combustion
/cast Berserking (or Blood Fury)
/use 14
/cast Combustion
```

Exercises: guide prose `(or Blood Fury)` that reads as subtext, `/use 14`.

### 28. Fire: Spellsteal priority chain

Source: https://www.method.gg/guides/fire-mage/interface-and-macros

```
#showtooltip
/cast [target=mouseover,exists][target=focus,exists][target=target,exists] Spellsteal; Spellsteal
```

Exercises: three `target=` groups ORed together, then a catch-all clause.

## Monk

### 29. Brewmaster: taunt through the Ox statue

Source: https://www.method.gg/guides/brewmaster-monk/interface-and-macros

```
#showtooltip Provoke
/tar [mod:shift] Black Ox Statue
/cast Provoke
/targetlasttarget [mod:shift]
```

Exercises: `/tar` short alias of `/target`, an NPC name as an argument, a conditional
`/targetlasttarget` with no argument.

### 30. Brewmaster: Detox mouseover (no spaces)

Source: https://www.method.gg/guides/brewmaster-monk/interface-and-macros

```
#showtooltip Detox
/cast [target=mouseover,help,nodead][]Detox;Detox
```

Exercises: `target=`, empty fallback group glued to the spell, no space around `;`.

### 31. Windwalker: don't clip Fists of Fury

Source: https://www.method.gg/guides/windwalker-monk/interface-and-macros

```
#showtooltip Tiger Palm
/stopmacro [channeling:Fists of Fury]
/cast Tiger Palm
```

Exercises: `/stopmacro` with `channeling:<spell>`.

### 32. German forum: Mistweaver modifier + mouseover

Source: https://eu.forums.blizzard.com/de/wow/t/mouseover-modifier-macro/259870

```
#showtooltip
/cast [nomod, @mouseover, nodead, exists] [nomod] Beruhigender Nebel
/cast [mod:alt, @mouseover, nodead, exists] [mod:alt] Sheiluns Gabe
```

Exercises: German spell names, `nomod` vs `mod:alt` split across two lines, spaces after every
comma.

## Paladin

### 33. Protection: Avenger's Shield (curly apostrophe)

Source: https://www.method.gg/guides/protection-paladin/interface-and-macros

```
#showtooltip Avenger's Shield
/cast [@focus,exists,harm] Avenger's Shield; Avenger’s Shield
```

Exercises: the **same spell spelled with `'` and `’`** (U+2019) in one line. The curly version
doesn't match the real spell name. Pasted macros from web pages often contain this.

### 34. Protection: trailing semicolon

Source: https://www.method.gg/guides/protection-paladin/interface-and-macros

```
#showtooltip Avenger's Shield
/cast [@focus] Avenger's Shield;
```

Exercises: a **trailing `;`** that leaves an empty last clause.

### 35. Retribution: help-chain fallback to self

Source: https://www.method.gg/guides/retribution-paladin/interface-and-macros

```
#showtooltip
/cast [target=mouseover,help,nodead][help,nodead][target=player] Lay on Hands
```

Exercises: `target=` and a bare group (current target) mixed, falling back to `target=player`.

### 36. Forum: Retribution one-button castsequence

Source: https://us.forums.blizzard.com/en/wow/t/player-castsequence/1186977

```
#showtooltip
/castsequence reset=45 Seraphim,Avenging Wrath,Unchained Aspirant's Badge of Ferocity,Divine Toll(Kyrian),@player Final Reckoning,Final Verdict,Wake of Ashes,Final Verdict
```

Exercises: no spaces after commas, an **item name** in a sequence, `Spell(Subtext)`, and `@player`
written **inside one sequence step** (wrong: the forum reply explains that options go in `[...]`
before `reset=`). 172 bytes.

## Priest

### 37. Shadow: self-editing Power Infusion macro

Source: https://www.method.gg/guides/shadow-priest/interface-and-macros

```
/run local n=UnitName("target") or "player" if not InCombatLockdown() then EditMacro(GetMacroIndexByName("PI"),nil,nil,"#showtooltip\n/cast [@mouseover,help,nodead][@"..n..",exists,nodead][] Power Infusion\n/use 13") print("PI Updated to "..n) end
```

Exercises: a **247-byte** `/run` line close to the limit, Lua string literals containing `[`, `]`,
`@`, `,`, `;`-free macro text and a literal `\n` escape. The lexer must not tokenize anything after
`/run`. It is also a macro that writes another macro.

### 38. Shadow: don't clip Void Torrent

Source: https://www.method.gg/guides/shadow-priest/interface-and-macros

```
#showtooltip
/cast [nochanneling:void torrent, @mouseover,harm,nodead][nochanneling: Void Torrent] Shadow Word: Madness
```

Exercises: the same argument in two cases (`void torrent` / `Void Torrent`) with and without a space
after the colon, and a spell name containing `:`.

### 39. Discipline / Holy: Angelic Feather self or cursor

Source: https://www.method.gg/guides/discipline-priest/interface-and-macros

```
#showtooltip Angelic Feather
/cast [@player, nomod] Angelic Feather; [@cursor, mod:alt] Angelic Feather
```

Exercises: `nomod` vs `mod:alt` as two clauses, `@cursor`.

### 40. Discipline / Holy: Power Infusion focus chain

Source: https://www.method.gg/guides/holy-priest/interface-and-macros

```
#showtooltip
/cast [@focus,exists,help,nodead][@mouseover,help,nodead][] Power Infusion
```

Exercises: a four-condition group, three-way fallback ending in `[]`.

### 41. German forum: Holy priest heal/damage (player's broken version)

Source: https://eu.forums.blizzard.com/de/wow/t/macro-hilfe/261581

```
/cast [mod:alt,target=player] heilung; [target=mouseover,exists] heilung; [help] Heilung
/Cast heilige Pein; [harm] heilige Pein 
```

Exercises: **capitalized `/Cast`**, German lowercase names, a trailing space, and an
**unreachable clause**: `heilige Pein` has no conditions, so `[harm] heilige Pein` can never run.
The forum reply points this out. This is exactly what the Explainer and Validator should catch.

### 42. German forum: the fixed version

Source: https://eu.forums.blizzard.com/de/wow/t/macro-hilfe/261581

```
#showtooltip Heilung
/cast [mod:alt,@player][@mouseover,help][help] Heilung; [harm] Heilige Pein
```

Exercises: the round-trip partner of #41 and a mixed OR-groups/clauses form.

### 43. German forum: Power Word: Shield (indented in post)

Source: https://eu.forums.blizzard.com/de/wow/t/problem-mit-ctrl-makro/295242

```
    #showtooltip
    /stopcasting
    /cast [mod:ctrl, @focus, help, nodead][@mouseover, help, nodead][@target, help, nodead][@player] Machtwort: Schild
```

Exercises: **leading indentation** (copied from a forum code block; WoW does not accept a command
that starts with spaces, so paste should trim it), a German spell name containing `:`.

## Rogue

### 44. Assassination: Deathmark + trinket

Source: https://www.method.gg/guides/assassination-rogue/interface-and-macros

```
/use Deathmark
/use 13
```

Exercises: `/use` with a spell name (it works like `/cast`), no `#showtooltip`.

### 45. Subtlety: Tricks of the Trade on a named player

Source: https://www.method.gg/guides/subtlety-rogue/interface-and-macros

```
#showtooltip
/cast [@NAME][] Tricks of the Trade
```

Exercises: an all-caps placeholder unit name, empty fallback group.

### 46. Subtlety: Shadowstep mouseover

Source: https://www.method.gg/guides/subtlety-rogue/interface-and-macros

```
#showtooltip
/cast [@mouseover, nodead, exists][] Shadowstep
```

Exercises: spaces after commas, `nodead` before `exists` (order doesn't matter).

## Shaman

### 47. Restoration: destroy totems and cancel buffs

Source: https://www.method.gg/guides/restoration-shaman/interface-and-macros

```
/click TotemFrameTotem1 RightButton
/click TotemFrameTotem2 RightButton
/click TotemFrameTotem3 RightButton
/click TotemFrameTotem4 RightButton
/cancelaura bron's call to action
/cancelaura slow fall
```

Exercises: `/click <frame> <mouse button>` (allowed: it clicks a UI frame, not another macro),
lowercase aura names with an apostrophe, 199 bytes.

### 48. Restoration: mouseover template

Source: https://www.method.gg/guides/restoration-shaman/interface-and-macros

```
/cast [target=mouseover](spell)
```

Exercises: **no space** between `]` and the action, and a placeholder in parentheses.

### 49. German forum: Hex variant with `target=`

Source: https://eu.forums.blizzard.com/de/wow/t/hilfe-bei-hex-macro/112169

```
#showtooltip
/cast [target=mouseover, exists][target=focus, exists][target=target]Hex(Skeletal Hatchling)
```

Exercises: `Spell(Subtext)` naming a spell variant, no space before the action.

### 50. Forum: help/harm Chain Heal with pet attack (indented)

Source: https://eu.forums.blizzard.com/en/wow/t/mouseover-help-harm-help/462810

```
    #showtooltip
    /targetenemy [noexists][dead][noharm]
    /startattack
    /use [help,@mouseover] Chain Heal; Chain Lightning
    /petattack
```

Exercises: `/targetenemy` with three OR groups, `/startattack`, `/petattack`, leading indentation.

## Warlock

### 51. Destruction: Havoc mouseover (missing `@`)

Source: https://www.method.gg/guides/destruction-warlock/interface-and-macros

```
#showtooltip Havoc
/cast [mouseover,harm] Havoc; [harm] Havoc
```

Exercises: **`mouseover` written without `@`**. That isn't a valid conditional, so the first clause
is broken. The validator should suggest `@mouseover`.

### 52. Affliction: Corruption with the wrong tooltip

Source: https://www.method.gg/guides/affliction-warlock/interface-and-macros

```
#showtooltip Agony
/cast [@mouseover,harm][exists] Corruption
```

Exercises: `#showtooltip` naming a spell **different** from the one cast (copy-paste slip), and a
bare `exists` group.

### 53. Destruction: Soulburn + Gateway at cursor

Source: https://www.method.gg/guides/destruction-warlock/interface-and-macros

```
#showtooltip Demonic Gateway
/cast Soulburn
/cast [@cursor] Demonic Gateway
```

Exercises: an off-GCD buff followed by a cursor cast.

### 54. Destruction: Soulstone mouseover

Source: https://www.method.gg/guides/destruction-warlock/interface-and-macros

```
#showtooltip
/use [target=mouseover] Soulstone
```

Exercises: `/use` of a spell that is also an item name, `target=`.

## Warrior (plus castsequence forum examples)

### 55. Arms / Fury: Pummel by modifier

Source: https://www.method.gg/guides/arms-warrior/interface-and-macros

```
/cast [nomod, target=target] Pummel
/cast [mod:shift, target=focus] Pummel
/cast [mod:ctrl, target=mouseover] Pummel
```

Exercises: `target=` with spaces after commas, `nomod`, one modifier per line rather than per clause.

### 56. Protection: Intervene / Charge on one key

Source: https://www.method.gg/guides/protection-warrior/interface-and-macros

```
#showtooltip Charge
/cast [target=mouseover,help,exists,nodead]Intervene;Intervene
/cast [target=target,harm,exists,nodead]Charge;Charge
```

Exercises: no spaces at all around `]` and `;`, two commands that both can fire.

### 57. Forum: Piercing Howl castsequence (repeated steps)

Source: https://us.forums.blizzard.com/en/wow/t/why-castsequence-macros-are-a-bad-idea/1255196

```
#showtooltip
/castsequence reset=30 Piercing Howl, Hamstring, Hamstring, Hamstring, Hamstring, Hamstring, Hamstring, Hamstring, Hamstring, Hamstring, Hamstring, Hamstring
```

Exercises: one step repeated 11 times, a 158-byte line. A graph should show it as a sequence, not
eleven nodes in a row.

### 58. Forum: castsequence with `reset=` and a conditional per clause (druid)

Source: https://us.forums.blizzard.com/en/wow/t/why-castsequence-macros-are-a-bad-idea/1255196

```
#showtooltip
/castsequence [@mouseover,help,nodead][help,nodead][dead][noexists]reset=target Rejuvenation, Rejuvenation, Lifebloom; reset=target Moonfire, Sunfire
```

Exercises: four OR groups glued to `reset=` with no space, a second `;` clause that has **its own
`reset=`**, 150 bytes.

### 59. Forum: castsequence vs `/use` alternative (druid)

Source: https://us.forums.blizzard.com/en/wow/t/why-castsequence-macros-are-a-bad-idea/1255196

```
#showtooltip
/castsequence [mod] Sunfire; reset=target Moonfire, Sunfire
```

Exercises: a castsequence clause with a single step and no reset, followed by one with a reset.

---

## Older syntax variants (Warcraft Wiki)

These come from the wiki's tutorial and class pages. Most use old spells, but the syntax is still
valid. They were transcribed through a fetch tool, not downloaded byte-for-byte.

### 60. `modifier:` long form, one per line

Source: https://warcraft.wiki.gg/wiki/Useful_macros

```
/cast [modifier:ctrl] Find Minerals
/cast [modifier:shift] Find Herbs
/cast [modifier:alt] Smelting
```

Exercises: `modifier:` instead of `mod:`.

### 61. `nomod` with trailing `;`

Source: https://warcraft.wiki.gg/wiki/Useful_macros

```
/use [nomod] Disenchant; [mod:alt] Milling;
```

Exercises: `nomod` / `mod:alt`, a trailing `;`.

### 62. `#showtooltip` with conditions and slot numbers

Source: https://warcraft.wiki.gg/wiki/Useful_macros

```
#showtooltip [mod] 0 16; 17
/equipslot 17 0 16
```

Exercises: `#showtooltip` with a conditional argument made of **numbers** (bag/slot), `/equipslot`.

### 63. `target=` on `/target`

Source: https://warcraft.wiki.gg/wiki/Useful_macros

```
/target [target=focustarget, harm, nodead]
```

Exercises: a compound unit (`focustarget`), a command with no argument.

### 64. Empty group with a space

Source: https://warcraft.wiki.gg/wiki/Making_a_macro

```
/cast [@mouseover, help] [ ] Flash of Light
```

Exercises: `[ ]` with a space inside, which still means "always true".

### 65. Slash-separated condition values

Source: https://warcraft.wiki.gg/wiki/Making_a_macro

```
/cast [stance:1/2] Shield Bash; Defensive Stance
```

Exercises: `stance:1/2` (OR inside one condition).

### 66. Empty parameter

Source: https://warcraft.wiki.gg/wiki/Making_a_macro

```
/petattack [@focus, harm];
```

Exercises: a clause with conditions and nothing after `;`.

### 67. `[modifier]` with no value, and `/stopmacro`

Source: https://warcraft.wiki.gg/wiki/Making_a_macro

```
/focus [@focus, noharm] [@focus, dead] [modifier]
/stopmacro [@focus, noexists]
/cast [@focus] Polymorph
```

Exercises: bare `modifier`, groups that each set `@focus`, `/stopmacro` with a target override.

### 68. `/castsequence` with a combined reset and an item

Source: https://warcraft.wiki.gg/wiki/Making_a_macro

```
/castsequence reset=10/shift Spell 1, Other Spell, Some Item
```

Exercises: `reset=10/shift` (time and modifier joined by `/`), spells and items mixed.

### 69. `!` inside a castsequence

Source: https://warcraft.wiki.gg/wiki/Making_a_macro

```
/castsequence Steady Shot, !Auto Shot
```

Exercises: the `!` prefix on one sequence step.

### 70. Bag and slot `/use`

Source: https://warcraft.wiki.gg/wiki/Making_a_macro

```
/cast Feed Pet
/use 0 1
```

Exercises: `/use <bag> <slot>`, two numbers.

### 71. Condition-free fallback on `/startattack`

Source: https://warcraft.wiki.gg/wiki/Useful_macros_for_warriors

```
/cast [stance:1]Charge; [stance:2,noharm]Intervene; [stance:3]Intercept
/startattack [harm]
```

Exercises: no space after `]`, `/startattack` with a condition and no argument.

### 72. Space before `;`

Source: https://warcraft.wiki.gg/wiki/Useful_macros_for_druids

```
/cast [@mouseover,help,combat][help, combat] Rebirth ; [@mouseover,help][help] Revive
```

Exercises: whitespace **before** `;`, which must be trimmed from the action name.

### 73. Comma where `;` was meant

Source: https://warcraft.wiki.gg/wiki/Useful_macros_for_druids

```
/cast [modifier] Travel Form, [swimming] Travel Form; [indoors] Cat Form; Travel Form;
```

Exercises: a **`,` instead of `;`**, so `Travel Form, [swimming] Travel Form` is read as one
(invalid) action name. Also a trailing `;`.

### 74. Unusual `reset=` value

Source: https://warcraft.wiki.gg/wiki/Useful_macros_for_mages

```
/castsequence [nochanneling] reset=10/nocombat Arcane Blast, Arcane Blast, Arcane Blast, Arcane Blast, Arcane Barrage
```

Exercises: `reset=10/nocombat`, a reset keyword that isn't in the documented list (`combat`,
`target`, `shift`, `alt`, `ctrl`, seconds). The parser should accept it and the validator should
warn.

---

## Coverage

| Class | Macros |
|---|---|
| Death Knight | 1–5 |
| Demon Hunter | 6–10 |
| Druid | 11–15, 58, 59, 72, 73 |
| Evoker | 16–20 |
| Hunter | 21–24, 69, 70 |
| Mage | 25–28, 67, 74 |
| Monk | 29–32 |
| Paladin | 33–36, 64 |
| Priest | 37–43 |
| Rogue | 44–46 |
| Shaman | 47–50 |
| Warlock | 51–54 |
| Warrior | 55–57, 65, 71 |
| Any class (professions, gear, generic) | 60–63, 66, 68 |

74 macros in all: 59 from Method's 12.1.5 guides and Blizzard forum posts (2020–2026), plus 15
older Warcraft Wiki examples kept for syntax variants.

## Patterns

What shows up again and again in current guides:

1. **Mouseover with fallback** dominates, appearing on almost every spec's page:
   `/cast [@mouseover,harm,nodead][] Spell` or `[@mouseover,help,nodead][help,nodead][@player]`.
   The fallback is either `[]`, `[@target]`, `[@player]` or a separate `; Spell` clause. Several guides
   use both `[]` and `; Spell`, which is redundant.
2. **`@cursor` ground-target** macros (`#showtooltip` + `/cast [@cursor] X`) are the second most
   common type: sigils, totems, traps, AoE, Heroic Leap.
3. **Focus interrupt / CC**: `/cast [@focus] Kick`, `[@focus,harm,nodead][]`.
4. **Burst stacking**: several `/cast` and `/use 13` / `/use 14` lines on one key, often with racial
   abilities only one race has.
5. **Cast-then-cancel**: `/cancelaura X` + `/cast X` (Ice Block, Aspect of the Turtle), and
   `/cast X` + `/cqs` + `/stopcasting` for channels.
6. **Anti-clip guards**: `/stopmacro [channeling:Spell]` or `[nochanneling:spell]`.
7. **Talent switches**: `[known:Spell]` picks whichever talent the player took.
8. **`#showtooltip` with no argument** is the norm. When given an argument, it is usually the main
   spell, sometimes the wrong one (#52).
9. **`target=` is still common** in guides (26 of about 250 Method macros), mixed freely with `@`.
10. **`/castsequence` is rare** in current guides (one use, as a charge guard with `null`). It
    survives mainly in forum posts, where people usually get told not to use it.
11. **Short command aliases**: `/cqs`, `/tm`, `/tar`, `/script`.
12. **Placeholders left in**: `SPELL_NAME`, `SPELL/ABILITY`, `(spell)`, `@Name`, `@NAME`,
    `@PlayerName-Realm`, `“Ability Name”`, `Sample Text`.

## Edge cases the lexer/parser must handle

Whitespace and punctuation:

- Spaces are optional almost everywhere: `]Spell`, `]` `[`, `;Spell`, `Spell;Spell`, and
  `, harm` vs `,harm` inside the same group (#12, #24, #30, #56).
- Trailing spaces after an action or `#showtooltip` (#10, #15, #41). Trim, but keep the original
  text for round-trip.
- Space **before** `;` (#72). Trim from the action name.
- Leading indentation from forum code blocks (#43, #50). Offer to trim on paste.
- Blank lines inside a macro (#26).
- Trailing `;` that creates an empty last clause (#34, #61, #66, #73).
- `[ ]` with a space is an empty group, like `[]` (#64).
- `known: Spell` / `nochanneling: Void Torrent`: a space after the condition colon (#11, #38).

Target overrides and units:

- `@unit` and `target=unit` are equivalent and can be mixed in one macro (#28, #35).
- The override can sit anywhere in the group, not just first (#2, #11, #38).
- Units can be player names, including `Name-Realm` with a hyphen (#14, #17) and placeholders.
- Compound units: `focustarget`, `pettarget`, `party1`–`party4`, `mouseover`, `cursor`.
- A missing `@` (`[mouseover,harm]`, #51) isn't a known conditional: show it as an
  unknown condition with a "did you mean `@mouseover`" hint, don't crash.

Conditions:

- `mod` / `modifier`, bare or with a value; `nomod`; `nomod:ctrl`.
- Condition arguments can contain spaces, apostrophes and mixed case (`channeling:Fists of Fury`,
  `known: Ursol's Vortex`, `nochanneling:rapid fire`).
- `/`-separated values in an argument: `stance:1/2`.
- Several groups in one clause are OR; conditions inside one group are AND.

Actions and names:

- Spell names contain `:` (`Shadow Word: Madness`, `Holy Word: Sanctify`, `Machtwort: Schild`),
  `'`, `’` and spaces. The lexer can't treat `:` or `'` as structure in an action.
- Curly quotes and apostrophes from web pages (`’`, `“ ”`, #21, #33). Normalise `’` to `'` when
  looking spells up, and say so.
- `Spell(Subtext)` (rank or variant, #36, #49) and guide annotations that look the same,
  e.g. `(Green)`, `(or Blood Fury)`, `(Trinket slots)` (#19, #22, #27).
- Case-insensitive names: `innervate`, `blizzard`, `spatial paradox`, `/Cast` (#13, #41).
- Non-English names with UTF-8 (`Gebrüll`, `Schmerzunterdrückung`). Byte count ≠ character count
  for the 255 limit.
- `!` prefix on actions and on sequence steps (#1, #69).
- `/use` takes a spell name, an item name, a slot number (`13`), or a bag and slot (`0 1`).
- `null` and repeated steps inside `/castsequence` (#7, #57).

Commands:

- Aliases: `/cqs` = `/cancelqueuedspell`, `/tm` = `/targetmarker`, `/tar` = `/target`,
  `/script` = `/run`. Commands are case-insensitive (`/Cast`).
- Commands with no argument but with conditions: `/startattack [harm]`, `/targetlasttarget [mod:shift]`,
  `/focus [@mouseover]`, `/petattack [@focus, harm];`.
- `/run` / `/script`: everything after the command is Lua and must stay one opaque token, even if
  it contains `[`, `;`, `@` or macro text (#37).
- `/click Frame Button` (#47) is fine. Only clicking a button that runs another macro is blocked.
- `/castsequence [conds] reset=X a, b; reset=Y c, d`: each clause has its own optional `reset=`,
  and conditions can be glued to `reset=` with no space (#58). Reset values are joined by `/` and
  may include values outside the documented list (#74).
- An option written inside a sequence step (`@player Final Reckoning`, #36) is a player mistake.
  Parse it as part of the name and warn.

Meta lines:

- `#showtooltip` with no argument, with a spell, with conditions (`[mod:alt] X; Y`), or with
  bag/slot numbers (#62).
- `#showtooltip` that names a different spell than the macro casts (#52).
- A meta line missing its `#` (`showtooltip`, #6) becomes a chat line. Flag it.

Semantics the Explainer/Validator should call out:

- Unreachable clauses after an unconditional one (#41, and the redundant `; Spell` after `[]`).
- Racial or talent spells the player doesn't have (#1, #27).
- `@party5` in a party (#13).
- `/castsequence reset=N` for N ≥ 5 is reported broken in current retail, while `reset=combat`, `reset=target` and 1–3 s still work
(player reports, not confirmed by Blizzard:
  https://us.forums.blizzard.com/en/wow/t/castsequence-reset-macros-do-not-work-need-help/1341482).
  This matches the CLAUDE.md warning. Keep it "supported, with a warning".
- Non-macro text pasted by mistake: Method's macro pages also have Edit Mode / Cooldown Manager
  export strings (`1|...`, `2 50 0 0 ...`) in the same `<pre>` styling. Detect lines that don't
  start with `/` or `#` and say so.
