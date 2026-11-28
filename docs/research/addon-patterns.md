# General add-on patterns worth adopting

Research for issue #12: which general add-on patterns Blueprint Macro should adopt, learned from
long-lived add-ons and libraries and checked against Blizzard's own UI code for the Forever build.

Researched 2026-11-28. We are MIT. Everything below is a pattern described in our own words. No
code was copied, and nothing here should be pasted into the add-on from these sources.

## Answer in brief

- Our Core already matches the mainstream on namespaces, slash commands, versioned SavedVariables
  with ordered migrations, a combat queue, a key-fallback locale table and luacheck + busted CI.
- The biggest gap is **error isolation**. Ace3's CallbackHandler, BigWigs and Blizzard all dispatch
  callbacks through `securecallfunction`, so one failing handler reports its error and the rest
  still run. Our `Core/Events.lua` and `Core/Combat.lua` call handlers directly. In `Combat.lua`
  one error also drops every queued change after it.
- The **combat queue** should coalesce by key (the last write wins) and re-check
  `InCombatLockdown()` when draining, as Bartender4 does with its "dirty" flags.
- **Settings on 12.x / Forever:** register with `Settings.RegisterCanvasLayoutCategory` or
  `RegisterVerticalLayoutCategory`, then `Settings.RegisterAddOnCategory`, and open the panel
  with `Settings.OpenToCategory(category:GetID())`. The ID is now a number from a counter, and the
  old trick of setting it to the name no longer works (Ace3 comment, Blizzard source).
- **Addon compartment:** register at runtime with `AddonCompartmentFrame:RegisterAddon{...}`
  (OmniCC, WeakAuras). The TOC `AddonCompartmentFunc` route needs a *global* function, which our
  no-globals rule forbids. Skip minimap buttons for now.
- **Secret values:** guard with `issecretvalue` before comparing or doing arithmetic on anything
  read in combat, and never write a possibly secret value to SavedVariables (Details! does this).
  Our add-on mostly runs out of combat, so the rule is cheap insurance.
- **Localisation:** keep plain tables with enUS as the base. Load other locales from the TOC with
  `Locales\[TextLocale].lua`, warn about missing keys only in dev builds, and check in CI that
  every `L.KEY` used exists in enUS. The packager's `@localization@` needs CurseForge, which is
  parked, so we don't use it.

## Sources

