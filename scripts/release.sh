#!/usr/bin/env bash
# Releases (CLAUDE.md → Releases, docs/releasing.md).
#
#   scripts/release.sh prepare X.Y.Z [--baseline]
#       On an up-to-date, clean main: prepend vX.Y.Z's section to CHANGELOG.md (players, from
#       "Player:" lines, cliff-player.toml) and docs/CHANGELOG-dev.md (developers, every commit,
#       cliff.toml), commit "chore(release): vX.Y.Z" on release/vX.Y.Z and open a PR. Polish the
#       player wording in the PR, then merge it.
#       --baseline: the first release (v0.1.0-alpha.1). The developer entry is "Initial development,
#       see git history", and the player notes are a draft to rewrite by hand.
#
#   scripts/release.sh tag X.Y.Z
#       After the PR is merged (or directly, for an alpha or beta): check that the stores know every
#       version of the game in the TOC, create the signed tag vX.Y.Z on main and push it. The release workflow then builds the zip and publishes the GitHub Release
#       (alphas and betas as pre-releases).
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

die() { echo "release: $*" >&2; exit 1; }

cliff() {
    if command -v git-cliff >/dev/null 2>&1; then
        git-cliff "$@"
    elif command -v docker >/dev/null 2>&1; then
        docker run --rm -v "$root":/app -w /app orhunp/git-cliff:2.14.2 "$@"
    else
        die "needs git-cliff, or Docker to run it"
    fi
}

check_version() {
    [[ "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-(alpha|beta)\.[0-9]+)?$ ]] \
        || die "version must look like 1.2.3, 1.2.3-alpha.1 or 1.2.3-beta.2 (got '$1')"
}

check_main() {
    [ "$(git rev-parse --abbrev-ref HEAD)" = "main" ] || die "switch to main first"
    [ -z "$(git status --porcelain)" ] || die "the working tree has uncommitted changes"
    git fetch -q origin main
    [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || die "main isn't up to date with origin"
}

# has_release_commit TAG: reads commit subjects and succeeds if one is TAG's release commit, with or
# without the " (#N)" that GitHub adds to a squashed PR's title.
has_release_commit() {
    grep -E "^chore\\(release\\): ${1//./\\.}( \\(#[0-9]+\\))?\$" >/dev/null
}

# prepend FILE TEXT: puts TEXT under the file's "# Changelog" title (creating the file if needed).
prepend() {
    local file="$1" text="$2" tmp
    tmp="$(mktemp)"
    if [ -f "$file" ]; then
        { head -n 1 "$file"; echo; printf '%s\n' "$text"; tail -n +2 "$file"; } > "$tmp"
    else
        { echo "# Changelog"; echo; printf '%s\n' "$text"; } > "$tmp"
    fi
    mv "$tmp" "$file"
}

prepare() {
    local version="$1" baseline="${2:-}"
    check_version "$version"
    check_main
    local tag="v$version" branch="release/v$version" today
    today="$(date +%Y-%m-%d)"
    git rev-parse -q --verify "refs/tags/$tag" >/dev/null && die "$tag already exists"

    local player dev
    player="$(cliff -c cliff-player.toml --unreleased --tag "$tag" 2>/dev/null)"
    if [ "$baseline" = "--baseline" ]; then
        dev="## $tag ($today)"$'\n\n'"Initial development, see git history."
        player="$player"$'\n\n'"<!-- Baseline release: rewrite these notes by hand before merging. -->"
    elif [ -n "$baseline" ]; then
        die "unknown option '$baseline'"
    else
        dev="$(cliff -c cliff.toml --unreleased --tag "$tag" 2>/dev/null)"
    fi

    git switch -q -c "$branch"
    prepend CHANGELOG.md "$player"
    prepend docs/CHANGELOG-dev.md "$dev"
    git add CHANGELOG.md docs/CHANGELOG-dev.md
    git commit -q -m "chore(release): $tag"
    git push -q -u origin "$branch"
    gh pr create --base main --head "$branch" --title "chore(release): $tag" \
        --body "Release notes for $tag. Polish the player wording in CHANGELOG.md, merge, then run \`scripts/release.sh tag $version\`."
    git switch -q main
    echo "Opened the release PR for $tag. After merging: scripts/release.sh tag $version"
}

tag() {
    local version="$1"
    check_version "$version"
    check_main
    local tag="v$version"
    git rev-parse -q --verify "refs/tags/$tag" >/dev/null && die "$tag already exists"
    if [[ "$version" != *-* ]] && ! git log --format=%s -n 50 | has_release_commit "$tag"; then
        die "a full release needs its merged release PR first: scripts/release.sh prepare $version"
    fi
    scripts/check-stores.sh || die "a store can't take this release yet"
    git tag -s "$tag" -m "$tag"
    git push -q origin "$tag"
    echo "Pushed $tag. The release workflow builds and publishes it: gh run list --workflow release.yml"
}

case "${1:-}" in
    prepare) shift; [ $# -ge 1 ] || die "usage: release.sh prepare X.Y.Z [--baseline]"; prepare "$@" ;;
    tag) shift; [ $# -eq 1 ] || die "usage: release.sh tag X.Y.Z"; tag "$1" ;;
    *) die "usage: release.sh prepare X.Y.Z [--baseline] | release.sh tag X.Y.Z" ;;
esac
