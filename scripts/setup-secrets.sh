#!/usr/bin/env bash
# Store the bar's credentials in the GNOME keyring (secret-tool), and write the weather settings.
#
#   scripts/setup-secrets.sh
#
# Asks for:
#   - OpenWeather API key            -> keyring: service quickshell-bar, key openweather
#   - OpenWeather city ID + unit     -> quickshell/bar/.env (not secret, but personal; git-ignored)
#   - Proton Mail Bridge username    -> keyring: service proton-bar, key bridge-user
#   - Proton Mail Bridge password    -> keyring: service proton-bar, key bridge-password
#   - Proton Calendar share links    -> keyring: service proton-bar, key calendar-ics-1, -2, …
#   - GitHub CLI login (gh auth login), if not logged in yet
#
# Secrets are typed hidden and never printed. Press Enter at any prompt to keep the current value.
# Safe to re-run: it only changes what you type.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
env_file="$repo/quickshell/bar/.env"

bold() { printf '\n\033[1m%s\033[0m\n' "$*"; }
info() { printf '  %s\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }

command -v secret-tool >/dev/null || { echo "secret-tool not found: install libsecret (scripts/install-packages.sh)"; exit 1; }

has_secret() { [ -n "$(secret-tool lookup "$@" 2>/dev/null)" ]; }

# store <label> <service> <key> <value>
store() {
    printf '%s' "$4" | secret-tool store --label="$1" service "$2" key "$3"
}

# ask_secret <prompt> <service> <key> <label>
ask_secret() {
    local prompt="$1" service="$2" key="$3" label="$4" value
    local state="not set"
    has_secret service "$service" key "$key" && state="already set, Enter to keep"
    read -r -s -p "  $prompt ($state): " value; echo
    if [ -n "$value" ]; then
        store "$label" "$service" "$key" "$value"
        ok "saved"
    elif has_secret service "$service" key "$key"; then
        info "kept"
    else
        info "skipped (still not set)"
    fi
}

# ---------------------------------------------------------------- OpenWeather
bold "OpenWeather (weather pill)"
info "Free API key: https://home.openweathermap.org/api_keys"
ask_secret "API key" quickshell-bar openweather "Bar: OpenWeather API key"

cur_city=""; cur_unit="metric"
if [ -f "$env_file" ]; then
    cur_city=$(sed -n "s/^OPENWEATHER_CITY_ID=[\"']\{0,1\}\([0-9]*\).*/\1/p" "$env_file")
    cur_unit=$(sed -n "s/^OPENWEATHER_UNIT=[\"']\{0,1\}\([a-z]*\).*/\1/p" "$env_file")
fi
info "City ID: search your city on https://openweathermap.org, it's the number at the end of the URL."
read -r -p "  City ID [${cur_city:-none}]: " city; city="${city:-$cur_city}"
read -r -p "  Units, metric or imperial [${cur_unit:-metric}]: " unit; unit="${unit:-${cur_unit:-metric}}"
if [ -n "$city" ]; then
    cat > "$env_file" <<EOF
# Weather for the bar (written by scripts/setup-secrets.sh). The API key is in the keyring, not here.
OPENWEATHER_CITY_ID=$city
OPENWEATHER_UNIT=$unit
EOF
    chmod 600 "$env_file"
    ok "wrote quickshell/bar/.env"
else
    info "no city ID: weather stays off until you set one"
fi

# ---------------------------------------------------------------- Proton Mail Bridge
bold "Proton Mail Bridge (unread mail counter)"
info "Open the Bridge app > your account > Mailbox details: use the IMAP username and the Bridge"
info "password shown there (NOT your Proton account password)."
ask_secret "Bridge IMAP username" proton-bar bridge-user "Proton bar: Bridge username"
ask_secret "Bridge password"      proton-bar bridge-password "Proton bar: Bridge password"

# ---------------------------------------------------------------- Proton Calendar
bold "Proton Calendar (events this week)"
info "For each calendar: Proton Calendar > Settings > Calendars > Share > 'Share with anyone' > copy link."
existing=0
for i in $(seq 1 9); do has_secret service proton-bar key "calendar-ics-$i" && existing=$i || break; done
read -r -p "  How many calendars? (Enter keeps the current $existing): " count
count="${count:-$existing}"
if ! [[ "$count" =~ ^[0-9]$ ]]; then
    info "not a number from 0 to 9, calendars unchanged"
else
    for i in $(seq 1 "$count"); do
        ask_secret "Calendar $i link" proton-bar "calendar-ics-$i" "Proton bar: Calendar link $i"
    done
    # Remove links beyond the new count
    for i in $(seq $((count + 1)) 9); do
        if has_secret service proton-bar key "calendar-ics-$i"; then
            secret-tool clear service proton-bar key "calendar-ics-$i"
            ok "removed old calendar link $i"
        fi
    done
fi

# ---------------------------------------------------------------- GitHub
bold "GitHub (issues / pull requests counter)"
if ! command -v gh >/dev/null; then
    info "gh not installed (github-cli): skipped"
elif gh auth status >/dev/null 2>&1; then
    ok "gh is already logged in"
else
    read -r -p "  gh is not logged in. Log in now? [Y/n] " yn
    [[ "${yn:-y}" =~ ^[Yy] ]] && gh auth login
fi

bold "Done. Run scripts/check.sh to verify everything."
