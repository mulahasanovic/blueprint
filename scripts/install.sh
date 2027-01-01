#!/usr/bin/env bash
# Copy the add-on into a WoW AddOns folder (dev build, debug files included):
#   scripts/install.sh [forever | retail | classic | tbc | mop]     (forever when left out)
# The others are for testing only: the installed .toc gets that game's interface number, ours keeps 16001.
# Only plain text files and our icon are copied. Nothing touches the running game: it reads them on /reload.
#
# Override the target in .env.local:  WOW_ADDONS_DIR="/mnt/c/.../_forever_/Interface/AddOns"
# TBC Anniversary and Mists Classic may be in another WoW folder:  WOW_CLASSIC_DIR="/mnt/d/.../World of Warcraft"
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
[ -f "$root/.env.local" ] && . "$root/.env.local"
wow="/mnt/c/Program Files (x86)/World of Warcraft"
interface=""
case "${1:-forever}" in
    forever) addons="${WOW_ADDONS_DIR:-$wow/_forever_/Interface/AddOns}" ;;
    retail) addons="$wow/_retail_/Interface/AddOns" interface=120107 ;;
    classic) addons="$wow/_classic_era_/Interface/AddOns" interface=11509 ;;
    tbc) addons="${WOW_CLASSIC_DIR:-$wow}/_anniversary_/Interface/AddOns" interface=20506 ;;
    mop) addons="${WOW_CLASSIC_DIR:-$wow}/_classic_/Interface/AddOns" interface=50504 ;;
    *) echo "usage: install.sh [forever | retail | classic | tbc | mop]" >&2; exit 1 ;;
esac
# A new install has no AddOns folder yet.
[ -z "$interface" ] || [ ! -d "${addons%/Interface/AddOns}" ] || mkdir -p "$addons"

if [ ! -d "$addons" ]; then
    echo "AddOns folder not found: $addons" >&2
    [ -n "$interface" ] || echo "Set WOW_ADDONS_DIR in .env.local." >&2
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

[ -z "$interface" ] || sed -i "s/^## Interface: .*/## Interface: $interface/" "$target/BlueprintMacro.toc"

echo "Installed to $target. Type /reload in game."
