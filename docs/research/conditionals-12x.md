# Macro conditionals on the 12.x client (WoW: Forever)

Research for issue #2: which macro conditionals the Mainline 12.x client (and so WoW: Forever 1.60.1) supports, their aliases and argument formats, and which slash commands accept them.

Researched 2026-11-26. Glossary terms (Condition, Condition group, Clause, Target override, Action) follow `CONTEXT.md`.

## Answer in brief

- **38 Conditions**, with 6 aliases (`stance`=`form`, `worn`=`equipped`, `mod`=`modifier`, `btn`=`button`, `bar`=`actionbar`, plus `target=`=`@` for the Target override). Source: [Warcraft Wiki: Macro conditionals][wiki-cond].
- **Every Condition takes the `no` prefix** (`nodead`, `nomod`, `nocombat`, ...). The wiki states the rule globally and lists no exceptions ([wiki-cond]).
- **No Condition was added, removed or renamed in Midnight (12.0.x–12.1.x).** None of the official 12.0.0, 12.0.5, 12.0.7, 12.1.0 or 12.1.5 API notes mention one. The most recent addition is `house` (11.2.7). The last removal was `talent` (10.0.0). ([wiki-cond], [n1200], [n1205], [n1207], [n1210], [n1215])
- Midnight changes *next to* conditionals: `/tm ~N` (12.0.7, mark only if unmarked), `/tm [cond] N` and `/outfit [cond] N` stopped throwing Lua errors (12.0.5), and macros can no longer use various chat-channel APIs (12.0.5). Secret values do not affect conditionals, because the client evaluates them in C (`SecureCmdOptionParse`), not in add-on Lua.
- **69 English slash commands (56 secure + 13 ordinary, plus aliases) run their argument through `SecureCmdOptionParse`**, so they accept conditionals. This was checked against Blizzard's own UI code for the Forever build. List below.

## Sources

| Ref | Source | Trust |
|---|---|---|
| [wiki-cond] | https://warcraft.wiki.gg/wiki/Macro_conditionals (raw wikitext, last edited 2025-10-27) | Community-maintained reference. The canonical list of conditionals, since Blizzard publishes none. |
| [wiki-sco] | https://warcraft.wiki.gg/wiki/Secure_command_options (last edited 2026-10-15) | Same. Covers syntax and evaluation order. |
| [wiki-cmd] | https://warcraft.wiki.gg/wiki/Macro_commands | Same. |
| [ui-forever] | Blizzard UI source, `forever` branch, build 1.60.1 (71139), mirrored at https://github.com/Gethe/wow-ui-source/tree/forever. Mainly `Interface/AddOns/Blizzard_ChatFrameBase/Shared/SlashCommands.lua`, `.../Mainline/SlashCommandsOverrides.lua`, `.../Shared/CastSequenceManager.lua`, `.../Shared/CastRandomManager.lua`, `Blizzard_ChatFrame/Shared/ClassTalentHelper.lua` | Primary (Blizzard's shipped code) |
| [gs-forever] | Forever `GlobalStrings` enUS, https://github.com/Ketho/BlizzardInterfaceResources/blob/forever/Resources/GlobalStrings/enUS.lua (the `SLASH_*` strings) | Primary data, extracted from the client |
| [n1200] [n1205] [n1207] [n1210] [n1215] | Official API notes, mirrored at https://warcraft.wiki.gg/wiki/Patch_12.0.0/API_changes/notes, `.../Patch_12.0.5/API_changes/notes`, `.../Patch_12.0.7/API_changes/notes`, `.../Patch_12.1.0/API_changes/notes`, `.../Patch_12.1.5/API_changes/notes` | Primary (Blizzard posts, quoted) |
| [n1601] | https://warcraft.wiki.gg/wiki/Patch_1.60.1/API_changes and `/notes` (Forever 1.60.1) | Primary (quoted Blizzard posts) plus a generated diff |

**Limitation.** Conditionals are parsed inside the game client (C++), not in the Lua UI. No primary source lists them. The table below comes from the wiki. Cross-checks against Blizzard sources are noted where they exist.

## Target override (not a Condition)

The `@unit` / `target=unit` part of a Condition group. It sets which unit the group's unit-based Conditions test, and which unit the Action is aimed at. It does not change the player's real target. ([wiki-cond], [wiki-sco])

