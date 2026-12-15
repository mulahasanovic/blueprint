# Icon names and keywords for the icon picker

Research for issue #47: our macro icon picker gets every icon from `GetMacroIcons()` /
`GetMacroItemIcons()` as a bare file ID (27,714 of them in game, none with a name; harness case
`icons.named`). Search only works through the player's spellbook names. Which sources map icon
file IDs to names or keywords, and can we ship that data in our zip?

Researched 2026-11-28. Downloaded data was read as data only; nothing was run from it. Sizes and
counts below were measured by us on those downloads, unless a source is cited for them.

## Answer in brief

- **Use Blizzard's own file names, taken from the Forever build, and ship them as a
  load-on-demand data folder.** The client's `ManifestInterfaceData` table lists every interface
  file with its folder and file name. wago.tools exports it per build, including the Forever
  build `1.60.1.71139` ([wago-builds], [wago-mid-f]). Filtered to `Interface\Icons\`, it has
  **30,411** icons for Forever. Every one of them has the same name in wowdev/wow-listfile
  ([lf-interface]), so the two sources check each other.
- **Keywords come almost for free.** Icon names are already descriptive (`Spell_Fire_Fireball`,
  `Ability_Mount_PolarBear_Black`). A plain lower-case substring search on the name, which
  `UI/IconList.lua` already does, finds 521 icons for "fire", 344 for "shield" and 66 for "bear"
  in the Forever list. 17,817 names use CamelCase (`BullRush`), so splitting on `_` and on case
  changes gives whole words if we ever want word matching.
- **No runtime API maps ID → name.** `C_Texture.GetFilenameFromFileDataID` exists on Forever, but
  the wiki says it returns the string `"FileData ID {fileDataID}"`, not a path ([wiki-gffid]).
  `GetFileIDFromPath` goes the other way (path → ID) ([wiki-gfip]), which makes it a good in-game
  check of our data, not a source for it.
- **Hand-written keywords exist but are old and small.** AdvancedIconSelector's keyword data
  (MIT) has rich keywords ("red silver pierce puncture bloody...") for **2,861** icons, last
  updated March 2013 ([ais-kwd]). All 2,861 names still exist today. It could be an optional
  extra layer, with its MIT notice. It is not enough on its own (about 9% of icons).
- **The ready-made table (Townlong-Yak IconFileNames) is the easiest, but states no licence.**
  It holds the same names (33,091 retail icons, all matching) and is what LargerMacroIconSelection
  pulls in ([tly-page], [lmis-pkgmeta]). With no licence we should not copy it into our zip.
  Generating our own file from Blizzard's table gives the same result.
- **Cost:** about 1.28 MB on disk (about 260 KB compressed) and about **1.2 MB of Lua memory** if
  kept as one string, against about **4.8 MB** as a `{ [id] = name }` table (measured in stock
  Lua 5.1, see *Shipping and size*). Load it only when the player first types in the search box.
- **Licences, in short:** wow-listfile and the wago.tools exports state no licence; the data is
  Blizzard's own file names, which many add-ons ship. AdvancedIconSelector data is MIT (keep the
  notice). LargerMacroIconSelection is GPL-3.0, so we must not copy its code. This is a reading of
  the stated terms, not legal advice.

## Sources

| Ref | Source | Trust |
|---|---|---|
| [lf-readme] | wowdev/wow-listfile README, https://github.com/wowdev/wow-listfile/blob/master/README.md | Primary (the project's own docs) |
| [lf-repo] | GitHub API, https://api.github.com/repos/wowdev/wow-listfile (licence field `null`, no LICENSE file in the tree) and its file tree | Primary |
| [lf-rel] | Releases, https://github.com/wowdev/wow-listfile/releases (latest `202611251712`, 2026-11-25) | Primary |
| [lf-interface] | `parts/interface.csv`, https://raw.githubusercontent.com/wowdev/wow-listfile/master/parts/interface.csv (11,470,882 bytes, downloaded 2026-11-28) | Primary data (community-maintained) |
| [lf-commits] | Commit history of `parts/interface.csv`, https://github.com/wowdev/wow-listfile/commits/master/parts/interface.csv | Primary |
| [wago-builds] | wago.tools build list, https://wago.tools/api/builds/latest (product `wowf`, version `1.60.1.71139`, 2026-11-25) | Primary data (extracted from Blizzard's CDN) |
| [wago-mid-f] | `ManifestInterfaceData` for Forever, https://wago.tools/db2/ManifestInterfaceData/csv?build=1.60.1.71139 (served as `ManifestInterfaceData.1.60.1.71139.csv`, 8,780,683 bytes) | Primary data (Blizzard's DB2, exported) |
| [wago-mid-r] | `ManifestInterfaceData`, latest, https://wago.tools/db2/ManifestInterfaceData/csv (served as `ManifestInterfaceData.12.1.7.71087.csv`) | Primary data |
| [tly-page] | Townlong-Yak IconFileNames, https://www.townlong-yak.com/addons/iconfilenames | Primary (author's page) |
| [tly-git] | Its data repo, https://www.townlong-yak.com/addons.git/iconfilenames (one commit, 2026-10-19, one file `IconFileNames.lua`, 1,284,437 bytes) | Primary data |
| [lmis] | LargerMacroIconSelection, https://github.com/Ketho/LargerMacroIconSelection (`LICENSE` is GPL-3.0-or-later) and https://www.wowace.com/projects/larger-macro-icon-selection | Primary |
| [lmis-pkgmeta] | Its `.pkgmeta` and `Data/LargerMacroIconSelectionData.toc`, same repo | Primary |
| [ais-cf] | AdvancedIconSelector on CurseForge, https://www.curseforge.com/wow/addons/advancediconselector ; LibAdvancedIconSelector-1.0, https://www.curseforge.com/wow/addons/libadvancediconselector-1-0 | Primary (project pages) |
| [ais-kwd] | `AdvancedIconSelector-KeywordData.lua` and `.toc`, https://repos.wowace.com/wow/advancediconselector/trunk/AdvancedIconSelector-KeywordData/ (SVN revision 29) | Primary data |
| [lais-readme] | LibAdvancedIconSelector `Readme.txt` (copy inside LMIS), https://github.com/Ketho/LargerMacroIconSelection/blob/master/Libs/LibAdvancedIconSelector-1.0-LMIS/Readme.txt | Primary |
| [bis] | BetterIconSelect, https://www.curseforge.com/wow/addons/bettericonselect | Primary (project page) |
| [mtk] | MacroToolkit, https://github.com/NumyAddon/MacroToolkit (`.pkgmeta`, `MacroToolkitIcons/MacroToolkitIcons.toc`, `MacroToolkit/modules/textures.lua`) | Primary |
| [bir-api] | Ketho/BlizzardInterfaceResources `forever` branch, `Resources/GlobalAPI.lua`, https://github.com/Ketho/BlizzardInterfaceResources/blob/forever/Resources/GlobalAPI.lua (1.60.1 (70938)) | Primary data, dumped from the client |
| [ui-tex] | Blizzard UI source, Forever 1.60.1 (71139), `Blizzard_APIDocumentationGenerated/TextureUtilsDocumentation.lua`, https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/TextureUtilsDocumentation.lua | Primary (shipped client code) |
| [wiki-gffid] | https://warcraft.wiki.gg/wiki/API_C_Texture.GetFilenameFromFileDataID (last edited 2026-08-10) | Community reference |
| [wiki-gfip] | https://warcraft.wiki.gg/wiki/API_GetFileIDFromPath (last edited 2026-08-10) | Community reference |

## 1. Blizzard's `ManifestInterfaceData` (via wago.tools)

**What it is.** A client data table with three columns, `ID,FilePath,FileName`, for example
`130646,Interface\AbilitiesFrame\,UI-AbilityPanel-BotLeft.blp` ([wago-mid-f]). The ID is the
file data ID, the same number `GetMacroIcons()` returns. Names keep Blizzard's own casing.

**Coverage for Forever.** wago.tools lists a product `wowf` at `1.60.1.71139` ([wago-builds]),
the same build number as the Forever UI source we already use ([ui-tex]). Its table has
**30,411** rows under `Interface\Icons\` ([wago-mid-f]). We compared it with the other sources:

| Compared with | Shared IDs | Same name | Only in Forever table |
|---|---|---|---|
| Retail `ManifestInterfaceData` 12.1.7 (33,114 icons) [wago-mid-r] | 30,126 | all | 285 |
| wow-listfile icons [lf-interface] | 30,411 | all | 0 |
| Townlong-Yak IconFileNames, retail rows [tly-git] | 30,123 | all | 288 |

So retail data covers almost all Forever icons, but 285 icons are in Forever's table and not in
today's retail one (removed from retail, or Forever-only; we didn't check which). Using the
Forever build's own table avoids the question.

**Size.** The full CSV is 8.8 MB. The icon rows, reduced to `id;name` in lower case with the
folder and `.blp` dropped, are 1,277,209 bytes for retail (about 260 KB gzipped), and about 8%
fewer for Forever. Average name length is 29 characters.

**Licence.** Neither wago.tools nor Blizzard states a licence for this export. We couldn't read
wago.tools' own pages (HTTP 403 to our fetcher), so any terms of use there are **unverified**.
The content is Blizzard's file names: a list of short facts that add-ons such as LargerMacroIconSelection
and MacroToolkit already ship ([lmis-pkgmeta], [mtk]).

**Update path.** Re-export for a new Forever build (`?build=<version>` on the CSV URL), filter,
regenerate. One download per Forever patch. A small dev script under `scripts/` could do it; it
needs network access, so it shouldn't run in CI on every push.

**Odd rows.** 310 of the 30,411 Forever names contain characters other than `a-z0-9_` (spaces,
`-`, `.tga`). For example `inv_iron horde elekk`, `inv_misc_ selfiecamera_01` and
`inv-mount_raven_54`. The generator must quote these correctly and must not assume `_` only.

## 2. wowdev/wow-listfile

**What it is.** A community list of WoW file names keyed by file data ID ([lf-readme]). Format is
`id;path`, e.g. `132089;Interface/ICONS/Ability_Ambush.blp` ([lf-interface]). The README warns
that names which can't be verified (most files since 8.2) "can change their name at any time",
and offers a *verified* listfile for stable names ([lf-readme]).

**Licence.** None. The repo has no LICENSE file and GitHub reports no licence ([lf-repo]).
Without a licence the default is "all rights reserved" for anything creative in it. File names
taken from the game are mostly facts, but we can't rely on a licence here.

**Size and updates.** The release `community-listfile.csv` is 153,986,797 bytes and
`verified-listfile.csv` 73,623,367 bytes (release `202611251712`) ([lf-rel]). There were five
releases between 2026-11-20 and 2026-11-25 ([lf-rel]), and `parts/interface.csv` was changed ten
times between 2026-10-27 and 2026-11-21 ([lf-commits]). So it updates several times a week.

**Getting only icons.** Don't download the 154 MB file. `parts/interface.csv` (11.5 MB) holds all
`Interface/` rows ([lf-interface]). Keep rows whose path starts with `interface/icons/` (case
varies, e.g. `Interface/ICONS/`) and ends in `.blp`. That gives **33,802** icons; another 3,227
rows in that folder are `.meta`, `.m2` and similar files we don't want. 47 names contain
placeholders such as `unk`, `autogen` or a long number.

**Use for us.** A cross-check, not the main source: every Forever icon name in
`ManifestInterfaceData` matched it exactly (section 1). It has no build tag, so it can't say which
icons exist on Forever.

## 3. Townlong-Yak IconFileNames

**What it is.** "A table mapping icon file IDs to file names within the Interface/Icons
directory", version 8.8.2, "Compatible with 12.1.5+3", latest release 2026-10-19, "All client
flavors are supported" ([tly-page]). The data repo has one commit and one file,
`IconFileNames.lua` ([tly-git]).

**Format.** A Lua file that parses one long string at load: each line is a flags digit, the ID and
the lower-case name, e.g. `85351056 10_2_raidability_black`. The first hex digit says which game
flavours have the icon, and mainline rows use `8`–`f` ([tly-git]). 33,143 rows in all, 33,091 for
mainline, all matching the retail names above.

**Licence.** None stated on the page ([tly-page]) or in the repo ([tly-git]). The author isn't
named on the page; LargerMacroIconSelection's TOC credits "foxlit" ([lmis-pkgmeta]).

**Who uses it.** LargerMacroIconSelection pulls it in at packaging time through `.pkgmeta`
`externals` and moves it into a load-on-demand folder `LargerMacroIconSelectionData`
([lmis-pkgmeta]).

**Verdict.** It's good data and a good design (one string, parsed on demand, keyed by flavour).
Without a licence we shouldn't redistribute it. Building our own file from section 1 gives the
same content with Forever's exact set.

## 4. AdvancedIconSelector keyword data (LibAdvancedIconSelector)

**What it is.** The keyword file that comes with AdvancedIconSelector, by Darthyl
(David Forrester) ([ais-cf]). The project page says it "specifies search terms for the 1200+
icons"; the data file we downloaded has **2,861** entries, keyed by lower-case icon name, not by ID
([ais-kwd]). For example:
`["ability_backstab"] = "red silver pierce puncture bloody steel metal sword blade weapon ..."`.
Many entries also tag the spells that use the icon (`spell:backstab(rogue)`).

**How it was made.** By hand, in the author's in-game "Icon Keyword Editor": the file says
"Everything below this line has been automatically generated by the Icon Keyword Editor"
([ais-kwd]), and the project page says "There's no way I can ever enter every single word you
could ever think of for every single icon" ([ais-cf]).

**Age.** Keyword data version 1.0.7, revision 12, `## Interface: 50200`, dated March 12, 2013
([ais-kwd]). Both CurseForge projects are marked *Abandoned* ([ais-cf]).

