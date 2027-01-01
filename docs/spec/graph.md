# Graph model (Model/Graph.lua)

Built in [#56](https://github.com/mulahasanovic/blueprint/issues/56) from the decisions on the M4 map
([#53](https://github.com/mulahasanovic/blueprint/issues/53)). Terms follow `CONTEXT.md`.

The graph is a **decision ladder**: the game tries a Command's options from top to bottom and stops at
the first match. The model says which blocks and wires there are. It holds no positions (see
[Layout](#layout-modellayoutlua)) and no frames. It is rebuilt from the text after every change and never saved.

Wording comes from the Explainer (`Explainer.phrases`), so both panes say the same. Facts such as
"never runs" come from `report.analysis`. The model works out neither itself.

## API

```lua
local graph = ns.Model.Graph.build(result, report, explanation, L)
-- graph.labels[i] = { node, lines = { segments, ... } }    -- #showtooltip and #show
-- graph.groups[i] = { node, blocks = { ... }, wires = { ... } }   -- one per Line, in order
```

`node` is always a path id, for linking with the code and the explanation. Segments are the
Explainer's (`{ kind, text, node? }`). Empty Lines have no group.

## Blocks

In reading order. Every block has `key` (unique in the graph), `node` and `kind`.

| `kind` | What | Fields |
|---|---|---|
| `command` | The start of a Command, `/cast` | `segments` |
| `check` | One Condition group, or "Otherwise" for a Clause without one | `target?` (`{ node, segments }`, "On your focus"), `items` (`{ node, segments }`, all must be true), `always?` |
| `action` | What a Clause does | `segments`, `icon?`, `side?`, `unknown?`, `ignored?` |
| `sequence` | A `/castsequence` or `/castrandom` | `segments` (heading), `steps`, `reset?`, `ignored?` |
| `note` | A Line with one meaning as a whole: chat, `/run`, unknown or broken commands, `#` notes | `segments` |

- **Steps** are `{ segments, count, nodes, text, icon?, side?, unknown? }`. Equal neighbours are one step with
  a `count`, and `nodes` keeps each one's id.
- **`always`** checks say "Always" when first and "Otherwise" later. A first bracket with only a Target
  override has no items: its target says enough.
- A Command's only option has no check when there is nothing to decide: no Condition group, or one
  without conditions (unless it says who the spell is cast on). The command leads straight to its action.
- **`target`** is set when the action is cast *on* it. When the action's own words name the unit
  (`/target [@focus]`) or aren't aimed (`/stopmacro [@focus,dead]`), the conditions name it instead.
- Brackets of one Clause share its action block. If the action's words name the unit and the brackets'
  targets differ, each target gets its own.
- **`ignored`** holds the Ignored text of the Clause.
- **`unknown`** means the lookups couldn't find the spell or item.

## Options that never run

- A Clause that can't be reached: its checks have `faded` and `unreachable`, and the first has the `reason`.
- A bracket that can never be true (`[combat,nocombat]`): `faded` with its own `reason`. Options after it
  are not affected.
- An action is `faded` when all its checks are.

## Wires

`{ from, to, kind, faded? }`, by block key.

| `kind` | From → to |
|---|---|
| `start` | the command → its first check, or its action |
| `yes` | a check → its action |
| `no` | a check → the next one down |

The last check has no `no` wire: if it fails, the Command does nothing.

## Layout (Model/Layout.lua)

Pure Lua, in the "Blueprint" look picked in [#54](https://github.com/mulahasanovic/blueprint/issues/54).

```lua
local plan = ns.Model.Layout.plan(graph)      -- plan.boxes[i] = { key, kind, blocks, group, first? }
-- measure: set box.w and box.h on every box
local placed = ns.Model.Layout.place(plan, round)   -- sets box.x and box.y
-- placed = { w, h, wires = { { from, to, kind, faded?, points = { { x, y }, ... } } } }
```

- x runs right and y runs down. `round` is optional and moves positions onto the caller's grid.
- Labels come first, then one group per Line. In a group: the command left, checks in the middle in
  macro order, actions right. Boxes never overlap.
- **Neighbouring** checks that lead to the same action share one box ("or"), with one `yes` wire. Checks
  with another action's check between them stay apart, so reading down is always the real order.

## Drawing (UI/Canvas/)

| File | What |
|---|---|
| `BlockText.lua` | A box's title and parts. A part is what can be lit, clicked and hovered: a bracket, a sequence step, or the whole block. |
| `Link.lua` | Node id → parts to light, and which boxes have a problem. |
| `Camera.lua` | Pan, zoom (50–160%), Fit, and bringing a block into view. |
| `Reorder.lua` | Where a dragged block lands. |
| `Blocks.lua`, `Canvas.lua` | The widgets, reused for every redraw, and the mouse. |

Found in game (#55), and kept in `Canvas.lua` and `Blocks.lua`:

- Text wraps differently at each zoom, so zooming measures and lays out again.
- Positions, sizes and borders are whole screen pixels, or thin borders vanish on one side while the
  graph moves.
- Below 50% the game stops shrinking text.

`UI/Room.lua` decides where the main window and the graph's own window go: always inside the game screen.

## Editing (UI/EditPanel/, #69)

A click on a block selects its code and opens a panel next to it. `Choices.lua` lists what can be picked,
`Content.lua` says what the panel shows for a node id, as data, and `EditPanel.lua` draws it and makes the
edits (`Macro/Edits.lua`, `docs/spec/round-trip.md`).

- Each change is one undo step in the code box's history and applies at once. The stored macro changes
  only with Save.
- A change that would pass 255 characters is refused, with Shorten if that helps. One that makes a macro
  that's already too long shorter is always fine.
- After a change the panel stays with the same Clause, also when its block changes kind
  (`Content.after`). Any other change of the text closes it.
- When the graph leaves out the check block (`/cast A`), the command shows the conditions, and
  the action leads to them with "When and on whom".
- An action opens a search box over the player's castable spells (`Lookups.spells`, `Search.filter`); any other
  name can be typed. Items and names are typed only (`Choices.TAKES`). Picking one closes the panel. While the
  search box has the keyboard, the block stays marked.
- **Sequences.** A step opens the spell list, how often it's there, Up, Down and Delete; the heading or the reset
  line opens when the Sequence starts over (`Choices.RESETS`). "+ step" (`+step.<sequence id>`) stays open for the
  next one. Each step has its own drag handle. A random list has no order and no reset.
- A bracket without Conditions offers a target only when the command does something with it: not `/stopcasting`.
- Lines the graph can't change, actions that take nothing, and the Start block of a command
  with several Clauses show "Edit in the code".
- **"+" buttons (#71).** `Content.adds` says which ones there are, `Layout.plan` / `place` put them where they
  cover no block or wire. "+ condition" is inside a check block with one bracket, "+ when…" stands in for a
  check block the graph leaves out, "+ option" is below a command's Clauses (only once it has an action),
  and "+ command" is last. They aren't nodes: ids like `+option.2` and `+command` name them.
- A new option is a draft in the panel's state (conditions, target, then its action) and is written only when
  complete, above the Clause that always matches. Where the unit is the name (`/target [@focus]`), picking one
  completes it and no name is asked for. Friend and enemy replace each other in a draft.
- An empty graph shows "Cast a spell", which also writes `#showtooltip`.
- **Simple and Advanced (#72)** change what is offered, never the text or the blocks shown. `Choices.lua` marks
  what Simple has; Advanced has every conditional and command the game has that the graph can edit (on Forever
  without `flyable`, `advflyable` and `flying`, never true there). Conditions with a value ask for it first. The
  switch starts on Simple and is
  remembered in `window.advanced`; "More (Advanced)" in the panel flips it too.
- "+ or" (Advanced) is in the block of an option's last bracket, unless that option already always matches. It
  makes a draft like a new option; a unit without a condition is only accepted for the last option.
- Up, Down and Delete act on the Clause, or on the whole line when it has one Clause. Deleting doesn't ask: Undo
  brings it back. The panel follows what moved (`Content.next`) and closes after a delete.
- **Dragging to reorder (#75).** The title bar of a block that can move is a handle (three short lines); anywhere
  else a drag moves the graph. `Content.moves` gives Up, Down and dragging the same places, and the edit is the same
  one, as one undo step. The held Clause or Line is pale, and a line shows where it will land. Near the top or bottom
  edge the graph scrolls. Letting go at its own place or outside the pane changes nothing.
- The panel stays inside the window the graph is in (`Room.beside`) and scrolls when it's too tall.

## Tests

`tests/graph_spec.lua` covers each block kind and odd case. On every fixture it checks that keys are
unique, node ids exist, no block is empty, everything is connected to the group's first block, and every
non-empty Line is in the graph. `tests/layout_spec.lua` does the same for the layout, and
`tests/ui_window_spec.lua` opens the real window on a fake screen (`tests/helpers/window.lua`).
