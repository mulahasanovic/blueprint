# Client profiles (Macro/Profiles/)

Decided 2026-11-28, while planning the M1 implementation. Terms follow `CONTEXT.md`.

## Why

Most of the engine is the same on every WoW client. What differs is data: which commands and
conditionals exist, the character limit, and facts checked in game (does an unknown condition count
as true, does `reset=` work). A **Client profile** bundles all of that into one table, and every
engine module receives it. Supporting another client (Retail, Classic) then means adding one
profile file, not editing the engine. M1 had only Forever; retail and Classic Era came with #106.

This is the abstract-factory idea in Lua form: the profile supplies a family of related tables.
There are no classes or metatables, only plain data that modules read.

## Shape

```lua
-- Macro/Profiles/Forever.lua
Profiles.forever = {
    id = "forever",
    project = 18,                 -- WOW_PROJECT_ID of its game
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

- `Core/Client.lua` sets `Profiles.default` from `WOW_PROJECT_ID` when the add-on loads
  (`Profiles.forProject`). A game we don't know gets retail's profile: it offers everything and says nothing special.
- `Commands.lua` and `Conditionals.lua` stay the base tables. A profile lists only its differences:
  `Commands.without({ ... })` and `Conditionals.without({ ... })` leave out what a client doesn't know.
- The edit panel offers what the profile has (`Choices.conditions()`, `Choices.commands()`), without conditions that
  are never true there (`Profiles.neverTrue`) or about something the game doesn't have (`absent`).
  There's no public list of conditions per game: in-game checks say what a client knows, and the game's history what it
  can't have. A macro that already has one still shows it.
- The fact `noFocus` (Classic Era, #108) is about a unit and two commands the client knows but that do nothing there.
  `Profiles.noUnit` and `Profiles.noEffect` say so, and the panel doesn't offer them.
- `ns.spellSet` (a profile's `id`, also from `Core/Client.lua`) decides which spell list and ready-made macros load:
  `"forever"`, `"retail"` or `"classicEra"`, and Forever's in a game we don't know. The other games' files return at once,
  so they take no memory.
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
