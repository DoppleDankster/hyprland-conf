#!/usr/bin/env bash
# Open GitHub issues/PRs that involve you (authored, assigned, mentioned, commented), via the gh CLI:
#   {"issues": 38, "prs": 0,
#    "issueItems": [{"title", "repo", "number", "url"}, …],   # 5 most recently updated
#    "prItems":    [ … ]}
# or {"error": "..."} if gh fails (offline, logged out…)
set -uo pipefail

# search <query> -> {total, items:[5 latest]}
search() {
    gh api -X GET search/issues -f q="$1" -f per_page=5 -f sort=updated -f order=desc \
        --jq '{total: .total_count,
               items: [.items[] | {title, number, url: .html_url,
                                   repo: (.repository_url | sub("^https://api.github.com/repos/"; ""))}]}' \
        2>/dev/null
}

issues=$(search "is:issue is:open involves:@me")
prs=$(search "is:pr is:open involves:@me")

if [ -n "$issues" ] && [ -n "$prs" ]; then
    jq -n -c --argjson i "$issues" --argjson p "$prs" \
        '{issues: $i.total, prs: $p.total, issueItems: $i.items, prItems: $p.items}'
else
    echo '{"error": "gh request failed"}'
fi
