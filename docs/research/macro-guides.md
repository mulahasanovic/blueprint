# Ready-made macros from Forever guides

Research for issue #76: which guides have macros for WoW: Forever, and which of those macros could we
ship as ready-made examples, each with its source?

Researched 2026-12-19, so every page below was checked on that date. Pages were read as data only.
Purposes are in our own words; macro texts are copied from the source by script, not retyped. Nothing
here was run in the game.

The candidate texts themselves aren't in the repo: most come from one page. We write our own versions (#76).
Short names such as W6 or S5 below are numbers in that private list.

## Answer in brief

- **Forever guides with macros exist for all nine classes.** The two we used are WarcraftMaps [wm] and
  ForeverDB [fdb]. Both name the Forever client build they checked against.
- **60 candidates: 6 general and 6 for each class.** All are from Forever guides; no Classic macro was
  needed. 52 come from [wm] and 8 from [fdb].
- **All 60 pass our text checks:** 128 characters at most, only conditionals the modern client has, and
  every spell under the right class in build 1.60.1.71542. That doesn't prove they work.
- **No source says these macros were tested in game.** [fdb] marks every one of its macros "Not yet
  tested in game"; [wm] says it checks names and commands, and makes no claim of testing. We should try
  them ourselves before shipping.
- **Only [wm] invites quoting with a link.** Nobody gives an open licence, and Warcraft Tavern and
  RankedBoost forbid copying.
- **Wowhead and Icy Veins couldn't be read,** so what they have is still open (see *Not readable*).

## What we ship (#76)

`Core/Examples.lua`: 58 macros of our own, four for everyone and five to seven per class. They're the common patterns
the guides agree on, with our names and descriptions, and the guides are linked in the window. Eighteen follow a
pattern from Elvenbane's forum thread, Method's class guides or Timesaver's macro pages, and say so in the list. None has been tried in game yet (#89).