| Form | Meaning | Notes |
|---|---|---|
| `@unitId` | Any unit token: `player`, `target`, `focus`, `mouseover`, `pet`, `party1`–`4`, `raid1`–`40`, `arena1`–`5`, `boss1`–`5`, plus `target` suffixes (`targettarget`, `focustarget`, ...) | Default when absent: `target` |
| `target=unitId` | Alias of `@unitId` | The compiler should emit `@` (shorter) |
| `@cursor` | Cast at the ground under the cursor (ground-targeted spells) | Added in 7.1.0 |
| `@none` | Suppress auto self-cast, so a targeting cursor appears | |

Caveat: Midnight makes unit identity secret to add-ons in instances ([n1205]). This does not affect macros, since the client resolves `@unit` itself.

## Conditions

Legend for **Args**:
- `none`: bare keyword.
- `opt:` the argument is optional.
- `list`: `/`-separated alternatives, any of which matches (OR). For example `form:1/2`, `mod:shift/ctrl`, `spec:1/3`.

**No?**: whether the `no` prefix works. Yes for all, per [wiki-cond].

**Tests**: which unit the Condition checks. *Unit* means the Target override, defaulting to `@target`. *Player* means always you, whatever the `@unit`. *UI* means the interface or input state.

| Canonical | Aliases | Args | No? | Tests | Meaning (one line) | Category | Caveats |
|---|---|---|---|---|---|---|---|
| `exists` | — | none | Yes | Unit | The unit exists | unit/target | `[@mouseover,exists]` is the usual mouseover guard |
| `help` | — | none | Yes | Unit | The unit exists and can take helpful spells (friendly) | unit/target | `nohelp` ≠ `harm` (neutral or no unit) |
| `harm` | — | none | Yes | Unit | The unit exists and can be attacked | unit/target | |
| `dead` | — | none | Yes | Unit | The unit exists and is dead or a ghost | unit/target | `nodead` is also true when no unit exists. Explain carefully. |
| `party` | — | none | Yes | Unit | The unit is in your party (not yourself) | unit/target | |
| `raid` | — | none | Yes | Unit | The unit is in your raid | unit/target | |
| `unithasvehicleui` | — | none | Yes | Unit | The unit is in a vehicle | unit/target | |
| `advflyable` | — | none | Yes | Player | The area allows Skyriding (advanced flying) | state | Added in 10.0.7. **Forever:** whether Skyriding exists in Forever is unverified, so this may always be false. Check in game. |
| `canexitvehicle` | — | none | Yes | Player | In a vehicle you can leave | state | |
| `channeling` | — | opt: spell name (list) | Yes | Player | Channeling any spell, or the named one | state | The argument is a localized spell name, so it must be resolved from the spell ID when compiling |
| `combat` | — | none | Yes | Player | You are in combat | state | |
| `equipped` | `worn` | item type/subtype (list) | Yes | Player | You have an item of that type equipped (e.g. `Shields`, `Two-Handed Swords`) | equipment | Item-type names are localized (see wiki `itemType`) |
| `flyable` | — | none | Yes | Player | The zone allows flying | state | The wiki flags it as unreliable in Wintergrasp |
| `flying` | — | none | Yes | Player | Mounted or in flight form, and in the air | state | |
| `form` | `stance` | opt: number (list) | Yes | Player | In a shapeshift form, stance, aura or presence. With a number, that form's index (`0` = none). | form/stance | Indexes depend on class and spec, and differ by spec (see `GetShapeshiftForm`). Explaining them needs a per-class table. |
| `group` | — | opt: `party`/`raid` | Yes | Player | You are in a group (or specifically a party or raid) | group | |
| `indoors` | — | none | Yes | Player | You are indoors | state | |
| `outdoors` | — | none | Yes | Player | You are outdoors | state | |
| `known` | — | spell name or spell ID (list) | Yes | Player | You know the spell (talent or learned) | state | Added in 10.0.2. Also works with `#showtooltip`. Prefer the ID form: it is locale-independent and matches our ID-based model. |
| `mounted` | — | none | Yes | Player | You are mounted | state | |
| `pet` | — | opt: pet name or family (list) | Yes | Player | You have a pet out (with that name or creature family) | state | Family names are localized |
| `petbattle` | — | none | Yes | Player | You are in a pet battle | state | |
| `pvpcombat` | — | none | Yes | Player | PvP talents are active (usable) | state | Added in 7.3.0. **Forever:** War Mode is disabled (`C_PvP.IsWarModeFeatureEnabled` returns false, per [n1601]), so whether this ever fires outside instanced PvP is unverified |
| `resting` | — | none | Yes | Player | You are in a rested area (inn or city) | state | |
| `spec` | — | number (list) | Yes | Player | Your active specialization index is N | state | Index 1–4 is the spec order shown in the talent UI |
| `stealth` | — | none | Yes | Player | You are stealthed | state | |
| `swimming` | — | none | Yes | Player | You are swimming (submerged) | state | |
| `actionbar` | `bar` | number (list) | Yes | UI | Action bar page N is showing | other | |
| `bonusbar` | — | opt: number (list) | Yes | UI | A bonus bar is active (stance, form or possess bars; e.g. `bonusbar:5` = possess/override) | other | Mostly used by bar add-ons and state drivers |
| `button` | `btn` | number or virtual-click name (list) | Yes | UI | The macro was triggered with mouse button N (1 L, 2 R, 3 M, 4, 5, ...) or a virtual click | modifier | Key bindings count as button 1 |
| `cursor` | — | none | Yes | UI | You are dragging something on the cursor (spell, item, macro, ...) | other | |
| `extrabar` | — | none | Yes | UI | The Extra Action Button or bar is shown | other | |
| `modifier` | `mod` | opt: key or action (list) | Yes | UI | A modifier is held: any (bare `mod`), or `shift`, `ctrl`, `alt`, `lshift`, `rshift`, `lctrl`, `rctrl`, `lalt`, `ralt`, or a modified-click action | modifier | Action names in the Forever UI include `SELFCAST`, `FOCUSCAST`, `MOUSEOVERCAST`, `AUTOLOOTTOGGLE`, ... ([ui-forever] `<ModifiedClick action=...>`). Users can rebind these, so explain them by name, not by key. `nomod` is very common. |
| `overridebar` | — | none | Yes | UI | The override bar replaces the main bar | other | |
| `possessbar` | — | none | Yes | UI | The possess bar is shown | other | |
| `shapeshift` | — | none | Yes | UI | A temporary shapeshift bar replaces the main bar | other | |
| `vehicleui` | — | none | Yes | UI | The vehicle UI is active | other | |
| `house` | — | opt: `inside`, `plot`, `editor`, `neighborhood` (list) | Yes (assumed) | UI | Player Housing state. Bare `house` = `inside/plot`. | other | Added in 11.2.7. **Forever:** the Housing UI add-ons still ship in the Forever UI source, but whether Housing is playable in Forever is unverified. `no` prefix support is assumed from the global rule. |

