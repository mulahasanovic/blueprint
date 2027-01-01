# AST shape (Macro/Parser.lua)

Decided in [#7](https://github.com/mulahasanovic/blueprint/issues/7), 2026-11-28. Part of the M1
spec ([#1](https://github.com/mulahasanovic/blueprint/issues/1)). Terms follow `CONTEXT.md`. Builds
on the token contract (`docs/spec/token-contract.md`). Background: `docs/research/macro-addon-prior-art.md`
(#11), *Implications for the AST shape*.

## Principles

- **Text is the source of truth.** The AST is a read-only result of `parse(text)`, rebuilt after
  every change (255 characters cost nothing to re-parse). Graph edits and Validator fixes are text
  edits `{s, e, replacement}`, followed by a re-parse. Nothing edits the tree.
- **Spans, not trivia.** Nodes point into the text with byte spans and into the token array with
  token ranges. Whitespace lives only in the tokens, so printing the macro exactly is
  `table.concat` of the token texts.
- **Syntax only.** The Parser records what was typed and the few facts checked in game that are
  purely syntactic (last `@` wins, an unclosed `[` makes the command inert). Meaning is derived later
  by the Validator and Explainer: unreachable clauses, always-true conditions, unknown spells.
- **Literal.** Names are kept exactly as typed. Resolving spell names to IDs, icons or "known by the
  player" happens in a side table owned by the caller, keyed by node, never in the tree or the text.
- **Total.** `parse` never throws and always returns a full tree, for any input.
- **Client facts are data.** Client-specific knowledge lives in a Client profile
  (`docs/spec/profiles.md`), passed in through `opts`, so the engine has no Forever-only code paths.

## API

```lua
local result = Parser.parse(text, opts)  -- never nil, never throws
-- result.lines        array of Line nodes, one per newline-separated line
-- result.tokens       the Lexer's token array for text
-- result.diagnostics  syntax diagnostics, in source order

local path = Parser.nodeAt(result, offset) -- nodes from Line down to the deepest one containing offset
Parser.N.CLAUSE == "clause"                -- node type constants, one per type below
```

`opts` (optional):

| Field | Default | Meaning |
|---|---|---|
| `profile` | `Profiles.default` (Forever) | Client profile. Its `commands` and `conditionals` fill `cmd`, `canonical` and `known`. |

`parse("")` returns `{ lines = {}, tokens = {}, diagnostics = {} }`. `offset` in `nodeAt` is a
1-based byte offset, the same convention as tokens. The UI converts from `GetCursorPosition()`.

## Every node

| Field | Meaning |
|---|---|
| `type` | One of the types below. Compare against `Parser.N.*`. |
| `id` | Path id from the node's position (see *Path ids*). Unique within one result. |
| `s`, `e` | 1-based inclusive byte span of the whole node. |
| `t1`, `t2` | First and last token index the node covers. |
| `spans` | Table of named parts, each `{ s = …, e = … }`. Only parts present in the text appear. |

Nodes are plain tables. There are no metatables and no parent links, so snapshots compare with
`assert.same`. `nodeAt` provides the path from the root when a caller needs parents.

## Node types

### Line

`{ type = "line", kind, command?, chat? }`. Spans: `indent` (leading whitespace, see the token
contract's `  /cast` row), `newline` (the line break after it, if any).

| `kind` | When | Holds |
|---|---|---|
| `command` | Starts with `/` (after optional indent) | `command` |
| `meta` | Starts with `#` | `command` |
| `chat` | Starts with anything else | `chat` |
| `empty` | Nothing, or only whitespace | nothing |

The Line's `s..e` covers its content without the line break.

### Command

`{ type = "command", word, cmd, mode, inert, clauses? , raw? }`. Spans: `word`.

- `word`: the command word as typed (`/tar`, `#Showtooltip`, `/cast[nocombat]`).
- `cmd`: canonical name from `Commands.lua`, or `nil` when unknown.
- `mode`: `options`, `list` or `raw`, from the token contract.
- `clauses`: in `options` and `list` mode, always at least one Clause, except that a command word
  with nothing after it (`#showtooltip`, `/stopcasting`) has zero.
- `raw`: in `raw` mode, one Raw node for the rest of the line (absent if the rest is empty).
- `inert`: `true` when any Condition group is unclosed. The client then returns nothing for the
  whole command, later clauses included (in-game run 1).

Meta lines with an `options`-mode command (`#showtooltip`, `#show`) get full clauses, split on `;`
like any command. Unknown `#foo` and unknown `/foo` are `cmd = nil`, `mode = "raw"`.

### Raw

`{ type = "raw", text }`. The rest of a raw-mode line (`/run …`, `/say …`, unknown commands, `#foo bar`),
never split on `;` or `,`.

### Chat

`{ type = "chat", text }`. A whole line the game sends as chat.

### Clause

`{ type = "clause", groups, ignored, action }`. Spans: `semicolon` (the `;` after it, if any).

- `groups`: Condition groups in source order. Several groups are OR, and the first that matches
  supplies the target. An empty array means the clause always matches; that fact is not stored.
- `ignored`: Ignored text nodes, in source order (usually empty).
- `action`: an Action, or a Sequence in `list` mode. Always present: an empty clause (`a;;b`,
  `/cast [combat]`) has an Action with `kind = "empty"`, so clause *n* in the text is always clause
  *n* in the tree.
- **Text before a group is always Ignored text**, wherever the group is (in-game runs 1 and 3).
  `/cast a [nocombat] b` → ignored `a`, group `[nocombat]`, Action `b`. `/cast X [combat]` → ignored
  `X`, group `[combat]`, and an empty Action: the client never casts `X` (`a [combat]` gives nothing,
  `a [nocombat]` gives an empty value, run 3). The Parser reports `textBeforeGroup` in the first case
  and `groupAfterAction` in the second.

### Condition group

`{ type = "group", conditions, targets, target, closed }`. Spans: `lbracket`, `rbracket` (absent
when unclosed).

- `conditions`: Conditions in source order (AND).
- `targets`: every Target override in source order.
- `target`: the last entry of `targets`, or `nil`. With two overrides the last one wins (run 2).
- `closed`: `false` when the group runs to the end of the line without `]`. The command is then
  `inert`, and the Parser reports `unclosedGroup` at the `[`.

`[]` is a group with no conditions: it always matches.

### Condition

`{ type = "condition", name, negated, canonical, known, args }`. Spans: `no`, `name`, `colon`.

- `negated`: `true` when the typed name starts with `no`, which is split off as the client does.
  `nomod` → `negated = true`, `name = "mod"`. `no combat` → `name = "no"` (unknown), because the
  space ends the name.
- `name`: the typed name after `no`, case kept.
- `canonical`: the name after alias folding in the profile's `conditionals` (`modifier` → `mod`), or `nil`.
- `known`: whether the profile's `conditionals` lists the name. Matching is **case-sensitive**, like the client
  (run 1: `Help` is unknown). Unknown conditions stay in the tree. The Explainer phrases them as
  always true, or always false when negated.
- `args`: array of `{ text, s, e }` pieces, one per `/`-separated alternative (`stance:1/2` → two).
  Text is literal (`SHIFT` is not lowercased); the Validator decides what the client accepts.

Whitespace around names, `:` and `,` is trivia (run 2), so it is never part of `name` or an arg.

### Target override

`{ type = "target", form, unit }`. Spans: `marker` (`@` or `target=`), `unit`.

- `form`: `"@"` or `"target="`.
- `unit`: the unit text as typed (`focus`, `Name-Realm`).

`[mouseover]` without `@` is a Condition named `mouseover` (unknown), not a Target override (run 2).

### Action

`{ type = "action", text, name, bang, rank, kind }`. Spans: `bang`, `name`, `rank`.

- `text`: the whole literal action text, `!` and rank included, without the whitespace around it.
- `bang`: the number of leading `!` (0 when none). The client accepts any number.
- `name`: the text after the `!`s and before a trailing `(Rank N)`, exactly as typed.
- `rank`: the text inside the parentheses (`"Rank 2"`, `"Rang 2"`: any word with a number), or `nil`. Split syntactically only;
  the Validator says what it means.
- `kind`:

  | `kind` | Text | Example |
  |---|---|---|
  | `spell` | Any plain name. It may name an item; the Validator tells them apart through lookups. | `Flash Heal` |
  | `itemId` | `item:` and digits | `item:5512` |
  | `slot` | Digits only (an equipment slot) | `13` |
  | `bagSlot` | Two digit groups separated by a space (bag and slot) | `0 1` |
  | `empty` | No action text at all | `/cast [combat]` |

- A stray `]` stays inside `text` and `name`, as the client keeps it (run 1). The Validator warns.

### Sequence

`{ type = "sequence", reset, steps }`, the action of a `list`-mode clause. Spans: `resetKey`,
`resetValue`.

- `reset`: the value after `reset=` as one string (`"5/target"`), or `nil`. The Validator splits it.
  `Reset=` (wrong case) is not a reset: it becomes part of the first step, as in the token contract.
- `steps`: Actions, one per `,`-separated Sequence step, in order.

### Ignored text

`{ type = "ignored", text, reason }`.

- `reason = "beforeGroup"`: action-like text before a Condition group (`a [nocombat] b`). The client
  ignores it (run 1). The Parser reports `textBeforeGroup`.

Ignored text is kept, not dropped, so the Explainer can say what the game skips and the graph can
show it greyed out.

## Path ids

Every node's `id` comes from its position, so the same text always gives the same ids, and a UI can
keep a selection across a re-parse. Indexes are 1-based.

| Node | Id | Example |
|---|---|---|
| Line | line number | `2` |
| Command | line id + `.cmd` | `2.cmd` |
| Raw | line id + `.raw` | `2.raw` |
| Chat | line id + `.chat` | `2.chat` |
| Clause | line id + `.` + clause number | `2.1` |
| Condition group | clause id + `.g` + n | `2.1.g1` |
| Condition | group id + `.c` + n | `2.1.g1.c2` |
| Target override | group id + `.t` + n | `2.1.g1.t1` |
| Ignored text | clause id + `.i` + n | `2.1.i1` |
| Action | clause id + `.a` | `2.1.a` |
| Sequence | clause id + `.seq` | `2.1.seq` |
| Sequence step | sequence id + `.` + n | `2.1.seq.3` |

Inserting a clause renumbers the clauses after it; callers follow the edit's position, not the id.

## Diagnostics

Both the Parser and the Validator produce diagnostics as data:

```lua
{ s = 9, e = 9, severity = "error", code = "unclosedGroup", args = {}, fix = { s = 30, e = 29, replacement = "]" } }
```

- `severity`: `"error"`, `"warning"` or `"info"`.
- `code`: a stable string. Messages are built from `code` and `args` through `L[]` by the Explainer or
  UI, so `Macro/` stays locale-free.
- `fix` (optional): one text edit `{ s, e, replacement }`. An insertion has `e = s - 1`.

The Parser emits only these syntax codes. Everything else, and the full list, is the Validator's
(#10).

| Code | At | When |
|---|---|---|
| `unclosedGroup` | the `[` | A group has no `]` before the end of the line. |
| `textBeforeGroup` | the ignored text | Action text appears before a Condition group, and an Action follows the groups. |
| `groupAfterAction` | the ignored text | Action text appears before a Condition group, and nothing follows the groups (`/cast X [combat]`). |

## Example

`/cast [@mouseover,help,nodead][] Flash Heal; Smite`

```lua
{ type = "line", id = "1", kind = "command", command =
  { type = "command", id = "1.cmd", word = "/cast", cmd = "cast", mode = "options", inert = false, clauses = {
    { type = "clause", id = "1.1", ignored = {}, spans = { semicolon = {…} },
      groups = {
        { type = "group", id = "1.1.g1", closed = true,
          targets = { { type = "target", id = "1.1.g1.t1", form = "@", unit = "mouseover" } },
          target = <that same target node>,
          conditions = {
            { type = "condition", id = "1.1.g1.c1", name = "help", negated = false,
              canonical = "help", known = true, args = {} },
            { type = "condition", id = "1.1.g1.c2", name = "dead", negated = true,
              canonical = "dead", known = true, args = {} } } },
        { type = "group", id = "1.1.g2", closed = true, targets = {}, conditions = {} } },
      action = { type = "action", id = "1.1.a", text = "Flash Heal", name = "Flash Heal",
                 bang = 0, kind = "spell" } },
    { type = "clause", id = "1.2", groups = {}, ignored = {},
      action = { type = "action", id = "1.2.a", text = "Smite", name = "Smite", bang = 0, kind = "spell" } } } } }
```

(`s`, `e`, `t1`, `t2` and most `spans` left out for reading.)

## Not decided here

- The Validator's codes and rules: #10.
- The Explainer's wording: #9.
- Round-trip and "shortest form" rules for the Compiler: #8.
- The shape of the injected lookups (spell name → ID, known): map fog.
- How the AST maps to canvas nodes and whether canvas positions are saved: M4. Assume automatic
  top-to-bottom layout until then.
- Other clients (retail, Classic): map fog. The data-table design keeps it open.

## Checked in game (#5, run 3)

- **`(Rank N)`** right after the name casts that rank; the name alone is the highest rank you know
  (#80: `Renew(Rank 1)` is spell 139, `Renew` was 10928, Rank 8). Run 3 took the rank for ignored, but
  its spell had only one. With a space before it the spell lookup fails. Other small text works too:
  `Berserking(Racial)` casts.
- **A group after the Action** makes the Action text ignored text (see *Clause*).
- **Leading whitespace is not trimmed:** an indented line is sent as chat (`line.spans.indent`).