- **Left out as doubtful:** Charge (Method says a talent adds a hidden rank, so the spellbook's version is needed),
  Ice Block, Ghost Wolf, other travel forms and Nature's Swiftness.
- **Left out because they depend on the game's language:** poisons, conditions on an item type such as `Shields`, and
  the kinds of `/ping`.
- **Shift with the keys 1 to 6** has a key binding of its own, and key bindings come before a macro's modifiers
  [elv]. The list says so; check it in game. [elv] also warns that the Self Cast Key (Alt by default) can disturb
  macros with Alt and a unit.

### Read on 2026-12-20

| Ref | Page | Macros | Reuse |
|---|---|---|---|
| [elv] | Elvenbane, "Useful Macro Templates", https://us.forums.blizzard.com/en/wow/t/useful-macro-templates/42937 | Templates for retail and Classic, with placeholders, and one utility macro per class for retail | Nothing said; we credit it |
| [met] | Method, "Interface, Addons & Macros" of every spec guide for patch 1.60.1, https://www.method.gg/wow-forever/class-guides | Yes, except for Holy Paladin | "All rights reserved" |
| [tim] | Timesaver, a macro page for every class by Sam Okonkwo, updated 4 to 16 December for 1.60.1, https://timesaver.gg/guides/wow-forever | 11 to 22 per class; checked against spell data, no word on testing in game | Nothing said; has copy buttons |
| Maxroll | Endgame guides of all nine classes, https://maxroll.gg/wow-forever/class-guides | None | May not be reproduced |
| Wowhead | "Macro Guide for World of Warcraft" and the Forever beginner's guide 34950 | The text didn't load | Unknown |
| Icy Veins | https://www.icy-veins.com/wow-forever | Refused (403) | Unknown |

## Retail (#107)

`Core/ExamplesRetail.lua`: 83 macros, five for everyone and five to seven per class. They're the same common patterns
(the unit under the mouse, focus, `@cursor`, `@player`) in our own words. Eight have the same text as one in Forever's
list that follows a guide, and credit it too. Every spell is in retail's own list for its class. None has been tried in
game yet.

- **A talent can replace the spell a macro names**: Holy Fire for Shadow Word: Pain, Eternal Flame for Word of Glory,
  Sigil of Silence for Sigil of Misery, and a few more (`TraitDefinition.OverridesSpellID`). What the macro does then
  hasn't been checked (`client.overrides`).
- **Dispels differ by specialization** (Cleanse and Cleanse Toxins, Purify and Purify Disease). Each macro has the one
  that most specializations have, and its description names the other.

## Classic Era (#108)

`Core/ExamplesClassic.lua`: 59 macros, four for everyone and five to seven per class. 40 are the same as Forever's; the
others replace what Classic Era doesn't have, or say what's different: a reagent, or only for your own group. None has been tried in game yet.

- **No focus.** Adreaver's guide says Classic doesn't know it [adr], players of Season of Discovery say the same
  (https://us.forums.blizzard.com/en/wow/t/sod-no-way-to-set-focus-despite-a-setting-in-options-to-use-a-cast-modifier-with-focus/1728498),
  and Blizzard's Classic Era key bindings have no focus while TBC's do. Those macros use the unit under the mouse.
- **No `[@cursor]`: the sources disagree.** [adr] says ground spells always need a second click in Classic; that part may
  be from before its release. [zoc] has `[@cursor] Rain of Fire`. Test it, then add Blizzard, Distract and the others.
- **Left out:** Holy Strike (Forever only), pickpocketing before Cheap Shot (players say only Cheap Shot happens) and the healthstones, which have a spell of their own for every size.

| Ref | Page | Read |
|---|---|---|
| [adr] | Adreaver, "Macros: Essential Information", part 6, https://us.forums.blizzard.com/en/wow/t/macros-essential-information/21139 | 2027-01-02 |
| [zoc] | Zockify, a macro page for every class (Classic Anniversary, Era, SoD, Hardcore), such as https://www.zockify.com/classic/warlock/macros/ | 2027-01-02 |

## Sources

### Used for the list

| Ref | Page | Date | Why it is about Forever |
|---|---|---|---|
| [wm] | WarcraftMaps, "WoW Forever Macros for Every Class", https://warcraftmaps.com/guides/macros | Updated 2026-12-15, reviewed 2026-11-25 | States patch 1.60.1, game build 1.60.1.71427. Uses Forever-only details such as Bane of Agony and Call of the Elements |
| [fdb] | ForeverDB, "WoW Forever macros", https://foreverdb.net/macros, and one page per class: `/macros/warrior`, `/paladin`, `/hunter`, `/rogue`, `/priest`, `/shaman`, `/mage`, `/warlock`, `/druid` | Page data says 2026-12-19; that may be set automatically | States client build 1.60.1.71346. Names Forever's new racials and items |

`[fdb-warrior]` and so on mean the class page of that name.

[wm] says one person writes it and that no second reviewer checks the pages (https://warcraftmaps.com/about).

### About Forever, read but not used

| Site | Page | Date | Why not used |
|---|---|---|---|
| Warcraft Tavern [wt] | Hunter Class Guide, https://www.warcrafttavern.com/forever/guides/hunter/ | None found on the page | Five hunter macros by a named author, in the Forever section, with a "Forever Trap Changes" part. Terms forbid copying. [wm] has the same Auto Shot line |
| Warcraft Tavern | Affliction and Destruction Warlock, https://www.warcrafttavern.com/forever/guides/affliction-warlock/ and `/destruction-warlock/` | 2026-11-11 and 2026-11-03 | One focus macro each, inside the text. Same terms |
| Warcraft Tavern | Enchanting, https://www.warcrafttavern.com/forever/guides/enchanting-leveling/ | Not noted | One macro for repeating an enchant. Same terms |
| RankedBoost [rb] | https://rankedboost.com/world-of-warcraft/forever/macros/ and one page per class | 2026-12-08 (Shaman 2026-11-14) | Macros for all nine classes. Terms forbid collecting and automated reading. Don't fetch it by script again |
| GuildJen [gj] | "Stop Clicking Everything", https://guildjen.com/best-wow-forever-macros/ | 2026-11-07 | Mostly general examples to fill in. Found no reuse terms |
| wow-forever.top | https://wow-forever.top/macros/ | 2026-11-29 | Says none of its 240 entries is claimed to be tested, and 211 are only "syntax templates" |
| Sythrak's Codex | https://sythrakguides.neocities.org/wow-forever/macros/ | None found | Short general list, no build named |

Kami Labs, TopBuilds, WoW Handbook and wow4ever.quest also have Forever macro pages. We downloaded
them but didn't compare their macros. The 18 class and 27 spec guides on Warcraft Tavern were searched
for macro text: only the pages in the table have any.

### Not readable

- **Wowhead** has a Forever section (https://www.wowhead.com/forever/guides), with guides marked patch
  1.60.1. Our fetch tool got only the page frame, not the guide body, and a direct download was refused
  (403). A search result says its Shaman tank guide has macros
  (https://www.wowhead.com/forever/guide/shaman-tank-dungeon-guide-wow-forever-34915, updated
  2026-12-15). We couldn't confirm that. We found no separate Forever macro guide there; its Classic
  Era macro guide (https://www.wowhead.com/classic/guide/classes/warrior/tank-macros) is marked 1.15.8.
- **Icy Veins** refuses automated reading (403). Search results show Forever levelling guides for
  several specs, and say the hunter, fury warrior and subtlety rogue ones mention macros. The macro
  pages we saw in search, such as
  https://www.icy-veins.com/wow-classic/classic-guide-to-warriors-best-macros, are for Classic or retail.
- wow-forever.gg refused us too (403).
- **Official posts:** we found no Blizzard post with Forever macros.

## How the texts were checked

- **Length:** Unicode characters, with each line break counted as one.
- **Spells:** exact English name against the class's own list, built from the client tables with the rules
  of `scripts/spell-ids.py` (see `spell-ids.md`). Bandages are items, so G6 was only matched by name.
- **Conditionals:** against the list in `conditionals-12x.md`.
- **`/tm !8`:** the Forever UI source handles the `!` (`SlashCommands.lua`, `TARGET_MARKER`).
- **Not checked:** whether one press does what we describe, learning levels, talents, and stance or form
  behaviour.

## Doubts to settle in game

- **Charge (W6).** On the Forever bug forum, players report that macros with Charge say "Spell not
  learned", even a plain `/cast charge` (2026-11-22 to 24,
  https://us.forums.blizzard.com/en/wow/t/macros-no-longer-work-11-22-26/2425598). No Blizzard reply is in
  the thread, and we found no Forever fix. Leave W6 out until it's tested.
- **Two spells on one press:** S5, D3 (Nature's Swiftness), H2 and Wl1 (pet attack plus a spell).
- **Switching off and on:** M4 (Ice Block) and S4 (Ghost Wolf) depend on when the game updates the aura or
  form between two lines.
- **Stance swaps (W1, W2, W4)** need a second press to cast. The description shown to players should say so.
- **Talents:** some spells, such as Nature's Swiftness, need a talent, so the list should show when the
  player doesn't know the spell.
- **G6** names Heavy Runecloth Bandage, which low-level players can't use yet.
- **Language:** all texts use English names, and macros use spell names in the client's language. Other
  clients need the names swapped in through spell IDs. `Shields` in W2 and P5 is localized too.

## Reuse terms

This is what the sites say, not legal advice.

| Site | What it says | For us |
|---|---|---|
| WarcraftMaps | Quote what you need, with a link to the page; gives a credit line with title, build, date and address (https://warcraftmaps.com/about) | Best fit. 52 macros is still a large part of one page, so asking first is sensible |
| ForeverDB | Copying data in bulk goes through its paid API, which has its own terms; nothing found on quoting single macros (https://foreverdb.net/terms) | 8 macros isn't bulk in our reading, but that is our reading |
| Warcraft Tavern | Personal, non-commercial viewing; no copying or public display (https://www.warcrafttavern.com/terms-of-use/) | Don't ship without permission |
| RankedBoost | Personal use; no republishing, no collections, no automated reading (https://rankedboost.com/terms/) | Don't ship without permission |
| TopBuilds | Personal, non-commercial use; no large-scale copying or republishing as your own (https://topbuilds.gg/terms/) | Not used |
| WoW Handbook | Brief excerpts with credit and a link are fine; no republishing of full guides (https://wowhandbook.com/terms/) | Possible extra source |
| Kami Labs | All content is its own property (https://kami-labs.fr/mention-legale-kami-labs-fr/) | Not used |
| GuildJen | Its legal page has no reuse clause we could find (https://guildjen.com/legal-privacy-policy/) | Ask first |
| Wowhead, Icy Veins | Terms not read | Unknown |

Many of these macros are standard patterns: 17 texts are identical on [wm] and [fdb],
including 6 of the 52 we picked from [wm].
That makes it realistic to write our own versions and list the guides as further reading.

Suggested credit: `WarcraftMaps, "WoW Forever Macros for Every Class", client build 1.60.1.71427, checked
2026-12-19, https://warcraftmaps.com/guides/macros`.