| Ref | Source | Licence | Trust |
|---|---|---|---|
| [ace3] | https://github.com/WoWUIDev/Ace3 (master @ `0111af4e87`): `AceDB-3.0`, `AceLocale-3.0`, `AceAddon-3.0`, `AceBucket-3.0`, `AceTimer-3.0`, `AceConfig-3.0/AceConfigDialog-3.0`, `CallbackHandler-1.0`, `tests/` | BSD-3-style with an extra clause: no stand-alone redistribution without permission (`LICENSE.txt`). Embedding is the intended use. | Primary (library source) |
| [bigwigs] | https://github.com/BigWigsMods/BigWigs (master @ `bdbeeca62c`): `BigWigs.toc`, `API.lua`, `Loader.lua`, `Core/Core.lua`, `Locales/`, `.luacheckrc`, `.pkgmeta`, `.github/workflows/` | TOC `X-License: All Rights Reserved: You are free to fork and modify on GitHub, please ask us about anything else.` | Primary |
| [packager] | https://github.com/BigWigsMods/packager (master @ `01e8631a69`): `README.md`, `release.sh` | Unlicense (public domain), per the header of `release.sh` | Primary (tool docs) |
| [details] | https://github.com/Tercioo/Details-Damage-Meter (master @ `1b6a2e6f6d`): `Details.toc`, `boot.lua`, `core/parser_nocleu*.lua`, `locales/` | `LICENSE`: "All rights reserved" | Primary |
| [wa] | https://github.com/WeakAuras/WeakAuras2 (main @ `3692082f6f`): `WeakAuras/Init.lua`, `WeakAuras/WeakAuras.lua`, `tests/`, `.pkgmeta`, `.github/workflows/pull_request.yml` | GPL-2.0 | Primary |
| [bt4] | https://github.com/Nevcairiel/Bartender4 (master @ `135355b5a5`): `Bartender4.toc`, `GameTypes.lua`, `ActionBar.lua`, `locale/`, `.luacheckrc` | TOC `X-License: All rights reserved.` | Primary |
| [omnicc] | https://github.com/tullamods/OmniCC (main @ `81e0891abd`): `OmniCC/main.lua`, `OmniCC/settings/settings.lua`, `OmniCC.toc` | MIT | Primary |
| [ui] | Blizzard UI source, Forever build 1.60.1.71139 (Gethe/wow-ui-source `forever` branch, https://github.com/Gethe/wow-ui-source/tree/forever): `Blizzard_Settings_Shared/` (incl. `Blizzard_ImplementationReadme.lua`), `Blizzard_Minimap/Mainline/AddonCompartment.lua`, `Blizzard_SharedXML/EventUtil.lua`, `Blizzard_SharedXMLBase/{ErrorUtil,Pools}.lua`, `Blizzard_ProjectConstants/Camelot/ProjectConstants.lua`, `Blizzard_APIDocumentationGenerated/{RestrictedActions,RestrictedActionsConstants,FrameScript,SettingsUtil,UIMacros}Documentation.lua` | Blizzard copyright. Read for facts, never copied. | Primary (shipped client code) |
| [wiki-toc] | https://warcraft.wiki.gg/wiki/TOC_format (last edited 2026-11-05) | CC BY-SA (site footer) | Community reference |
| [wiki-taint] | https://warcraft.wiki.gg/wiki/Secure_Execution_and_Tainting (last edited 2026-02-15) | CC BY-SA | Community reference |
| [wiki-sv] | https://warcraft.wiki.gg/wiki/Saving_variables_between_game_sessions (last edited 2023-12-11) | CC BY-SA | Community reference |
| [wiki-1200] | https://warcraft.wiki.gg/wiki/Patch_12.0.0/API_changes and `/notes` | CC BY-SA (quotes Blizzard posts) | Primary quotes plus a generated diff |
| [wiki-secret] | https://warcraft.wiki.gg/wiki/Secret_aspects, https://warcraft.wiki.gg/wiki/API_issecretvalue | CC BY-SA | Community reference |

Licence note: of the add-ons studied, only OmniCC (MIT) and the packager (Unlicense) would allow
copying code into an MIT project. Ace3 may be *embedded* unchanged under `Libs/` with its licence
file. BigWigs, Details! and Bartender4 are all-rights-reserved and WeakAuras is GPL-2.0, so we
take patterns only from them.

---

## 1. File layout, namespaces and load order

**What established add-ons do**

- Every add-on studied uses the private add-on table from `local addonName, ns = ...` as its
  namespace. Globals are limited to SavedVariables, `SLASH_*` and (for big add-ons) a public API
  table ([bigwigs] `API.lua`, [bt4], [omnicc] `main.lua`).
- Load order is the TOC order, top to bottom ([wiki-toc]). The usual order is libraries, then
  locales, then core, then features, then options. BigWigs loads `Locales\enUS.lua` before
  `Locales\[TextLocale].lua` ([bigwigs] `BigWigs.toc`).
- **TOC variables and inline directives** (11.1.5+) replace most per-client file juggling.
  `[Game]` and `[Family]` expand to the client type, `[TextLocale]` to the client locale, and
  `[AllowLoadGameType camelot]` / `[AllowLoadTextLocale ...]` gate single lines ([wiki-toc],
  [packager] README). BigWigs uses `Init_[Game].lua`, which loads `Init_Camelot.lua` on Forever
  ([bigwigs]).
- **Detecting Forever:** Blizzard defines `WOW_PROJECT_CAMELOT = 18` and sets `WOW_PROJECT_ID` to
  it only on the Camelot game type ([ui] `ProjectConstants.lua`). Bartender4 still detects Forever
  from the build number, with a TODO to switch once there is a project ID ([bt4] `GameTypes.lua`).
  It also guards its game-type table with a metatable that errors on an unknown key, which catches
  typos.
- Heavy options UIs are often a separate **LoadOnDemand** add-on (BigWigs_Options,
  WeakAurasOptions, OmniCC_Config), loaded on first `/command` ([wiki-toc] `LoadOnDemand`).
- `## LoadSavedVariablesFirst: 1` (11.1.5) makes SavedVariables available before the add-on's
  files run ([wiki-toc]). Nobody studied relies on it yet.

**Us:** we follow the namespace, TOC order and `WOW_PROJECT_CAMELOT` patterns. Our UI *is* the
product, so a LoadOnDemand split would gain little.

## 2. SavedVariables: defaults, versioning, migrations

**What established add-ons do**

- **SavedVariables arrive after the add-on's files run.** Initialise them in `ADDON_LOADED` for
  your own add-on name. Values loaded from disk overwrite anything set at file load. Only strings,
  numbers, booleans and tables are saved ([wiki-sv]).
- **AceDB keeps defaults out of the saved file.** Defaults are applied through metatables, so
  reads see them. On `PLAYER_LOGOUT` it strips every value equal to its default and removes empty
  sections ([ace3] `AceDB-3.0.lua`, `copyDefaults` / `removeDefaults` / logout handler). Changing a
  default in code then reaches every user who never changed that setting.
- **Explicit DB version plus ordered migrations.** OmniCC stores `db.global.dbVersion` and runs
  migrations when it differs from the code's `DB_VERSION`. It migrates from a legacy SV when the
  version is nil and records `addonVersion` separately ([omnicc] `settings/settings.lua`). WeakAuras
  runs each stored aura through a numbered "Modernize" step inside `xpcall`, so one bad record
  can't break loading ([wa] `WeakAuras.lua`).
- Account-wide vs per-character data use separate TOC directives (`SavedVariables`,
  `SavedVariablesPerCharacter`). Details! uses both ([details] `Details.toc`).
- `Settings.RegisterAddOnSetting` writes its default straight into your table ([ui]
  `Blizzard_ImplementationReadme.lua`). `RegisterProxySetting` leaves storage to you.

**Us:** `Core/DB.lua` already has a schema number, ordered migrations, a stamp after each step,
and it refuses to touch a DB from a newer version. That matches OmniCC and goes further. There is
no defaults layer yet, and no migration tests.

## 3. Localisation

**What established add-ons do**

- **AceLocale:** the default locale is registered with `isDefault`. Other locales are skipped
  unless they match `GetLocale()`. The default never overwrites a key that a translation already
  set, so files can load in any order. `= true` means "the value is the key". An unknown key
  returns the key and, unless `silent`, reports it once through `geterrorhandler()` ([ace3]
  `AceLocale-3.0.lua`). Bartender4 passes `silent = not debug`, so only dev builds warn ([bt4]
  `locale/enUS.lua`).
- **BigWigs** has dropped AceLocale for its core strings. It uses plain tables with its own small
  `NewLocale` that only returns a table for enUS or the client's region. Translations then
  overwrite keys in the enUS table, so enUS is the fallback ([bigwigs] `API.lua`, `Locales/`).
  It loads locale files with `[TextLocale]` and `[AllowLoadTextLocale ...]` TOC lines, and a CI
  job (`dump_missing_localization.lua`) lists untranslated keys ([bigwigs] workflows).
- **Packager substitution** (`@localization(locale=..., format="lua_additive_table")@`) fills
  locale files from CurseForge's translation site at build time ([packager] README,
  [bt4] `locale/enUS.lua`). It needs a CurseForge project and API token.
