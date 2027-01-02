# Blueprint Macro — WoW: Forever macro helper

Blueprint Macro is a World of Warcraft add-on for **WoW: Forever** that lets beginners
build, read and understand macros through a visual node graph, similar to Unreal Blueprints,
with a synced text/code view for people who want the details.

## Product goals (in priority order)

1. **Paste & explain.** Paste any macro (e.g. from Icy Veins or Wowhead) and immediately see it as a
   graph, with a plain-English explanation for each branch. This is the main feature.
2. **Beginner-friendly building.** Drag spells in from the spellbook or a searchable side panel,
   connect them to condition nodes ("When Shift is held", "If mouseover is a friend") and get a
   working macro without learning the syntax.
3. **Depth when they want it.** A *Simple* mode (When… → Cast…) and an *Advanced* mode with every
   conditional, `@target`, `/castsequence`, `/stopcasting`, `#showtooltip`, etc.
4. **Code view.** Text editor with IDE-style syntax colouring. A toggle switches between Graph, Code
   and a Split view, synced both ways: selecting a node highlights its text, and the reverse.

Positioning: GSE and similar sequencers are for experienced players. Ours focuses on helping
people **understand** macros. We don't automate rotations.

## Platform facts (WoW: Forever)

- Forever runs on the **Mainline (retail) client and UI code**, sharing most of the 12.1.5
  (Midnight-era) API. Classic-era APIs and assumptions don't apply.
- TOC: `## Interface:` lists every game a release is for, and nothing else does (`docs/releasing.md`). Forever is
  `16001`; the debug harness records the real value. Project ID constant: `WOW_PROJECT_CAMELOT`.
- **Midnight add-on restrictions apply**: secret values, no `COMBAT_LOG_EVENT_UNFILTERED`, and
  add-ons may not decide what to cast in combat. This add-on only **writes macro text**, so
  that's fine. Never add logic that picks spells at runtime.
- Forever has its own client folder, `_forever_/`, with its own `Interface/AddOns` and `WTF/`
  (checked on a real install, 2026-11-28). Other add-ons there list `16001` among several
  `## Interface:` values.

## Hard constraints the design must respect

- **255 characters per macro.** The in-game editor stops at 255 UTF-8 *characters*
  (`letters="255"`). Checked in game (run 2): `EditMacro` keeps up to 256 characters and counts
  characters, not bytes (256 Cyrillic characters = 512 bytes were kept whole). Use 255, so our
  macros always fit the Blizzard editor. Count with a UTF-8-aware count (not `#text`). After a relog
  everything is kept, and the server adds a trailing `\n` (still within 256 characters). Show a live counter and
  block saving over the limit, with a clear message.
- **No macro chaining.** Since 11.0 a macro can't `/click` a button that runs another macro.
  Don't plan an overflow trick built on `/click`.
- **No longer macros.** A secure action button's `macrotext` is cut short too: in game (run 3) a
  317-character `macrotext` ran its first line and never reached its last. Don't plan a
  "longer than 255" feature on secure buttons.
- **No editing in combat.** `CreateMacro` / `EditMacro` / secure attribute changes are blocked
  during combat lockdown. Queue changes with `ns.RunOutOfCombat(key, fn, label)` (one entry per key,
  the latest request wins) and tell the user. Check `InCombatLockdown()` right before every
  protected call (`CreateMacro`, `EditMacro`, `SetAttribute`, `SetOverrideBindingClick`), even on
  paths that look combat-free. Dev builds report `ADDON_ACTION_BLOCKED`.
- **Macro slots are limited** (account and character). Read
  `Constants.MacroConsts.MAX_ACCOUNT_MACROS` and `.MAX_CHARACTER_MACROS` (that's where the
  Forever UI source defines them). Don't hard-code them.
- `/castsequence reset=...` works on Forever: `reset=3`, `reset=8` and `reset=target/combat` were
  checked in game (run 3), despite reports that it broke on retail.
