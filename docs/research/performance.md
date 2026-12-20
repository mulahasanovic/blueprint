# Memory and CPU: where the add-on can use less

Research and benchmarks: where can Blueprint Macro use less memory and processor time? The ideas to check
were: load only the player's class spells, load other icons only when they're looked for, and unload what
hasn't been used for 30 seconds to a few minutes.

Researched 2026-12-19, on `main` at `9912a2d`. Third-party code was read for the idea only; nothing was copied.

## Answer in brief

- **The add-on is small, and idle it does nothing.** About 0.9 MB of Lua after login, no `OnUpdate`, no
  ticker, and the window is only built on the first `/bpm`. One typed letter costs about 0.5 to 0.8 ms of
  our own Lua on the test PC. A frame at 60 fps is 16.7 ms.
- **Four changes are worth making** (54 changed lines together; all 1112 specs and luacheck pass on the trial copy):
  1. Read the spellbook once, until the game says it changed. Today it's read again at **every letter** while
     the macro has a name the game doesn't find, which includes every spell name you're halfway through.
  2. Ask the game for its icons once per opening of the picker. Today **every letter in the icon search**
     asks again: four calls, 27,714 icons, 2.3 MB of garbage.
  3. Let go of the icon list when the picker closes, and of the all-class names when the window closes:
     about 0.5 MB and 0.85 MB.
  4. Two small reuses while typing: 348 → 273 KB of garbage per letter.
- **The ideas:** "free what isn't used" is right, and closing is a better moment than a timer. "Only class
  spells" saves nothing at rest (the IDs of all classes are 12 KB; names load on first need) and would
  break "that's a Mage spell". Icons aren't pictures in our memory: the list holds numbers, and only the
  visible buttons have a texture.
- **Not worth it now:** splitting the add-on into a load-on-demand part (saves about 0.8 MB until the first
  `/bpm`), table pools, spreading work over frames, delaying the graph, calling `collectgarbage`.
- **Only the game can tell** what its own calls and the widgets cost. One debug case is proposed below.

## Result (#88)

The four changes are made. Measured again on the real code, still outside the game:

| | Before | After |
|---|---|---|
| Spellbook, per letter while a name is unknown | 110 game calls | 0, after reading it once |
| Opening the icon picker | 8 icon calls, 6.3 MB used | 4 calls, 4.0 MB |
| One letter in the icon search | 4 icon calls, 2.3 MB | 0 calls, 27 KB |
| Colours stripped per letter | 3 times | once |
| Freed when the picker closes | 0 | 517 KB |
| Freed when the window closes | 0 | 844 KB |

What the game's own calls cost is still open: the guided case `perf.cost` measures it. The benchmark scripts
(`bench/` below) aren't in the repo.

## Sources

| Ref | Source | Trust |
|---|---|---|
| [ui] | Blizzard UI source, Forever 1.60.1 (71542), Gethe/wow-ui-source @ `d3c9f5a263`. Paths are relative to `Interface/AddOns/` | Primary |
| [lua] | Lua 5.1 manual, §2.10, https://www.lua.org/manual/5.1/manual.html | Primary |
| [gems] | R. Ierusalimschy, *Lua Performance Tips*, https://www.lua.org/gems/sample.pdf | Primary (Lua's author) |
| [w-frame] [w-toc] [w-load] | warcraft.wiki.gg: `API_CreateFrame`, `TOC_format`, `API_C_AddOns.LoadAddOn` | Wiki |
| [w-mem] [w-metric] [w-call] | warcraft.wiki.gg: `API_GetAddOnMemoryUsage`, `API_C_AddOnProfiler.GetAddOnMetric`, `API_C_AddOnProfiler.MeasureCall` | Wiki |
| [wi-tex] | WoWInterface thread 53777 (June and July 2016), https://www.wowinterface.com/forums/archive/index.php/t-53777.html | Forum, old |
| [wi-gc] | WoWInterface thread (July 2019), https://wowinterface.com/forums/showthread.php?p=332781 | Forum |
| [wa] | WeakAuras/WeakAuras2 @ `d2100be83f` (GPL-2.0) | Primary |
| [gse] | TimothyLuke/GSE-Advanced-Macro-Compiler @ `bc5000b2f1` | Primary |
| [mtk] | NumyAddon/MacroToolkit @ `706a3e22eb` | Primary |
| [lmis] | Ketho/LargerMacroIconSelection @ `4f9e9f97dc` (GPL-3.0) | Primary |
| [att] | ATTWoWAddon/AllTheThings @ `c4f916e8b9` (MIT) | Primary |

