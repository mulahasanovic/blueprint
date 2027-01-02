#!/bin/sh
# Writes the versions of the game a release is for, from "## Interface:" in the TOC: 16001, 120107 -> 1.60.1,12.1.7
# Usage: scripts/game-versions.sh [toc]
set -eu

toc="${1:-$(dirname "$0")/../BlueprintMacro.toc}"
tr -d '\r' < "$toc" | awk '
    /^## Interface:/ && !seen {
        seen = 1
        sub(/^## Interface:/, "")
        n = split($0, numbers, ",")
        for (i = 1; i <= n; i++) {
            v = numbers[i]
            gsub(/^[ \t]+|[ \t]+$/, "", v)
            if (v !~ /^[0-9][0-9][0-9][0-9][0-9]+$/) { bad = 1; exit }
            if (i > 1) out = out ","
            out = out int(v / 10000) "." (int(v / 100) % 100) "." (v % 100)
        }
    }
    END {
        if (bad || out == "") { print "## Interface: in the TOC needs numbers with commas between them." > "/dev/stderr"; exit 1 }
        print out
    }'