- Spell names are localized, and macros reference spells by name. Store the **literal spell
  name** exactly as written, so pasted macros round-trip unchanged. Resolve names to IDs (for
  icons, tooltips and "unknown spell" warnings) through lookup functions passed into `Macro/`.
  In game, back them with `C_Spell.GetSpellInfo`.

## Architecture

The repo root is the add-on folder. `.pkgmeta` sets `package-as: BlueprintMacro` and
ignores dev-only files (`tests/`, `.github/`, `.luacheckrc`, etc.), so the packaged zip
contains a clean `BlueprintMacro/` folder.

```
(repo root → packaged as BlueprintMacro/)
  BlueprintMacro.toc
  .pkgmeta
  Core/        Namespace, events, SavedVariables (BlueprintMacroDB), combat-lockdown queue
  Model/Graph.lua  macro → the graph's blocks and wires (pure Lua, like Macro/). Spec: docs/spec/graph.md
  Model/Layout.lua where those blocks go, from their measured sizes (pure Lua)
  Macro/
    Lexer.lua      macro text → tokens (commands, [conditions], @unit, spells, ; , etc.).
                   Lossless: every byte, whitespace included, belongs to a token, so the
                   tokens join back to the exact input. Command-aware: commas split steps
                   only in /castsequence, and /run, /script and unknown commands keep the
                   rest of the line as one raw token. Spec: docs/spec/token-contract.md.
    Commands.lua   table of slash and meta commands: name, aliases, lexer mode (options /
                   list / raw), meta flag. Other tickets add fields.
    Utf8.lua       pure UTF-8 helpers (character count for the 255 limit); no strlenutf8
    Typos.lua      which spell a misspelled name means: weighted edit distance over names passed in
    Parser.lua     tokens → AST (lines → commands → clauses → conditions + action)
    Compiler.lua   text edits for graph changes (house style), Tidy, Shorten, meaningKey,
                   char count. Spec: docs/spec/round-trip.md
    Edits.lua      one function per graph edit (add a condition, move an option, ...) → text edits
    Explainer.lua  AST + Validator report → sentences per node (segments for the UI) and
                   diagnostic messages, in priority order. Takes the locale table L as an
                   argument (Macro/ never reads ns.L itself). Spec: docs/spec/explainer.md
    Validator.lua  diagnostics (only over-length blocks saving), resolved spell/item IDs and
                   analysis facts for the Explainer. Spec: docs/spec/validator.md
    Conditionals.lua  table of every conditional: name, aliases, args, description, category
    Profiles/      Client profiles: one table per WoW client (commands, conditionals, limit,
                   in-game facts). Forever, Retail and ClassicEra; Core/Client.lua picks one at start.
                   Spec: docs/spec/profiles.md
  UI/
    Theme.lua      every colour, named by purpose, and the presets (Theme.use). UI code never writes a colour
                   itself: ask while drawing, or Theme.fill for a texture that's painted once
    Settings.lua   the colour choice: the Colours menu and our page in the game's add-on settings
    MainFrame.lua  window, mode toggle (Graph / Code / Split), Simple/Advanced switch
    Canvas/        the graph pane: block texts, links to the code, camera (no frames), then widgets
    EditPanel/     the panel next to a clicked block: Choices (what it offers), Content (what it shows,
                   as data), EditPanel (widgets, edits, undo steps, the limit)
    Room.lua, GraphWindow.lua  the graph in its own window; windows never leave the game screen
    CodeView/      multi-line EditBox with colouring, line ↔ node mapping
    ListKeys.lua   arrows and Enter in a search box: they go through the list under it
    Insert.lua     what a dropped or Shift-clicked spell or item becomes in the code (no frames)
    IconPicker.lua the small icon window (GraphWindow.shell); it closes when another macro opens
    ExamplePicker.lua  the window with ready-made macros, next to the main one (Core/Examples.lua, and ExamplesRetail.lua
                   and ExamplesClassic.lua for those games: ours, spells as IDs)
    Drops.lua      takes spells and items from Blizzard's spellbook and bags; no spell panel of our own
    MacroList/     the player's existing macros, import/export, save to slot
  Media/icon.tga  our icon in the game (64x64, 32-bit); docs/images/icon.svg and .png for everything else
  Locales/     enUS first; all user-facing strings go through L[]
  Debug/       in-game test harness (/bpm debug): cases, runner, report. Listed in the TOC
               inside #@debug@ … #@end-debug@, so packaged releases leave it out
  scripts/spell-ids.py  writes Core/ClassSpells.lua (Forever), ClassSpellsRetail.lua or ClassSpellsClassic.lua from the client's tables; run it after a patch
  scripts/install.sh  copies the dev build into _forever_/Interface/AddOns (allow-list); "retail", "classic", "tbc" or "mop" for tests
  scripts/game-versions.sh, check-stores.sh  the TOC's numbers as versions, and whether the stores know them
  docs/        research/ (findings), spec/ (locked M1 decisions), agents/ (skill config)
  tests/       busted specs for Lexer / Parser / Compiler / Explainer (run outside WoW)
  .github/workflows/  lint (luacheck) + tests + packaging (BigWigsMods/packager), at repo root
```

