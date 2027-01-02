#!/bin/sh
# Checks that WoWInterface and Wago know every version of the game in the TOC, from their public lists. Run before a
# tag, because an upload can't be taken back. CurseForge's list needs a key, so docs/releasing.md says how to check it.
# Usage: scripts/check-stores.sh [toc]
set -eu

versions="$(sh "$(dirname "$0")/game-versions.sh" "$@")"
echo "This release is for $versions."
failed=0

check() {
    store="$1"
    if ! list="$(curl -fsS --max-time 30 --retry 2 "$2")" || [ -z "$list" ]; then
        echo "Couldn't read the versions $store knows ($2)." >&2
        failed=1
        return
    fi
    for version in $(echo "$versions" | tr ',' ' '); do
        case "$list" in
            *"\"$version\""*) ;;
            *) echo "$store doesn't know $version." >&2; failed=1 ;;
        esac
    done
}

check WoWInterface "${WOWI_VERSIONS_URL:-https://api.wowinterface.com/addons/compatible.json}"
check Wago "${WAGO_VERSIONS_URL:-https://addons.wago.io/api/data/game}"
exit "$failed"
