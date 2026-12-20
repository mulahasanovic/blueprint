#!/usr/bin/env bash
# Copy the add-on into the WoW: Forever AddOns folder (dev build, debug files included).
# Only plain text files and our icon are copied. Nothing touches the running game: it reads them on /reload.
#
# Override the target in .env.local:  WOW_ADDONS_DIR="/mnt/c/.../_forever_/Interface/AddOns"
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
[ -f "$root/.env.local" ] && . "$root/.env.local"
addons="${WOW_ADDONS_DIR:-/mnt/c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns}"

if [ ! -d "$addons" ]; then
    echo "AddOns folder not found: $addons" >&2
    echo "Set WOW_ADDONS_DIR in .env.local." >&2
    exit 1
fi

if [ ! -f "$root/BlueprintMacro.toc" ]; then
    echo "BlueprintMacro.toc not found in $root" >&2
    exit 1
fi

target="$addons/BlueprintMacro"
mkdir -p "$target"

# Copy only what the add-on loads: an allow-list, so dev folders never reach the game.
items=()
for item in BlueprintMacro.toc LICENSE Core Locales Debug Macro Media Model UI Libs; do
    [ -e "$root/$item" ] && items+=("$item")
done
(cd "$root" && rsync -rtR --delete --delete-excluded --itemize-changes "${items[@]}" "$target/")
# rsync -R with --delete only cleans inside the copied folders; drop stale top-level entries too.
for entry in "$target"/* "$target"/.[!.]*; do
    [ -e "$entry" ] || continue
    name="$(basename "$entry")"
    keep=0
    for item in "${items[@]}"; do [ "$name" = "$item" ] && keep=1; done
    [ "$keep" = 1 ] || rm -rf -- "$entry"
done

echo "Installed to $target. Type /reload in game."
