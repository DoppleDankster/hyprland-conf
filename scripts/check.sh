#!/usr/bin/env bash
# Check that everything this config needs is in place, and print a checklist.
#
#   scripts/check.sh
#
# ✓ = OK   ✗ = missing / broken (with a hint)   ! = optional / outside this repo
# Exit code: number of ✗ items (0 = all good). Secrets are tested, never printed.
set -uo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
bar="$repo/quickshell/bar"
fails=0; warns=0

section() { printf '\n\033[1m%s\033[0m\n' "$*"; }
pass()    { printf '  \033[32m✓\033[0m %s\n' "$1"; }
fail()    { printf '  \033[31m✗\033[0m %s\033[2m  → %s\033[0m\n' "$1" "$2"; fails=$((fails + 1)); }
warn()    { printf '  \033[33m!\033[0m %s\033[2m  → %s\033[0m\n' "$1" "$2"; warns=$((warns + 1)); }

# need <command> <package> [what it's for]
need() {
    if command -v "$1" >/dev/null 2>&1; then pass "$1${3:+  ($3)}"
    else fail "$1${3:+  ($3)}" "install $2"; fi
}

# ======================================================================
section "Desktop"
need Hyprland            hyprland                "compositor"
need hyprctl             hyprland
need quickshell          quickshell              "bar, launcher, menus"
need hypridle            hypridle                "idle"
need hyprlock            hyprlock                "lock screen"
need mako                mako                    "notifications"
need makoctl             mako
need swayosd-server      swayosd                 "volume pop-up"
need swayosd-client      swayosd
need playerctl           playerctl               "media keys, Spotify pill"
need playerctld          playerctl
need cliphist            cliphist                "clipboard history"
need wl-copy             wl-clipboard
need wl-paste            wl-clipboard
need wallr                wallr                   "animated wallpaper (cargo install wallr, or a release binary)"
need wallr-daemon        wallr
need grim                grim                    "screenshots"
need slurp               slurp                   "screenshot region"
need hyprpicker          hyprpicker              "freeze screen while selecting"
need satty               satty                   "screenshot editor"
need notify-send         libnotify
need pw-play             pipewire                "pomodoro bell"
need cava                cava                    "Spotify visualizer"
if [ -x /usr/lib/hyprpolkitagent/hyprpolkitagent ] || systemctl --user cat hyprpolkitagent >/dev/null 2>&1; then
    pass "hyprpolkitagent  (password prompts)"
else
    fail "hyprpolkitagent  (password prompts)" "install hyprpolkitagent"
fi
if systemctl --user is-active --quiet xdg-desktop-portal-hyprland 2>/dev/null || dpkg -s xdg-desktop-portal-hyprland >/dev/null 2>&1; then
    pass "xdg-desktop-portal-hyprland"
else
    fail "xdg-desktop-portal-hyprland" "install xdg-desktop-portal-hyprland"
fi

section "Apps bound to keys"
need ghostty             ghostty                 "MOD+Enter"
need brave-browser       "brave-browser (Brave apt repo)" "MOD+Shift+Enter"
need nautilus            nautilus                "MOD+E"
if command -v proton-mail >/dev/null || [ -x /usr/bin/proton-mail ]; then pass "proton-mail  (mail pill click)"
else warn "proton-mail  (mail pill click)" "optional: Proton Mail .deb from proton.me"; fi

section "Bar data"
need curl                curl                    "weather"
need jq                  jq
need python3             python
need secret-tool         libsecret               "keyring access"
need nmcli               networkmanager          "network pill"
need ip                  iproute2
need gh                  github-cli              "GitHub pill"
need apt                  apt                     "updates pill (apt list --upgradable)"
need protonmail-bridge   protonmail-bridge       "mail counter"
for mod in psutil icalendar recurring_ical_events; do
    pkg="python3-${mod//_/-}"
    if /usr/bin/python3 -c "import $mod" 2>/dev/null; then pass "python: $mod"
    else fail "python: $mod" "install $pkg"; fi
done

section "Look"
if fc-list : family | grep -i "JetBrains Mono" >/dev/null; then pass "font: JetBrains Mono"
else fail "font: JetBrains Mono" "install fonts-jetbrains-mono"; fi
if [ -d /usr/share/icons/Papirus-Dark ]; then pass "icons: Papirus-Dark"
else fail "icons: Papirus-Dark" "install papirus-icon-theme"; fi
if [ -f /usr/share/sounds/freedesktop/stereo/bell.oga ]; then pass "sound: bell (pomodoro)"
else fail "sound: bell (pomodoro)" "install sound-theme-freedesktop"; fi

# ======================================================================
section "Config linked into ~/.config  (./install.sh)"
check_link() { # <target in ~/.config> <source in repo>
    local target="$HOME/.config/$1" src="$repo/$2"
    if [ "$(readlink -f "$target" 2>/dev/null)" = "$(readlink -f "$src")" ]; then pass "~/.config/$1"
    elif [ -e "$target" ]; then warn "~/.config/$1" "exists but isn't this repo's copy: run ./install.sh"
    else fail "~/.config/$1" "run ./install.sh"; fi
}
check_link hypr/hyprland.lua      hypr/hyprland.lua
check_link hypr/colors.lua        hypr/colors.lua
check_link hypr/hypridle.conf     hypr/hypridle.conf
check_link hypr/hyprlock.conf     hypr/hyprlock.conf
check_link hypr/bin               hypr/bin
for d in common bar launcher clipboard powermenu keybinds screenshot; do check_link "quickshell/$d" "quickshell/$d"; done
check_link mako/config            mako/config
check_link swayosd/style.css      swayosd/style.css
if command -v Hyprland >/dev/null && [ -f "$HOME/.config/hypr/hyprland.lua" ]; then
    if Hyprland --verify-config -c "$HOME/.config/hypr/hyprland.lua" 2>&1 | grep -q "config ok"; then pass "hyprland.lua passes Hyprland --verify-config"
    else fail "hyprland.lua has errors" "Hyprland --verify-config -c ~/.config/hypr/hyprland.lua"; fi
