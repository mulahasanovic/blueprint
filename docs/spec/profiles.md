# Client profiles (Macro/Profiles/)

Decided 2026-11-28, while planning the M1 implementation. Terms follow `CONTEXT.md`.

## Why

Most of the engine is the same on every WoW client. What differs is data: which commands and
conditionals exist, the character limit, and facts checked in game (does an unknown condition count
as true, does `reset=` work). A **Client profile** bundles all of that into one table, and every
engine module receives it. Supporting another client (Retail, Classic) then means adding one
profile file, not editing the engine. Forever is the only profile in M1.

This is the abstract-factory idea in Lua form: the profile supplies a family of related tables.
There are no classes or metatables, only plain data that modules read.

## Shape

```lua
-- Macro/Profiles/Forever.lua
Profiles.forever = {
    id = "forever",
    commands = Commands,          -- Macro/Commands.lua: name, aliases, mode, meta
    conditionals = Conditionals,  -- Macro/Conditionals.lua: name, aliases, args, about, removed
    limit = 255,                  -- characters, counted with Macro/Utf8.lua
    facts = {                     -- client behaviour checked in game (#5), read by Validator rules
        unknownConditionTrue = true,   -- run 1
        conditionsCaseSensitive = true, -- run 1
        metaCaseSensitive = true,      -- run 3
        indentSendsChat = true,        -- run 3
        dashLineSkipped = true,        -- run 3
        ranksCount = true,             -- #80: Name(Rank 1) is Rank 1, Name the highest
        resetWorks = true,             -- run 3
        noFlying = true,               -- no flying except flight paths, and [flying] is false there too (#24)
    },
}
Profiles.default = Profiles.forever
```

- `Commands.lua` and `Conditionals.lua` stay the base tables. A later profile may reuse them and
  list only its differences.
- A Validator rule that depends on client behaviour reads a named fact instead of assuming
  Forever. Add a fact when a rule needs one; don't add facts nothing reads.
- `facts` hold only what was observed. A profile without a fact gets the rule's default, which is
  the Forever behaviour.

## Where it is passed

| Module | Takes | Uses |
|---|---|---|
| Lexer | `Lexer.lex(text, profile)` | `commands` (command modes) |
| Parser | `Parser.parse(text, { profile = … })` | `commands`, `conditionals` (`canonical`, `known`) |
| Validator | `ctx.profile` | everything, including `limit` and `facts` |
| Compiler | `Compiler.shorten(result, profile)` and friends | `conditionals` (aliases), `limit` |
| Explainer | nothing extra | reads facts through `report.analysis` |

The profile argument is always optional and defaults to `Profiles.default`. Tests may pass a tiny
profile of their own.

## Loading

Every `Macro/` file starts with `local _, ns = ...` and registers itself under `ns.Macro`
(`ns.Macro.Lexer = Lexer`), and reads other modules from `ns.Macro`. The TOC loads them in
dependency order. Busted specs load them the same way: `loadfile(path)(addonName, ns)` with one
shared `ns`, so tests run the same code as the game.
