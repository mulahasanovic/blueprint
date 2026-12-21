#!/bin/sh
# Writes the changelog for WoWInterface: every version, newest first, in BBCode. WoWInterface keeps a single
# Change Log per add-on that each upload replaces, and shows Markdown as plain text.
# Usage: scripts/wowi-changelog.sh <this version's notes> <CHANGELOG.md as committed>
# A beta's notes are generated, not committed: then they go above the versions in the changelog.
set -eu

notes="$1" changelog="$2"
head="$(grep -m1 '^## ' "$notes" || true)"

{
    if [ -z "$head" ] || ! grep -qxF "$head" "$changelog"; then
        cat "$notes"
        echo
    fi
    cat "$changelog"
} | tr -d '\r' | awk '
    function inline(s,    out, pre, text, url) {
        out = ""
        while (match(s, /\[[^]]*\]\([^)]*\)/)) {
            pre = substr(s, 1, RSTART - 1)
            text = substr(s, RSTART + 1)
            text = substr(text, 1, index(text, "](") - 1)
            url = substr(s, RSTART + length(text) + 3, RLENGTH - length(text) - 4)
            out = out pre "[url=\"" url "\"]" text "[/url]"
            s = substr(s, RSTART + RLENGTH)
        }
        s = out s
        while (match(s, /\*\*[^*]+\*\*/)) {
            s = substr(s, 1, RSTART - 1) "[b]" substr(s, RSTART + 2, RLENGTH - 4) "[/b]" substr(s, RSTART + RLENGTH)
        }
        return s
    }
    function put(line) {
        if (blank && printed) print ""
        blank = 0
        print line
        printed = 1
    }
    function endlist() { if (inlist) { put("[/list]"); inlist = 0 } }

    /^# / || /^Earlier versions:/ { next }
    /^[ \t]*$/ { endlist(); if (!afterhead) blank = 1; next }
    { afterhead = 0 }
    /^## / { endlist(); put("[size=\"5\"]" inline(substr($0, 4)) "[/size]"); next }
    /^### / { endlist(); put("[size=\"4\"]" inline(substr($0, 5)) "[/size]"); afterhead = 1; next }
    /^- / {
        if (!inlist) { put("[list]"); inlist = 1 }
        put("[*]" inline(substr($0, 3)))
        next
    }
    { endlist(); put(inline($0)) }
    END { endlist() }
'