- Bartender4 and BigWigs both ship a script that scans the source for used locale keys ([bt4]
  `locale/find-locale-strings.lua`, [bigwigs]).

**Us:** `Locales/enUS.lua` uses a plain table whose missing keys fall back to the key, with
symbolic `UPPER_SNAKE` keys. That matches the BigWigs style. We have no missing-key warning, no
key check, and no plan for loading other locales yet.

## 4. Combat lockdown and taint

**What established add-ons do and what the client says**

- Protected functions need a secure execution path. Secure frames are configured with
  `SetAttribute` only out of combat, so check `InCombatLockdown()` before creating or changing
  them. Taint lasts until `/reload` ([wiki-taint]).
- Post-hook with `hooksecurefunc` / `HookScript`. Never replace Blizzard functions ([wiki-taint]).
  WeakAuras also embeds Townlong Yak's *TaintLess* to work around known Blizzard taint bugs
  ([wa] `.pkgmeta`).
- **Bartender4's dirty-flag pattern:** when an event needs a protected update in combat, it sets
  a flag (`updateSmartTargetOnOutOfCombat = true`). On `PLAYER_REGEN_ENABLED` it checks the flag
  *and* `not InCombatLockdown()`, then does the update once ([bt4] `ActionBar.lua`). Repeated
  requests collapse into one.
