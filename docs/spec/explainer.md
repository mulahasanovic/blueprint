# Explainer voice (Macro/Explainer.lua)

Decided in [#9](https://github.com/mulahasanovic/blueprint/issues/9), 2026-11-28. Part of the M1
spec ([#1](https://github.com/mulahasanovic/blueprint/issues/1)). Terms follow `CONTEXT.md`. Builds
on `docs/spec/ast.md` and `docs/spec/validator.md`, whose `report.analysis` supplies every derived
fact. Background: `docs/research/macro-addon-prior-art.md` (MAF's explainer and its pitfalls).

## Principles

- **Priority order, always.** One sentence per clause, in order. The explanation never sorts
  clauses into buckets (MAF's Click / Shift / Ctrl rows hide first-match order).
- **Say what the macro does.** Problems become notes on the line. The one exception is unknown
  conditions, which change what happens, so they appear inside the sentence.
- **Nothing silently dropped.** Every line, clause and ignored piece of text is explained or noted.
- **Facts come from the Validator.** The Explainer reads `report.analysis` and `report.diagnostics`
  and never works out "unreachable" or "always true" itself.
- **All English in one place.** The Explainer also writes the diagnostic messages. `Macro/` reads no
  globals: the locale table `L` is passed in.

## Voice

> Casts **Flash Heal** on your mouseover target if it's friendly and alive.
> Otherwise, casts **Flash Heal** on your target if it's friendly.
> Otherwise, casts **Smite**.

(`/cast [@mouseover,help,nodead][help] Flash Heal; Smite`)

- Lead with the action. Present tense. "You" and "your".
- Keep game words (Shift, focus, mouseover). Leave syntax words out of the main text: no
  "conditional", "clause" or "group". The Code view shows the syntax.
- Short sentences. One sentence per clause or OR'd group.

## API

```lua
local ex = Explainer.explain(result, report, L)
-- ex.lines[i] = {
--   id       = "2",                      -- Line path id
--   summary  = sentence or nil,          -- set when the whole line has one meaning (see below)
--   clauses  = { sentence, ... },        -- in priority order
--   notes    = { sentence, ... },        -- diagnostic messages, in source order (see Notes)
-- }
-- ex.diagnostics[i] = sentence           -- message for report.diagnostics[i]
```

A **sentence** is `{ id, text, segments }`:

- `id`: the node it explains (a clause, group or line).
- `text`: the plain joined string, for tests and tooltips.
- `segments`: an array of `{ kind, text, node? }`, where `kind` is `text`, `action`, `unit`,
  `condition`, `code` (literal macro text shown in code style) or `number`. `node` is the path id
  of the node the segment came from. The UI picks colours and makes segments clickable; `Macro/`
  emits no colour codes.

`summary` is set for lines that have one meaning as a whole: inert commands, indented lines, raw,
chat, meta and empty lines, and unknown commands. Command lines with clauses leave it `nil`.

## Priority order

- The first clause's sentence starts plainly. Every later sentence starts with "Otherwise".
- A clause with several Condition groups gives one sentence per group, each an "Otherwise" after the
  first, because the first group that matches wins and supplies the target. It reads exactly like
  separate clauses.
- A clause with no groups (or that is `unconditional`) has no "if" part: "Otherwise, casts **Smite**."
- An `unreachable` clause: "Never happens: the part before it always matches first."
- A `doesNothing` clause: "Otherwise, if you're in combat, does nothing."

## Units

Conditions are checked against the group's Target override, or against your target when there is
none.

- `UNIT_<unit>` phrases for known units: `UNIT_mouseover` "your mouseover target", `UNIT_player`
  "yourself", `UNIT_focus` "your focus", `UNIT_target` "your target", `UNIT_pet` "your pet", and so on.
- Numbered units use a pattern key: `UNIT_party_N` "party member {n}", `UNIT_arena_N`, `UNIT_boss_N`,
  `UNIT_raid_N`.
- A unit with no phrase (`Name-Realm`, a typo) is shown as written, as a `code` segment.
- Once a sentence has named the unit ("…on your focus"), its conditions say `UNIT_IT` ("if it is dead").
- Commands whose phrase has no `{value}` (`/stopmacro`, `/cancelform`, …) are never aimed: their Target
  override shows up only in the conditions ("if your focus doesn't exist").
- Sequences name the unit before the steps (`EXPLAIN_SEQUENCE_ON`: "…in the sequence on {unit}: …").
- A plain number is an equipment slot only for `/cast`, `/use`, `/equip` and meta lines (`/tm 3` is marker 3).
- With no Target override, the action sentence has no "on …" part, because the game may cast on you
  or ask you to pick depending on the spell. Unit conditions then say "your target".

## Conditions

- Every known condition has **two keys**: `COND_<canonical>` ("{unit} is friendly") and
  `COND_NO_<canonical>` ("{unit} isn't friendly, or doesn't exist"). Negations get their own wording
  because many are not simple opposites. Negations stay short and plain (`nodead`: "{unit} isn't dead"),
  because a clause such as "or doesn't exist" becomes unreadable once conditions are joined with "and"
  (found on the corpus). The finer point (`nodead` is also true with no unit) is for a tooltip.
- Conditions about you, not a unit (`combat`, `mod`, `stance`), simply have no `{unit}` placeholder.
- `{args}` is filled with the argument values joined by "or" (`stance:1/2` → "you're in form 1 or 2").
  Optional `ARG_<canonical>_<value>` keys give nicer words (`ARG_mod_shift` → "Shift"); otherwise the
  literal value is used.
- A conditional whose value is **optional** (`mod`, `form`, `group`, …) has four keys: `COND_<c>` and
  `COND_NO_<c>` for the bare form (`[mod]`: "you're holding a modifier key"), and `COND_<c>_ARGS` and
  `COND_NO_<c>_ARGS` for the form with a value (`[mod:shift]`: "you're holding {args}"). A conditional
  whose value is required has `{args}` in its two keys; one that takes none has no `{args}`.
- Several conditions in one group are joined with the list templates (AND).
- An **unknown condition** appears inline: "if `mouseover` (not a real condition, so always true)".
  Negated: "(not a real condition, so `no…` is always false)".
- A test checks that every canonical name in `Conditionals.lua` has its `COND_` keys in enUS, with
  `{unit}` exactly on the conditions about a unit, and `{args}` exactly where a value is given.

## Commands

Each known command has a sentence template, `EXPLAIN_CMD_<cmd>`.

| Line | Text |
|---|---|
| `/cast`, `/use` | "Casts **X** …", "Uses **X** …" |
| `/target`, `/focus` | "Targets …", "Sets your focus to …" |
| `/stopcasting` | "Stops your current cast." |
| Any command with nothing after it | Summary, from the same template: "Stops your current cast.", "Starts attacking your target.", "Does nothing." (`/cast`). |
| `/castsequence` | "Casts the next spell in the sequence: **A**, then **B**, then **C**. Starts over after 5 seconds or when you change target." The reset part is built from the reset words. |
| `/castrandom` | "Casts one of **A**, **B** or **C** at random." |
| Known command without its own template | "Runs `/cmd` with **X**." |
| `/run`, `/script` | Summary: "Runs Lua code (not explained here)." |
| Unknown command | Summary: "Runs `/foo`, which isn't a built-in command." |
| Chat line | Summary: "Says "…" in chat." |
| `#showtooltip`, `#show` | Summary: "Shows the tooltip of the first spell this macro casts", or "… of **X**" when it names one. With clauses, explained like `/cast`. |
| `#note` (unknown meta) | Summary: "A note. The game ignores it." |
| Empty line | No sentence. |

## Actions

| Action | Text |
|---|---|
| `spell` | "Casts **X**". When `report.resolved` says it is unknown, the sentence is the same and the `spellUnknown` note explains. |
| `!X` | "Casts **X** (and won't turn it off if it's already on)." |
| Rank | Named after the spell: "Casts **X (Rank 2)**". The `rank` diagnostic says what it means. |
| `slot` | "Uses your top trinket (slot 13)", from `SLOT_<n>` keys. |
| `bagSlot` | "Uses the item in bag 0, slot 1." |
| `itemId` | "Uses **Healthstone**" when the lookup resolves the name, otherwise "Uses item 5512". |
| `empty` | "does nothing" (see *Priority order*). |

## Lines that do nothing, and ignored text

| Case | Where | Text |
|---|---|---|
| Inert command | summary, no clause sentences | "This line does nothing: a `[` is missing its `]`." |
| Ignored text | note | "The game ignores `a`." |
| Spell before a group (`/cast X [combat]`) | clause sentence | "…does nothing", plus the `groupAfterAction` note: "**X** is ignored, so this never casts it." |
| Indented line | summary | "Says "…" in chat, because of the spaces before `/`." |
| Meta line in the wrong case | summary | "The game ignores this line: `#showtooltip` must be lowercase." |
| `--` line | summary | "A note. The game skips it." |
| Any diagnostic | note | Its `DIAG_<code>` message |

## Notes

A line's `notes` are the messages of the diagnostics on that line, except those its sentences
already say: `unreachableClause`, `emptyClause`, `unclosedGroup`, `indentedLine`, `metaCase`,
`chatLine`, `luaComment` and `unknownMeta`. Every diagnostic still gets its message in
`ex.diagnostics`. A trailing `;` gets no clause sentence; its `trailingSemicolon` note says it.

## Locale

- Verb phrases (`EXPLAIN_CMD_cast` = "casts {value}") start lowercase, because they sit inside sentence
  templates (`EXPLAIN_OTHERWISE_IF` = "Otherwise, {action} if {conditions}."). The Explainer capitalises the
  first letter of every sentence.
- `Validator.CODES` lists every diagnostic code; each has a `DIAG_<code>` message. Variants:
  `DIAG_unknownCondition_NO`, `DIAG_badArg_none`, `DIAG_badArg_missing`, and `DIAG_DID_YOU_MEAN`, which is
  appended when a diagnostic has a suggestion.
- Whole-sentence templates with **named placeholders**, filled by a tiny formatter in `Macro/`:
  `L.EXPLAIN_CAST_ON_IF = "Casts {action} on {unit} if {conditions}."`. Never build sentences by
  joining fragments in English order.
- Lists are templates too: `L.LIST_AND_2 = "{1} and {2}"`, `L.LIST_AND_MORE = "{rest}, and {last}"`,
  and the same for `OR`.
- The formatter turns `{action}`, `{unit}`, `{condition…}` and `{code}` placeholders into the
  matching segment kinds.
- Key prefixes:

  | Prefix | For |
  |---|---|
  | `EXPLAIN_` | sentence templates, including `EXPLAIN_CMD_<cmd>` |
  | `COND_` | condition phrases (`COND_<canonical>`, `COND_NO_<canonical>`) |
  | `ARG_` | optional argument words |
  | `UNIT_` | unit phrases |
  | `SLOT_` | equipment slot names |
  | `DIAG_` | diagnostic messages, keyed by code, with `{arg}` placeholders from `args` |
  | `LIST_` | list joining |

## Not in M1

- A **"what happens if…" view** (Click, Shift, in combat, …). It needs an evaluator over simulated
  state, which is a feature of its own (M2 or later). It must evaluate clauses in order, never sort
  them. The structure above doesn't block adding it.
- A one-line gist for a whole command line.
