# Fixtures and snapshots (tests/fixtures/)

Decided in [#13](https://github.com/mulahasanovic/blueprint/issues/13), 2026-11-28. Part of the M1
spec ([#1](https://github.com/mulahasanovic/blueprint/issues/1)). Builds on
`docs/spec/token-contract.md`, `docs/spec/ast.md`, `docs/spec/round-trip.md`,
`docs/spec/validator.md` and `docs/spec/explainer.md`.

## Layout

```
tests/fixtures/
  macros/<id>.macro       the macro text, byte-exact
  index.lua               one entry per fixture
  snapshots/<id>.txt      generated output, reviewed in diffs
tests/fixtures_spec.lua   runs every check below over every fixture
```

## Macro files

- One file per macro, holding its **exact bytes**: trailing spaces, CRLF, a lone `\r`, curly quotes,
  invalid placeholders, and no added final newline. An empty file is the empty macro.
- `.gitattributes` marks `*.macro -text`, and `.editorconfig` turns off trimming and the final
  newline for `*.macro`. Lua strings and Markdown can't hold these bytes reliably, which is why the
  text lives in its own files.

## Index

`tests/fixtures/index.lua` returns an array of entries:

| Field | Required | Meaning |
|---|---|---|
| `id` | yes | File name without `.macro`. Corpus fixtures are `NNN-slug` (the corpus number); hand-written ones are `edge-slug`. |
| `title` | yes | Short human title. |
| `origin` | yes | `guide`, `forum`, `wiki` or `edge`. |
| `exact` | yes | `false` when the text wasn't verified byte for byte (the Warcraft Wiki copies). |
| `exercises` | yes | What the fixture tests, in a sentence. |
| `source` | no | URL it came from. |
| `class` | no | Class, for guide and forum macros. |
| `corpus` | no | Entry number in `docs/research/macro-corpus.md`. |
| `expect.codes` | no | Diagnostic codes that **must** appear. Other codes may appear too; the snapshot pins them. |

Fixtures `001`–`074` were extracted once from the corpus document's code blocks, which are the
source of truth for their bytes. (The corpus states 172 and 150 bytes for #36 and #58: those counts
leave out the `#showtooltip` line.) The edge fixtures cover the token-contract edge cases and the
facts from the in-game runs on #5. Add a fixture by adding the file and its entry.

## Checks over every fixture

`tests/fixtures_spec.lua` loops over the index:

1. Every entry has a file, and every file has an entry.
2. **Token invariants** from the token contract: the token texts join to the input, tokens are
   contiguous and non-empty, and `lex` doesn't throw.
3. `Parser.parse` and `Validator.validate` don't throw.
4. **Round-trip** (`docs/spec/round-trip.md`): Tidy and Shorten keep the meaning key, Shorten never
   makes the text longer, and both are idempotent.
5. Every code in `expect.codes` appears in the report.
6. The snapshot matches.

Fixtures run **without lookups** and with the enUS table passed straight to the Explainer. Spell
and item checks are skipped, as the Validator allows; `spellUnknown` and `itemNotFound` get focused
unit specs with tiny fake lookups instead.

## Snapshots

One readable text file per fixture, `tests/fixtures/snapshots/<id>.txt`, with a section per module:

```
== tokens
command "/cast"
ws " "
lbracket "["
...
== diagnostics
7-7 error unclosedGroup
== explanation
1: This line does nothing: a `[` is missing its `]`.
== meaning
...
```

- `tokens`: one `kind "text"` per line, with `\`, `"`, `\r`, `\n`, `\t` and other control bytes escaped,
  plus ` cmd=<name>` on command and meta tokens the profile knows.
- `diagnostics`: `s-e severity code` plus `args` as `key=value`, in report order.
- `explanation`: per line, its summary, clause sentences and notes, using the sentences' `text`.
- `meaning`: a compact dump of `Compiler.meaningKey`.

Exact AST fields are tested in focused unit specs, not in snapshots, so harmless changes to the tree
don't churn 111 files.

### Updating

- When output differs, the spec fails and prints a diff.
- `UPDATE_SNAPSHOTS=1 busted` rewrites the snapshots. Review the changes in `git diff` before
  committing.
- A missing snapshot is written on the first run and reported as pending, never a silent pass.

## Build order

The fixtures are data and land first. `tests/fixtures_spec.lua` arrives with the Lexer (checks 1–2
and the `tokens` section). Each later module adds its own checks and snapshot section: the Parser
check 3, the Validator check 5 and `diagnostics`, the Explainer `explanation`, and the Compiler
check 4 and `meaning`. A section whose module doesn't exist yet is left out of the snapshot, not
failed.
