<img src="https://raw.githubusercontent.com/mulahasanovic/blueprint/main/docs/images/icon.png" alt="A keyboard drawn as a blueprint" width="140" align="right">

# Blueprint Macro

[![Build status](https://github.com/mulahasanovic/blueprint/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/mulahasanovic/blueprint/actions/workflows/ci.yml)
[![Newest version](https://img.shields.io/github/v/release/mulahasanovic/blueprint?include_prereleases&label=version)](https://github.com/mulahasanovic/blueprint/releases)

**Understand any macro, and build your own without learning the code.** An add-on for *World of Warcraft*:
Forever, retail and Classic Era, with Hardcore and Season of Discovery.

Paste a macro from a guide, and Blueprint Macro draws it as a graph and explains it in plain English:

```
#showtooltip
/cast [@mouseover,help,nodead][help,nodead][@player] Flash Heal
```

> Casts Flash Heal on your mouseover target if it is friendly and it isn't dead.
>
> Otherwise, casts Flash Heal if your target is friendly and your target isn't dead.
>
> Otherwise, casts Flash Heal on yourself.

## What it does

- **Explains macros.** Click a part of the graph, the explanation or the code, and the same part lights up in the others.
- **Builds them by clicking.** Pick a spell, then when to cast it and on whom. Or drag spells in from your spellbook.
- **Gets you started.** 58 ready-made macros on Forever, 83 on retail and 59 on Classic Era, with some for every class.
- **Finds mistakes.** Misspelled spells, conditions that don't exist, options that can never happen. Many are fixed
  with one click.
- **Knows your game.** Forever, retail and Classic Era each have their own spells, ready-made macros and rules.
- **Saves to your normal macros.** They keep working without the add-on.

It only writes macros. It never picks or casts a spell for you.

The add-on is in English for now. Spells keep the names they have in your game.

## Install

1. Download the newest `BlueprintMacro-….zip` from [Releases](https://github.com/mulahasanovic/blueprint/releases).
2. Unpack it into the `Interface\AddOns` folder of your game. You should end up with a folder called `BlueprintMacro`
   in there. The download is the same for every game:
   - Forever: `World of Warcraft\_forever_\Interface\AddOns`
   - Retail: `World of Warcraft\_retail_\Interface\AddOns`
   - Classic Era: `World of Warcraft\_classic_era_\Interface\AddOns`
3. Start the game, or restart it if it was running, and type `/bpm`.

You can also open it from the add-on menu by the minimap.

New to macros? The **[user guide](https://github.com/mulahasanovic/blueprint/blob/main/docs/guide.md)** takes you from reading your first macro to building one.

## Found a bug?

Blueprint Macro is in beta, so reports help a lot. [Open an issue](https://github.com/mulahasanovic/blueprint/issues)
with:

- what you did, what you expected and what happened instead
- the macro's text, if it's about a macro
- which game you play: Forever, retail or Classic Era
- the version: type `/bpm version`
- the error message, if you saw one

## Made with AI

Blueprint Macro is built with the help of AI (Claude). I decide what goes in, and I test it in the game myself.

## Buy me a coffee

Blueprint Macro is free and stays free. If it helps you and you'd like to say thanks, you can
[buy me a coffee](https://buymeacoffee.com/sead1dev).

## For developers

See [docs/development.md](https://github.com/mulahasanovic/blueprint/blob/main/docs/development.md). The code is under the [MIT licence](https://github.com/mulahasanovic/blueprint/blob/main/LICENSE).

Blueprint Macro is a fan project. It isn't made or endorsed by Blizzard Entertainment.