- The client reports blocked calls with `ADDON_ACTION_BLOCKED` / `ADDON_ACTION_FORBIDDEN`
  (payload: `isTainted`, `function`) and has `MACRO_ACTION_BLOCKED` / `MACRO_ACTION_FORBIDDEN`
  for macros ([ui] `RestrictedActionsDocumentation.lua`).
- **Midnight adds restriction states** beyond combat. `C_RestrictedActions.IsAddOnRestrictionActive`
  and `ADDON_RESTRICTION_STATE_CHANGED` cover the types Combat, Encounter, ChallengeMode, PvPMatch,
  Map and Chat. The event "will always be fired before a restriction becomes active, or after it
  is deactivated" ([ui] `RestrictedActions*Documentation.lua`). Whether `EditMacro` is blocked
  under a non-combat restriction (for example the Map type in a dungeon) is **not documented**.
  That needs an in-game test.

**Us:** `Core/Combat.lua` has `ns.RunOutOfCombat(fn, label)`, which runs at once or queues, and
drains on `PLAYER_REGEN_ENABLED`. Three gaps:
(a) every call adds a new closure, so saving the same macro three times in combat runs three edits;
(b) `InCombatLockdown()` isn't re-checked when draining;
(c) `queue` is swapped out before the loop, so if one `fn()` errors, every item after it is lost.

## 5. Secret values (Midnight)

- Some combat APIs return **secret values** on tainted paths. Tainted code may store and pass
  them on, but may not compare them, test them as booleans, do arithmetic on them, take their
  length, use them as table keys or index them ([wiki-1200] notes, [wiki-secret]). The test
  functions are `issecretvalue`, `canaccessvalue`, `canaccesssecrets` and `hasanysecretvalues`
  ([ui] `FrameScriptDocumentation.lua`).
- Details! checks `issecretvalue(...)` on data from `C_DamageMeter` before it uses or stores it,
  and rebuilt its parser after `COMBAT_LOG_EVENT_UNFILTERED` was removed (`core/parser_nocleu*`)
  ([details] `boot.lua`).
- For us: `C_Spell.GetSpellInfo` is `SecretArguments = "AllowedWhenTainted"` and
  `GetMacroName` is `"AllowedWhenUntainted"` ([ui] `SpellDocumentation.lua`,
  `UIMacrosDocumentation.lua`). That attribute is about secret *arguments*, not secret returns.
  Spell lookups made for the UI out of combat should be fine, but nothing documents what they
  return in combat. So guard any comparison on data read during combat.

## 6. Settings panel API on 12.x / Forever

- Blizzard ships an implementation guide in `Blizzard_Settings_Shared/Blizzard_ImplementationReadme.lua`
  ([ui]):
  - *Canvas:* `local category, layout = Settings.RegisterCanvasLayoutCategory(frame, name)`. The
    frame may define `OnCommit`, `OnDefault` and `OnRefresh`. Finish with
    `Settings.RegisterAddOnCategory(category)`.
  - *Vertical list:* `Settings.RegisterVerticalLayoutCategory(name)`, then settings made with
    `Settings.RegisterProxySetting(category, VARIABLE, Settings.VarType.Boolean, label, default, get, set)`
    or `RegisterAddOnSetting`, and controls from `Settings.CreateCheckbox` / `CreateSlider` /
    `CreateDropdown`. Subcategories come from the `...Subcategory` variants.
  - The guide registers inside `EventUtil.ContinueOnAddOnLoaded(addonName, fn)`.
- **Opening the panel:** `Settings.OpenToCategory(categoryID, scrollToElementName)` now calls
  `C_SettingsUtil.OpenSettingsPanel`. That function is flagged `HasRestrictions = true` and its ID
  argument is a number ([ui] `Blizzard_Settings.lua`, `SettingsUtilDocumentation.lua`). Category
  IDs come from a counter (`SettingsCategoryMixin:Init`). AceConfigDialog notes that its old trick
  of overriding `category.ID` with the name "is no longer possible" with the 12.0 API ([ace3]
  `AceConfigDialog-3.0.lua`). So keep the category object and pass `category:GetID()`.
