#!/usr/bin/env bash
# Install everything this config needs on Arch Linux.
#
#   scripts/install-packages.sh            # required packages
#   scripts/install-packages.sh --apps     # + the apps the workspace rules expect (Discord, Spotify, Steam, Emacs)
#
# Official repo packages go through pacman, AUR packages through paru (installed first if missing).
# Already-installed packages are skipped (--needed). Graphics drivers are not included: install those for your GPU.
set -euo pipefail

# ---- Official repositories ----
repo_pkgs=(
    # Compositor and desktop plumbing
    hyprland xdg-desktop-portal-hyprland xdg-desktop-portal-gtk hyprpolkitagent hypridle hyprlock qt6ct
    # Shell UI (bar, launcher, menus) and its look
    quickshell papirus-icon-theme ttf-jetbrains-mono
    # Notifications, on-screen volume, clipboard, media
    mako libnotify swayosd cliphist wl-clipboard playerctl
    # Audio (+ visualizer, pomodoro bell)
    pipewire pipewire-pulse wireplumber cava sound-theme-freedesktop
    # Bar data: weather, network, GitHub, Proton, system stats, updates
    curl jq libsecret gnome-keyring networkmanager iproute2 github-cli protonmail-bridge
    python python-psutil python-icalendar python-recurring-ical-events pacman-contrib
    # Screenshots: grim captures, slurp selects, hyprpicker freezes the screen, satty annotates
    grim slurp hyprpicker satty
    # Apps bound to keys
    ghostty nautilus
)

# ---- AUR ----
aur_pkgs=(
    brave-bin          # MOD+Shift+Enter
    mpvpaper           # video wallpaper
    proton-mail-bin    # opened from the mail pill
    proton-pass-bin    # lives on the scratchpad
)

# ---- Optional apps (--apps): the ones the workspace rules place on WS 3-6 ----
optional_repo=(emacs discord steam)
optional_aur=(spotify)

if [ "${1:-}" = "--apps" ]; then
    repo_pkgs+=("${optional_repo[@]}")
    aur_pkgs+=("${optional_aur[@]}")
fi

echo ":: Official packages"
sudo pacman -S --needed "${repo_pkgs[@]}"

if ! command -v paru >/dev/null; then
    echo ":: Installing paru (AUR helper)"
    sudo pacman -S --needed base-devel git
    tmp=$(mktemp -d)
    git clone https://aur.archlinux.org/paru-bin.git "$tmp/paru-bin"
    (cd "$tmp/paru-bin" && makepkg -si)
    rm -rf "$tmp"
fi

echo ":: AUR packages"
paru -S --needed "${aur_pkgs[@]}"

echo
echo "Done. Next: ./install.sh (link the config), scripts/setup-secrets.sh, then scripts/check.sh."