**Key rule:** `Macro/` is pure Lua 5.1 with no WoW API calls, so it can be unit-tested with
`busted` outside the game. Pass in all WoW lookups (spell name ↔ ID, "is this spell known")
and the locale table as arguments.

### Graph ↔ macro mapping

A macro is a declarative priority list, not a program. The graph mirrors that:

- **Command node** (`/cast`, `/use`, `/castsequence`, `/stopcasting`, `/target`, `/focus`, ...)
- **Branch** = an ordered list of clauses. Each clause is zero or more condition groups followed
  by an action. Order is shown visually from top to bottom and can be reordered by dragging.
- **Condition nodes**: modifiers, target/`@unit`, help/harm, dead/exists, combat, stance/form,
  mounted, etc. Conditions inside one `[...]` group = AND. Several groups on one clause
  (`[mod:shift][combat] Spell`) = OR, and the first group that matches supplies the target.
  Separate clauses (split by `;`) = OR, in priority order. A clause with no group always matches.
- **Action node**: a spell or item, with an optional `@unit` override.
- **Meta nodes**: `#showtooltip`, `#show`.
- No loops, variables or arbitrary Lua. If the macro can't express it, the graph doesn't offer it.

Round-trip: text is the source of truth and the AST is rebuilt from it after every change
(`docs/spec/ast.md`). Parsing is **lossless**: untouched text keeps its exact bytes through any
number of graph edits. Text is only rewritten by explicit Tidy or Shorten (with a diff preview),
and those must keep `Compiler.meaningKey` the same (`docs/spec/round-trip.md`). Keep a corpus of
real macros in `tests/fixtures/` (class guides, odd spacing, aliases like `mod:shift` /
`modifier:shift`, `nomod`, `@` vs `target=`) and test both guarantees against all of them.

### Syntax colouring (Code view)

Use our own lexer, not a Lua highlighter. Insert colour escapes into a display copy of the text
and strip them on read. ForAllIndentsAndPurposes (FAIAP) is prior art for in-game highlighting.
Suggested colours: commands, conditions, `@units`, spell names (red if unknown or not known by
the player), separators `; ,`, comments/meta lines.

## Conventions

- Lua 5.1 (WoW). Local-first: `local addonName, ns = ...`. No globals except the SavedVariables,
  the slash commands (`/bpm`, `/blueprintmacro`, and the `/payed` easter egg) and one frame name, `BlueprintMacroFrame`, which goes
  into `UISpecialFrames` so Escape closes the window. Don't use `RegisterGameMenuEscHandler`: an
  add-on handler there taints Blizzard's Escape chain (found in game).