- `InterfaceOptions_AddCategory` is gone. Details! has it commented out ([details]
  `core/windows.lua`).

**Us:** no settings yet. A small vertical-list category whose proxy settings read and write
`ns.db` keeps defaults and migrations under our control.

## 7. Slash commands

- Every add-on studied sets `SLASH_NAME1..n` and `SlashCmdList.NAME` at file load. The handler
  dispatches on the first word, and a bare command (or an unknown word) opens the main UI or
  prints help ([omnicc] `main.lua`).
- **Us:** `Core/Slash.lua` follows this, with a subcommand registry. Once the main window exists,
  a bare `/bpm` should open it rather than print the version.

## 8. Error handling

- **Isolate callbacks.** CallbackHandler dispatches every handler through `securecallfunction`
  ([ace3] `CallbackHandler-1.0.lua`), and so does BigWigs' message bus ([bigwigs] `Loader.lua`).
  AceAddon wraps `OnInitialize` and `OnEnable` in `xpcall(fn, geterrorhandler-based handler)`
  ([ace3] `AceAddon-3.0.lua`). Blizzard uses `securecallfunction` hundreds of times in its own UI
  (243 call sites in the 1.60.1 source) ([ui]). The error still reaches the user's error handler
  (default dialog, BugSack, ...), and the loop keeps going.
- **Report through `geterrorhandler()`**, not `print` or `error`. BigWigs' `core:Error` prints a
  short line *and* passes a prefixed message to `geterrorhandler()` ([bigwigs] `Core/Core.lua`).
  Blizzard's `CallErrorHandler(...)` does the same and sets the reported stack level ([ui]
  `ErrorUtil.lua`). Non-fatal checks: AceLocale's missing-key warning ([ace3]).
- WeakAuras wraps every user-supplied or migrated record in `xpcall` with a handler that names
  the record ([wa] `WeakAuras.lua`). That fits our future handling of pasted macros and imports.

**Us:** `ns.On` and the combat queue call handlers directly. One error in an `ADDON_LOADED`
handler stops every later handler for that event.

## 9. Performance habits

- **Event-driven, not polling.** Coalesce bursty events: AceBucket collects events over an
  interval and calls back once ([ace3] `AceBucket-3.0.lua`). AceTimer is now a thin layer over
  `C_Timer.After` ([ace3] `AceTimer-3.0.lua`). Blizzard has `RunNextFrame(fn)` ([ui]
  `FunctionUtil.lua`). For us that means `SPELLS_CHANGED` and `UPDATE_MACROS` refreshes are
  deferred and merged.
- **Pool widgets.** Blizzard's `CreateFramePool` / `CreateObjectPool` ([ui] `Pools.lua`) and
  AceGUI's widget recycling reuse frames, because frames can never be freed. The graph canvas
  will create and destroy nodes and wires (`CreateLine`) all the time, so pool them.
- No `OnUpdate` on hidden frames, and none at all unless something is animating (drag, pan).
  Throttle by elapsed time.
- Avoid building tables in per-frame code. Reuse scratch tables in hot paths (canvas redraw).

## 10. Testing, CI and release

- **Tests outside WoW:** Ace3 ships a hand-written `tests/wow_api.lua` stub. Its fake
  `CreateFrame` records events and scripts, and helper functions fire events. Each test file runs
  standalone ([ace3] `tests/`). WeakAuras loads real add-on files with stubbed globals
  (`tests/wow_stubs.lua`) and runs each test in its own interpreter so stubs can't leak ([wa]
  `tests/README.md`, `run.lua`). Both are plain Lua 5.1, not busted. busted's `insulate` gives
  the same isolation.
- **Lint:** luacheck with `std = "lua51"` and `exclude_files` for libraries. BigWigs declares
  allowed WoW globals per file, so each file's API surface is explicit ([bigwigs] `.luacheckrc`).
  Bartender4 uses one global allow-list and ignores some warning codes ([bt4] `.luacheckrc`).
