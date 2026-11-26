# Handoff to Claude Code

Put this file and `CLAUDE.md` in an empty folder and run `git init`. Then start Claude Code there
and paste the kickoff prompt below.

## Kickoff prompt

> Read CLAUDE.md. We're starting the Blueprint Macro WoW: Forever add-on from an empty repo.
> Do Milestone 0 and Milestone 1 from HANDOFF.md. Keep `Macro/` pure Lua 5.1 and fully covered
> by busted tests. Before writing code, show me the AST shape you plan for the parser and the
> list of conditionals you'll support in v1, and wait for my OK.

## Milestones

### M0: Repo scaffold
- `.toc` (Interface 16001, SavedVariables `BlueprintMacroDB`), folder layout from CLAUDE.md
- `.luacheckrc` with WoW globals, `.editorconfig`, `.gitignore`, `README.md`, `LICENSE` (ask me: MIT or GPL)
- GitHub Actions: luacheck + busted on push. Packaging via BigWigsMods/packager on tags
- `/bpm` slash command that prints the version (smoke test in game)

### M1: Macro engine (no UI)
- `Lexer`, `Parser` → AST, `Compiler` AST → text, `Conditionals` table
- `Explainer`: AST → English, e.g. *"If you hold Shift: cast Power Word: Shield on yourself.
  Otherwise, if your mouseover is a living friend: cast Flash Heal on them. …"*
- `Validator`: length > 255, empty clauses, unreachable clauses (an unconditional clause
  before others), unknown commands
- Fixtures: at least 30 real-world macros, with round-trip tests and explanation snapshot tests

### M2: Paste & explain (first usable release)
- Window with a paste box, the explanation and a char counter
- Read existing macros (`GetMacroInfo`) and explain them
- Save or overwrite a macro slot, respecting combat lockdown

### M3: Code view
- Syntax-coloured editor driven by the Lexer, with an inline error marker from the Validator

### M4: Graph canvas
- Pan/zoom/grid, nodes, sockets, wires, selection, delete, undo/redo
- Graph ↔ AST both ways, Graph / Code / Split toggle, selection kept in sync
- Simple vs Advanced node palettes

### M5: Spells
- Spell panel listing spellbook spells with search. Drag from the panel and from the real
  spellbook (`GetCursorInfo` on receive)
- Unknown-spell highlighting: names stay as written, resolved to IDs through injected lookups

### M6 (optional): Long macros
- Secure button with `macrotext`, bound directly to a key. Only if the in-game tests show it works on Forever

## In-game test results (fill in before M2/M6)

Run on a Priest. Use Lesser Heal if Flash Heal isn't learned yet.

| # | Macro | Expected | Result |
|---|-------|----------|--------|
| 1 | `#showtooltip`<br>`/cast [mod:shift,@player] Power Word: Shield; [@mouseover,help,nodead] Flash Heal; [harm] Smite; Flash Heal` | Each branch behaves as written | |
| 2 | `#showtooltip`<br>`/stopcasting`<br>`/cast [@focus,harm,exists] Shadow Word: Pain; Shadow Word: Pain` | Casts on focus if set | |
| 3 | `/castsequence Shadow Word: Pain, Smite, Smite` | Steps through | |
| 4 | `/castsequence reset=target/combat Shadow Word: Pain, Smite, Smite` | Resets on target change / leaving combat | |
| 5 | `/click ActionButton1` (slot 1 = a Fortitude macro) | Expected to fail (chaining) | |
| 6 | Type past 255 chars | Editor stops at 255 | |
| 7 | `/dump MAX_ACCOUNT_MACROS, MAX_CHARACTER_MACROS` | Record numbers | |
| 8 | `/dump select(4, GetBuildInfo())` | Interface number for the .toc | |