### Removed or never-current

| Name | Status | Source |
|---|---|---|
| `talent:row/col` | Added in 6.0.2, **removed in 10.0.0**. Old guides still use it. The Validator should flag it as unsupported and suggest `known:<spellID>`. | [wiki-cond] Patch changes |

### Parsing notes for our Lexer/Parser (from [wiki-sco])

- Conditions inside one `[...]` are separated by `,` and ANDed. Several `[...][...]` groups on one Clause are ORed. `[]` (empty) always matches. A Clause with no group behaves as `[]`.
- Clauses are separated by `;` and evaluated in order. The first matching group wins and returns the Clause's value plus its Target override.
- A Clause value may not contain `[`, `]` or `;`.
- Argument separator: `:` after the name. Alternatives are separated by `/`.
- Old guides sometimes write spaces inside brackets (`[ mod:shift , @focus ]`), and `target=` instead of `@`. Both are accepted (fixtures should cover them). *The tolerance for whitespace inside brackets is common knowledge, not stated on the wiki pages read. Confirm in game.*

## Slash commands that accept conditionals

Method: every command whose handler passes its argument to `SecureCmdOptionParse` in the Forever UI source [ui-forever]. Slash strings (enUS) come from [gs-forever]. Most are **secure commands** (registered in `SecureCmdList` through `CheckAddSecureSlashCommand`). These can run protected actions from a macro in combat. A few ordinary (`SlashCmdList`) commands also parse conditionals.

### Secure commands that parse conditionals

