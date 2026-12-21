#!/usr/bin/env bash
# Pending apt updates for the bar, as JSON:
#   {"repo":[{"name":"fzf","old":"0.60-1","new":"0.61-1"},…]}
# Read from `apt list --upgradable` (uses the local package lists, refreshed by apt-daily.timer; needs no root).
apt list --upgradable 2>/dev/null | awk '
    /\[upgradable from: / {
        split($1, a, "/"); old = $NF; sub(/\]$/, "", old)
        printf "%s %s -> %s\n", a[1], old, $2
    }' |
    jq -R -s -c '{repo: (split("\n") | map(select(length > 0) | split(" ") | {name: .[0], old: .[1], new: .[3]}))}'
