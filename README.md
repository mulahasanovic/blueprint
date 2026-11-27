# Blueprint Macro

A World of Warcraft: Forever add-on that shows macros as a visual graph with plain-English
explanations, so beginners can read, build and understand them.

## Development

Copy the dev build (debug tools included) into the Forever client, then `/reload` in game:

```bash
./scripts/install.sh
```

The target defaults to `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns`.
Override it with `WOW_ADDONS_DIR=...` in a `.env.local` file.

In game:

- `/bpm` prints the version.
- `/bpm debug` opens the in-game test window (dev builds only). **Run all auto** runs the
  automatic checks; guided cases tell you what to do and ask Yes / No. **Report** shows a
  copyable text report. It's also saved in `BlueprintMacroDB` when you `/reload` or log out.
  **Clean up** deletes the temporary `BPM_TEST` / `BPM_STORE` macros.

Tests and lint run in CI (`luacheck .`, `busted`).