## 1. What the techniques do

**Load on demand.** A folder with `## LoadOnDemand: 1` waits until `C_AddOns.LoadAddOn` is called ([w-toc],
[w-load]). Blizzard's own macro window works this way (`Blizzard_MacroUI/Blizzard_MacroUI.toc`, [ui]). So do
WeakAuras' options, templates and model paths, GSE's editor (`GSE_GUI`), and the icon names of MacroToolkit and
LargerMacroIconSelection ([wa], [gse], [mtk], [lmis]). The cost: a second folder, a way to share our private `ns`
(each add-on gets its own, so it needs a global or a frame field), and a decision about combat. WeakAuras won't
load its options in combat and waits until it ends (`WeakAuras/WeakAuras.lua` L145–168, [wa]); ours opens in combat.

**Unloading.** We found no way to unload an add-on: [ui]'s API documentation and the wiki list none. So its
code stays until `/reload`.

| What | Can it be freed? |
|---|---|
| Tables and strings | Yes, once nothing points to them |
| Emptying a big table | Not its size: free the table itself ([gems]) |
| Functions | Only when nothing points to them; ours hang on `ns` |
| Frames | No: "cannot be deleted or garbage collected" ([w-frame]). Reuse them, as our pools do |

**The garbage collector** works in small steps as memory is used, so creating less gives it less to do ([lua] §2.10).
A full `collectgarbage()` does all of it at once. Forum authors report jerky screens from it ([wi-gc]); we found no
measurement by Blizzard. Blizzard does call it once, right after freeing its icon list
(`Blizzard_FrameXMLBase/IconDataProvider.lua` L24–27, [ui]). For 0.5 MB we don't need to.

**Timers and weak tables.** None of the add-ons we read drops a cache on a timer that we could find. They free on an
event: Blizzard's icon provider when its last user closes, MacroToolkit's search results when its popup resets
([ui], [mtk]). Weak tables are widely used for data about frames or functions ([gse], [att]). Weak values are wrong
for a cache that should last: it can vanish at any collection. Our `Typos.lua` uses weak keys correctly: the letters
it keeps go when the names go.

**Reusing tables.** Reuse pays in hot loops, and closures made in a loop can be moved out ([gems]). `table.create`
exists on Forever (`Blizzard_SharedXML/BenchmarkUtil.lua`, [ui]). The Parser's tables are kept as the document, so
reusing them risks one macro's data showing up in the next.

**Spreading over frames** is for long work. WeakAuras walks all spell IDs in a background coroutine
(`WeakAurasOptions/Cache.lua` L81–133, [wa]), AllTheThings has a runner with a time budget per frame
(`lib/Runner.lua`, [att]), and MacroToolkit warms up its icon search step by step ([mtk]). Their data is far
larger: AllTheThings' `db/Standard` alone is 29 MB of source, `db/Camelot` 3.9 MB.

**Icons.** Our list and Blizzard's hold file IDs, which are numbers. Pictures belong to textures, and only the
visible buttons have one. In 2016, forum authors found that the client frees a texture when it's hidden and loads
it again when it's shown ([wi-tex]). We couldn't confirm that for today's client, nor find a source that says whether
textures count in `GetAddOnMemoryUsage`. Nothing here suggests that clearing them ourselves would help.

**The slow icon calls.** A comment in MacroToolkit says each call to `GetMacroIcons` / `GetMacroItemIcons` "takes
tens of ms and can't be split" (`modules/iconsearch.lua` L333–334, [mtk]). Ours makes all four calls for each
letter typed in the icon search. That's their measurement, not ours; the debug case checks it.

