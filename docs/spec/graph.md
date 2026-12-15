# Graph model (Model/Graph.lua)

Built in [#56](https://github.com/mulahasanovic/blueprint/issues/56) from the decisions on the M4 map
([#53](https://github.com/mulahasanovic/blueprint/issues/53)). Terms follow `CONTEXT.md`.

The graph is a **decision ladder**: the game tries a Command's options from top to bottom and stops at
the first match. The model says which blocks and wires there are. It holds no positions (layout, #57)
and no frames. It is rebuilt from the text after every change and never saved.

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
| `action` | What a Clause does | `segments`, `icon?`, `unknown?`, `ignored?` |
| `sequence` | A `/castsequence` or `/castrandom` | `segments` (heading), `steps`, `reset?`, `ignored?` |
| `note` | A Line with one meaning as a whole: chat, `/run`, unknown or broken commands, `#` notes | `segments` |

- **Steps** are `{ segments, count, nodes, text, icon?, unknown? }`. Equal neighbours are one step with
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

## Tests

`tests/graph_spec.lua` covers each block kind and odd case. On every fixture it checks that keys are
unique, node ids exist, no block is empty, everything is connected to the group's first block, and every
non-empty Line is in the graph.