- **Packaging:** `BigWigsMods/packager@v2` in GitHub Actions. On PRs WeakAuras runs it with `-d`
  (no upload) to check that the package builds, and pins every third-party action to a commit SHA
  ([wa] `pull_request.yml`). A GitHub Release upload needs `GH_API_TOKEN`. CurseForge, WoWI and
  Wago need their own tokens ([packager] README). `.pkgmeta` `manual-changelog` lets the release
  use our own `CHANGELOG.md` ([wa] `.pkgmeta`). `externals` pulls embedded libraries at build time
  instead of committing them ([wa], [bigwigs] `.pkgmeta`).
- **Build keywords:** `--@debug@` blocks run only from an unpackaged checkout (commented out in
  packages, so line numbers don't change). `--@do-not-package@` removes the block entirely ([packager]
  README).
- **TOC Interface:** list only versions you have tested. The packager README warns against adding
  untested ones ([packager]). Bartender4 and BigWigs list `16001` among many values ([bt4],
  [bigwigs]).

**Us:** CI already runs luacheck + busted. The TOC uses `#@debug@` for the harness. Actions are
pinned by tag, not by SHA. No packager job yet, which matches CLAUDE.md ("not set up yet").

## 11. Addon compartment and minimap buttons

- The compartment (the minimap's add-on dropdown) lives in `Blizzard_Minimap/Mainline/` and is
  in the Forever build ([ui]). There are two ways to register:
  - TOC `## AddonCompartmentFunc: GlobalName` (+ `...OnEnter` / `...OnLeave`). The client reads
    it on `PLAYER_ENTERING_WORLD` and calls `_G[name]`, after `forceinsecure()` for non-Blizzard
    add-ons. Title and icon come from the TOC (`IconTexture` / `IconAtlas`) ([ui]
    `AddonCompartment.lua`, [wiki-toc]). Details! uses this ([details] `Details.toc`).
  - `AddonCompartmentFrame:RegisterAddon{ text, icon, func, funcOnEnter, funcOnLeave, ... }` at
    runtime. OmniCC calls it when its add-on loads, guarded by `if AddonCompartmentFrame`, and reads
    text and icon from its TOC metadata. WeakAuras uses `registerForAnyClick` to map different
    mouse buttons to different actions ([omnicc] `main.lua`, [wa] `Init.lua`).
- The compartment hides itself when `C_GameRules.IsGameRuleActive(Enum.GameRule.UserAddonsDisabled)`
  ([ui]).
- Minimap buttons are mostly LibDBIcon + LibDataBroker (embedded by BigWigs and WeakAuras). With
  the compartment available they are optional.
- `## IconTexture` (10.1.0) also shows in the AddOn list. `## Category` (11.1.0, with localized
  `Category-deDE` etc.) groups the list ([wiki-toc], [omnicc] `OmniCC.toc`).

## 12. Midnight-specific changes add-ons had to make

- `COMBAT_LOG_EVENT(_UNFILTERED)` now error when registered. Damage meters moved to
  `C_DamageMeter` (Details! `parser_nocleu`) ([wiki-1200], [details]).
- Secret values, and guards with `issecretvalue` (see section 5).
- New restriction states and chat-messaging lockdown (`C_ChatInfo.InChatMessagingLockdown`)
  ([wiki-1200], [ui]).
- Settings `OpenToCategory` now takes a numeric ID (see section 6), which broke Ace3's name-as-ID
  trick ([ace3]).
- `ExcludeLoadGameType` (12.0.0) and the `_Standard` TOC suffix (12.1.5), so Forever and retail
  can share one TOC ([wiki-toc]).
- None of these affect writing macro text out of combat. CLAUDE.md's "never pick spells at
  runtime" matches Blizzard's stated aim ([wiki-1200], [wiki-taint]).

---

## Candidate rules for CLAUDE.md → Conventions

Status: **Follow** = we already do this. **New** = no conflict, just not done yet.
**Conflict** = current code or CLAUDE.md does it differently.

1. **Run every event handler and queued callback through `securecallfunction`, so one error
   doesn't stop the rest.** Why: errors still reach the user's error handler, and other
   handlers keep running. Source: [ace3] CallbackHandler, [bigwigs] Loader, [ui]. **Conflict:**
   `Core/Events.lua` and `Core/Combat.lua` call `fn()` directly.
2. **Send internal errors to `geterrorhandler()` with a "Blueprint Macro: " prefix. Tell players
   about problems through `ns.Print(L.X)`. Never `error()` inside an event path.** Why: works
   with BugSack and the default error dialog and keeps chat clean. Source: [bigwigs]
   `core:Error`, [ui] `CallErrorHandler`. **New** (we only have `ns.Print`).
3. **Key the combat queue by name (a new request for the same key replaces the old one).
   Re-check `InCombatLockdown()` when draining. Keep items that weren't run.** Why: saving one
   macro three times in combat should run one edit, and an error mustn't drop later edits.
   Source: [bt4] dirty-flag pattern. **Conflict:** `ns.RunOutOfCombat` appends closures and
   drops the queue tail on error.
4. **Check `InCombatLockdown()` right before every protected call (`CreateMacro`, `EditMacro`,
   `SetAttribute`, `SetOverrideBindingClick`), even on paths that "can't" run in combat.
   Register `ADDON_ACTION_BLOCKED` in dev builds and report it.** Why: these are taint or lockdown
   bugs that are otherwise silent. Source: [wiki-taint], [ui] RestrictedActions docs. **New**
   (it extends the existing "No editing in combat" constraint).
5. **Never replace or write to Blizzard functions, frames or globals. Use `hooksecurefunc` /
   `HookScript` if a hook is ever needed.** Why: taint lasts until `/reload` and breaks protected
   actions for the whole UI. Source: [wiki-taint]. **Follow** (implied by the no-globals rule;
   worth writing down).
6. **Treat data read during combat as possibly secret. Guard comparisons, arithmetic and table
   keys with `issecretvalue`, and never write a secret into SavedVariables.** Why: these
   operations error on tainted paths in Midnight. Source: [wiki-1200], [wiki-secret], [details].
   **New.**
7. **SavedVariables: keep defaults in code, not on disk. Apply defaults after migrations,
   filling missing keys only. Migrations must never depend on the defaults table.** Why: a new
   default reaches every user, and migrations stay reproducible. Source: [ace3] AceDB, [omnicc].
   **New** (`Core/DB.lua` has no defaults layer). If we later strip defaults on `PLAYER_LOGOUT`
   as AceDB does, it's an option, not a requirement.
8. **Every migration gets a busted spec: an old-schema fixture goes in, the expected table comes
   out, and running it twice is safe.** Why: migrations run once on real users' data and can't
   be patched afterwards. Source: [wa] Modernize-in-`xpcall`, [omnicc]. **New.**
9. **Initialise in `EventUtil.ContinueOnAddOnLoaded(addonName, fn)` or unregister our
   `ADDON_LOADED` handler after it fires.** Why: it runs once and also works if the file loads
   late. Source: [ui] EventUtil, [omnicc]. **Conflict (minor):** our handler stays registered and
   string-compares every add-on's name.
10. **Locales: `enUS.lua` defines every key and loads first. Other locales go in
    `Locales\[TextLocale].lua [AllowLoadTextLocale ...]` and only override keys. Missing keys fall
    back to enUS and then to the key.** Why: one table, no library, and the client picks the file.
    Source: [bigwigs] `BigWigs.toc` / `API.lua`, [wiki-toc]. **Follow** for enUS. **New** for the
    TOC line.
11. **In dev builds (`--@debug@`), report each missing locale key once through
    `geterrorhandler()`. Add a CI check that every `L.KEY` in the code exists in `enUS.lua`.**
    Why: a forgotten string otherwise shows up only as its key in front of players. Source: [ace3]
    AceLocale non-silent mode, [bt4] `find-locale-strings.lua`, [bigwigs] missing-localization job.
    **New.**
12. **Don't use the packager's `@localization@` substitution.** Why: it needs a CurseForge project
    and token, and CurseForge is parked. Source: [packager] README. **Follow** (matches the
    release scope).
13. **Settings: one vertical-list category (`Settings.RegisterVerticalLayoutCategory` plus proxy
    settings over `ns.db`), registered with `Settings.RegisterAddOnCategory`. Keep the category
    object and open it with `Settings.OpenToCategory(category:GetID())`.** Why: on 12.x the ID is
    a number and the name no longer works, and proxy settings leave defaults to us (rule 7).
    Source: [ui] `Blizzard_ImplementationReadme.lua` / `Blizzard_Settings.lua`, [ace3]
    AceConfigDialog. **New.**
14. **Addon compartment: register at runtime with `AddonCompartmentFrame:RegisterAddon{...}`,
    guarded by `if AddonCompartmentFrame`. Don't use the TOC `AddonCompartmentFunc`. No minimap
    button until someone asks.** Why: the TOC route needs a global function, and the compartment
    already covers the minimap. Source: [ui] `AddonCompartment.lua`, [omnicc], [wa]. **New**
    (the TOC route would *conflict* with our no-globals rule).
15. **TOC metadata: add `## IconTexture`, `## Category` (plus localized `Category-xxXX`) and
    `## X-License: MIT`. List only `## Interface` values we have tested.** Why: the icon is reused
    by the compartment and AddOn list, and untested Interface values hide breakage. Source:
    [wiki-toc], [omnicc] `OmniCC.toc`, [packager] README. **Follow** for Interface. **New** for
    the rest.
16. **A bare `/bpm` opens the main window. Subcommands stay in a registry. Unknown words print
    help.** Why: it's what players expect. Source: [omnicc].
    **Follow**, apart from what a bare `/bpm` does (it prints the version until a window exists).
17. **Coalesce bursty events (`SPELLS_CHANGED`, `UPDATE_MACROS`, `BAG_UPDATE`) into one refresh
    on the next frame (`RunNextFrame` / `C_Timer.After(0)`). No `OnUpdate` unless something is
    animating.** Why: these events fire in bursts and the UI only needs the final state. Source:
    [ace3] AceBucket/AceTimer, [ui] `FunctionUtil.lua`. **New.**
18. **Pool canvas widgets (nodes, sockets, wires) with `CreateFramePool` / `CreateObjectPool`,
    and reuse scratch tables in redraw paths.** Why: frames are never freed, and graph editing
    creates and drops many. Source: [ui] `Pools.lua`, [ace3] AceGUI recycling. **New.**
19. **Tests for `Core/` and `UI/` logic use one shared WoW stub (`tests/helpers/wow.lua`) with a
    fake `CreateFrame` that can fire events and a switchable `InCombatLockdown`. Load add-on files
    with `loadfile(path)(addonName, ns)` inside busted `insulate` blocks.** Why: the combat queue
    and migrations need tests too, and stubs mustn't leak between specs. Source: [ace3]
    `tests/wow_api.lua`, [wa] `tests/`. **New.**
20. **CI: also run the packager with `-d` on PRs to check the zip builds. Pin third-party actions
    to a commit SHA.** Why: catches `.pkgmeta` or TOC mistakes before a tag, and a moved tag
    can't change CI. Source: [wa] `pull_request.yml`, [packager]. **Conflict (minor):**
    `ci.yml` pins `actions/checkout@v4`, `leafo/gh-actions-lua@v11` and others by tag.
21. **When we add a library, pull it through `.pkgmeta` `externals` into `Libs/`. Don't commit a
    copy.** Why: we stay on upstream versions and the repo holds only our code. Source: [wa],
    [bigwigs] `.pkgmeta`. **Follow** (refines the existing "embedded under `Libs/`" rule). Note:
    with externals, busted and luacheck in CI need the libs fetched or stubbed.
22. **Detect Forever with `WOW_PROJECT_ID == WOW_PROJECT_CAMELOT` or a TOC
    `[AllowLoadGameType camelot]` line, never with build-number ranges.** Why: Blizzard defines
    the constant only on Camelot, while build numbers change. Source: [ui] `ProjectConstants.lua`,
    [wiki-toc]. Counter-example: [bt4] `GameTypes.lua`. **Follow.**

## Open questions (for the in-game test ticket)

- Are `EditMacro` / `CreateMacro` blocked under Midnight's non-combat restriction types
  (Encounter, ChallengeMode, Map) when `InCombatLockdown()` is false? If so, rule 3's queue
  should also wait for `ADDON_RESTRICTION_STATE_CHANGED`. Nothing primary documents this.
- Can `Settings.OpenToCategory` be called in combat? `OpenSettingsPanel` is flagged
  `HasRestrictions = true` ([ui]), but the flag isn't explained.
