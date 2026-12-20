// Shared look for every Quickshell config (bar, launcher, clipboard, powermenu).
// Each config has a `common` symlink to this folder and uses:  import "common"  ->  Theme.accent, Theme.radius…
// Notifications (mako) can't read this file: keep ~/.config/mako/config in step by hand.
pragma Singleton
import QtQuick

QtObject {
    // ---- Backgrounds (dark -> light) ----
    readonly property color bg: "#161616"            // bar background
    readonly property color surface: "#262626"       // pills, popups, cards
    readonly property color surfaceSunken: "#1e1e1e" // inputs, image placeholders
    readonly property color surfaceHover: "#2e2e2e"  // row under the mouse
    readonly property color surfaceSelected: "#3a3a3a" // selected row / pressed
    readonly property color border: "#333333"
    readonly property color borderStrong: "#444444"
    readonly property color scrim: "#99000000"       // dimmed backdrop behind launcher, menus

    // ---- Text (bright -> faint) ----
    readonly property color textStrong: "#ffffff"    // titles, today, selection
    readonly property color text: "#dddddd"          // normal text
    readonly property color textMuted: "#aaaaaa"     // secondary info
    readonly property color textDim: "#777777"       // disabled, paused, placeholders
    readonly property color textFaint: "#555555"     // separators, other-month days

    // ---- Accents ----
    readonly property color accent: "#9bcbfb"        // focus, progress, highlights (matches Hyprland's active border)
    readonly property color success: "#3fb950"
    readonly property color warning: "#ff9f0a"
    readonly property color danger: "#ff453a"

    // ---- Shape ----
    readonly property int radius: 14                 // popups, cards, notifications
    readonly property int radiusSmall: 8             // rows, buttons, images
    readonly property int pillHeight: 26
    readonly property int popupGap: 10               // space between the bar and a popup

    // ---- Text ----
    readonly property string font: "JetBrains Mono"
    readonly property int fontSmall: 13
    readonly property int fontBody: 14
    readonly property int fontBar: 15
    readonly property int fontLarge: 16
    readonly property int fontTitle: 18
}