| Group | Commands (aliases) |
|---|---|
| Casting | `/cast` (`/spell`), `/use`, `/castsequence`, `/castrandom`, `/userandom`, `/usetoy`, `/stopcasting`, `/stopspelltarget`, `/cancelqueuedspell` (`/cqs`), `/cancelaura`, `/cancelform`, `/stopmacro` |
| Attack | `/startattack`, `/stopattack` |
| Targeting | `/target` (`/tar`), `/targetexact`, `/targetenemy`, `/targetenemyplayer`, `/targetfriend`, `/targetfriendplayer`, `/targetparty`, `/targetraid`, `/targetlasttarget`, `/targetlastenemy`, `/targetlastfriend`, `/cleartarget`, `/assist` (`/a`), `/focus`, `/clearfocus` |
| Equipment | `/equip` (`/eq`), `/equipslot`, `/equipset` |
| Action bars | `/changeactionbar`, `/swapactionbar` |
| Pet | `/petattack`, `/petfollow`, `/petmoveto`, `/petstay`, `/petpassive`, `/petdefensive`, `/petassist`, `/petaggressive`, `/petautocaston`, `/petautocastoff`, `/petautocasttoggle` |
| Raid roles | `/maintank` (`/mt`), `/maintankoff` (`/mtoff`), `/mainassist` (`/ma`), `/mainassistoff` (`/maoff`) |
| Markers / pings | `/worldmarker` (`/wm`), `/clearworldmarker` (`/cwm`), `/ping`, `/pingspell`, `/pingitem` |
| Other | `/click`, `/duel` |

### Ordinary commands that also parse conditionals

`/targetmarker` (`/tm`), `/dismount`, `/leavevehicle`, `/summonpet` (`/sp`), `/randompet`, `/randomfavoritepet` (`/rfp`), `/dismisspet` (battle pet), `/outfit`, `/settitle`, `/loadoutname` (`/lon`), `/loadoutindex` (`/loi`), `/specname` (`/spn`), `/specindex` (`/spi`).

### Secure commands that do **not** parse conditionals

`/forfeit` (`/concede`, `/yield`), `/petdismiss`, `/abandon`, `/logout` (`/camp`), `/quit` (`/exit`), and the guild commands (`/gpromote`, `/gdemote`, `/gremove`, `/gleader`, `/gquit`, `/gdisband`). A `[...]` on these is passed through as plain text. The Validator should warn that conditions there are ignored.

Notes:
- `/castsequence` returns early in Plunderstorm only ([ui-forever] `CastSequenceManager.lua`). The known `reset=` problems are a separate ticket.
- `/stopmacro` and `/stopcasting` ignore the Clause value and use only whether a group matched ([wiki-sco]).
- `/target`, `/focus`, `/assist` and `/startattack` use the Target override as the unit, so `/focus [@mouseover,exists][]` is meaningful.
- `PET_DEFENSIVEASSIST` is registered with a conditional-parsing handler, but the Forever GlobalStrings have no `SLASH_PET_DEFENSIVEASSIST*` string, so no typed slash command reaches it.
- `/tm` prefixes (12.0.7, present in Forever source): `!N` = don't toggle off if already that marker, `~N` = only mark if the unit has no marker ([n1207], [ui-forever]).
- Meta lines `#showtooltip` / `#show` accept conditionals too (handled in C). 12.1.5 changed pinging a `#showtooltip` macro to ping its spell ([n1215]).
- Side finding: in this UI source the macro slot limits are `Constants.MacroConsts.MAX_ACCOUNT_MACROS` / `MAX_CHARACTER_MACROS` (`Blizzard_MacroUI.lua`), not bare globals.

## Open questions (need an in-game check on Forever)

1. Confirm no undocumented conditionals exist: the list is wiki-sourced and the parser is in C. A quick test is to `/run print(SecureCmdOptionParse("[foo] a; b"))` for unknown names. Find out whether unknown Conditions error or evaluate false.
2. `advflyable`: does Skyriding exist on Forever?
3. `house:*`: is Housing active on Forever?
4. `pvpcombat` with War Mode disabled.
5. `no` prefix on `house` and `known` (assumed from the global rule).
6. Whitespace tolerance inside `[...]` and around `:`/`/`.
7. Whether `help`/`harm`/`exists` against `@mouseover` behave differently under Midnight's unit-identity secrecy. Expected no, since that secrecy applies to add-on Lua, not to the client's conditional evaluation.
