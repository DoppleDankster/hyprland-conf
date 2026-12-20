#!/usr/bin/env bash
# Link this repo's config into ~/.config, so editing either place edits the repo.
#
#   ./install.sh
#
# Anything already there (that isn't already a link to this repo) is moved to <name>.bak-<date>.
# Personal files from a previous bar config (.env, pomodoro.json) are copied into the repo copy
# (they're git-ignored). Safe to run again.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
stamp="$(date +%Y%m%d-%H%M%S)"

# link <path in repo> <path under ~/.config>
link() {
    local src="$repo/$1" dst="$HOME/.config/$2"
    mkdir -p "$(dirname "$dst")"
    if [ -L "$dst" ] && [ "$(readlink -f "$dst")" = "$(readlink -f "$src")" ]; then
        echo "  ok       ~/.config/$2"
        return
    fi
    if [ -e "$dst" ] || [ -L "$dst" ]; then
        mv "$dst" "$dst.bak-$stamp"
        echo "  backup   ~/.config/$2  ->  $2.bak-$stamp"
    fi
    ln -s "$src" "$dst"
    echo "  linked   ~/.config/$2"
}

echo ":: Hyprland"
link hypr/hyprland.lua  hypr/hyprland.lua
link hypr/colors.lua    hypr/colors.lua
link hypr/hypridle.conf hypr/hypridle.conf
link hypr/hyprlock.conf hypr/hyprlock.conf
link hypr/bin           hypr/bin

echo ":: Quickshell (bar, launcher, clipboard, power menu, shortcut list + shared styling)"
old_bar=""
[ -d "$HOME/.config/quickshell/bar" ] && [ ! -L "$HOME/.config/quickshell/bar" ] && old_bar="$HOME/.config/quickshell/bar.bak-$stamp"
for d in common bar launcher clipboard powermenu keybinds screenshot; do
    link "quickshell/$d" "quickshell/$d"
done
# Keep personal bar settings from the config we just replaced
if [ -n "$old_bar" ]; then
    for f in .env pomodoro.json; do
        if [ -f "$old_bar/$f" ] && [ ! -f "$repo/quickshell/bar/$f" ]; then
            cp -p "$old_bar/$f" "$repo/quickshell/bar/$f"
            echo "  kept     quickshell/bar/$f (from the old config)"
        fi
    done
fi

echo ":: Notifications and volume pop-up"
link mako/config        mako/config
link swayosd/style.css  swayosd/style.css

chmod +x "$repo"/scripts/*.sh "$repo"/hypr/bin/* "$repo"/quickshell/bar/*.sh "$repo"/quickshell/bar/*.py

cat <<EOF

Done. Next:
  scripts/setup-secrets.sh   store the OpenWeather / Proton credentials and weather city
  scripts/check.sh           verify everything
Then log out and back in to Hyprland (or: hyprctl reload; quickshell kill -c bar; quickshell -c bar -n -d).
EOF
