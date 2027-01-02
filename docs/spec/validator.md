# Validator rules (Macro/Validator.lua)

Decided in [#10](https://github.com/mulahasanovic/blueprint/issues/10), 2026-11-28. Part of the M1
spec ([#1](https://github.com/mulahasanovic/blueprint/issues/1)). Terms follow `CONTEXT.md`. Builds
on `docs/spec/ast.md` (the diagnostic format and the three Parser codes) and
`docs/spec/round-trip.md` (what Tidy and Shorten may change). Evidence: `docs/research/`
(conditionals-12x, macro-syntax-edges, macro-corpus) and the in-game runs on #5.

## Principles

- **Explain, don't police.** Only `overLimit` blocks saving, because the game would cut the text
  off. Every other problem is shown clearly and the macro can still be saved.
- **One source of derived facts.** The Validator computes facts such as "unreachable" or "always
  true" once, in `report.analysis`. The Explainer reads them and never works them out again.
- **Graceful without game data.** Every lookup is optional. A missing lookup skips its checks.
- **Messages are not built here.** Diagnostics carry `code` and `args`; the Explainer or UI turns
  them into words through `L[]`.

## Severities

| Severity | Meaning | Blocks saving |
|---|---|---|
| `error` | The line won't do what it looks like, or does nothing. | Only `overLimit` |
| `warning` | Probably a mistake, but the macro runs. | No |
| `info` | A tip or a plain fact worth knowing. | No |

Severity is fixed per code. Players can't hide diagnostics in M1. Codes are stable strings, so a
later UI can add hiding per macro and per code.

## API

```lua
local report = Validator.validate(result, ctx)   -- result from Parser.parse; never throws
-- report.diagnostics  the Parser's diagnostics plus the Validator's, sorted by s, then e
-- report.resolved     resolved[actionNode] = { id, known, icon }
-- report.analysis     analysis[node] = { unreachable = true, alwaysTrue = true, ... }
```

`ctx` (every field optional):

| Field | Default | Meaning |
|---|---|---|
| `profile` | `Profiles.default` (Forever) | Client profile (`docs/spec/profiles.md`): commands, conditionals, `limit` and in-game `facts`. Rules that depend on client behaviour read a named fact. |
| `lookup.spell` | none | `function(name) → { id, known, icon, side } or nil`. `side`: `"friend"`, `"enemy"`, or nil when it isn't clear. In game only a spell with a range gets one (`C_Spell.IsSpellHelpful`, `IsSpellHarmful`, `SpellHasRange`), and not one for your pet or the ground (Mend Pet, Blizzard). |
| `lookup.names` | none | `function() → { list, index, classNames, class, meant }`: the spells of every class, for names `lookup.spell` can't find. `list`: `{ name, id, icon, classes, own? }`, one per name, no passive ones. `classes`: class IDs, empty for racials, weapons and professions. `own`: in the spellbook. `index`: the same by `Typos.key(name)`. `class`: the player's class ID. `meant`: an empty table where the Validator keeps its suggestions; the same one until the spellbook changes. |
| `typingAt` | none | The caret while the player types. A name it's in or behind, spaces included, isn't judged; `report.pending` is then true, and the caller validates again without `typingAt` after a rest. |
| `lookup.item` | none | `function(text) → { id, icon } or nil`. `text` is a name or `item:123`. |

Lookups take the literal name, and `Name(Rank N)` when a rank is written. Case and localisation are the lookup's concern. In game they are
backed by `C_Spell.GetSpellInfo` with `C_SpellBook.IsSpellKnown`, and by
`C_Item.GetItemInfoInstant`. Item data can be uncached in game, so a missing item is never an error.

### Analysis facts

| Fact | On | Meaning |
|---|---|---|
| `alwaysTrue` | Condition | Unknown and not negated: the client treats it as true. |
| `alwaysFalse` | Condition | Unknown and negated. |
| `neverMatches` | Group | Contains a contradiction or an always-false condition. |
| `alwaysMatches` | Group | Empty (`[]`), or only always-true conditions. |
| `unconditional` | Clause | Has no groups, or a group that always matches. |
| `unreachable` | Clause | Comes after an unconditional clause in the same command. |
| `doesNothing` | Clause | Its Action has `kind = "empty"`. |
| `inert` | Command | Copied from the AST, for the Explainer's convenience. |

## Inert commands

A command with an unclosed `[` does nothing (in-game run 1). On it the Validator reports only the
Parser's syntax diagnostics and `overLimit`, and skips every other rule, so the one real problem
stands out.

## Suggestions

`unknownCondition` offers a fix to the nearest known name only when exactly one known name is within
edit distance 2. A name that differs only in case is `conditionCase` instead. 

Spell names (#64, `Macro/Typos.lua`) need `lookup.names`, and are only judged when `lookup.spell` doesn't
find them:

1. **A real name is never a mistake.** One in `index` gets a fact (`spellNotLearned`, `spellOtherClass`,
   `spellTwoClasses`, `spellElsewhere`) and its icon, however close it is to another name.
2. **Otherwise the closest name is suggested** (`spellTypo`), by an edit distance that counts characters and
   ignores capitals. A neighbouring key (QWERTY, QWERTZ or AZERTY), two swapped letters, and a doubled or
   missing double letter cost 0.5; any other letter costs 1. Allowed: 0.5 up to 3 characters, 1 up to 7, 2 up
   to 12, 3 above.
3. **The class most of the macro's other spells belong to comes first.** A tie goes to the player's own
   spell; with any other tie nothing is suggested (`spellUnknown`).
4. `/use` and `/equip` get no suggestions: a correct item may just not be loaded.

The fix replaces only the name; the rank and the rest stay as written.

## Catalogue

*Pending #5* means the severity or wording rests on community evidence until an in-game check
confirms it. A confirmed result changes that row only. New codes can be added without a new ticket,
provided each row gives severity, fix and evidence.

### Length

| Code | Example | Severity | Fix | Evidence |
|---|---|---|---|---|
| `overLimit` | more than 255 characters | error, **blocks saving** | offers Shorten (`docs/spec/round-trip.md`) | run 2 |

### Lines and commands

| Code | Example | Severity | Fix | Evidence |
|---|---|---|---|---|
| `noSpaceAfterCommand` | `/cast[nocombat] X` | error | insert a space | syntax-edges §2 |
| `indentedLine` | `  /cast X` | error: "the game sends this line as chat" | remove the indent | run 3 |
| `unknownCommand` | `/foo` | warning: "not a built-in command; an add-on may provide it" (later lines still run) | | syntax-edges §9, run 3 |
| `missingHash` | `showtooltip` as a plain line | warning | add `#` | corpus #6 |
| `luaComment` | `-- note` | info: "the game skips this line; `#` is the documented way to write a note" | replace `--` with `#` | run 3 |
| `chatLine` | any other plain line | info: "will be said in chat" | | syntax-edges §9 |
| `metaCase` | `#Showtooltip` | error: "the game ignores this line; it must be lowercase" | lowercase | run 3 |
| `unknownMeta` | `#note` | info: "ignored, works as a comment" | | token contract |
| `duplicateShow` | a second `#show` / `#showtooltip` | warning: "ignored" | remove the line | syntax-edges §8 |
| `showtooltipMismatch` | `#showtooltip A` when no command casts A | info | | corpus #52 |

### Groups and conditions

| Code | Example | Severity | Fix | Evidence |
|---|---|---|---|---|
| `unclosedGroup` (Parser) | `[combat X` | error: "this line does nothing" | insert `]` | run 1 |
| `textBeforeGroup` (Parser) | `a [nocombat] b` | warning: "`a` is ignored" | remove the text | run 1 |
| `groupAfterAction` (Parser) | `X [combat]` | error: "`X` is ignored, so this never casts it" | move the group before `X` | run 3 |
| `unknownCondition` | `[fake]` | warning: "always true" (with `no`: "always false"). For one that another game has (`ELSEWHERE`, such as `[flyable]` in Classic Era): "this game doesn't know it" | nearest name (see *Suggestions*); none for one of another game | run 1, #108 |
| `conditionCase` | `[Help]` | warning | lowercase | run 1 |
| `spacedNo` | `[no combat]` | warning | remove the space | run 2 |
| `unitWithoutAt` | `[mouseover]`, `[focus]` | warning | insert `@` | run 2, corpus |
| `spacedTargetEq` | `[target = focus]` | warning | replace with `@focus` | run 1 |
| `removedCondition` | `talent:2/1` | warning: "removed in 10.0", suggests `known:` | | conditionals-12x |
| `badArg` | `mod:shiftt`, `stance:x` | warning | | conditionals-12x |
| `duplicateTarget` | `[@focus,@player]` | warning: "`@focus` is ignored" | remove the first | run 2 |
| `duplicateCondition` | `[combat,combat]` | info | remove the copy | |
| `contradiction` | `[combat,nocombat]` | warning: "this group never matches" | | |
| `partyUnitRange` | `@party5` | info: "parties only go up to party4" | | corpus #13 |
| `noFlying` | `[flyable]`, `[flying]`, `[noadvflyable]` | info: "there's no flying in this game, so this is never true" (with `no`: always true). Analysis follows: `alwaysFalse` / `alwaysTrue`. Only with the profile fact `noFlying`. | | player report, run 1 (`advflyable` false), #24 (`flying` false on a flight path) |
| `noFocus` | `@focus`, `@focustarget`, `/focus`, `/clearfocus` | "this game has no focus". Warning, but info for a group that asks something of the unit when another group or clause can get its turn (`[@focus,harm][] X`). Also for the unit as plain text: `/assist focus`. Analysis follows: `help`, `harm`, `exists`, `dead`, `party` and `raid` are `alwaysFalse` there. Only with the profile fact `noFocus`. | | #108: `/focus` does nothing in game; forum guide, Blizzard's key bindings |

### Clauses and actions

| Code | Example | Severity | Fix | Evidence |
|---|---|---|---|---|
| `unreachableClause` | `X; Y`, `[] X; Y` | warning | remove the clause | corpus #41 |
| `emptyClause` | `/cast [combat]; X` | info: "does nothing when chosen" (a real idiom) | | |
| `trailingSemicolon` | `X;` at the end | info | remove | |
| `strayBracket` | `nocombat] X` | warning | | run 1 |
| `spellUnknown` | a name `lookup.spell` can't find | warning: "check the spelling, or it may belong to another class or talent" | | run 3: name lookups only find your own spells, so the two can't be told apart |
| `spellTypo` | `Flsh Heal` | warning: "did you mean Flash Heal?", with the class when it isn't the player's own spell | replace the name | #64 |
| `spellNotLearned` | `Shadowform` on a priest without it | info: "it may be a talent, a pet's spell, or one you'll learn later" | | #64 |
| `spellOtherClass`, `spellTwoClasses` | `Frostbolt` on a priest; `Charge` | info: "you don't have it, it's a Mage spell" | | #81 |
| `spellElsewhere` | `Blood Fury` on a troll | info: "it comes with a race, a weapon or a profession" | | #81 |
| `itemNotFound` | `/use Nothing` | warning (it may just be uncached) | | |
| `rank` | `X(Rank 2)` | info: "always uses Rank 2; without the rank the game uses the highest one you know" | remove it, offered as "Use highest rank" because the rank may be on purpose | #80 |
| `rankUnknown` | `Levitate(Rank 1)`, `X(Rank 9)` | warning: "you don't have that rank, so the game can't find it". Instead of `rank`, when `lookup.spell` finds the name but not the name with its rank | remove it | #80 (lookup) |
| `spacedRank` | `X (Rank 2)` | warning: "with a space before the rank the game can't find the spell" | remove the space; then `rank` says the rest | run 3 (lookup) |
| `noRanks` | `Judgment(Rank 1)`, `Judgment (Rank 1)` on retail | warning: "spells have no ranks in this game". Instead of the three above, when the profile has the fact `noRanks` | remove it, and the space before it | #107 (lookup) |
| `wrongSide` | `[help] Smite`, `[harm] Flash Heal` | warning: "this only runs on a friend, but Smite is for enemies". Needs `side` from `lookup.spell`. One per condition, naming the first spell that doesn't fit. Nothing for `nohelp`, `noharm`, a bracket with both, or a unit alone: `[@player] Blizzard` is fine | swap `help` and `harm`, offered as "Change condition"; none when another step of the sequence needs the condition, when the bracket has another `help` or `harm` (negated too), or when another bracket of the command already asks for the other side of the same unit and is right | #77, #80 |
| `badSlot` | `/cast 20554`, `/use 0` | warning: "slots go from 1 to 19; `/cast` doesn't take spell IDs" | | run 3 |

### Sequences

| Code | Example | Severity | Fix | Evidence |
|---|---|---|---|---|
| `resetCase` | `Reset=10` | warning: "the game ignores it" | lowercase | syntax-edges §6 |
| `resetUnknownWord` | `reset=mod`, `reset=nocombat` | warning | | syntax-edges §6, corpus |
| `resetNumber` | `reset=1.5`, `reset=5/10` | warning: "only the first whole number counts" | | syntax-edges §6 |
| `emptyStep` | `A,,B` | warning | remove | |

## Not decided here

- The wording of each message: #9 (Explainer voice).
- How the Code view and canvas show diagnostics: M3 and M4.
- Fixture expectations for diagnostics: #13.