- `luacheck` clean, with a `.luacheckrc` listing WoW globals.
- Small files, one responsibility each. UI never reaches into the Parser/Compiler internals.
- Detect Forever with `WOW_PROJECT_ID == WOW_PROJECT_CAMELOT`. Build numbers change.
- SavedVariables schema is versioned with migrations from day one. Defaults live in code and are
  applied after migrations, filling missing keys only; migrations never read the defaults. Every
  migration has a busted spec: old-schema fixture in, expected table out, safe to run twice.
- Every user-visible string goes through the locale table. `Locales/enUS.lua` defines every key
  and loads first; other locales only override keys. Dev builds report a missing key once.
- **Errors:** every event handler and queued callback runs through `securecallfunction` (that's
  what `ns.On` and `ns.RunOutOfCombat` do), so one error never stops the others. Internal errors go
  to `ns.Error(msg)` (the error handler, so BugSack sees them); messages for players go through
  `ns.Print(L.X)`.
- **Taint:** leave Blizzard functions, frames and globals as they are. If a hook is needed, use
  `hooksecurefunc` / `HookScript`.
- **Secret values (Midnight):** treat anything read during combat as possibly secret. Guard
  comparisons, arithmetic and table keys with `issecretvalue`, and keep secrets out of
  SavedVariables.
- **Tests outside `Macro/`** load add-on files with `loadfile(path)(addonName, ns)` inside a busted
  `insulate` block, on top of the shared WoW stub in `tests/helpers/wow.lua`.
- Don't add libraries until they're needed. If you do, use LibStub-based Ace3 pieces only
  (e.g. AceDB), pulled into `Libs/` through `.pkgmeta` `externals`, not committed.
- CI pins third-party actions to a commit SHA, and builds the package without uploading.
- **Building settings, the add-on compartment, TOC metadata, the bare `/bpm` window, bursty event
  refreshes or canvas widgets:** follow rules 13–18 in `docs/research/addon-patterns.md` →
  *Candidate rules*.
- **Commits follow Conventional Commits**: `type(area): summary`, with type `feat`, `fix`,
  `docs`, `refactor`, `test`, `chore` or `ci`, e.g. `feat(lexer): add link token`. If players
  will notice the change, add a footer line written for them:
  `Player: You can now paste item links.` Release changelogs are generated from these, so
  keep both honest.
- **Releases**: one branch (`main`) with SemVer tags (`vX.Y.Z`, `vX.Y.Z-beta.N` for betas).
  `scripts/release.sh prepare X.Y.Z` opens a release PR that writes `CHANGELOG.md` (players, from
  `Player:` lines) and `docs/CHANGELOG-dev.md` (developers, every commit); after merging,
  `scripts/release.sh tag X.Y.Z` pushes the user's signed tag, and the Release workflow publishes a
  **GitHub Release** (alphas and betas as pre-releases, notes generated). Details:
  `docs/releasing.md`. It also uploads to each store whose project ID is in the TOC (CurseForge, Wago,
  WoWInterface); keys are repository secrets. A website is parked: don't add one.

## Prior art to study (don't copy code without checking licences)

GSE, GRIP, Macro Toolkit, ForAllIndentsAndPurposes, Clique. Warcraft Wiki pages for macro
conditionals, `/castsequence`, `SecureActionButtonTemplate`, and the Patch 1.60.1 API notes for
Forever.

## Agent skills

### Issue tracker

Issues live in GitHub Issues on mulahasanovic/blueprint (gh CLI). See `docs/agents/issue-tracker.md`.

### Triage labels

Default vocabulary: needs-triage, needs-info, ready-for-agent, ready-for-human, wontfix. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `CONTEXT.md` + `docs/adr/` at the repo root (created lazily). See `docs/agents/domain.md`.
