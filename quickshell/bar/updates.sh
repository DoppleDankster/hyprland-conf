#!/usr/bin/env bash
# Pending Arch updates for the bar, as JSON:
#   {"repo":[{"name":"fzf","old":"0.75.0-1","new":"0.76.0-1"},…],"aur":[…]}
# Official repos via checkupdates (pacman-contrib: uses a temporary database copy, never touches the real one),
# AUR via paru -Qua.
to_json() { jq -R -s -c 'split("\n") | map(select(length > 0) | split(" ") | {name: .[0], old: .[1], new: .[3]})'; }
repo=$(checkupdates 2>/dev/null | to_json)
aur=$(paru -Qua 2>/dev/null | grep -v '\[ignored\]' | to_json)
printf '{"repo":%s,"aur":%s}\n' "${repo:-[]}" "${aur:-[]}"