**Measuring.** `GetAddOnMemoryUsage` returns what `UpdateAddOnMemoryUsage` last counted ([w-mem]).
`C_AddOnProfiler.GetAddOnMetric` gives times per frame, but leaves out mouse scripts such as `OnClick` ([w-metric]).
`C_AddOnProfiler.MeasureCall` gives the milliseconds **and the bytes** of one call, and is documented for Forever
(`AddOnProfilerDocumentation.lua`, [ui]; [w-call]).

Not checked: LibSharedMedia (its source couldn't be fetched).

## 2. Benchmarks

Stock Lua 5.1.5 (64-bit) in Docker, with a fake game: 652 class spells, a spellbook of 110, 27,714 icons (the number
measured in game, `icon-keywords.md`). Memory figures repeat closely between runs; times vary by about 20%. The
game's own calls are free here, so real times are higher. Scripts: `bench/scripts/`, run with
`bench/run.sh base|new <script>`.

### Idle: the window never opened

| | KB |
|---|---|
| All 58 files | **923** (the first estimate was 830) |
| `Locales/enUS` | 102 |
| `UI/MainFrame` | 89 |
| `Macro/Commands` | 62 |
| `UI/EditPanel/Content` | 53 |
| `Macro/Validator` | 49 |
| `Core/ClassSpells` (IDs of all classes) | 12 |
| `Debug/`, dev builds only | about 210 more |

So a dev build shows about 1.1 MB in game where a release shows less. At rest there are only a few events, and
`UPDATE_MACROS` returns at once while the window is closed.

### Caches

| | Kept | Used while making it | Time |
|---|---|---|---|
| Names of all classes (first unknown name) | 452 KB | 1.0 MB | 6 ms |
| Their letters, after the first typo | 432 KB more | 0.4 MB | 4 ms |
| Icon list | 512 KB | 2.3 MB | 6.5 ms + the game's calls |

The first estimates were 300 KB for the names and 500 KB for 20,000 icons. The first one missed the letters.

### One letter

| Stage | Small (16) | Typical (133) | Long (255) |
|---|---|---|---|
| Parse (lexing included) | 6 KB | 54 KB | 87 KB |
| Validate | 3 | 13 | 19 |
| Explain | 6 | 57 | 97 |
| Colours (spans, display) | 1 | 17 | 27 |
| Strip colours, each time | 2 | 21 | 21 |
| Explanation rows | 1 | 5 | 6 |
| Graph build | 6 | 50 | 66 |
| Layout (plan, "+" buttons, place) | 7 | 30 | 30 |
| Block texts, places to drag to | 7 | 61 | 63 |
| **Sum, strip counted once** | **38 KB, 0.05 ms** | **307 KB, 0.5 ms** | **416 KB, 0.8 ms** |
| A name the game doesn't find | +130 | +130 | +130 |

In the real window, colours are stripped **three** times per letter, so a typical letter is about 348 KB, or about
480 KB with an unfinished spell name. The first estimate of 116 KB covered only parse, validate and explain.
A typo never seen before adds about 1.2 ms once, a second after typing stops.

## 3. Worth doing

All measured on a trial copy (`bench/new`, made by `bench/scripts/patch.py`).

| Change | Before | After | Risk |
|---|---|---|---|
| **1. Keep the spellbook** until `SPELLS_CHANGED`, `PLAYER_SPECIALIZATION_CHANGED` or `LEARNED_SPELL_IN_SKILL_LINE` (Blizzard's spellbook listens to all three) | 110 game calls, 132 KB per letter with an unknown name | 0 calls, 3.5 KB | Low to medium. A missed event leaves an old list until the next one. A list with secret values in it must not be kept (the trial doesn't) |
| **2. One icon list per filter** while the picker is open; a search only filters it | 4 icon calls, 2.3 MB per letter | 0 calls, about 25 KB | Low |
| **3a. Free the icon list** when the picker closes | 512 KB kept | 0 | Low: made again on opening, as today |
| **3b. Free the all-class names** when the window closes | 844 KB kept | 0 | Low: about 6 ms once, at the next unknown name |
| **4. Reuse within a letter:** strip the same text once; one set of phrases per check instead of one per block | 348 KB (typical) | 273 KB | Low |

- Opening the picker made the list twice on the fake screen (8 calls), because clearing the search box also fills
  it. Change 2 makes that 4. Whether the real client does this too depends on when it reports the cleared text.
- 4 hardly changes the time (within the noise). It's worth it because it's a few lines.
- 3 needs no timer. Closing is a clear moment, and rebuilding takes less than a frame. A 30-second timer would
  only save that rebuild for someone who reopens quickly.
- Each change needs a spec. The existing ones only show that nothing broke.

## 4. Leave alone

| Idea | Why |
|---|---|
| Only the player's class spells | Saves at most about 11 KB idle. The names already wait for the first unknown name. It would lose "that's a spell of another class" and cross-class typo suggestions (#64) |
| A load-on-demand part | Saves about 800 of 923 KB, only for a session that never opens the window. Costs a second folder, a shared `ns`, and a new combat case. **Do use it if the icon names ship** (1.2 MB, `icon-keywords.md`) |
| Smaller command tables | 62 → 42 KB. Not worth less readable code |
| Not keeping a typo's letters | Saves 432 KB while open, but each new typo takes 5 ms instead of 1. Closing frees them anyway |
| Table pools in Macro/ | A risk of stale data, for a cost of under 1 ms per letter |
| Drawing the graph after a pause, or over frames | Our part is about 0.2 ms. Reconsider only if the game shows more than about 5 ms per letter |
| `collectgarbage` | Lua does it in steps by itself |
| Clearing icon textures | No evidence that it helps |

For later: when more languages come, give each file `[AllowLoadTextLocale xxXX]` in the TOC, as AllTheThings and
MacroToolkit do ([att], [mtk]). Each language would otherwise cost every player about 100 KB.

## 5. What only the game can tell

- How long `GetSpellBookItemInfo` × the whole book, and the four icon calls, really take.
- What the widgets cost per letter (text measuring, wires, moving blocks). Probably more than our Lua; not measured.
- The real total, and whether the fixed 3 events cover levelling up, a new rank and a changed specialization.

Proposed case for `Debug/Cases.lua` (full code: `bench/perf-case.lua`; it ran on the fake game, not in WoW):

> `perf.cost`, guided. Steps: `/reload`, open the window, type `/cast [help] Flash Haal; Smite` letter by letter,
> wait two seconds, open the icon picker, search for fire, close the picker, click Run out of combat.

It reports our memory after a full collection, our slowest frame and the number of frames over 5 and 10 ms, and
uses `MeasureCall` for the names (first and again), the spellbook, one letter with and without an unknown name, each
icon call, and the icon list. Run it before and after the changes. The documentation and the wiki disagree on whether
the slowest frame is counted from start-up or from `/reload`, so compare the counts with a run right after `/reload`.

After change 1, also check by hand: learn a spell or change specialization with the window open, then type it.

### Measured in game (2026-12-20)

A priest on build 71542, `next` at e1ce5ad, with the case `perf.cost`, after the window had been used:

| What | Time | New memory |
|---|---|---|
| Our memory, window open | | 2.8 MB in all |
| Spellbook, first time / kept | 0.94 ms / 0 | 173 KB / 0 |
| Names of all classes, first time / kept | 7.2 ms / 0 | 904 KB / 0 |
| One letter, without the window | 0.4 ms | 132 KB |
| One letter with an unknown name | 1.7 ms | 273 KB |
| The whole icon list, once per opening | 47 ms | 5.2 MB |
| of that, the game's own four calls | 42 ms | 0.8 MB |

The game reported 0.6 ms for our slowest frame and none over 5 ms. The icon list takes about three frames, once, when
the icon window opens; nearly all of it is the game's own call for item icons (38 ms), which can't be split.
