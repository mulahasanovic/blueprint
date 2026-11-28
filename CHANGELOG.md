# Changelog


## v0.1.0-alpha.1 (2026-11-28)

### New

- Type /bpm to open Blueprint Macro, paste a macro and read what it does.
- The window now tells you when a spell name in your macro isn't one you have.
- The explanation is now coloured, shows spell icons, and highlights the matching part of your macro when you hover a word.
- Your macros now appear at the top of the window. Click one to open it, or drag it onto your action bars.
- Ctrl+arrow keys now move word by word in the code box, and Ctrl+Z / Ctrl+Y undo and redo.
- You can now create, save, rename, revert and delete macros in the Blueprint Macro window.
- You can now pick an icon for a macro, with the icons of its own spells suggested first.
- The macro grid now looks like Blizzard's, with names on the icons and empty slots shown.
- The icon picker can now be filtered to spells or items and searched by your spell names.
- Problems now show what's wrong with one-click fixes, and macros over 255 characters can be shortened with a preview.
- Unsaved changes and the window's position now survive /reload and logging out.
- Escape now closes the icon picker before the window, and the window makes the same sounds as Blizzard's macro window.
- Click anywhere in the code box to start typing, use Tab and Ctrl+S, and confirm Delete in a popup.
- Try typing /payed instead of /played.

### Fixed

- Changes you make during combat are no longer lost when one of them fails.
- Ctrl+arrow keys now move through macro text word by word, like any text editor.
- Saves made during combat now show as saved once combat ends, and unsaved work survives /reload.
- Ctrl+Backspace and Ctrl+arrows stay on the current line, and the Delete popup is a small dialog.
- Press Enter to confirm deleting a macro.

<!-- Baseline release: rewrite these notes by hand before merging. -->
