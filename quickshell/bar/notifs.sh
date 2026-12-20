#!/usr/bin/env bash
# Notifications for the bar (from mako), as JSON:
#   {"list":[…showing now…],"history":[…dismissed/expired…],"modes":"default do-not-disturb"}
list=$(makoctl list -j 2>/dev/null) || list='[]'
history=$(makoctl history -j 2>/dev/null) || history='[]'
modes=$(makoctl mode 2>/dev/null | tr '\n' ' ')
jq -n -c --argjson list "${list:-[]}" --argjson history "${history:-[]}" --arg modes "$modes" \
    '{list: $list, history: $history, modes: $modes}'
