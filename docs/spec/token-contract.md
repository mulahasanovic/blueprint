# Token contract (Macro/Lexer.lua)

Decided in [#6](https://github.com/mulahasanovic/blueprint/issues/6), 2026-11-28. Part of the M1
spec ([#1](https://github.com/mulahasanovic/blueprint/issues/1)). Terms follow `CONTEXT.md`.
Background: `docs/research/macro-syntax-edges.md` (#3) and `docs/research/macro-corpus.md` (#4).

## API

```lua
local tokens = Lexer.lex(text, profile) -- flat array, never nil, never throws; profile is optional
local line, col = Lexer.lineCol(text, s) -- 1-based line and byte column of offset s
Lexer.K.ACTION == "action"               -- kind constants, one per kind below
```

A token is a table:

| Field | Meaning |
|---|---|
| `kind` | One of the kinds below, a string. Compare against `Lexer.K.*`. |
| `text` | The exact bytes of the input it covers. Never empty. |
| `s`, `e` | 1-based **inclusive byte** offsets: `input:sub(s, e) == text`. |
| `cmd` | Only on `command` and `meta`: the canonical name from `Commands.lua` (`/tar` → `"target"`), or `nil` if unknown. |

Nothing else is normalised in the Lexer: case, curly quotes and aliases are handled later.

## Rules

- **Lossless.** Every byte belongs to exactly one token. Whitespace and newlines are tokens.
- **Total and silent.** `lex` never fails and never reports. Text it can't place becomes `bad`.
  All diagnostics come from the Parser and the Validator.
- **Flat.** One array for the whole Macro. Lines are separated by `newline` tokens.
- **Byte offsets only.** Character counts (the 255 counter) are done separately by
  `Macro/Utf8.lua`. Converting to EditBox positions is the UI's job.
- **Stock Lua 5.1 only.** No WoW globals (`strsplit`, `strtrim`, `strlenutf8`), so busted runs
  the same code as the game.

## Kinds (24)

| Group | Kind | Text |
|---|---|---|
| Line | `command` | `/` plus every following non-whitespace byte (`/cast`, `/cast[nocombat]`). |
| | `meta` | `#` plus following letters (`#showtooltip`, `#Show`, `#`). |
| | `chat` | A whole line that starts with neither `/` nor `#` (after optional leading `ws`). |
| | `raw` | The rest of a line in raw mode. |
| | `newline` | `\r\n`, `\n` or a lone `\r`, one token each. |
| | `ws` | A run of spaces and tabs. Adjacent whitespace is always one token. |
| | `bad` | Reserved for a byte that fits nowhere. Kept so the Lexer stays total; no current rule emits it. |
| | `link` | A chat hyperlink, `\|c…\|H…\|h[…]\|h\|r` or bare `\|H…\|h[…]\|h`, as one token. |
| Groups | `lbracket`, `rbracket` | `[` and `]`. |
| | `comma` | `,` inside a group (AND). |
| Conditions | `cond` | A condition name, `no` included (`nomod`). The Parser splits off `no`. |
| | `colon` | `:` after a condition name. |
| | `arg` | One argument value, inner spaces kept (`Fists of Fury`). |
| | `argSep` | `/` between argument alternatives (`stance:1/2`). |
| | `at` | `@`. |
| | `targetEq` | `target=`, matched case-insensitively. |
| | `unit` | The unit after `at`/`targetEq`, up to `,`, `]` or whitespace (`Name-Realm` stays whole). |
| Clauses | `semicolon` | `;`. |
| | `bang` | One or more leading `!` on an Action. |
| | `action` | The Action text, inner spaces, `:`, `'`, `’` and `(Rank 2)` included. |
| List mode | `stepSep` | `,` between sequence steps. |
| | `resetKey` | Literal lowercase `reset=` at the start of a clause value. |
| | `resetValue` | The value after `reset=`, up to whitespace, as one token. The Validator splits it. |

## Command modes

The word after `/` is looked up case-insensitively in the Client profile's commands (`Macro/Commands.lua` for Forever, see `docs/spec/profiles.md`)
(`name`, `aliases`, `mode`, `meta`). The mode decides how the rest of the line is lexed.

| Mode | Commands | Rest of line |
|---|---|---|
| `options` | the commands that take conditionals (research #2: 56 secure + 13 ordinary); `#showtooltip`, `#show` | Condition groups, `;` Clauses, Actions |
| `list` | `/castsequence`, `/castrandom` | As `options`, plus `stepSep` and `reset=` |
| `raw` | `/run`, `/script`, chat commands (`/say`…), **any unknown command**, unknown `#foo` | One `raw` token (after `ws`) |

A line with neither `/` nor `#` first is one `chat` token: the game sends it as chat.

## Inside options mode

- **`[` always opens a group**, wherever it appears, even after Action text. The Parser flags
  "condition after the spell".
- **An unclosed group runs to the end of the line.** It doesn't stop at `;`. The Parser reports
  "missing `]`" at the `[`.
- **A stray `]`** outside a group is ordinary Action text, because the client keeps it in the
  value (`nocombat] a; b` → `"nocombat] a"`, in-game run 1). The Validator warns about it.
- **Conditions:** `cond` [`ws`] [`colon` [`ws`] `arg` (`argSep` `arg`)*]. An `arg` ends at `/`, `,`,
  `]` or the end of the line. Whitespace at either end of an `arg` is split off as `ws`.
- **Target override:** `at` or `targetEq`, optional `ws`, then `unit`. `target =focus` is not a
  `targetEq` and falls through as `cond "target"`. The Validator catches it.
- **Text before a group** (`a [nocombat] b`) is lexed as an `action` like any other. The client
  ignores it (`→ b`, in-game run 1), so the Parser marks it as ignored text.
- **Action:** everything after the last group up to `;`, end of line, or `,` in list mode. Leading
  `!`s become one `bang`. Whitespace at either end is `ws`. Forms like `0 1`, `13` and `item:123`
  stay a plain `action`. The Parser classifies them.
- **`|` is ordinary text** (`||`, `|cff…|r` inside an `action` or `raw`), except for chat links,
  which become `link` so their `[Name]` isn't read as a group. The Code view escapes `|` in its
  display copy; that's a CodeView rule.

## Inside list mode

- `reset=` is matched **case-sensitively, at the start of the clause value**, mirroring the client
  (`^reset=([^%s]+)`). `Reset=10` doesn't match: it becomes part of the first step's `action`, and
  the Validator says the game ignores it.
- `,` between steps is `stepSep`. `,` inside a group stays `comma`.

## Edge cases

| Input | Tokens | Why |
|---|---|---|
| `/cast[nocombat] X` | `command "/cast[nocombat]"` (`cmd=nil`), `ws`, `raw` | Mirrors the client, which sees an unknown command. Validator: "add a space after /cast". |
| `  /cast X` | `ws`, `command`, … as usual | Lexed as a command so the graph can show it, but the client sends the line as chat (run 3). Validator: error, offers to trim. |
| `#Showtooltip` | `meta` with `cmd="showtooltip"` | Matched case-insensitively so it can be explained, but the client ignores it (run 3). Validator: error, offers to lowercase. |
| `# note`, `#foo bar` | `meta` (`cmd=nil`), `ws`, `raw` | The only safe comment form. |
| `nomod:shift` | `cond "nomod"`, `colon`, `arg "shift"` | `no` is split by the Parser. |
| `[@ focus]` | `lbracket`, `at`, `ws`, `unit`, `rbracket` | |
| `/cast !!Stealth` | …, `bang "!!"`, `action "Stealth"` | The client accepts any number of `!`. |

## Invariants (property tests)

Asserted on every fixture in `tests/fixtures/` and on random strings built from
`[]@;,/:!#=|` plus spaces, tabs, letters, `\r`, `\n` and multi-byte UTF-8:

1. `table.concat(texts) == input`.
2. Contiguous: `tok[1].s == 1`, `tok[i+1].s == tok[i].e + 1`, last `e == #input`.
3. No token has empty text, and `text == input:sub(s, e)`.
4. `lex` never throws, for any byte string, including invalid UTF-8. `lex("")` is `{}`.
5. Adjacent `ws` tokens are always merged.

## Checked in game (#5, run 1, client 1.60.1 build 71139)

These match the rules above, and the Parser and Validator depend on them:

- An **unclosed `[`** makes the whole command return nothing, later clauses included.
- **Unknown conditionals evaluate true**, and negated unknown ones (`nofake`) evaluate false. So a typo
  silently always matches.
- **Conditionals are case-sensitive.** `Help` is not `help`, so it's unknown and true.
- **`target = player`** (with spaces) is not a Target override. `[@ player]` is.
- An **item link's `[Name]`** is read as a Condition group, which the `link` kind prevents.

Run 2 (same client, 2026-11-28):

- **Whitespace is ignored** inside brackets (`[ combat ]`), around `,` and around `:`
  (`mod: shift`, `mod :shift`). The Parser trims it. It is never an error.
- **`no combat`** (a space after `no`) is one unknown name, so it is true. The Validator should flag it.
- **`[mouseover]`** without `@` is an unknown conditional (true), not a Target override. That makes
  `[mouseover,harm]` a common silent mistake.
- **With two Target overrides in one group, the last one wins** (`[@focus,@player]` → player).
- A Target override still applies alongside an unknown conditional.

Run 3 (same client, 2026-11-28):

- **Leading whitespace is not trimmed.** `  /run …` is sent as chat instead of running.
- **`#showtooltip` is case-sensitive.** `#Showtooltip` sets no icon. On line 3 (lowercase) it works.
- **A `--` line is skipped:** nothing is said in chat, and the next line runs.
- **An unknown command doesn't stop the macro:** the next line still runs.
- **Text before a group is ignored even when nothing follows the group:** `a [combat]` gives nil
  out of combat, and `a [nocombat]` gives an empty value.
- **`mod:ctrlalt`** matches only with Ctrl and Alt held together.
- **Stored macros gain a trailing `\n` after a relog**, within the 256-character cap (`a|b` →
  `a|b\n`, 255 characters → 255 + `\n`). Nothing else changes.
