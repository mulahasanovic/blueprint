#!/usr/bin/env bash
# Uploads the packaged zip to WoWInterface. The release workflow runs it after the packager, which can't upload
# Forever add-ons there. Does nothing until BlueprintMacro.toc has an "## X-WoWI-ID:" line.
# Usage: WOWI_API_TOKEN=... scripts/upload-wowinterface.sh <version> <zip> <changelog>
set -euo pipefail

version="$1" zip="$2" changelog="$3"
api="${WOWI_API_URL:-https://api.wowinterface.com/addons}"
toc="$(dirname "$0")/../BlueprintMacro.toc"

id="$(tr -d '\r' < "$toc" | sed -n 's/^## X-WoWI-ID: *\([0-9][0-9]*\) *$/\1/p')"
if [ -z "$id" ]; then
    echo "No X-WoWI-ID in the TOC: skipping WoWInterface."
    exit 0
fi
[ -n "${WOWI_API_TOKEN:-}" ] || { echo "The WoWInterface key is missing." >&2; exit 1; }
[ -f "$zip" ] || { echo "No such zip: $zip" >&2; exit 1; }

# 16001 -> 1.60.1
interface="$(tr -d '\r' < "$toc" | sed -n 's/^## Interface: *\([0-9][0-9]*\) *$/\1/p')"
game="$((interface / 10000)).$((interface / 100 % 100)).$((interface % 100))"

answer="$(mktemp)"
trap 'rm -f "$answer"' EXIT
echo "Uploading $(basename "$zip") ($version, for $game) to WoWInterface add-on $id"
status="$(curl -sS --retry 3 --retry-delay 10 -o "$answer" -w '%{http_code}' \
    -H @<(printf 'x-api-token: %s\n' "$WOWI_API_TOKEN") \
    --form-string "id=$id" --form-string "version=$version" --form-string "compatible=$game" \
    -F "changelog=<$changelog" -F "updatefile=@$zip" "$api/update")"
if [ "$status" != 202 ]; then
    echo "WoWInterface refused the upload ($status):" >&2
    cat "$answer" >&2
    exit 1
fi
echo "Uploaded."
