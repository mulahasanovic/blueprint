# Round-trip policy (Macro/Compiler.lua)

Decided in [#8](https://github.com/mulahasanovic/blueprint/issues/8), 2026-11-28. Part of the M1
spec ([#1](https://github.com/mulahasanovic/blueprint/issues/1)). Terms follow `CONTEXT.md`. Builds
on the AST spec (`docs/spec/ast.md`), where text is the source of truth and the AST is a read-only
result of `parse(text)`.

## Two guarantees

1. **Lossless.** Parsing never changes the text. `table.concat` of the token texts equals the input,
   byte for byte, for every fixture. Untouched text is never regenerated, so spacing, alias choice
   and case survive any number of graph edits.
2. **Same meaning.** Anything that rewrites existing text (Tidy, Shorten) produces text with the
   same meaning key (below) as the input. Asserted on every fixture.

Text written by a graph edit is new text: it follows the house style, and only the spans the edit
touches change.

## Meaning key

`Compiler.meaningKey(result)` returns a plain value built from the AST that two macros share exactly
when they mean the same thing to the client, as far as the allowed transforms are concerned. Tests
compare keys with `assert.same`.

| Included | Ignored |
|---|---|
| Lines in order, with their kind | Whitespace between tokens (indentation at the start of a line is the exception) |
| Command `cmd`, or the typed `word` when unknown (`/cast[nocombat]` is unknown, so it keeps its text) | Alias spelling: `modifier` and `mod` give the same key |
| Clauses and groups in order | `@` vs `target=` |
| Each Condition: `canonical` (or typed `name` when unknown, case kept), `negated`, args (literal) | Line endings (`\r\n` vs `\n`) |
| Every Target override's unit, in order | Trailing whitespace on a line |
| Actions: literal `name` (case kept), `bang` count, `rank`, `kind` | |
| Sequences: `reset` value, steps | |
| Ignored text, `closed` | |
| Raw and chat text, exactly | |
| Whether a line is indented (`line.spans.indent`) | |

Spell names count case and all, because the client matches them exactly. Actions count by their
literal text, so `!`, links and a space before `(Rank N)` are part of the key.

Inside a group, the key also records whether each item follows a `,` or only a space. In-game run 2
showed `[no combat]` is one unknown name to the client, while the Lexer reads two names, so Tidy and
Shorten keep a space a space and never turn it into a comma. Conditions that are
unknown keep their typed case, because `Help` (unknown, always true) and `help` differ.

## When text is normalised

Never automatically. Pasted macros stay exactly as pasted, so the user can compare them with the
guide they came from.

- **Tidy** and **Shorten** are explicit commands. Each shows a diff of the change before it applies.
- A graph edit that would take the macro over 255 characters is blocked with the usual counter
  message, which offers Shorten (with its preview).
- Validator fixes (`fix` on a Diagnostic) are separate edits the user picks one at a time.

## House style

Used for text that graph edits write, and by Tidy.

```
/cast [@focus,mod:shift,nodead][] Spell; Other Spell
/castsequence reset=5 A, B, C
```

- One space after the command word.
- No spaces inside brackets, or around `,` and `:`.
- A group the editor creates puts its Target override first, as `@unit`.
- Condition names are canonical (`mod`, not `modifier`), with `no` attached (`nodead`).
- One space after `]` before the Action. `; ` between clauses. `, ` between Sequence steps.
- Lines end in `\n`.

## Tidy

Applies the house style to the whole macro, keeping the meaning key.

**Changes:**
- whitespace, to the house style;
- condition aliases to canonical names, and `target=` to `@`;
- `\r\n` to `\n`, and trailing whitespace removed.

**Never touches** (each of these would change the meaning key, so the Validator offers it as a
fix instead):
- the case of a condition (`Help` → `help` would turn an always-true unknown into a real test);
- spell and item names;
- the order of conditions, Target overrides, groups or clauses;
- raw, chat and unknown lines;
- leading indentation, and a missing space after the command word.

## Shorten

Tidy, plus changes that only save characters:

- the shortest spelling of each condition (an alias, where one is shorter than the canonical name);
- no space after `]` before the Action, no space after `;`, and `,` without a space between
  Sequence steps. (Sequence steps are trimmed by the client too: syntax-edges §2.)

The compact separators are safe: in-game run 2 showed the client ignores that whitespace
(`[combat]a;b` and `[combat] a; b` both give `b`, and padded values are trimmed).

Shorten makes no structural change. Dropping an unreachable clause, a duplicate condition or a
redundant `[]` changes the meaning key; those are Validator fixes.

## API

```lua
local key   = Compiler.meaningKey(result)            -- result from Parser.parse
local edits = Compiler.tidy(result)                  -- array of { s, e, replacement }
local edits = Compiler.shorten(result)               -- array of { s, e, replacement }
local text  = Compiler.apply(text, edits)            -- applies non-overlapping edits; nil, err if they overlap
local n     = Compiler.charCount(text)               -- UTF-8 characters, for the 255 limit
```

Tidy and Shorten return edits rather than new text, so the UI can show them as a diff and the
Explainer can describe them.

## Graph edits (Macro/Edits.lua)

Built in [#67](https://github.com/mulahasanovic/blueprint/issues/67). Each function takes a Parser result
and a path id, and returns edits for `Compiler.apply`, or `nil` and a reason. No edits (`{}`) means it
already is that way. Edits touch only their own part of the text and write it in house style. The
caller checks the 255 limit on the new text.

| Function | What it does |
|---|---|
| `addCondition(result, id, { name, arg?, negated? })` | Adds to a Condition group. On a Clause or Command it uses the first group, or opens one. `help` and `harm`, or the same test the other way round, replace each other. |
| `removeCondition(result, id)` | With its comma. The Clause's only group goes when nothing is left in it. |
| `negate(result, id, negated)` | Adds or removes `no`; the typed spelling stays. |
| `setTarget(result, id, unit?)` | Sets, changes (the one that counts) or removes the Target override. |
| `setAction(result, id, name)` | Replaces or fills in the spell or item, `!` and rank included. |
| `addStep(result, id, name)` | A new last step for a Sequence (its id, its Clause's, or a Command without one). |
| `setStep(result, id, name)`, `repeatStep(result, id, times)`, `removeStep(result, id)`, `moveStep(result, id, to)` | Work on a step with its equal neighbours: a run (`Edits.stepRuns`). `to` is a run's number. |
| `setReset(result, id, value?)` | `"5/target"`, or `nil` to take `reset=` away. |
| `addOption(result, cmdId, { conditions, unit?, name? })` | A new Clause above the first one that always matches, or at the end. Needs a Condition. |
| `removeOption(result, id)`, `moveOption(result, id, to)` | `to` is a Clause number. Removing the last Clause removes the Line. |
| `addGroup(result, id, { conditions?, unit? })`, `removeGroup(result, id)` | An "or" for a Clause that has a group. |
| `addCommand(result, word, option?)` | A new last Line. In an empty macro `#showtooltip` goes above it. |
| `removeLine(result, id)`, `moveLine(result, id, to)` | `to` is a Line number. Meta and empty Lines keep their place. After the last Command, `#showtooltip` and `#show` go too. |
| `setTooltip(result, on)` | Adds `#showtooltip`, or removes every `#showtooltip` and `#show`. |

Reasons: `notThere`, `inert` (an unclosed `[`), `badText` (a name or unit with `;`, brackets or a line
break), `needsCondition`, `always` (nothing to add an "or" to), `sequence` (it has steps: use the step edits), `lastStep`
(a Sequence's only step can't go). `addStep` and `moveStep` also return the step's number, as `edits.step`.

- **`[]` stays** in two cases: as one of several groups, and next to Ignored text. `a [combat] b` without
  its group would be the spell `a b`.
- **Ignored text between two groups** goes when one of them is removed, for the same reason.
- **Moving swaps texts between places,** so separators and spacing around them stay where they were.

## Tests

On every fixture in `tests/fixtures/`:

1. `table.concat` of the token texts equals the input (lossless).
2. `meaningKey(parse(apply(t, tidy(parse(t)))))` equals `meaningKey(parse(t))`.
3. The same for `shorten`, and `charCount` of the shortened text is never greater.
4. Tidy is idempotent: tidying tidied text returns no edits. The same for Shorten.

The fixture and snapshot format is its own ticket.