fi

section "Personal files (not in this repo)"
if compgen -G "$HOME/Pictures/wallpaper/animated.*" >/dev/null; then pass "animated wallpaper  (~/Pictures/wallpaper/animated.*)"
else warn "animated wallpaper  (~/Pictures/wallpaper/animated.*)" "put an animated.gif / .webp / .mp4 there (hypr/bin/wallpaper falls back to wallpaper.*)"; fi

# ======================================================================
section "Accounts and secrets"
secret() { secret-tool lookup service "$1" key "$2" 2>/dev/null; }

# GitHub
if ! command -v gh >/dev/null; then fail "GitHub" "install github-cli"
elif gh auth status >/dev/null 2>&1; then pass "GitHub: gh is logged in"
else fail "GitHub: gh is not logged in" "gh auth login"; fi

# OpenWeather
if [ -z "$(secret quickshell-bar openweather)" ]; then
    fail "OpenWeather: API key in keyring" "scripts/setup-secrets.sh"
else
    pass "OpenWeather: API key in keyring"
    city=$( [ -f "$bar/.env" ] && sed -n "s/^OPENWEATHER_CITY_ID=[\"']\{0,1\}\([0-9]*\).*/\1/p" "$bar/.env")
    if [ -z "$city" ]; then
        fail "OpenWeather: city ID (quickshell/bar/.env)" "scripts/setup-secrets.sh"
    else
        pass "OpenWeather: city ID set"
        code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 \
            "https://api.openweathermap.org/data/2.5/weather?APPID=$(secret quickshell-bar openweather)&id=$city")
        case "$code" in
            200) pass "OpenWeather: API answers" ;;
            401) fail "OpenWeather: key rejected (401)" "check the key; new keys take up to 2 h to activate" ;;
            404) fail "OpenWeather: city ID not found (404)" "check OPENWEATHER_CITY_ID" ;;
            *)   fail "OpenWeather: API unreachable (HTTP $code)" "check the network" ;;
        esac
    fi
fi

# Proton Mail Bridge
if [ -z "$(secret proton-bar bridge-user)" ] || [ -z "$(secret proton-bar bridge-password)" ]; then
    fail "Proton Mail: Bridge username / password in keyring" "scripts/setup-secrets.sh"
else
    pass "Proton Mail: Bridge credentials in keyring"
    if ! pgrep -f "protonmail/bridge|protonmail-bridge" >/dev/null; then
        fail "Proton Mail: Bridge is not running" "start it (protonmail-bridge --no-window) or log in to Hyprland again"
    elif out=$(/usr/bin/python3 -I "$bar/proton.py" mail 2>&1) && printf '%s' "$out" | jq -e '.mail >= 0' >/dev/null 2>&1; then
        pass "Proton Mail: Bridge login works"
    else
        fail "Proton Mail: Bridge login failed" "check the Bridge username/password (scripts/setup-secrets.sh): $(printf '%s' "$out" | tail -1 | cut -c1-80)"
    fi
fi

# Proton Calendar
if [ -z "$(secret proton-bar calendar-ics-1)" ] && [ -z "$(secret proton-bar calendar-ics)" ]; then
    warn "Proton Calendar: no calendar links" "optional: scripts/setup-secrets.sh"
else
    n=0; for i in $(seq 1 9); do [ -n "$(secret proton-bar "calendar-ics-$i")" ] && n=$i || break; done
    pass "Proton Calendar: $n calendar link(s) in keyring"
    if out=$(/usr/bin/python3 -I "$bar/proton.py" calendar 2>&1) && printf '%s' "$out" | jq -e '.events >= 0' >/dev/null 2>&1; then
        pass "Proton Calendar: links load"
    else
        fail "Proton Calendar: couldn't load the calendars" "check the share links: $(printf '%s' "$out" | tail -1 | cut -c1-80)"
    fi
fi

# Outlook (work, on-prem Exchange via EWS)
if [ ! -f "$bar/outlook.conf" ]; then
    warn "Outlook: quickshell/bar/outlook.conf missing" "optional: copy outlook.conf.example and set EWS_URL"
elif [ -z "$(secret-tool lookup service "$(sed -n 's/^KEYRING_SERVICE=//p' "$bar/outlook.conf" | tr -d "\"'" | grep . || echo outlook-ews)" 2>/dev/null)" ]; then
    fail "Outlook: credentials not in keyring" "secret-tool store --label='Outlook EWS' service outlook-ews username 'DOMAIN\\user'"
else
    pass "Outlook: credentials in keyring"
    for what in mail calendar; do
        if out=$(/usr/bin/python3 -I "$bar/outlook.py" $what 2>&1) && ! printf '%s' "$out" | jq -e '.error' >/dev/null 2>&1; then
            pass "Outlook: $what loads"
        else
            fail "Outlook: $what failed" "$(printf '%s' "$out" | tail -1 | cut -c1-100)"
        fi
    done
fi

# ======================================================================
printf '\n'
if [ "$fails" -eq 0 ]; then
    printf '\033[32m\033[1mAll required items OK\033[0m'
else
    printf '\033[31m\033[1m%d missing or broken\033[0m' "$fails"
fi
[ "$warns" -gt 0 ] && printf ', \033[33m%d optional / outside the repo\033[0m' "$warns"
printf '\n'
exit "$fails"