**Coverage today.** All 2,861 names still exist in the current listfile icon set (our
comparison). It covers about 9% of Forever's 30,411 icons, and nothing added after Mists of
Pandaria. It has 44 entries mentioning "bear".

**Licence.** MIT; the copyright and permission notice must be kept in copies ([ais-kwd],
[lais-readme]). The file's own header asks bundlers to rename the folder and keep it load-on-demand
rather than embed it ([ais-kwd]); that matters only if we used the library itself.

**Size.** 376,300 bytes.

**Use for us.** Optional. We could merge its keywords into our generated data (keyed by name, so
it joins on the names from section 1), keeping the MIT notice. We don't need the library; its
search code is the part LargerMacroIconSelection and MacroToolkit embed ([lmis], [mtk]).

## 5. Other add-ons (prior art)

- **LargerMacroIconSelection** (Xinhuan, Ketho): adds a search box to the Blizzard icon picker,
  last release 1.11.0 on 2026-01-24, GPL-3.0-or-later ([lmis]). Data comes from Townlong-Yak
  (section 3); search code is a copy of LibAdvancedIconSelector. GPL, so we read it for ideas only.
- **BetterIconSelect**: a fork of AdvancedIconSelector that "created and included LibIconPath to
  make it work with Legion", MIT, last updated 2017-09-05 and discontinued ([bis]). Too old.
