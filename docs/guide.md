# User guide

Type `/bpm` to open Blueprint Macro. Words in **bold** are what you see on the screen.

- [The window](#the-window)
- [Read a macro](#read-a-macro)
- [Start from a ready-made one](#start-from-a-ready-made-one)
- [Build your own](#build-your-own)
- [Build a sequence](#build-a-sequence)
- [When something's wrong](#when-somethings-wrong)
- [With the keyboard](#with-the-keyboard)
- [Good to know](#good-to-know)

## The window

Your macros are at the top, in the same two tabs as in the game's own macro window: one for all your characters and one
for this character. Click one to open it. Below are three views of it:

- **Graph**: the macro as blocks and lines.
- **What it does**: the same in plain English.
- **Code**: the text itself.

All three always show the same macro, so a change in one shows up in the others. Need more room? **Hide macros** hides
the icons at the top, and **Own window** gives the graph a window of its own.

## Read a macro

1. Click **New**.
2. Copy a macro from a guide, click into **Code** and press Ctrl+V.

Try this one:

```
/cast [@mouseover,help,nodead] Flash Heal; [harm] Smite
```

**What it does** now says:

> Casts Flash Heal on your mouseover target if it is friendly and it isn't dead.
>
> Otherwise, casts Smite if your target can be attacked.

The game tries the options from top to bottom and uses the **first one that fits**. Everything after it is ignored. Your
mouseover target is whoever your mouse is over, so you can heal someone without changing your target.

Click a block in the graph to see which part of the code it stands for.

To keep the macro, type a **Name** and click **Save**. It's now one of your normal macros: drag its icon from the top of
the window onto an action bar.

## Start from a ready-made one

1. Click **Ready-made**.
2. Pick your class with the icons, then click a macro. It appears in the main window right away, so click through a few
   and watch the graph change.
3. Found one you like? Change it if you want, then click **Save**. Until then it isn't added to your macros.

**Back to my macro** brings back what you had open before. **Sources** shows the guides behind the macros, with their
addresses.

## Build your own

This builds the macro from above by clicking. The spells are a priest's: pick your own instead.

1. Click **New**, then **Cast a spell** in the empty graph, and pick Flash Heal.
2. Click **+ when…** in the graph. Under **Target**, choose **Is friendly**.
3. The panel stays open. Click **+ condition** and choose **Is alive**.
4. Under **On whom**, choose **Your mouseover target**.
5. Click **+ option** in the graph and choose **Can be attacked**. Click **Next: pick a spell** and pick Smite.
6. Type a **Name** and click **Save**.

You can change any block later by clicking it. Some more ways to work:

- **Drag a spell** from your spellbook onto a spell in the graph to swap it, or onto **+ option** to add it.
- **Change the order** by dragging a block by its title bar, or with **Up** and **Down** in its panel.
- **Undo** takes back your last changes, in the graph and in the code.
- **Advanced** offers every condition, target and command the game has. Leave it off until you miss something.

## Build a sequence

A sequence casts the next spell each time you press the button.

1. Click **New** and tick **Advanced**.
2. Click **Cast a spell** and pick your first spell.
3. Click **+ command**, choose **Cast several spells, one per press** and pick a spell. That's the first step.
4. Click **+ step** for each spell after it.
5. Click the first command, the one with a single spell, and choose **Delete command**.

Click the title of the sequence to choose when it starts over, for example **When you change target**.

A sequence waits for each spell. If one can't be cast, it stays on that step until it can or until it starts over.

## When something's wrong

Mistakes are marked in the code, and the part of the graph they're in gets a coloured edge: red for something that won't
work, orange for something to look at. The list of problems says what's wrong. Where the add-on knows the answer, it
offers a **Fix** button.

Is the macro too long? The game keeps at most 255 characters. **Shorten…** shows the same macro with fewer characters,
and nothing changes until you click **Use shortened text**.

## With the keyboard

- Tab goes from your macro's name to the code and on to the macro search. Shift+Tab goes back.
- Ctrl+F in the name or the code goes to the macro search, and Ctrl+S saves.
- In a search box, the arrow keys move through the list and Enter takes the marked entry. Without a mark, Enter takes
  the first match.
- Escape in the macro search clears it and leaves the box. In the lists of icons and spells it clears the search first,
  and the next one closes the list.

## Good to know

- **Your game**: Forever, retail and Classic Era each have their own spells, ready-made macros and rules, so the lists
  you see depend on the game you're in. Classic Era has no focus target, for example.
- **In combat** the game doesn't let add-ons change macros. If you save during a fight, it happens when the fight ends.
- **Unsaved work** is kept when you `/reload` or log out. If you open another macro or click **New** instead, you're asked
  first.
- **Colours** has a set that's easy to tell apart with red-green colour blindness, one with high contrast and a soft one.
- A macro can't react to health, cooldowns or buffs, and can't cast several spells that each need the global cooldown
  with one press. That's a rule of the game, so no add-on can offer it.

Is something in this guide wrong or unclear? [Tell us](https://github.com/mulahasanovic/blueprint/issues).
