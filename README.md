# hyprland-conf

My Hyprland desktop on Arch Linux: a Lua Hyprland config plus a Quickshell UI (top bar, launcher,
clipboard history, power menu, shortcut list) with one shared theme.

## Setup on a new machine

```sh
git clone <this repo>  && cd ./hyprland-conf
scripts/install-packages.sh        # packages (add --apps for Discord, Spotify, Steam, Emacs)
./install.sh                       # link the config into ~/.config (existing files are backed up)
scripts/setup-secrets.sh           # helper for OpenWeather key + city, Proton Bridge login, calendar links, gh login
scripts/check.sh                   # checklist of anything still missing
```

Then log in to Hyprland. `install.sh` links files instead of copying them, so editing
`~/.config/...` edits this repo.

Each Quickshell config has a `common` symlink to `quickshell/common`, which is how they share the theme.

## The bar

**Left:** date and time (click: short/long format, hover: month calendar), weather (hover: weekly forecast),
Proton unread mail and this week's events (hover: lists), GitHub issues and PRs (hover: latest 5 of each, click to open).

**Centre:** workspaces that have windows, shown as app icons.

**Right:**

- Pomodoro: click to start or pause, right-click for settings.
- Spotify: title, visualizer and controls.
- Volume: click the icon to pick the output.
- Network: hover for details.
- CPU, RAM, GPU and disk: hover for details.
- Arch updates: click to run paru.
- Notifications: click for history and do-not-disturb.

## Secrets

Credentials are in the GNOME keyring (`secret-tool`):

| Keyring entry                                            | Used for                      |
| -------------------------------------------------------- | ----------------------------- |
| `service quickshell-bar key openweather`                 | OpenWeather API key           |
| `service proton-bar key bridge-user` / `bridge-password` | Proton Mail Bridge IMAP login |
| `service proton-bar key calendar-ics-1`, `-2`, …         | Proton Calendar share links   |

The weather city and units go in `quickshell/bar/.env`, (cf `.env.example`).
GitHub uses the `gh` CLI login.

## Not included

- **Wallpaper video** (`~/Videos/black-hole.mp4`, played by mpvpaper).
- **Graphics drivers.** The NVIDIA environment variables in `hyprland.lua` assume an NVIDIA GPU.
- **Monitors.** The two `hl.monitor` lines match my screens. Other screens get a "preferred mode, auto position" fallback.

## Screenshots and lock

- **Super+Shift+S** opens the picker: region / window / monitor, a 3, 5 or 10 s delay (region: select
  first, then wait), open in the editor, or clipboard only. It remembers your last choice.
- **Print** captures the monitor and **Super+Print** the window instantly.
- Shots are saved to `~/Pictures/Screenshots` and copied; the notification's **Edit** button opens satty.
- **Super+Escape** locks (hyprlock); hypridle also locks after 10 minutes and before sleep.

## Reminder

**Super+Shift+H** opens the helper with the shortcuts
