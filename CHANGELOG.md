# Changelog

## v0.1.0-beta.4 (2027-01-02)

Blueprint Macro now works in retail and Classic Era too. It's the same download for every game.

### New

- Retail: your classes and spells, and 83 ready-made macros.
- Classic Era, with Hardcore and Season of Discovery: its own spells and 59 ready-made macros. You're told when a macro uses something that game doesn't have, such as a focus target.
- On Forever, the list of conditions no longer offers things the game doesn't have, such as houses, pet battles and vehicles.

### Fixed

- Spell ranks are now understood in every game language, for example "(Rang 3)" in German, so a misspelled spell with a rank gets a suggestion too.

Earlier versions: [the full changelog](https://github.com/mulahasanovic/blueprint/blob/main/CHANGELOG.md).

## v0.1.0-beta.3 (2026-12-29)

Find a macro in seconds and get around without the mouse.

### New

- Search your macros by name or by what they cast, from the box next to Colours. The ones that don't match turn grey.
- Use the keyboard: Tab moves between the search, the name and the code, and Ctrl+F jumps to the search. In the lists of macros, icons and spells, pick with the arrows and Enter.
- Macros with [flying] now tell you that there's no flying on Forever, so that part never happens.

Earlier versions: [the full changelog](https://github.com/mulahasanovic/blueprint/blob/main/CHANGELOG.md).

## v0.1.0-beta.2 (2026-12-20)

The first release on CurseForge, Wago and WoWInterface. Paste any macro and see it as a graph, explained in plain English, or build your own by dragging spells in, with no syntax to learn.

### New

- Ready-made macros open in a window of their own. Click through them and watch the graph and the code change, then go back to your own macro.
- Blueprint Macro has its own icon in the add-on list and the add-on menu by the minimap.

Earlier versions: [the full changelog](https://github.com/mulahasanovic/blueprint/blob/main/CHANGELOG.md).


## v0.1.0-beta.1 (2026-12-20)

The first beta: start from ready-made macros for your class, build cast sequences in the graph, and pick your colours.

### New

- New "Ready-made" button: 58 macros, with some for every class and some for everyone. Click one to see what it does, then change it or save it. The list credits and links the guides behind them.
- Build cast sequences (/castsequence) in the graph: add, swap, repeat, move and delete steps, and choose when the sequence starts over.
- Spells show whether they're for friends or enemies. You get a warning when one can't work with its condition, such as an attack on a friend, and one click fixes it.
- Pick your colours: Blizzard's, a set that's easy to tell apart with red-green colour blindness, high contrast or soft. By default they follow the game's own colorblind settings.
- The icon list is now a small window you can move, so your macro and its graph stay in view.

## v0.1.0-alpha.5 (2026-12-20)

Drag spells straight from your spellbook into the graph, and get help when you misspell one.

### New

- Drag spells and items from your spellbook and bags into the graph: onto a spell to swap it, or onto "+ option" or "+ command" to add it.
- Drop or Shift-click them in the code too: the whole line is written for you. Click a spell in the explanation first, and the next one you Shift-click replaces it.
- Change the order of options and commands by dragging a block by its title bar.
- Misspelled a spell? Blueprint Macro asks "Did you mean Flash Heal?" and fixes it with one click.
- Writing a macro for another character? Spells of other classes are recognised, and you see whose they are.

### Fixed

- Spell ranks are explained correctly: Renew(Rank 1) always casts Rank 1, and Renew alone casts your highest rank. You're also warned about a rank you don't have.
- If you save in combat and then open another macro, your next save no longer overwrites the first one.
- The graph's own window no longer mixes with the main window where they overlap.

## v0.1.0-alpha.4 (2026-12-19)

Build and change macros right in the graph, without typing any code.

### New

- Build a whole macro in the graph: start with a spell, then add conditions, options and commands with the + buttons.
- Click a block to change when a spell is cast and who it's cast on. The code follows at once.
- Swap a spell for another one from your spellbook, or type any name.
- Move options and commands up or down, or delete them, from the panel next to a block.
- The graph starts with the most common choices. Tick Advanced for many more conditions, targets and commands.
- In Advanced, "+ or" gives an option a second set of conditions: it's used when either set matches.
- Changed your mind? Undo and Redo now have buttons, and they cover changes in both the graph and the code.

## v0.1.0-alpha.3 (2026-12-16)

See your macro as a graph: follow the lines from each condition to the spell it casts.

### New

- Your macro is drawn as a graph next to its explanation, with spell icons. Read it from top to bottom: the first option that matches is the one that's cast.
- Click a block to find its code, or move through your code and watch the matching block light up.
- Blocks with a problem get a red or orange edge, so you can see which part of the macro to fix.
- Drag to move around the graph, zoom with Ctrl+wheel, or click Fit to see all of it.
- Open the graph in its own window, or hide the macro icons to give it more room.

### Fixed

- Commands on their own, like /stopcasting or /dismount, are now explained too.

## v0.1.0-alpha.2 (2026-12-15)

Your macro's code is now easier to read: it's coloured, mistakes stand out, and the explanation follows your cursor.

### New

- Your macro is coloured as you type: commands, conditions, targets and spells each have their own colour.
- Mistakes are marked right in your macro: errors in red, warnings in orange.
- Click anywhere in your macro and the matching part of the explanation lights up.
- Open Blueprint Macro from the add-on menu by the minimap.

## v0.1.0-alpha.1 (2026-11-28)

The first alpha of Blueprint Macro: paste a macro to see what it does, then edit and save it as in Blizzard's macro window.

### New

- Type /bpm to open the window. Paste any macro and read a plain-English explanation of each part; hover a word to highlight the matching part of the macro.
- Spell names you don't have are flagged, and problems come with one-click fixes.
- Macros over 255 characters can be shortened, with a preview before anything changes.
- The icon picker suggests your macro's own spells first, and you can search it by your spell names.
- Editor shortcuts in the code box: Ctrl+arrows and Ctrl+Backspace by word, Ctrl+Z / Ctrl+Y, Tab between name and code, Ctrl+S to save.
- Save during combat: the change is made as soon as combat ends.
- Unsaved work and the window's position survive /reload and logging out.
