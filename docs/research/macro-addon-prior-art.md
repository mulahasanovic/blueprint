# Prior art: how macro add-ons parse, explain and highlight macros

Research for issue [#11](https://github.com/mulahasanovic/blueprint/issues/11), 2026-11-28. Feeds the AST
shape ([#7](https://github.com/mulahasanovic/blueprint/issues/7)) and the Code view. Terms follow
`CONTEXT.md`; token kinds follow `docs/spec/token-contract.md`.

**Licence rule.** Blueprint Macro is MIT. Nothing below is licensed to us: three add-ons are GPL and three are
proprietary or unlicensed. This file describes **patterns** and cites line numbers. It quotes no more than a
few identifiers, and no code from these add-ons may be pasted into the repo.

**Method.** I read the source of every add-on that has public source, at the commits linked below. GRIP has
no public source, so that section relies on its own docs and store page. The issue trackers were read through
`gh`. Claims tagged **[source]** were read in code, **[doc]** come from the author's own page or docs, and
**[issue]** come from a user report or maintainer reply.

## At a glance

| Add-on | Licence | Alive on 12.x / Forever? | Real parser? | Colouring technique | Combat handling |
|---|---|---|---|---|---|
| **Macro Assist Forever** (MAF) | **GPL-3.0-or-later** | Yes: Forever-only, `Interface: 16001`, pushed 2026-11-27 | **Yes**: lossless lexer, then an AST with byte spans | Transparent EditBox text, with a coloured FontString drawn per laid-out row | Refuses to write, with a message |
| **Macro Toolkit** (MTK) | **GPLv2** (CurseForge; no LICENSE file in the repo) | Yes: Retail and Forever, v2.3.53 on 2026-10-14 | No: pattern matching per line, then `string.find` back into the text | Two stacked EditBoxes (a coloured "faux" box behind a 40%-alpha real box) | Refuses to write, with a popup |
| **GSE** | **All Rights Reserved** (LICENSE) | Yes: TOC lists `16001` and `120105`, pushed 2026-11-27 | No: per-line `gmatch` translator that normalises the text | Colour codes inline in the same EditBox, plus cursor remapping | Typed OOC queue drained by a 7 s ticker |
| **FAIAP / IndentationLib** | **None found** (treat as all rights reserved) | Library only: repo idle since 2020 (rev 22). Rev 23 ships inside WeakAuras and rev 22 inside GSE | Lua tokenizer, not a macro parser | Inline codes, `\|` escaped as `\|\|`, GetText/SetText overridden | n/a |
| **GRIP-EMS** | **Custom licence**, no public source | Yes: Retail 12.x and Forever 1.60.1, v2.4.23 on 2026-11-05 | Unknown (closed). Imports plain `/cast` lines into steps | Not documented | Override bindings; documented locks |
| **Clique** | **All rights reserved**, "for viewing and reference purposes only" | Yes: v5.1.6 on 2026-11-27, Retail and Forever | None: macrotext is stored as a raw string | None | `Defer()` queue run on `PLAYER_REGEN_ENABLED` |

MAF is the closest prior art and also a **direct competitor**. It is a Forever-only add-on that already
highlights, checks, explains ("What it does", one row per modifier) and shortens macros. We still have the graph
to ourselves, but explanation alone doesn't set us apart.

---

## 1. Macro Assist Forever (MAF)

Source: [cjber/macro-assist-forever @ cfedfc6](https://github.com/cjber/macro-assist-forever/tree/cfedfc6)
· Store page: [CurseForge](https://www.curseforge.com/wow/addons/macro-assist-forever) · Licence: GPL-3.0
([LICENSE](https://github.com/cjber/macro-assist-forever/blob/cfedfc6/LICENSE), TOC `X-License`).

- **Liveness.** Created 2026-11-09, last pushed 2026-11-27, v0.8.21-forever, about 14k downloads. It ships
  busted specs and an offline "forever_sim" client simulator (`tools/forever_sim/`). It depends optionally on
  ForeverCore. [source] [doc]
- **Data structure.** A macro is its body string. The parse result is
  `Parse → lines[] → clauses[] → groups[] → conditions[]` plus `args.items[]`. Every node has 1-based inclusive
  **byte spans**, and the important sub-parts have their own (`nameFrom/To`, `colonFrom/To`, `paramFrom/To`,
  `alternatives[]`, `unit.from/to`, `bangFrom/To`, `resetFrom/To`, `rankFrom/To`). See the type block in
  [Core/Parser.lua L518–625](https://github.com/cjber/macro-assist-forever/blob/cfedfc6/Core/Parser.lua#L518-L625).
  Diagnostics are data: `{from, to, severity, code, message, fix?}`. [source]
- **Lexing.** [Core/Lexer.lua](https://github.com/cjber/macro-assist-forever/blob/cfedfc6/Core/Lexer.lua)
  is a 12-kind punctuation splitter (`word`, `space`, `slash`, `lbracket`, `semicolon`…). It is lossless and
  "never rejects input", the same principle as our token contract. Unlike ours, it is **not command-aware**:
  `/run` text is split into clauses on `;`, and the line is split on `\n` only (a `\r` is lexed as a space).
  [source]
- **Parsing.** [Parser.lua L380–516](https://github.com/cjber/macro-assist-forever/blob/cfedfc6/Core/Parser.lua#L380-L516):
  - `;` ends a clause. Commas split `args.items` for **every** command, not just `/castsequence`.
  - `reset=` is matched **case-insensitively**. The client is case-sensitive (see our token contract).
  - `/ cast` (a space after the slash) is still read as the command `cast`.
  - `(Rank N)` is split off the item name.
  - Each clause gets two computed fields: `unconditional`, true when the clause has no group or has an empty
    `[]`, and a canonical `key` built from sorted conditions and sorted `/` alternatives. The Checker uses the
    key to report unreachable or duplicate clauses
    ([Check.lua L230–256](https://github.com/cjber/macro-assist-forever/blob/cfedfc6/Core/Check.lua#L230-L256)).
  - **Bug to avoid:** `#showtooltip` lines are parsed as a *single* clause (`single = true`), so
    `#showtooltip [mod:alt] A; B` doesn't split on `;`. [source]
- **Explaining.** [Core/Explain.lua](https://github.com/cjber/macro-assist-forever/blob/cfedfc6/Core/Explain.lua)
  works from the AST only:
  - Phrases come from a condition→phrase table
    ([L13–](https://github.com/cjber/macro-assist-forever/blob/cfedfc6/Core/Explain.lua#L13)) and a target-phrase
    table (`your mouseover enemy` etc.).
  - `ExplainCases` ([L471](https://github.com/cjber/macro-assist-forever/blob/cfedfc6/Core/Explain.lua#L471))
    sorts every cast clause into rows for **Click / Shift / Ctrl / Alt / Also**. A clause that names an
    unsupported modifier or unit is skipped without notice.
  - Problems with this design:
    - (a) Sorting into rows by modifier loses first-match priority. In `[combat] A; [mod:shift] B`, Shift in
      combat casts A, but the Shift row reads "B".
    - (b) The phrase table maps bare `mouseover` to "on mouseover", but run 2 of #5 showed `[mouseover]` without
      `@` is an unknown conditional, and unknown conditionals are always true.
    - (c) Anything not understood is dropped rather than shown as "unknown".

  [source]
- **"Now" preview.** [Core/Now.lua](https://github.com/cjber/macro-assist-forever/blob/cfedfc6/Core/Now.lua)
  plus `Editor:NowRaw` ([UI/Editor.lua L1278](https://github.com/cjber/macro-assist-forever/blob/cfedfc6/UI/Editor.lua#L1278))
  call `SecureCmdOptionParse` to show what would fire right now. They do so **only when every condition is
  known and well-formed**, because (per the comment at Now.lua L7) the client "writes an unknown or half-typed
  condition to chat". The pure part takes the evaluator as an argument, so it is unit-testable. [source]
- **Colouring.** The editor header comment
  ([UI/Editor.lua L1–12](https://github.com/cjber/macro-assist-forever/blob/cfedfc6/UI/Editor.lua#L1-L12))
  and [L495–560](https://github.com/cjber/macro-assist-forever/blob/cfedfc6/UI/Editor.lua#L495-L560) describe
  the approach:
  - The EditBox holds **plain text**, with its text colour at alpha 0 and `SetCountInvisibleLetters(true)`.
  - A coloured overlay is drawn **one FontString per laid-out visual row**. MAF does its own word-wrap layout
    with a hidden measuring FontString, so the overlay can't wrap differently from the box.
  - It draws its own caret (EditBoxes draw the caret in the text colour, which is transparent here), blinked by
    an AnimationGroup with no OnUpdate.
  - The selection colour is translucent, because the EditBox draws its selection above the overlay.
  - [Core/Highlight.lua](https://github.com/cjber/macro-assist-forever/blob/cfedfc6/Core/Highlight.lua) is pure:
    it paints a per-byte colour array from AST spans, then emits colour runs and doubles every literal `|`.
  - Re-parsing and repainting happen synchronously on every `OnTextChanged`. At 255 characters there's no
    debounce. Colour codes never touch the real text, so there's no cursor mapping and no stripping on read.
    [source]
- **Length and limits.** [Core/Length.lua](https://github.com/cjber/macro-assist-forever/blob/cfedfc6/Core/Length.lua)
  counts UTF-8 lead bytes, matching `MacroFrameText letters="255"`. The editor deliberately does **not** call
  `SetMaxLetters`, so an over-long macro loads whole and can be reported and shortened (L498). Slot caps are
  read from `Constants.MacroConsts.MAX_*`, because the old globals are gone on this build
  ([UI/MacroWindow.lua L110](https://github.com/cjber/macro-assist-forever/blob/cfedfc6/UI/MacroWindow.lua#L110)).
  [source]
- **Saving and combat.** Every macro write is refused in combat with a status line, with no queue
  ([MacroWindow.lua L1256, L1292, L1353](https://github.com/cjber/macro-assist-forever/blob/cfedfc6/UI/MacroWindow.lua#L1256)).
  [source]
- **Checks.** Diagnostic codes include `unknown-command`, `unknown-condition`,
  `condition-missing-parameter`, `condition-unexpected-parameter`, `conditions-ignored`, `unreachable-clause`,
  `too-long`, `unknown-spell`, `unknown-rank` and `never-on-forever`. The last one marks conditions MAF believes
  can't be true on Forever's content (`forever = false` in
  [Data/Conditions.lua](https://github.com/cjber/macro-assist-forever/blob/cfedfc6/Data/Conditions.lua#L240-L330),
  for example `advflyable`, `vehicleui`, `spec`, `petbattle`, `house`, `extrabar`). Its own header says these are
  all `verified = false`. [source]
- **Complaints.** These come from closed issues, all fixed:
  - highlight hiding text (#242);
  - the mono font having no CJK or Hangul glyphs (#193);
  - long pasted lines running past the edge and leaving the gutter (#171);
  - several taint reports (#306, #309, #330, #331) from touching Blizzard UI (gamepad, icon data provider).

  [issue]

## 2. Macro Toolkit (MTK)

Source: [NumyAddon/MacroToolkit @ 9d5a54e](https://github.com/NumyAddon/MacroToolkit/tree/9d5a54e) ·
[CurseForge](https://www.curseforge.com/wow/addons/macro-toolkit) (GPLv2, 3.25 M downloads, Retail and Forever
listed). The TOC lists `16001` and `@toc-version-forever@`.

- **Data structure.** No AST. `MT:ParseMacro(line)`
  ([parser.lua L720](https://github.com/NumyAddon/MacroToolkit/blob/9d5a54e/MacroToolkit/modules/parser.lua#L720))
  returns the coloured line, an error list, the command word and the first parameter. Internally it builds a
  flat `parsed_text` list of `{t = text, c = colour, s = start}` and sorts it by start. [source]
- **Parsing.** It splits the line with `strsplit(";")` and finds condition groups with the greedy pattern
  `%[.*%]`, then `%[(.-)%]`. Each piece's **position is found again with `string.find(macrotext, escape(piece), lastPos)`**,
  which can land on the wrong copy of repeated text. Conditions are split on `,`, arguments on `/`, and `no` is
  stripped. Validation is by "condition type":
  numeric, alphanumeric, mod keys, and so on (`validateCondition`). Users have reported both too strict and
  too loose results:
  - #78: `channeling:Shifting Power` is rejected because the argument has a space;
  - #63: `/castsequence` with `known:` gives false "known spell mismatch" warnings;
  - #67: Chinese spell names in `known:` mis-highlight;
  - #82: `overridebar` has its argument type wrong.

  `/castsequence` goes through `parseSequence` (L309), which matches `reset%s*=%s*` leniently (the client
  doesn't). Lines starting with `//` are MTK's own comment convention. Unmatched brackets are found by **counting**
  `[`/`]`/`(`/`)`/`{`/`}`/`"` across the whole line, not by structure. [source] [issue]
- **Explaining.** None. It offers "did you mean" via Damerau–Levenshtein (L130–170) and a condition builder
  dialog. [source]
- **Colouring.** It uses two stacked EditBoxes
  ([mainframe.lua L326–405](https://github.com/NumyAddon/MacroToolkit/blob/9d5a54e/MacroToolkit/modules/mainframe.lua#L326-L405)).
  The real `MacroToolkitText` sits on top with its FontString at alpha 0.4. Behind it, `MacroToolkitFauxText`
  is a second EditBox fed `SetText(FormatMacro(text))` on every user keystroke, and the two scrollbars are synced
  by hand. Codes never enter the real text. `MT:Decolourise` (L487) strips `|cffXXXXXX` and `|r`, which would
  also eat any the user typed. The maintainer calls this approach "one massive hack": the two boxes don't wrap at
  the same point, so long unbroken runs make the colours overlap the next line
  ([#51](https://github.com/NumyAddon/MacroToolkit/issues/51)). [source] [issue]
- **Length bugs.** `UpdateCharLimit`
  ([MacroToolkit.lua L682](https://github.com/NumyAddon/MacroToolkit/blob/9d5a54e/MacroToolkit/MacroToolkit.lua#L682))
  counts with `strlenutf8` but truncates with byte `string.sub(dct, 1, 255)`. `FormatMacro` (L485) checks
  `macrotext:len() > 255` in bytes and trims its output with `strlenutf8(mout) - 1` as a byte index. Both mix up
  bytes and characters. [source]
- **Shorten.** `MT:ShortenMacro` (L522) runs dozens of regex rewrites:
  - `target=` → `@`, `modifier` → `mod`, `stance` → `form`;
  - it collapses `[mod:ctrl,mod:alt]` → `[mod:ctrlalt]`;
  - it strips all whitespace inside `[...]`, which breaks `channeling:Shifting Power` (#78);
  - it drops `exists` next to `help`/`harm`.

  This is lossy by design. [source] [issue]
- **Saving and combat.** `MT:SaveMacro` (L1084) shows a popup and returns if `InCombatLockdown()`, then calls
  `EditMacro`. There's no queue. [source]
- **Extended macros are dead.** A comment at L23 says extended macros (secure-button `macrotext` beyond 255)
  "will no longer work beyond the 255 character limit", and the feature only works on Cata 4.4.0. The CurseForge
  page agrees: "It's no longer possible to 'extend' macros beyond the 255 character limit." This bears on the
  "Longer macros" milestone in `CLAUDE.md`. [source] [doc]
- **`#showtooltip` mock.** [showtooltipMock.lua](https://github.com/NumyAddon/MacroToolkit/blob/9d5a54e/MacroToolkit/modules/showtooltipMock.lua)
  resolves line 2 with `SecureCmdOptionParse` on a 0.2 s throttle and calls `SetMacroSpell`, so a stub macro shows
  the right icon. [source]

## 3. GSE (GnomeSequencer-Enhanced / "Advanced Macro Compiler")

Source: [TimothyLuke/GSE-Advanced-Macro-Compiler @ f33253c](https://github.com/TimothyLuke/GSE-Advanced-Macro-Compiler/tree/f33253c).
Licence: "All Rights Reserved"
([LICENSE](https://github.com/TimothyLuke/GSE-Advanced-Macro-Compiler/blob/f33253c/LICENSE)). The TOC
lists `11509, 16001, 20506, 50504, 120105, 120107`. Very active: issue numbers are past 2200, and there are many
busted specs in `spec/`, including `forevercontexts_spec.lua`.

- **Data structure.** A sequence is `{MetaData, Versions[]}`. Each version has `Actions`, a **tree** of typed
  nodes (`Action`, `Loop`, `If`, `Repeat`, `Pause`, `Embed`;
  [Statics.lua L598](https://github.com/TimothyLuke/GSE-Advanced-Macro-Compiler/blob/f33253c/GSE/API/Statics.lua#L598)).
  An `Action` holds raw macro text in `macro` (for example `{Type = "Action", macro = "/cast Fireball"}`).
  Macro text stays opaque in storage. [source]
- **Parsing.** `translateStringUncached`
  ([translator.lua L186](https://github.com/TimothyLuke/GSE-Advanced-Macro-Compiler/blob/f33253c/GSE/API/translator.lua#L186))
  splits into lines, then `gmatch("/(%w+)%s+([^\n]+)")`, and branches on `use`, `castsequence`, `click` and a
  `CastCmds` set. `GetConditionalsFromString` (L464) takes the **first `[` to the last `]`** as one "mods"
  blob. `reset=` is found with a plain `find`. A `--` anywhere marks the line as a comment. `;` and `,` are
  split with `GSE.split`. Output is **normalised** (`%s+` → single space, trailing `, ` removed, `, ;` → `; `),
  and spell names are translated to and from **spell IDs** for locale-independent storage. Comments in the
  editor code record the cost:
  - live re-translation wasn't idempotent (a trailing comma grew into `Spell, , , ,`);
  - #2209: recompiling while a spell is overridden wrote the override's name (`Eviscerate` → `Coup de Grace`),
    so steps did nothing for the whole next fight;
  - #2211: unknown names were coloured as known.

  [source] [issue]
- **`#showtooltip`.** A comment at
  [StringFunctions.lua ~L112](https://github.com/TimothyLuke/GSE-Advanced-Macro-Compiler/blob/f33253c/GSE/API/StringFunctions.lua#L112)
  says `#showtooltip`/`#show` **do nothing in secure-button `macrotext`**. GSE strips the directive and promotes
  its argument to the block icon. [source]
- **Colouring.** Colour codes are written **inline into the same EditBox** by the translator. A long comment at
  [Editor.lua L989–1040](https://github.com/TimothyLuke/GSE-Advanced-Macro-Compiler/blob/f33253c/GSE_GUI/Editor.lua#L989-L1040)
  calls it an "8-year cursor-snap-back fix": four whole-text cursor heuristics failed before a **per-line**
  mapping (line index, visible offset in the line, at-end-of-line) worked. `RefreshMacroEditorColoredText`
  (≈L1160–1230):
  - skips the live repaint unless the visible characters are unchanged;
  - waits while the text ends in whitespace;
  - restores the caret **synchronously** right after `SetText` to avoid a visible jump;
  - notes that WoW treats `SetCursorPosition(len)` as "before the last byte" when the text ends in `|r`, so it
    overshoots by 2.

  `DecodeMacroEditorText`
  ([StringFunctions.lua L52–92](https://github.com/TimothyLuke/GSE-Advanced-Macro-Compiler/blob/f33253c/GSE/API/StringFunctions.lua#L52-L92))
  strips single and doubled codes and even repairs `|cast` → `/cast`, which points to past escape corruption.
  Lua variable boxes use an embedded FAIAP rev 22
  ([GSE_Utils/Indent.lua](https://github.com/TimothyLuke/GSE-Advanced-Macro-Compiler/blob/f33253c/GSE_Utils/Indent.lua)).
  [source]
- **Length.** Characters are counted with `strlenutf8`, and `--` lines are excluded (StringFunctions L98–111).
  Every block's 255 is checked on the **compiled** text, not the display text (Editor ≈L8339). [source]
- **Saving and combat.** `GSE.OOCQueue` is an array of typed records (`{action = "Save"|"Replace"|"updatemacro"|…}`).
  A `C_Timer.NewTicker` drains it every `OOCQueueDelay` (7 s), and items that can't run yet are re-queued
  ([Events.lua L3532–3600](https://github.com/TimothyLuke/GSE-Advanced-Macro-Compiler/blob/f33253c/GSE/API/Events.lua#L3532-L3600)).
  The queue is swapped atomically and work waits while a boss encounter is in progress. Because the ticker
  drains the queue rather than an event, recompiles landed on idle frames and caused 0.5–0.6 s hitches on every
  out-of-combat target change ([#2101](https://github.com/TimothyLuke/GSE-Advanced-Macro-Compiler/issues/2101)).
  [source] [issue]
- **`StripControlandExtendedCodes`** (StringFunctions L379) keeps only bytes 32–126 plus `\n`. This **deletes
  every non-ASCII spell name** (`Gebrüll`, `圣洁鸣钟`) when used on import. [source]

## 4. ForAllIndentsAndPurposes (FAIAP, `IndentationLib`)

Source: [krka/ForAllIndentsAndPurposes @ d36c45b](https://github.com/krka/ForAllIndentsAndPurposes/blob/d36c45b/indent.lua)
(rev 22, TOC `20003`, last push 2020-02-27). Still in use: WeakAuras ships rev 23
([WeakAurasOptions/ForAllIndentsAndPurposes.lua](https://github.com/WeakAuras/WeakAuras2/blob/3692082/WeakAurasOptions/ForAllIndentsAndPurposes.lua),
which only adds a guard and bumps the revision), and GSE ships rev 22. **No licence** in the repo or file
header. Inclusion in GPLv2 WeakAuras doesn't grant us anything, so treat it as all rights reserved.

It is a **Lua** tokenizer, indenter and colouriser, not a macro parser. It is still the canonical in-game
EditBox highlighter, and its WoW glue is the part worth learning from:

- **Inline codes plus escaping.** `encode` doubles every `|` and `decode` strips codes and un-doubles. `enable`
  **replaces the EditBox's `GetText`/`SetText`**, so callers always see plain text, and caches the decoded
  string ([L952–965, L1139–1155](https://github.com/krka/ForAllIndentsAndPurposes/blob/d36c45b/indent.lua#L952)).
  [source]
- **Letter limits.** `enable` calls `SetMaxBytes(0)` and `SetMaxLetters(0)` because colour codes count toward
  the box's limits (L1185). The changelog lists "MaxLetters and MaxBytes causing text disappearing" as a fixed
  bug. The caller then has to enforce any limit on the decoded text. [source]
- **Cursor mapping, two tricks:**
  - (1) `stripWowColorsWithPos` (L967) inserts a sentinel byte `\2` at the caret, strips the codes, then finds
    the sentinel again. That is an exact offset map with no arithmetic.
  - (2) `colorCodeCode` (L556) keeps a running output length while emitting tokens and records the new caret
    when the input position passes the old one.

  The old `getCaretPos`/`setCaretPos` hacks (L862–893: insert a char, `HighlightText`, `Insert("\0")`) predate
  `Get/SetCursorPosition`, which the Forever 1.60.1 `SimpleEditBoxAPI` now provides. [source]
- **Performance.** `OnTextChanged` only marks the box dirty. An `OnUpdate` hook recolours after **0.2 s idle**,
  skips while `IsInIMECompositionMode()` is true (L1104–1137), and skips work when the text equals the cached
  string (L1017–1020). The `OnTextSet` script is unhooked around its own `SetText` (`critical_enter/leave`).
  [source]
- **Known hack.** `stripWowColors` special-cases `|r\n\n$` because a reindent moved the `|r` past newlines and
  then kept appending lines (L895–902, changelog rev 17 and 22). [source]

## 5. GRIP – Enhanced Macro Sequencer (GRIP-EMS)

[CurseForge](https://www.curseforge.com/wow/addons/grip-enhanced-macro-sequencer) · owner sirsataana
(JesperLive) · "Custom License", **no public source**. Plugin docs:
[JesperLive/GRIP-EMS-PluginAPI](https://github.com/JesperLive/GRIP-EMS-PluginAPI). The prose is all rights
reserved; only the example code is MIT. Retail 12.0.1–12.1.5 and Forever 1.60.1, v2.4.23 (2026-11-05).

- **Data structure.** [doc] A sequence has versions and an **authored action tree** (Loops, IF/Else nodes)
  that compiles to a flat array of macrotext strings. A pluggable "step function" (Sequential, Priority…)
  expands that array ([docs/api/data.md](https://github.com/JesperLive/GRIP-EMS-PluginAPI/blob/HEAD/docs/api/data.md)).
  Variables are `~name~` placeholders, substituted at compile time.
- **Parsing and highlighting.** Not documented. The page mentions:
  - Tab-completion of spell names from the spellbook;
  - per-step spellbook validation with yellow and red badges;
  - a 255-character counter per step;
  - "pasted plain `/cast` lines are parsed into steps".
- **Combat and security.** Keys are bound with override bindings. The plugin API is explicitly read-only for
  anything that changes which spell fires. Secret (12.0) values returned by plugins are rejected
  ([docs/concepts/security-model.md](https://github.com/JesperLive/GRIP-EMS-PluginAPI/blob/HEAD/docs/concepts/security-model.md)).
  `EnsureSequenceMacro` "guards in-combat". [doc]
- I couldn't read the source: CurseForge file downloads are blocked from this environment. Everything above is
  from the author's docs.

## 6. Clique

[CurseForge](https://www.curseforge.com/wow/addons/clique) (jnwhiteh, v5.1.6, 2026-11-27, Retail and Forever).
I read the source through an unofficial WowUp repackaging,
[hippuli/Clique](https://github.com/hippuli/Clique), whose LICENSE says "proprietary… provided for viewing and
reference purposes only". I read it for patterns only.

- **Data structure.** A binding is a flat record:
  `{key, type = "spell"|"macro"|"target"|"menu", spell?, macrotext?, unit?, sets = {...}}`
  ([core/bindings.lua L55–70](https://github.com/hippuli/Clique/blob/main/core/bindings.lua#L55-L70)).
  Macro text is opaque: no parsing, validation or colouring. The custom-macro page is a plain ScrollingEditBox
  with help text ([config/EditMacroPage.lua](https://github.com/hippuli/Clique/blob/main/config/EditMacroPage.lua)).
  [source]
- **Combat.** Every attribute change goes through one message handler. If `InCombatLockdown()`, it calls
  `self:Defer("BINDINGS_CHANGED")` and returns (bindings.lua L101–105). `Defer` queues a string or function and
  runs the queue on `PLAYER_REGEN_ENABLED`
  ([AddonCore.lua L484–498](https://github.com/hippuli/Clique/blob/main/AddonCore.lua#L484-L498)). Separate
  frame register and unregister queues are also drained on leaving combat (`core.lua L329–356`). The store page
  says outright that changes can't be made in combat. [source] [doc]

## 7. Not studied in depth

- **Mega Macro** (forks such as [paulbuechner/mega-macro](https://github.com/paulbuechner/mega-macro), last push
  2024, no licence): not maintained for 12.x.
- **MacroBank, "Better Macro UIs"**: I found no public source with a parser or highlighter. Skipped.

---

## Patterns worth adopting

1. **A lossless lexer with byte spans**, feeding a syntax-only parser that never throws and returns diagnostics
   as data (MAF). We already decided the lexer half in #6. The parser should keep the same contract.
2. **Spans on sub-parts, not just nodes** (MAF): condition name, colon, each `/` alternative, unit, bang,
   `reset=` and its value, the action name without `!`/rank. Colouring, squiggles, quick-fixes and node↔text
   selection all read these spans instead of searching the text again (MTK's `string.find` approach is fragile).
3. **Highlighting as a pure function** from spans to colour runs, with `|` doubled when building the display
   string (MAF `Highlight.lua`). It belongs in `Macro/` or a pure CodeView helper and can be tested with busted.
4. **Overlay rendering**: plain text in the EditBox, colours on top (MAF, and MTK in a cruder form). Colour codes
   then never count toward letters, never need stripping on read, never move the caret, and never corrupt `|`.
   MAF's extra steps make it reliable:
   - its own row layout measured with a hidden FontString;
   - one FontString per visual row;
   - a custom caret;
   - a translucent selection.
5. **Pass the evaluator in** for any "what fires now" preview (MAF `Now.lua`). The pure code decides *whether*
   a line is safe to evaluate. The UI supplies `SecureCmdOptionParse`.
6. **A canonical clause key** (sorted conditions, sorted alternatives, aliases normalised) for "this clause can
   never run" and duplicate detection (MAF `ClauseKey` plus `unreachable-clause`).
7. **Diagnostics with codes and optional fixes**, shown under the caret or on hover, with Tab to apply (MAF).
8. **"Did you mean"** with Damerau–Levenshtein against the known conditionals and commands (MTK).
9. **A deferred-apply queue on `PLAYER_REGEN_ENABLED`**, driven by the event (Clique `Defer`). Swap the queue
   atomically before draining and re-check `InCombatLockdown()` per item (GSE).
10. **Read slot caps from `Constants.MacroConsts.MAX_*`** (MAF, MTK). The old globals are gone on this build.
11. **Don't cap the editor with `SetMaxLetters`.** Load over-long text whole, report it, and block only at save
    (MAF).
12. **Skip work during IME composition** (`IsInIMECompositionMode`, present in the Forever 1.60.1 EditBox API)
    and when the text hasn't changed (FAIAP).
13. **Offline tests with a mocked client** (GSE `spec/wowmock`, MAF `tools/forever_sim`). This confirms our
    `Macro/` purity rule is the norm among maintained add-ons.

## Pitfalls to avoid

1. **Inline colour codes in the editable box** (GSE, FAIAP):
   - they force cursor remapping (GSE needed eight years and four failed attempts);
   - the `|r`-at-end caret quirk;
   - `||` escaping bugs (GSE repairs `|cast`);
   - the letter limit must be disabled;
   - stripping deletes user-typed codes.
2. **Two independently wrapped boxes** (MTK). The wrap points drift and colours overlap the next line (#51).
   If we overlay, we own the line layout.
3. **Transforming the text in the live path.** GSE's normalising translator wasn't idempotent (`, , ,` growth),
   so it had to be gated to "visible text unchanged". The Code view should only *paint*. Rewrites (shorten,
   alias canonicalisation) are explicit user actions with a preview.
4. **Resolving names to IDs and writing them back.** GSE #2209 (override names) and #2211 (unknown shown as
   known) both came from round-tripping through IDs. This confirms our rule: store the literal name, and use
   lookups only for icons and warnings.
5. **Mixing bytes and characters.** MTK counts with `strlenutf8` and truncates with `string.sub`. GSE's import
   strips all non-ASCII. Our spans are bytes and our counter uses `Utf8.lua`. Never feed one into the other.
6. **Regex-based "shorten"** that silently changes meaning: MTK strips spaces in `channeling:Shifting Power`
   (#78) and merges `mod:` lists. Any shortening must work on the AST and keep the meaning.
7. **Hard-coded argument types** that are too strict (MTK rejects spaces, apostrophes and CJK in `channeling:`
   and `known:`; #78, #67). Unknown argument values should warn, not error.
8. **Flattening the macro's priority order for an explanation.** MAF's Click/Shift/Ctrl/Alt rows hide
   first-match order. Our explanation must follow clause order, and every "case" view must be derived by
   evaluating clauses in order.
9. **Silently skipping things the explainer doesn't understand** (MAF). Say "unknown condition `X`: the game
   treats it as always true" instead (in-game run 1).
10. **Treating `[mouseover]` as a target** (MAF's phrase table). Run 2 showed it is an unknown conditional. Only
    `@`/`target=` overrides the unit.
11. **`#showtooltip` parsed as one clause** (MAF). It takes the full options syntax with `;`.
12. **Case-insensitive `reset=`** (MAF), lenient `reset%s*=` (MTK) and `/ cast` accepted as a command (MAF).
    Each of these makes the explanation disagree with the client.
13. **Polling queues** (GSE's 7 s ticker caused hitches, #2101). Drain on `PLAYER_REGEN_ENABLED` instead.
14. **Calling `SecureCmdOptionParse` on unvalidated text.** Per MAF it prints errors to chat. Never on half-typed
    input.
15. **Touching Blizzard frames** (MAF #306/#330/#331, GSE #2222): taint shows up as `ADDON_ACTION_FORBIDDEN`
    blamed on us. Keep our window self-contained.

## Implications for the AST shape (#7) and Code view

### AST (#7)

1. **Every node and sub-part carries byte spans `s`/`e`** (1-based, inclusive, the same convention as tokens),
   plus the index range of the tokens it covers.
   - **Command**: word span, `cmd`, mode.
   - **Clause**: span, `;` span.
   - **Condition group**: `[` and `]` spans, `closed`.
   - **Condition**: name span, `no` flag with its span, colon span, `args[]` each with a span.
   - **Target override**: form `@` or `target=`, unit span.
   - **Action**: `!` span, name span, optional rank span.
   - **Sequence**: `reset` key and value spans, steps with spans.

   The Code view, squiggles and node↔text sync read only these spans and never search the text again.
2. **Keep Condition groups as separate nodes** (OR), each with its own conditions and `targets[]`. Don't hoist
   conditions to the clause, as MAF's `clause.conditions` does. Record every Target override in source order and
   expose `effectiveTarget` as the last one (in-game run 2: the last one wins).
3. **The Action is structured but literal:** `{text, name, bang, rank?, kind}` where `kind` ∈
   `spell|item|slot|itemId|empty|unknown`. `name` is the exact substring with no case folding or alias
   resolution. Names resolve to IDs only through injected lookups, into a side table such as
   `resolved[actionNode] = {id, known}`. Resolved names never go back into the AST or the text (GSE #2209).
4. **Line kinds mirror the lexer:** `command | meta | chat | raw | empty`. **Meta lines with an `options`-mode
   command (`#showtooltip`, `#show`) get full clauses**, with `;` splitting (unlike MAF). `raw` commands
   (`/run`) hold one opaque node. Never split them on `;` or `,` (MAF does).
5. **Mark dead and ignored text explicitly instead of dropping it.**
   - `ignoredText` for text before a group (`a [nocombat] b`).
   - `strayBracket` inside an action.
   - `unclosed` on a group, plus `command.inert = true`, because an unclosed `[` makes the whole command
     return nothing (run 1).

   The explainer can then say "this line never does anything" rather than leave it out.
6. **Conditions record `known`** (looked up in `Conditionals.lua` by the Parser or Validator, not the Lexer) and
   the canonical name after alias folding (`modifier` → `mod`, `stance` → `form`), while keeping the typed text.
   Unknown conditions stay in the tree with `known = false`, and the explainer phrases them as "always true".
   A negated unknown one is "always false".
7. **Leave derived facts to a Validator or Analysis pass, not the Parser:** `unconditional`, the canonical
   clause key, `unreachable`, `conditionsIgnored` (commands that ignore options),
   `alwaysTrue`/`neverTrue` on Forever. This keeps the Parser purely syntactic, as MAF's is, and lets the
   Validator use `Conditionals.lua` and the in-game facts.
8. **Diagnostics are data** `{s, e, severity, code, args, fix?}`, and `fix` is a text edit
   `{s, e, replacement}`. Messages are built from `code` and `args` through `L[]` by the Explainer or UI, so
   `Macro/` stays locale-free (MAF bakes English in).
9. **Explanation follows priority order.** The Explainer walks clauses in order, and within a clause it walks
   groups in order: the first matching group supplies the target. Any "per modifier" or "case" summary (a nice
   MAF idea) must come from evaluating the ordered clauses with an injected evaluator, never from sorting
   clauses into buckets.
10. **Expose a pure `isSafeToEvaluate(line)`** (every condition known and well-formed, no unclosed group) so a
    later out-of-combat "what fires now" preview can pass `SecureCmdOptionParse` in from the UI (MAF `Now.lua`
    pattern). This is display only. It never chooses a spell to cast, which keeps us within the Midnight rules.

### Code view

11. **Use the overlay design, not inline codes.**
    - The EditBox holds plain text with text alpha 0 and `SetCountInvisibleLetters(true)`, and no `SetMaxLetters`.
    - Coloured FontStrings are drawn per visual row from our own wrap layout, measured with a hidden FontString
      at the box width.
    - We draw our own caret (`OnCursorChanged` gives the rect).
    - The selection colour is translucent.

    The result: no cursor mapping, no stripping on read, `|` handled only in the display copy, and the 255
    counter runs on `GetText()` directly.
12. **Repaint synchronously on `OnTextChanged`.** 255 characters is cheap. Skip while
    `IsInIMECompositionMode()` and when the text hasn't changed. Painting never alters the text: shortening and
    canonicalising are explicit commands that show a diff.
13. **Node↔text sync uses the AST spans.** Selecting a node highlights `s..e` on the overlay. A caret move maps
    `GetCursorPosition()` (a 0-based byte offset) to the smallest node containing it. **Check in game that
    `GetCursorPosition` is a byte offset on multi-byte text**, because MAF and FAIAP both assume it is.
14. **Bundle a monospace font with a CJK and Hangul fallback** (MAF #193). Check its licence: MAF uses JetBrains
    Mono under OFL, per its `THIRD_PARTY.md`.
15. **If inline codes are ever needed** (a read-only tooltip, or a colour preview in the macro list), use FAIAP's
    sentinel-byte trick for offset mapping and GSE's per-line rule, and never feed display text back into a
    parser.

## Side findings for other tickets

- **"Longer macros" milestone.** MTK's code and store page, and GSE's per-block 255 checks, say secure-button
  `macrotext` over 255 no longer works on retail-family clients. Add this to the #5 in-game test list before
  building on it. Change `CLAUDE.md` only if the test confirms it.
- **`#showtooltip` and `#show` are ignored in secure `macrotext`** (GSE comment). Relevant if we ever compile
  to a secure button.
- **`SecureCmdOptionParse` reportedly prints an error to chat on unknown or half-typed conditions** (MAF
  comment). Unverified. Add to #5.
- **MAF marks `advflyable`, `vehicleui`, `unithasvehicleui`, `canexitvehicle`, `spec`, `pvpcombat`,
  `petbattle`, `house` and `extrabar` as never true on Forever**, but unverified by its own admission. This
  overlaps the open questions in `conditionals-12x.md`.
- **Competition.** MAF already covers highlighting, checks, a per-modifier explanation and Shorten on Forever.
  Our differentiator is the graph and a priority-faithful explanation.

## Uncertainty

- GRIP's parser and editor weren't read (no public source, and the download was blocked). Everything about GRIP
  is [doc].
- Clique was read from an unofficial repackaging. Its contents may lag the official zip.
- FAIAP's licence is unknown. No LICENSE was found in the repo or the file header, and the WowAce page returned 404.
- "MTK is GPLv2" comes from the CurseForge sidebar. The repo has no LICENSE file.
- The overlay approach's cost on Forever (FontString count for 255 characters, scroll performance) is inferred
  from MAF's design, not measured.
