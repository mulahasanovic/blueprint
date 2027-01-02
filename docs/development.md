# Development

How the add-on is built is described in [CLAUDE.md](../CLAUDE.md), the design decisions are in [spec](spec/), and
releases are covered in [releasing.md](releasing.md).

## Try the dev build in game

Close the game, then copy the dev build (debug tools included) into the Forever client:

```bash
./scripts/install.sh
```

The target defaults to `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns`.
Override it with `WOW_ADDONS_DIR=...` in a `.env.local` file.

For another game, add its name: `retail`, `classic` (Classic Era), `tbc` or `mop`, as in `./scripts/install.sh retail`. If TBC and Mists are in another WoW folder, set `WOW_CLASSIC_DIR=...` in `.env.local`.
TBC and Mists are
for testing: releases are for the games in the TOC (see [releasing.md](releasing.md#the-games-a-release-is-for)).

`/bpm debug` opens the in-game test window (dev builds only):

- **Run all auto** runs the automatic checks. Guided cases tell you what to do and ask Yes / No.
- **Report** shows a text report to copy. It's also saved in `BlueprintMacroDB` when you `/reload` or log out.
- **Clean up** deletes the temporary `BPM_TEST` and `BPM_STORE` macros.

## Tests

CI runs `luacheck .`, `lua scripts/check-locale.lua` and `busted`. `tests/guide_spec.lua` checks the
[user guide](guide.md): its button names, and what it says the add-on explains.
