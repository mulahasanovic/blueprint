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
| `lookup.spell` | none | `function(name) → { id, known, icon } or nil` |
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
edit distance 2. A name that differs only in case is `conditionCase` instead. There are no spell
name suggestions in M1. They would need a scan of the spellbook, which belongs to the UI.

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
| `unknownCondition` | `[fake]` | warning: "always true" (with `no`: "always false") | nearest name (see *Suggestions*) | run 1 |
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
| `noFlying` | `[flyable]`, `[noadvflyable]` | info: "there's no flying on Forever, so this is never true" (with `no`: always true). Analysis follows: `alwaysFalse` / `alwaysTrue`. Only with the profile fact `noFlying`. `[flying]` waits for #24 | | player report, run 1 (`advflyable` false) |

### Clauses and actions

| Code | Example | Severity | Fix | Evidence |
|---|---|---|---|---|
| `unreachableClause` | `X; Y`, `[] X; Y` | warning | remove the clause | corpus #41 |
| `emptyClause` | `/cast [combat]; X` | info: "does nothing when chosen" (a real idiom) | | |
| `trailingSemicolon` | `X;` at the end | info | remove | |
| `strayBracket` | `nocombat] X` | warning | | run 1 |
| `spellUnknown` | a name `lookup.spell` can't find | warning: "check the spelling, or it may belong to another class or talent" | | run 3: name lookups only find your own spells, so the two can't be told apart |
| `itemNotFound` | `/use Nothing` | warning (it may just be uncached) | | |
| `rank` | `X(Rank 2)` | info: "always uses Rank 2; without the rank the game uses the highest one you know" | remove it, offered as "Use highest rank" because the rank may be on purpose | #80 |
| `rankUnknown` | `Levitate(Rank 1)`, `X(Rank 9)` | warning: "you don't have that rank, so the game can't find it". Instead of `rank`, when `lookup.spell` finds the name but not the name with its rank | remove it | #80 (lookup) |
| `spacedRank` | `X (Rank 2)` | warning: "with a space before the rank the game can't find the spell" | remove the space; then `rank` says the rest | run 3 (lookup) |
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