- **MacroToolkit**: ships a load-on-demand `MacroToolkitIcons` folder whose TOC loads
  `MacroToolkit/modules/textures.lua` (461,695 bytes), a `MacroToolkit.TextureNames` table
  "Based on info from https://www.townlong-yak.com/framexml/live/Helix/ArtTextureID.lua", cut down
  to icons ([mtk]). Its keys don't look like icon file IDs (`[5]="Bracer ChallengePriest"`); we
  didn't check further. No LICENSE file was found. Its TOC already lists `16001`, so it targets
  Forever ([mtk]).

## 6. Runtime APIs on a 12.x / Forever client

- `C_Texture.GetFilenameFromFileDataID(fileDataID)` is in the Forever API list ([bir-api]) and in
  Blizzard's docs, returning a non-nil `filename` string, `SecretArguments = "AllowedWhenUntainted"`
  ([ui-tex]). The wiki says the string has the form `"FileData ID {fileDataID}"` ([wiki-gffid]),
  so it gives no path. **Unverified on Forever**: the in-game check below prints a few.
- `GetFileIDFromPath(filePath)` maps path → ID, e.g. `GetFileIDFromPath("Interface/Icons/Temp")`
  returns 136235; unknown paths return negative temporary IDs ([wiki-gfip]). It's in the Forever
  API list ([bir-api]). It can't list names, but it can **confirm** that a name in our data belongs
  to that ID on the player's client.
