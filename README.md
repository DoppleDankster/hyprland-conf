# hyprland-conf

My Hyprland desktop on Debian 13 (trixie): a Lua Hyprland config plus a Quickshell UI (top bar, launcher,
clipboard history, power menu, shortcut list) with one shared theme.

## Setup on a new machine (Debian 13)

Hyprland 0.55+ (Lua config) and Quickshell come from `trixie-backports`; enable it first.

```sh
git clone <this repo>  && cd ./hyprland-conf

# Hyprland stack and Quickshell (backports)
sudo apt install -t trixie-backports hyprland hypridle hyprlock hyprpicker hyprpolkitagent \
    xdg-desktop-portal-hyprland quickshell wl-clipboard

# Everything else
sudo apt install qml6-module-qtquick-effects xdg-desktop-portal-gtk qt6ct mako-notifier libnotify-bin swayosd \
    cliphist playerctl pipewire pipewire-pulse pipewire-bin wireplumber cava sound-theme-freedesktop \
    curl jq libsecret-tools gnome-keyring network-manager iproute2 gh protonmail-bridge \
    python3 python3-psutil python3-icalendar python3-recurring-ical-events python3-requests python3-requests-ntlm \
    grim slurp nautilus papirus-icon-theme fonts-jetbrains-mono evolution evolution-ews

./install.sh                       # link the config into ~/.config (existing files are backed up)
scripts/setup-secrets.sh           # helper for OpenWeather key + city, Proton Bridge login, calendar links, gh login
scripts/check.sh                   # checklist of anything still missing
```

`qml6-module-qtquick-effects` is easy to miss: without it the bar fails to load.

Not in Debian, so install them separately:

| Program | Used for | How |
| --- | --- | --- |
| `wallr` | animated wallpaper | `cargo install wallr`, or a release binary in `~/.local/bin` |
| `satty` | screenshot editor | `cargo install satty`, or a release binary |
| `ghostty` | terminal (Super+Enter) | build it, or change `terminal` in `hyprland.lua` |
| `brave-browser` | browser (Super+Shift+Enter) | Brave's apt repository |
| Proton Mail, Proton Pass | mail pill click, scratchpad | `.deb` from proton.me |

The Arch package lists in `scripts/install-packages.sh` (pacman + paru) are kept for reference and don't work on Debian.

Then log in to Hyprland. `install.sh` links files instead of copying them, so editing
`~/.config/...` edits this repo.

Each Quickshell config has a `common` symlink to `quickshell/common`, which is how they share the theme.

## The bar

**Left:** date and time (click: short/long format, hover: month calendar), weather (hover: weekly forecast),
Proton unread mail and this week's events (personal; hover: lists), Outlook unread mail and this week's remaining
events (work; hover: lists, click: open Evolution), GitHub issues and PRs (hover: latest 5 of each, click to open).

**Centre:** workspaces that have windows, shown as app icons.

**Right:**

- Pomodoro: click to start or pause, right-click for settings.
- Spotify: title, visualizer and controls.
- Bluetooth: click connects/disconnects the headset, right-click lists paired devices, middle-click powers the adapter.
- Volume: click the icon to pick the output.
- Network: hover for details.
- CPU, RAM, GPU and disk: hover for details.
- apt updates: pending upgrades from `apt list --upgradable` (refreshed by `apt-daily.timer`); click runs `sudo apt update && sudo apt upgrade` in a terminal.
- Notifications: click for history and do-not-disturb.

## Secrets

Credentials are in the GNOME keyring (`secret-tool`):

| Keyring entry                                            | Used for                      |
| -------------------------------------------------------- | ----------------------------- |
| `service quickshell-bar key openweather`                 | OpenWeather API key           |
| `service proton-bar key bridge-user` / `bridge-password` | Proton Mail Bridge IMAP login |
| `service proton-bar key calendar-ics-1`, `-2`, …         | Proton Calendar share links   |
| `service outlook-ews username 'DOMAIN\user'`             | Outlook (Exchange) login      |

The weather city and units go in `quickshell/bar/.env`, (cf `.env.example`).
GitHub uses the `gh` CLI login.

Outlook is an on-prem Exchange server read over EWS with NTLM (`quickshell/bar/outlook.py`). Copy
`quickshell/bar/outlook.conf.example` to `outlook.conf` (git-ignored) and set `EWS_URL` and `WEB_URL`; the password
is the keyring entry above (`secret-tool store --label="Outlook EWS" service outlook-ews username 'DOMAIN\user'`).
`CLIENT=evolution` makes a click open Evolution; leave it out to open Outlook on the web in Brave. After a rejected
login (HTTP 401) the script stops querying until the keyring password changes, so a wrong password can't lock the account.

The bar runs its Python helpers with `/usr/bin/python3`, so they see the apt packages even when a version manager
(mise, pyenv) puts another `python3` first on the PATH.

## Not included

- **Wallpaper.** `hypr/bin/wallpaper` plays the first `animated.*` (gif, webp, mp4) in `~/Pictures/wallpaper`
  with wallr, falling back to `wallpaper.*`. Swap the file and run it again to change the wallpaper. wallr is
  pinned to the NVIDIA Vulkan driver in that script: on an Intel iGPU it renders a black screen.
- **Graphics drivers.** The NVIDIA environment variables in `hyprland.lua` assume an NVIDIA GPU (`nvidia-driver`).
- **Monitors.** The two `hl.monitor` lines match my screens (Lenovo T24D-40 and Dell P2317H, 1920x1080). Other
  screens get a "preferred mode, auto position" fallback.

## Screenshots and lock

- **Super+Shift+S** opens the picker: region / window / monitor, a 3, 5 or 10 s delay (region: select
  first, then wait), open in the editor, or clipboard only. It remembers your last choice.
- **Print** captures the monitor and **Super+Print** the window instantly.
- Shots are saved to `~/Pictures/Screenshots` and copied; the notification's **Edit** button opens satty.
- **Super+Escape** locks (hyprlock); hypridle also locks after 10 minutes and before sleep.

## Reminder

**Super+Shift+H** opens the helper with the shortcuts
