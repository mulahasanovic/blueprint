# Releasing

Releases go to **GitHub Releases** and the add-on stores (see [below](#the-add-on-stores)). One branch, `main`, with SemVer tags.
Changelogs come from Conventional Commits: `CHANGELOG.md` for players (only `Player:` lines) and
`docs/CHANGELOG-dev.md` for developers (every commit).

## A full release, or the first alpha

1. On an up-to-date, clean `main`:

   ```bash
   scripts/release.sh prepare 0.2.0
   ```

   This prepends the version's section to both changelogs on `release/v0.2.0` and opens a
   `chore(release): v0.2.0` PR. For the first release, `v0.1.0-alpha.1`, add `--baseline`: the
   developer entry becomes "Initial development, see git history", and the player notes are a draft
   to rewrite by hand.
2. Polish the player wording in `CHANGELOG.md` on the PR, then merge it.
3. Tag it, signed with your key:

   ```bash
   scripts/release.sh tag 0.2.0
   ```

4. The **Release** workflow (`.github/workflows/release.yml`) runs on the tag. It takes this version's
   section of `CHANGELOG.md` as the notes, builds the zip with the BigWigs packager, and publishes the
   GitHub Release. Check it with `gh run list --workflow release.yml`.

## An alpha or beta

Tag it directly, no PR: `scripts/release.sh tag 0.2.0-beta.1`. The workflow generates the player
notes from `Player:` lines since the last full release and publishes a **pre-release**. Nothing is
committed. `ignore_tags = "alpha|beta"` in both cliff configs means the next full release's notes
cover the whole cycle.

## The add-on stores

The same workflow uploads the same zip and notes to each store whose project ID is in
`BlueprintMacro.toc`. Without its line, a store is skipped.

| Store | Line in the TOC | Secret on GitHub | Uploaded by |
|---|---|---|---|
| CurseForge | `## X-Curse-Project-ID: 123456` | `BPM_CURSE_GITHUB` | the packager |
| Wago Addons | `## X-Wago-ID: abcd1234` | `WAGO_ADDON_API` | the packager |
| WoWInterface | `## X-WoWI-ID: 12345` | `BPM_WOWINTERFACE_GITHUB` | `scripts/upload-wowinterface.sh` |

The IDs are public, the keys aren't: they're only in the repository's secrets. CurseForge and Wago mark
alphas and betas by the tag's name; WoWInterface has no such mark.

Changelogs: CurseForge, Wago and GitHub keep notes per file, so each gets only this version's notes.
WoWInterface has one Change Log per add-on that each upload replaces, and shows BBCode, not Markdown, so it gets
every version, written by `scripts/wowi-changelog.sh`. The project descriptions on the stores are edited by hand.

## Tools

`scripts/release.sh` runs `git-cliff` locally if installed, otherwise through Docker
(`orhunp/git-cliff`). Configs: `cliff.toml` (developers), `cliff-player.toml` (players). Tags are
pushed by you, signed: a tag pushed by a GitHub workflow can't start another workflow, so the
release must start from your push.

## Writing commits that make good notes

Every commit follows Conventional Commits (`feat(ui): …`). Add a `Player:` line, in its own
paragraph or as a footer, only when a player will notice the change, and write it for them.