- `C_Texture.GetAtlasInfo` and friends cover atlases, not icon files ([ui-tex]). Nothing in the
  Forever API list maps an ID to a path ([bir-api]).
- `GetMacroIcons()` returns bare IDs on Forever (harness case `icons.named`, 27,714 icons).

## Shipping and size

**Licence terms for bundling.**

| Data | Licence | What we'd need |
|---|---|---|
| `ManifestInterfaceData` names (wago.tools) | none stated (Blizzard's names) | nothing formal; credit the source in a `NOTICE` or the data file header |
| wow-listfile | none (no LICENSE) | use only as a cross-check, not as shipped data |
| Townlong-Yak IconFileNames | none stated | don't ship |
| AdvancedIconSelector keywords | MIT | keep the copyright and permission notice with the data |
| LargerMacroIconSelection code | GPL-3.0+ | don't copy (it would make our add-on GPL) |

None of these is share-alike except LMIS's GPL code, which we don't need.

**Where to put it.** Two options:

1. **A separate load-on-demand add-on folder**, e.g. `BlueprintMacro_IconNames/` with
   `## LoadOnDemand: 1`, loaded with `C_AddOns.LoadAddOn` the first time the player types in the
   search box. Memory is used only by players who search, and only from then on. This is what
   LargerMacroIconSelection and MacroToolkit do ([lmis-pkgmeta], [mtk]). Cost: our zip gets a
   second top-level folder (`.pkgmeta` `move-folders`), so `scripts/install.sh` and the
   "clean `BlueprintMacro/` folder" rule in `CLAUDE.md` need updating.
2. **A file inside our add-on**, listed in the TOC. Simpler packaging, but the data loads at every
   login for every player, searching or not. WoW add-ons only load files listed in a TOC (there is no
   `loadfile` in game; **unverified** on Forever, not checked here), so "inside our folder but on
   demand" isn't an option.

Option 1 is the better fit.

**Memory.** Measured with stock Lua 5.1.5 (64-bit, `nickblah/lua:5.1-luarocks-alpine` Docker
image), on the 33,360 retail listfile rows whose names use only `a-z0-9_`, after a full garbage collection:

| Layout | File size | Lua memory |
|---|---|---|
| One string, `"id=name\n..."`, searched with `string.find` / `gmatch` | 1.29 MB | **about 1.2 MB** |
| A table `{ [id] = "name", ... }` | 1.43 MB | **about 4.8 MB** |

Forever's 30,411 rows will be about 10% less. WoW's Lua is a modified 5.1, so in-game numbers may
differ (**unverified**). Townlong-Yak's file parses its string into a table at load ([tly-git]),
so it pays the table cost. For a search box, keeping the string and scanning it per query (or
building an ID → name table only for the icons shown) is cheaper. (The 33,000-entry table
constructor did load in stock Lua 5.1, so size limits aren't the problem; memory is.)

## Open questions

- Does `C_Texture.GetFilenameFromFileDataID` really return `"FileData ID N"` on Forever, or a
  path? (in-game check below)
- How many of the 27,714 picker icons have a name in the Forever `ManifestInterfaceData` set? We
  expect nearly all, since that set has 30,411 icons, but only the game can say.
- Do the names match what the client itself thinks? `GetFileIDFromPath` answers that.
- Do we also want AdvancedIconSelector's 2,861 hand-written keyword lists (colours, shapes,
  "bloody")? They help for words that aren't in file names, but cover only old icons.
- Where does the generator script live, and do we commit the generated file or build it at
  release time? Committing it keeps CI offline; it changes once per Forever patch.
- Packaging a second folder changes our zip layout and `scripts/install.sh` allow-list.
- The 285 Forever icons missing from today's retail table: removed from retail or Forever-only?
  Not needed if we use Forever's own table.

## Suggested in-game check (`/bpm debug`)

Add an auto case next to `icons.named`, e.g. `icons.coverage`, that loads the candidate data
(for the test, a small sample file under `Debug/` with, say, 500 `id;name` rows picked from the
generated data) and reports:

1. `total`: the number of unique IDs from `GetMacroIcons` + `GetMacroItemIcons` (+ the two
   `Loose` variants).
2. `named`: how many of those IDs have a name in the full data. For a test build without the full
   file, count only against the sample's IDs: how many sample IDs appear in the picker list.
3. `confirmed`: for each sample row, `GetFileIDFromPath("Interface\\Icons\\" .. name) == id`;
   report confirmed / mismatched / negative (unknown path), with the first three mismatches.
4. Three calls of `C_Texture.GetFilenameFromFileDataID(id)` on picker icons, printed as returned,
   to settle question one.

Pass if `confirmed` is all or nearly all of the sample and `named / total` is above 99%. With the
real data file, step 2 can count every picker ID directly.
