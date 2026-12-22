//@ pragma IconTheme Papirus-Dark
// Top bar — run with: quickshell -c bar
// Left: time/date (click: compact/detailed, hover: month) + weather (hover: forecast) + Proton and Outlook mail/calendar
// Centre: workspaces that have windows, shown as app icons (focused one underlined, click to switch)
// Right: Spotify + GitHub issues/PRs + pomodoro + Bluetooth + volume + network + system gauge (hover: CPU/RAM/GPU/disk) + apt updates + notifications
// Widgets are grouped in rounded "pills" (common/Pill.qml); popups use common/Card.qml. Colours, fonts and sizes: common/Theme.qml.
// Hover the clock for this month's calendar, the weather for the forecast, Spotify for track details.

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import "common"

ShellRoot {
    id: root

    // ---- Weather: refresh every 10 minutes ----
    property var weather: null // {desc, icon, temp, unit}

    Process {
        id: weatherProc
        command: ["bash", Quickshell.shellDir + "/weather.sh"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { const w = JSON.parse(text); if (w.desc !== undefined) root.weather = w; } catch (e) {}
            }
        }
    }

    // Daily forecast for the hover popup: [{day, date, min, max, icon, desc}], refreshed every 30 minutes
    property var forecast: []

    Process {
        id: forecastProc
        command: ["bash", Quickshell.shellDir + "/weather.sh", "forecast"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { const f = JSON.parse(text); if (Array.isArray(f) && f.length) root.forecast = f; } catch (e) {}
            }
        }
    }

    Timer {
        interval: 30 * 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: forecastProc.running = true
    }

    // OpenWeather condition code ("01d", "10n"…) -> icon theme name
    function weatherIcon(code) {
        const night = (code ?? "").endsWith("n");
        switch ((code ?? "").slice(0, 2)) {
        case "01": return night ? "weather-clear-night" : "weather-clear";
        case "02": return night ? "weather-few-clouds-night" : "weather-few-clouds";
        case "03": return night ? "weather-clouds-night" : "weather-clouds";
        case "04": return "weather-overcast";
        case "09": return "weather-showers";
        case "10": return "weather-showers-scattered";
        case "11": return "weather-storm";
        case "13": return "weather-snow";
        case "50": return "weather-fog";
        default:   return "weather-overcast";
        }
    }

    // Temperature colour: purple (-10°C) → blue → teal → green → yellow → orange → red (40°C)
    readonly property var tempStops: [
        [-10, "#b07cff"], [0, "#4d8dff"], [10, "#3cc8c8"], [18, "#4cd964"],
        [25, "#ffd60a"], [32, "#ff9f0a"], [40, "#ff453a"],
    ]

    function tempColor(t, unit) {
        let c = unit === "F" ? (t - 32) * 5 / 9 : t;
        const s = tempStops;
        if (c <= s[0][0]) return s[0][1];
        if (c >= s[s.length - 1][0]) return s[s.length - 1][1];
        for (let i = 1; i < s.length; i++) {
            if (c <= s[i][0]) {
                const f = (c - s[i - 1][0]) / (s[i][0] - s[i - 1][0]);
                const a = Qt.color(s[i - 1][1]), b = Qt.color(s[i][1]);
                return Qt.rgba(a.r + (b.r - a.r) * f, a.g + (b.g - a.g) * f, a.b + (b.b - a.b) * f, 1);
            }
        }
        return Theme.text;
    }

    Timer {
        interval: 10 * 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: weatherProc.running = true
    }

    // Workspace icons (icon theme names); workspaces not listed show their number
    readonly property var wsIcons: ({
        1: "com.mitchellh.ghostty",
        2: "brave-browser",
        3: "emacs",
        4: "discord",
        5: "spotify",
        6: "steam",
    })

    SystemClock {
        id: clock
        precision: SystemClock.Seconds
    }

    // Click the date to switch between compact and detailed (shared by all monitors)
    property bool compactDate: false

    // Previews for the animated clock and weather backgrounds, e.g.
    //   quickshell ipc -c bar call preview weather 13d   (snow; 01d sun, 01n stars, 02d, 04d, 10d, 11d, 50d…)
    //   quickshell ipc -c bar call preview hour 18.5     (sky at 18:30)
    //   quickshell ipc -c bar call preview clear
    property string previewWeather: ""
    property real previewHour: -1
    IpcHandler {
        target: "preview"
        function weather(code: string): void { root.previewWeather = code; }
        function hour(h: real): void { root.previewHour = h; }
        function clear(): void { root.previewWeather = ""; root.previewHour = -1; }
    }

    // Month calendar (hover the clock): 6 weeks x 7 days starting on Monday.
    // Each cell: {day, inMonth, today, weekend}; plus the ISO week number of each row.
    readonly property var monthGrid: {
        const now = clock.date;
        const y = now.getFullYear(), m = now.getMonth(), d = now.getDate();
        const first = new Date(y, m, 1);
        const offset = (first.getDay() + 6) % 7;            // Monday = 0
        const start = new Date(y, m, 1 - offset);
        const weeks = [];
        for (let w = 0; w < 6; w++) {
            const days = [];
            for (let i = 0; i < 7; i++) {
                const c = new Date(start.getFullYear(), start.getMonth(), start.getDate() + w * 7 + i);
                days.push({ day: c.getDate(), inMonth: c.getMonth() === m,
                            today: c.getMonth() === m && c.getDate() === d, weekend: i >= 5 });
            }
            // ISO week number, from that row's Thursday
            const th = new Date(start.getFullYear(), start.getMonth(), start.getDate() + w * 7 + 3);
            const jan4 = new Date(th.getFullYear(), 0, 4);
            const week = 1 + Math.round(((th - jan4) / 86400000 - 3 + (jan4.getDay() + 6) % 7) / 7);
            weeks.push({ week: week, days: days });
        }
        return weeks;
    }

    // ---- Pomodoro ----
    // Left-click the pill: start / pause. Right-click: settings (durations, skip, reset).
    // Phases alternate: work -> break -> work… Each phase starts the next one.
    // Durations are saved in pomodoro.json next to this file.
    property int pomoWork: 25          // minutes
    property int pomoBreak: 5
    property string pomoPhase: "work"  // "work" | "break"
    property bool pomoRunning: false
    property bool pomoStarted: false   // false = fresh, nothing started yet
    property int pomoDone: 0           // work sessions finished
    property int pomoLeft: pomoWork * 60 // seconds left in the phase
    property real pomoEndsAt: 0        // ms timestamp, while running (avoids drift)

    function pomoLength(phase) {
        return 60 * (phase === "work" ? pomoWork : pomoBreak);
    }
    function pomoLabel(phase) {
        return phase === "work" ? "Focus" : "Break";
    }
    function pomoToggle() {
        if (pomoRunning) {
            pomoLeft = Math.max(0, Math.round((pomoEndsAt - Date.now()) / 1000));
            pomoRunning = false;
        } else {
            pomoEndsAt = Date.now() + pomoLeft * 1000;
            pomoRunning = true;
            pomoStarted = true;
        }
    }
    function pomoReset() {
        pomoRunning = false;
        pomoStarted = false;
        pomoPhase = "work";
        pomoDone = 0;
        pomoLeft = pomoLength("work");
    }
    // Move to the next phase (finished or skipped) and keep running
    function pomoNext(notify) {
        if (pomoPhase === "work") pomoDone++;
        pomoPhase = pomoPhase === "work" ? "break" : "work";
        pomoLeft = pomoLength(pomoPhase);
        pomoEndsAt = Date.now() + pomoLeft * 1000;
        if (notify) {
            Quickshell.execDetached(["pw-play", "/usr/share/sounds/freedesktop/stereo/bell.oga"]);
            const body = pomoPhase === "work"
                ? "Back to work: " + pomoWork + " min"
                : "Break: " + pomoBreak + " min";
            Quickshell.execDetached(["notify-send", "-a", "Pomodoro", "-i", "com.github.tomatoers.tomato",
                                     pomoPhase === "work" ? "Break over" : "Focus session done", body]);
        }
    }
    // Change a duration from the settings popup; a fresh (not started) timer follows the new value
    function pomoSet(which, delta) {
        if (which === "work") pomoWork = Math.max(1, Math.min(120, pomoWork + delta));
        else pomoBreak = Math.max(1, Math.min(60, pomoBreak + delta));
        if (!pomoStarted) pomoLeft = pomoLength(pomoPhase);
        pomoFile.setText(JSON.stringify({ work: pomoWork, break: pomoBreak }));
    }
    readonly property string pomoText: {
        const t = Math.max(0, pomoLeft);
        return String(Math.floor(t / 60)).padStart(2, "0") + ":" + String(t % 60).padStart(2, "0");
    }

    Timer {
        interval: 250
        running: root.pomoRunning
        repeat: true
        onTriggered: {
            root.pomoLeft = Math.max(0, Math.round((root.pomoEndsAt - Date.now()) / 1000));
            if (root.pomoLeft <= 0) root.pomoNext(true);
        }
    }

    FileView {
        id: pomoFile
        path: Quickshell.shellDir + "/pomodoro.json"
        printErrors: false
        onLoaded: {
            try {
                const c = JSON.parse(text());
                root.pomoWork = c.work ?? 25;
                root.pomoBreak = c.break ?? 5;
                if (!root.pomoStarted) root.pomoLeft = root.pomoLength(root.pomoPhase);
            } catch (e) {}
        }
    }

    // ---- Now playing (MPRIS): Spotify only, shown whenever Spotify is running (playing or paused) ----
    function isSpotify(p) { return (p.identity ?? "").toLowerCase().includes("spotify"); }
    readonly property var player: Mpris.players.values.find(isSpotify) ?? null

    // Visualizer: cava (cava.conf) runs only while Spotify plays and prints 12 bar heights (0-100) per frame
    readonly property bool playing: player?.isPlaying ?? false
    property var vizBars: []

    Process {
        id: cavaProc
        running: root.playing
        // cava may live in ~/.local/bin, which isn't always on PATH for programs started by Hyprland
        command: ["sh", "-c", "exec \"$(command -v cava || echo \"$HOME/.local/bin/cava\")\" -p \"$1\"", "_",
                  Quickshell.shellDir + "/cava.conf"]
        stdout: SplitParser {
            onRead: data => root.vizBars = data.split(";").filter(x => x !== "").map(Number)
        }
        onRunningChanged: if (!running) root.vizBars = []
    }

    // Hue that drifts slowly around the colour wheel (one turn every 40 s) while playing
    property real vizHue: 0
    NumberAnimation on vizHue {
        from: 0
        to: 1
        duration: 40000
        loops: Animation.Infinite
        running: root.playing
    }
    function vizColor(offset, alpha) {
        return Qt.hsla((vizHue + offset) % 1, 0.75, 0.65, alpha);
    }

    // "161.5" seconds -> "2:41"
    function formatDuration(sec) {
        if (!(sec > 0)) return "–:––";
        const s = Math.floor(sec);
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }
    readonly property string track: player?.trackTitle ?? ""
    readonly property int trackWidth: 10 // characters shown at once

    // Titles longer than trackWidth scroll sideways, one character per tick
    property int marqueeOffset: 0
    onTrackChanged: marqueeOffset = 0

    readonly property string trackDisplay: {
        if (track.length <= trackWidth) return track;
        const loop = track + "   ";
        return (loop + loop).substr(marqueeOffset % loop.length, trackWidth);
    }

    Timer {
        interval: 350
        running: root.track.length > root.trackWidth
        repeat: true
        onTriggered: root.marqueeOffset++
    }

    // ---- GitHub: open issues/PRs involving me, refreshed every 5 minutes ----
    property var gh: ({ issues: -1, prs: -1, issueItems: [], prItems: [] }) // -1 = not loaded yet

    // Open a link in Brave (GitHub pill and its list)
    function openInBrowser(url) {
        Quickshell.execDetached(["brave-browser", url]);
    }

    Process {
        id: ghProc
        command: ["bash", Quickshell.shellDir + "/github.sh"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (r.error === undefined) root.gh = r; // keep last good values on failure
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 5 * 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: ghProc.running = true
    }

    // ---- Proton: unread mail (via Bridge) every minute, events this week every 15 minutes ----
    property int protonMail: -1    // -1 = unknown (not loaded yet / failing)
    property int protonEvents: -1
    property var protonMailItems: []   // [{from, subject, when}]
    property var protonEventItems: []  // [{title, when}]

    function openProtonMail() { Quickshell.execDetached(["proton-mail"]); }

    Process {
        id: protonMailProc
        command: ["/usr/bin/python3", "-I", Quickshell.shellDir + "/proton.py", "mail"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { const r = JSON.parse(text); if (r.mail !== undefined) { root.protonMail = r.mail; root.protonMailItems = r.items ?? []; } } catch (e) {}
            }
        }
    }

    Timer {
        interval: 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: protonMailProc.running = true
    }

    Process {
        id: protonCalProc
        command: ["/usr/bin/python3", "-I", Quickshell.shellDir + "/proton.py", "calendar"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { const r = JSON.parse(text); if (r.events !== undefined) { root.protonEvents = r.events; root.protonEventItems = r.items ?? []; } } catch (e) {}
            }
        }
    }

    Timer {
        interval: 15 * 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: protonCalProc.running = true
    }

    // ---- Outlook (outlook.py, on-prem Exchange): unread mail every minute, events this week every 5 minutes ----
    property int outlookMail: -1    // -1 = unknown (not loaded yet / failing)
    property int outlookEvents: -1
    property var outlookMailItems: []   // [{from, subject, when}]
    property var outlookEventItems: []  // [{title, when}]

    function openOutlook(page) { Quickshell.execDetached(["/usr/bin/python3", "-I", Quickshell.shellDir + "/outlook.py", "open", page]); }

    Process {
        id: outlookMailProc
        command: ["/usr/bin/python3", "-I", Quickshell.shellDir + "/outlook.py", "mail"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { const r = JSON.parse(text); if (r.mail !== undefined) { root.outlookMail = r.mail; root.outlookMailItems = r.items ?? []; } } catch (e) {}
            }
        }
    }

    Timer {
        interval: 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!outlookMailProc.running) outlookMailProc.running = true
    }

    Process {
        id: outlookCalProc
        command: ["/usr/bin/python3", "-I", Quickshell.shellDir + "/outlook.py", "calendar"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { const r = JSON.parse(text); if (r.events !== undefined) { root.outlookEvents = r.events; root.outlookEventItems = r.items ?? []; } } catch (e) {}
            }
        }
    }

    Timer {
        interval: 5 * 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!outlookCalProc.running) outlookCalProc.running = true
    }

    // ---- Bluetooth (BlueZ): click = connect/disconnect the headset, right-click = device list, middle-click = power ----
    readonly property string btHeadsetAddress: "80:99:E7:F9:D4:85"   // WH-1000XM6
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool btOn: btAdapter?.enabled ?? false
    readonly property var btDevices: (btAdapter?.devices?.values ?? []).filter(d => d.paired)
    readonly property var btConnected: btDevices.filter(d => d.connected)
    readonly property var btHeadset: btDevices.find(d => d.address === btHeadsetAddress) ?? null
    property var btPending: null   // device to connect as soon as the adapter has powered on

    function btToggle(dev) {
        if (!dev) return;
        if (dev.connected) { dev.disconnect(); return; }
        if (!btOn) { btPending = dev; btAdapter.enabled = true; btPendingTimer.restart(); return; }
        dev.connect();
    }

    function btPower() { if (btAdapter) btAdapter.enabled = !btAdapter.enabled; }

    Timer {
        id: btPendingTimer
        interval: 1000
        onTriggered: { if (root.btPending && root.btOn) root.btPending.connect(); root.btPending = null; }
    }

    // ---- Audio (PipeWire) ----
    readonly property var sink: Pipewire.defaultAudioSink
    // Real output devices (not app streams)
    readonly property var sinks: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio)

    // Nodes must be tracked for their volume/mute/properties to be live
    PwObjectTracker { objects: root.sinks }

    function isHeadset(node) {
        const ff = node?.properties?.["device.form-factor"] ?? "";
        return ff === "headset" || ff === "headphone";
    }

    function sinkLabel(node) {
        return (isHeadset(node) ? "Headset" : "Speakers") + " — " + (node.nickname || node.description || node.name);
    }

    readonly property string volIcon: !sink?.audio || sink.audio.muted ? "audio-volume-muted"
        : isHeadset(sink) ? "audio-headset" : "audio-speakers"

    // Step volume by 5%, snapped to multiples of 5, capped at 0–100%
    function stepVolume(dir) {
        if (!sink?.audio) return;
        const pct = Math.round(sink.audio.volume * 100 / 5) * 5 + dir * 5;
        sink.audio.volume = Math.max(0, Math.min(100, pct)) / 100;
    }

    // ---- Network: poll net.sh every 2 seconds, compute rates from byte counters ----
    property var net: ({ type: "none" })

    // ---- Notifications (mako): showing + history, polled every 2 s ----
    // Unread = arrived since the list was last opened. "Clear" hides everything up to now.
    property var notifs: []            // newest first: {id, app_name, app_icon, summary, body, urgency}
    property int notifSeenId: -1       // -1 until the first poll (what's there at startup counts as read)
    property int notifClearedId: 0
    property bool dnd: false
    readonly property int notifMaxId: notifs.length ? notifs[0].id : 0
    readonly property var notifShown: notifs.filter(n => n.id > notifClearedId)
    readonly property int notifUnread: notifSeenId < 0 ? 0 : notifShown.filter(n => n.id > notifSeenId).length

    Process {
        id: notifProc
        command: ["bash", Quickshell.shellDir + "/notifs.sh"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    const byId = {};
                    for (const n of [...(d.history ?? []), ...(d.list ?? [])]) byId[n.id] = n;
                    const all = Object.values(byId).sort((a, b) => b.id - a.id);
                    const maxId = all.length ? all[0].id : 0;
                    // mako restarted (ids start over): forget old markers
                    if (maxId < root.notifSeenId || maxId < root.notifClearedId) {
                        root.notifSeenId = 0;
                        root.notifClearedId = 0;
                    }
                    if (root.notifSeenId < 0) root.notifSeenId = maxId;
                    root.notifs = all;
                    root.dnd = (d.modes ?? "").includes("do-not-disturb");
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!notifProc.running) notifProc.running = true
    }

    function notifClear() {
        notifClearedId = notifMaxId;
        notifSeenId = notifMaxId;
        Quickshell.execDetached(["makoctl", "dismiss", "--all"]);
    }
    function toggleDnd() {
        dnd = !dnd; // immediate feedback; the next poll confirms
        Quickshell.execDetached(["makoctl", "mode", "-t", "do-not-disturb"]);
    }

    // ---- apt updates (updates.sh, every 30 min) ----
    property var updates: ({ repo: [] })
    readonly property int updateCount: updates.repo.length

    Process {
        id: updatesProc
        command: ["bash", Quickshell.shellDir + "/updates.sh"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.updates = JSON.parse(text); } catch (e) {} }
        }
    }

    Timer {
        interval: 30 * 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!updatesProc.running) updatesProc.running = true
    }

    // Click the pill: run apt upgrade in a terminal; re-check once that terminal is closed
    Process {
        id: upgradeProc
        command: ["ghostty", "--title=System update", "-e", "bash", "-c",
                  "sudo apt update && sudo apt upgrade; echo; read -n1 -s -p 'Done. Press any key to close.'"]
        onExited: updatesProc.running = true
    }

    // ---- System stats (stats.py, every 3 s): CPU / RAM / GPU / disk ----
    property var stats: null
    // Load colour: normal, then orange above 60 %, red above 85 %
    function loadColor(pct) {
        return pct >= 85 ? Theme.danger : pct >= 60 ? Theme.warning : Theme.text;
    }

    Process {
        id: statsProc
        command: ["/usr/bin/python3", "-I", Quickshell.shellDir + "/stats.py"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.stats = JSON.parse(text); } catch (e) {} }
        }
    }

    Timer {
        interval: 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!statsProc.running) statsProc.running = true
    }
    property real rxRate: 0   // bytes/s
    property real txRate: 0
    property real lastSample: 0

    readonly property string netIcon: {
        if (net.type === "ethernet") return "network-wired";
        if (net.type === "wifi") {
            const s = parseInt(net.signal) || 0;
            if (s >= 75) return "network-wireless-signal-excellent";
            if (s >= 50) return "network-wireless-signal-good";
            if (s >= 25) return "network-wireless-signal-ok";
            return "network-wireless-signal-weak";
        }
        return "network-offline";
    }

    function formatBytes(b) {
        const units = ["B", "KB", "MB", "GB", "TB"];
        let i = 0;
        while (b >= 1024 && i < units.length - 1) { b /= 1024; i++; }
        return b.toFixed(i === 0 ? 0 : 1) + " " + units[i];
    }

    Process {
        id: netProc
        command: ["bash", Quickshell.shellDir + "/net.sh"]
        stdout: StdioCollector {
            onStreamFinished: {
                let n;
                try { n = JSON.parse(text); } catch (e) { return; }
                const now = Date.now();
                // Rates only make sense when comparing the same interface
                if (n.type !== "none" && root.net.iface === n.iface && root.lastSample > 0) {
                    const dt = (now - root.lastSample) / 1000;
                    root.rxRate = Math.max(0, (n.rx - root.net.rx) / dt);
                    root.txRate = Math.max(0, (n.tx - root.net.tx) / dt);
                } else {
                    root.rxRate = 0;
                    root.txRate = 0;
                }
                root.lastSample = now;
                root.net = n;
            }
        }
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: netProc.running = true
    }

    // ---- One bar per monitor ----
    Variants {
        model: Quickshell.screens

        PanelWindow {
            required property var modelData
            screen: modelData

            anchors { top: true; left: true; right: true }
            implicitHeight: 36
            color: Theme.bg

            // Centre: occupied workspaces
            Pill {
                anchors.centerIn: parent
                padding: 6
                spacing: 2

                Repeater {
                    model: Hyprland.workspaces

                    // Each workspace: its app icon (or the number if it has none).
                    // Focused one is fully opaque with an accent underline; others are dimmed.
                    Item {
                        id: ws
                        required property var modelData
                        readonly property string icon: root.wsIcons[modelData.id] ?? ""

                        // Skip special workspaces (scratchpad) and empty ones
                        visible: modelData.id > 0 && modelData.toplevels.values.length > 0

                        width: 30
                        height: 26
                        opacity: modelData.focused ? 1.0 : (wsHover.containsMouse ? 0.85 : 0.55)

                        Image {
                            anchors.centerIn: parent
                            visible: ws.icon !== ""
                            width: 18
                            height: 18
                            sourceSize: Qt.size(36, 36)
                            source: ws.icon !== "" ? Quickshell.iconPath(ws.icon) : ""
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: ws.icon === ""
                            text: modelData.id
                            color: Theme.text
                            font.pixelSize: Theme.fontBar
                            font.family: Theme.font
                        }

                        // Focus indicator
                        Rectangle {
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 1
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 16
                            height: 2
                            radius: 1
                            color: Theme.accent
                            visible: modelData.focused
                        }

                        MouseArea {
                            id: wsHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: modelData.activate()
                        }
                    }
                }
            }

            // Left: time/date (click to toggle compact/detailed) + weather + Proton/Outlook mail and calendar
            Row {
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                // Clock: time-of-day sky behind it (ClockSky.qml), bold time, seconds in the sky's colour.
                // Click to toggle compact/detailed; hover for this month's calendar.
                Pill {
                    id: clockPill
                    anchors.verticalCenter: parent.verticalCenter
                    border.color: clockSky.edge
                    backdrop: [
                        ClockSky {
                            id: clockSky
                            anchors.fill: parent
                            date: clock.date
                            previewHour: root.previewHour
                        }
                    ]

                    Row {
                        anchors.verticalCenter: parent.verticalCenter

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Qt.formatDateTime(clock.date, "HH:mm")
                            color: Theme.textStrong
                            font.pixelSize: Theme.fontBar
                            font.bold: true
                            font.family: Theme.font
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Qt.formatDateTime(clock.date, ":ss")
                            color: clockSky.accent
                            font.pixelSize: Theme.fontBar
                            font.family: Theme.font
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Qt.formatDateTime(clock.date, root.compactDate ? "dd/MM/yy" : "ddd d MMM yyyy")
                        color: Theme.textMuted
                        font.pixelSize: Theme.fontBar
                        font.family: Theme.font
                    }

                    // Covers the whole pill (it sits on top of the row's children)
                    MouseArea {
                        parent: clockPill
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.compactDate = !root.compactDate
                    }
                }

                // Weather: condition icon + description, thermometer + temperature (coloured by value).
                // Hover for the daily forecast.
                Pill {
                    id: weatherPill
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.weather !== null
                    spacing: 6
                    border.color: weatherScene.kind !== "" ? weatherScene.withAlpha(weatherScene.tint, 0.75) : Theme.border
                    // Animated sky for the current conditions (WeatherScene.qml)
                    backdrop: [
                        WeatherScene {
                            id: weatherScene
                            anchors.fill: parent
                            code: root.previewWeather || (root.weather?.icon ?? "")
                        }
                    ]

                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 18
                        height: 18
                        sourceSize: Qt.size(36, 36)
                        source: Quickshell.iconPath(root.weatherIcon(root.previewWeather || root.weather?.icon))
                    }

                    // Thermometer, tinted with the temperature colour
                    Item {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16
                        height: 16

                        Image {
                            id: thermo
                            anchors.fill: parent
                            sourceSize: Qt.size(32, 32)
                            source: Quickshell.shellDir + "/common/icons/thermometer.svg"
                            visible: false
                        }

                        MultiEffect {
                            anchors.fill: parent
                            source: thermo
                            colorization: 1.0
                            colorizationColor: root.tempColor(root.weather?.temp ?? 0, root.weather?.unit)
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.weather ? root.weather.temp + "°" + root.weather.unit : ""
                        color: root.tempColor(root.weather?.temp ?? 0, root.weather?.unit)
                        font.pixelSize: Theme.fontBar
                        font.bold: true
                        font.family: Theme.font
                    }
                }

                // Proton: unread mail + events this week.
                // Hover either part for the 10 latest unread mails / next 10 events; click opens Proton Mail.
                Pill {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 14

                    // ---- Mail ----
                    Item {
                        id: protonMailBox
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: mailRow.implicitWidth
                        implicitHeight: mailRow.implicitHeight

                        Row {
                            id: mailRow
                            spacing: 8

                            Image {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 16
                                height: 16
                                sourceSize: Qt.size(32, 32)
                                source: Quickshell.iconPath("proton-mail")
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.protonMail < 0 ? "…" : root.protonMail
                                color: Theme.text
                                font.pixelSize: Theme.fontBar
                                font.family: Theme.font
                            }
                        }

                        MouseArea {
                            id: mailHover
                            anchors.fill: parent
                            anchors.margins: -4
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openProtonMail()
                        }

                        PopupWindow {
                            anchor.item: protonMailBox
                            anchor.edges: Edges.Bottom | Edges.Left
                            anchor.gravity: Edges.Bottom | Edges.Right
                            anchor.margins.bottom: -Theme.popupGap // sit just below the bar
                            visible: mailHover.containsMouse
                            implicitWidth: mailList.implicitWidth + 24
                            implicitHeight: mailList.implicitHeight + 20
                            color: "transparent"

                            Card {
                                anchors.fill: parent

                                Column {
                                    id: mailList
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        visible: root.protonMailItems.length === 0
                                        text: root.protonMail < 0 ? "Mail unavailable (is Bridge running?)" : "No unread mail"
                                        color: Theme.textMuted
                                        font.pixelSize: Theme.fontBody
                                        font.family: Theme.font
                                    }

                                    Repeater {
                                        model: root.protonMailItems

                                        Text {
                                            required property var modelData
                                            width: 640
                                            elide: Text.ElideRight
                                            textFormat: Text.PlainText
                                            text: modelData.when + "  " + modelData.from + " — " + modelData.subject
                                            color: Theme.text
                                            font.pixelSize: Theme.fontBody
                                            font.family: Theme.font
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ---- Calendar ----
                    Item {
                        id: protonCalBox
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: calRow.implicitWidth
                        implicitHeight: calRow.implicitHeight

                        Row {
                            id: calRow
                            spacing: 8

                            Image {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 16
                                height: 16
                                sourceSize: Qt.size(32, 32)
                                source: Quickshell.iconPath("office-calendar")
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.protonEvents < 0 ? "…" : root.protonEvents
                                color: Theme.text
                                font.pixelSize: Theme.fontBar
                                font.family: Theme.font
                            }
                        }

                        MouseArea {
                            id: calHover
                            anchors.fill: parent
                            anchors.margins: -4
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openProtonMail()
                        }

                        PopupWindow {
                            anchor.item: protonCalBox
                            anchor.edges: Edges.Bottom | Edges.Left
                            anchor.gravity: Edges.Bottom | Edges.Right
                            anchor.margins.bottom: -Theme.popupGap // sit just below the bar
                            visible: calHover.containsMouse
                            implicitWidth: calList.implicitWidth + 24
                            implicitHeight: calList.implicitHeight + 20
                            color: "transparent"

                            Card {
                                anchors.fill: parent

                                Column {
                                    id: calList
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        visible: root.protonEventItems.length === 0
                                        text: root.protonEvents < 0 ? "Calendar unavailable" : "No more events this week"
                                        color: Theme.textMuted
                                        font.pixelSize: Theme.fontBody
                                        font.family: Theme.font
                                    }

                                    Repeater {
                                        model: root.protonEventItems

                                        Text {
                                            required property var modelData
                                            width: 560
                                            elide: Text.ElideRight
                                            textFormat: Text.PlainText
                                            text: modelData.when + "  " + modelData.title
                                            color: Theme.text
                                            font.pixelSize: Theme.fontBody
                                            font.family: Theme.font
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Outlook: Outlook logo, then unread mail and this week's remaining events.
                // Hover either part for details; click opens it in Outlook on the web.
                Pill {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 12

                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16
                        height: 16
                        sourceSize: Qt.size(32, 32)
                        source: Quickshell.iconPath("ms-outlook")
                    }

                    Item {
                        id: outlookMailBox
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: outlookMailBoxRow.implicitWidth
                        implicitHeight: outlookMailBoxRow.implicitHeight

                        Row {
                            id: outlookMailBoxRow
                            spacing: 8

                            Image {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 16
                                height: 16
                                sourceSize: Qt.size(32, 32)
                                source: Quickshell.iconPath("mail-unread")
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.outlookMail < 0 ? "…" : root.outlookMail
                                color: Theme.text
                                font.pixelSize: Theme.fontBar
                                font.family: Theme.font
                            }
                        }

                        MouseArea {
                            id: outlookMailHover
                            anchors.fill: parent
                            anchors.margins: -4
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openOutlook("mail")
                        }

                        PopupWindow {
                            anchor.item: outlookMailBox
                            anchor.edges: Edges.Bottom | Edges.Left
                            anchor.gravity: Edges.Bottom | Edges.Right
                            anchor.margins.bottom: -Theme.popupGap // sit just below the bar
                            visible: outlookMailHover.containsMouse
                            implicitWidth: outlookMailBoxTip.implicitWidth + 24
                            implicitHeight: outlookMailBoxTip.implicitHeight + 20
                            color: "transparent"

                            Card {
                                anchors.fill: parent

                                Column {
                                    id: outlookMailBoxTip
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        visible: root.outlookMailItems.length === 0
                                        text: root.outlookMail < 0 ? "Mail unavailable (see outlook.conf and the keyring)" : "No unread mail"
                                        color: Theme.textMuted
                                        font.pixelSize: Theme.fontBody
                                        font.family: Theme.font
                                    }

                                    Repeater {
                                        model: root.outlookMailItems

                                        Text {
                                            required property var modelData
                                            width: 640
                                            elide: Text.ElideRight
                                            textFormat: Text.PlainText
                                            text: modelData.when + "  " + modelData.from + " — " + modelData.subject
                                            color: Theme.text
                                            font.pixelSize: Theme.fontBody
                                            font.family: Theme.font
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Item {
                        id: outlookCalBox
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: outlookCalBoxRow.implicitWidth
                        implicitHeight: outlookCalBoxRow.implicitHeight

                        Row {
                            id: outlookCalBoxRow
                            spacing: 8

                            Image {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 16
                                height: 16
                                sourceSize: Qt.size(32, 32)
                                source: Quickshell.iconPath("office-calendar")
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.outlookEvents < 0 ? "…" : root.outlookEvents
                                color: Theme.text
                                font.pixelSize: Theme.fontBar
                                font.family: Theme.font
                            }
                        }

                        MouseArea {
                            id: outlookCalHover
                            anchors.fill: parent
                            anchors.margins: -4
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openOutlook("calendar")
                        }

                        PopupWindow {
                            anchor.item: outlookCalBox
                            anchor.edges: Edges.Bottom | Edges.Left
                            anchor.gravity: Edges.Bottom | Edges.Right
                            anchor.margins.bottom: -Theme.popupGap // sit just below the bar
                            visible: outlookCalHover.containsMouse
                            implicitWidth: outlookCalBoxTip.implicitWidth + 24
                            implicitHeight: outlookCalBoxTip.implicitHeight + 20
                            color: "transparent"

                            Card {
                                anchors.fill: parent

                                Column {
                                    id: outlookCalBoxTip
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        visible: root.outlookEventItems.length === 0
                                        text: root.outlookEvents < 0 ? "Calendar unavailable" : "No more events this week"
                                        color: Theme.textMuted
                                        font.pixelSize: Theme.fontBody
                                        font.family: Theme.font
                                    }

                                    Repeater {
                                        model: root.outlookEventItems

                                        Text {
                                            required property var modelData
                                            width: 560
                                            elide: Text.ElideRight
                                            textFormat: Text.PlainText
                                            text: modelData.when + "  " + modelData.title
                                            color: Theme.text
                                            font.pixelSize: Theme.fontBody
                                            font.family: Theme.font
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Right: media, GitHub, pomodoro, Bluetooth, volume, network, system gauge, updates, notifications
            Row {
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                // Media (Spotify): previous · title (greyed out when paused) · next
                // Click the title to play/pause; hover the pill for track details.
                Pill {
                    id: mediaPill
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.player !== null
                    spacing: 10
                    border.color: root.playing ? root.vizColor(0, 0.7) : Theme.border

                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16
                        height: 16
                        sourceSize: Qt.size(32, 32)
                        source: Quickshell.iconPath("media-skip-backward")
                        opacity: root.player?.canGoPrevious ? 1 : 0.3

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -4
                            enabled: root.player?.canGoPrevious ?? false
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.player.previous()
                        }
                    }

                    // Title (grey while paused); click toggles play/pause
                    Item {
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: titleRow.implicitWidth
                        implicitHeight: titleRow.implicitHeight

                        // Visualizer bars behind the title, rising from the bottom of the pill.
                        // Each bar is a slightly different hue, so together they form a drifting gradient.
                        Row {
                            id: vizRow
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.verticalCenter
                            anchors.bottomMargin: -(Theme.pillHeight / 2 - 3) // bottom of the pill, inside the border
                            height: Theme.pillHeight - 6
                            spacing: 2
                            opacity: root.vizBars.length > 0 ? 0.45 : 0
                            Behavior on opacity { NumberAnimation { duration: 600 } }

                            Repeater {
                                model: 12

                                Rectangle {
                                    required property int index
                                    readonly property real level: (root.vizBars[index] ?? 0) / 100
                                    anchors.bottom: parent.bottom
                                    width: (titleRow.width - 11 * 2) / 12
                                    height: Math.max(2, level * vizRow.height)
                                    radius: 1.5
                                    color: root.vizColor(index * 0.025, 1)
                                    Behavior on height { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }
                                }
                            }
                        }

                        Row {
                            id: titleRow
                            spacing: 6

                            // Fixed width of trackWidth characters; shorter titles are centred
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: titleMetrics.advanceWidth
                                horizontalAlignment: Text.AlignHCenter
                                text: root.track !== "" ? root.trackDisplay : "Spotify"
                                color: root.player?.isPlaying ? Theme.text : Theme.textDim
                                font.pixelSize: Theme.fontBar
                                font.family: Theme.font

                                TextMetrics {
                                    id: titleMetrics
                                    font.pixelSize: Theme.fontBar
                                    font.family: Theme.font
                                    text: "M".repeat(root.trackWidth)
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -4
                            enabled: root.player?.canTogglePlaying ?? false
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.player.togglePlaying()
                        }
                    }

                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16
                        height: 16
                        sourceSize: Qt.size(32, 32)
                        source: Quickshell.iconPath("media-skip-forward")
                        opacity: root.player?.canGoNext ? 1 : 0.3

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -4
                            enabled: root.player?.canGoNext ?? false
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.player.next()
                        }
                    }
                }

                // GitHub: icon + open issues / PRs involving me. Click a count to open the full list in Brave;
                // hover for the 5 latest issues and PRs (click one to open it).
                Pill {
                    id: ghPill
                    anchors.verticalCenter: parent.verticalCenter

                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16
                        height: 16
                        sourceSize: Qt.size(32, 32)
                        source: Quickshell.shellDir + "/common/icons/github.svg"
                    }

                    Item { width: 2; height: 1 }

                    // Open issues (Octicons issue-opened)
                    Item {
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: gh_issues_row.implicitWidth
                        implicitHeight: gh_issues_row.implicitHeight

                        Row {
                            id: gh_issues_row
                            spacing: 5

                            Image {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 14
                                height: 14
                                sourceSize: Qt.size(28, 28)
                                source: Quickshell.shellDir + "/common/icons/issue-opened.svg"
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.gh.issues < 0 ? "…" : root.gh.issues
                                color: Theme.text
                                font.pixelSize: Theme.fontBar
                                font.family: Theme.font
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -4
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openInBrowser("https://github.com/issues?q=is%3Aissue+is%3Aopen+involves%3A%40me")
                        }
                    }

                    // Open pull requests (Octicons git-pull-request)
                    Item {
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: gh_prs_row.implicitWidth
                        implicitHeight: gh_prs_row.implicitHeight

                        Row {
                            id: gh_prs_row
                            spacing: 5

                            Image {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 14
                                height: 14
                                sourceSize: Qt.size(28, 28)
                                source: Quickshell.shellDir + "/common/icons/git-pull-request.svg"
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.gh.prs < 0 ? "…" : root.gh.prs
                                color: Theme.text
                                font.pixelSize: Theme.fontBar
                                font.family: Theme.font
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -4
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openInBrowser("https://github.com/pulls?q=is%3Apr+is%3Aopen+involves%3A%40me")
                        }
                    }
                }

                // Pomodoro: tomato + time left. Left-click start/pause, right-click settings.
                Pill {
                    id: pomoPill
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    border.color: root.pomoRunning ? (root.pomoPhase === "work" ? Theme.danger : Theme.success) : Theme.border

                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16
                        height: 16
                        sourceSize: Qt.size(32, 32)
                        source: Quickshell.iconPath("com.github.tomatoers.tomato", "alarm-timer")
                        opacity: root.pomoRunning ? 1 : 0.6
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.pomoText
                        color: !root.pomoRunning ? Theme.textDim
                             : root.pomoPhase === "work" ? Theme.text : Theme.success
                        font.pixelSize: Theme.fontBar
                        font.family: Theme.font
                    }

                    // Covers the whole pill (it sits on top of the row's children)
                    MouseArea {
                        parent: pomoPill
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) pomoMenu.visible = !pomoMenu.visible;
                            else root.pomoToggle();
                        }
                    }
                }

                // Bluetooth: icon (+ battery of the first connected device).
                // Click: connect/disconnect the headset · right-click: pick a paired device · middle-click: power on/off.
                Pill {
                    id: btPill
                    anchors.verticalCenter: parent.verticalCenter
                    padding: 10
                    spacing: 6

                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 18
                        height: 18
                        sourceSize: Qt.size(36, 36)
                        source: Quickshell.iconPath("bluetooth")
                        opacity: root.btOn ? 1 : 0.6
                        // Same coloured icon whenever powered; greyed out when off
                        layer.enabled: !root.btOn
                        layer.effect: MultiEffect { saturation: -1.0 }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.btConnected.length > 0 && root.btConnected[0].batteryAvailable
                        text: visible ? Math.round(root.btConnected[0].battery * 100) + "%" : ""
                        color: Theme.text
                        font.pixelSize: Theme.fontBar
                        font.family: Theme.font
                    }

                    MouseArea {
                        parent: btPill
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (mouse.button === Qt.LeftButton) root.btToggle(root.btHeadset);
                            else if (mouse.button === Qt.RightButton) btPicker.visible = !btPicker.visible;
                            else root.btPower();
                        }
                    }
                }

                // Volume
                Pill {
                    anchors.verticalCenter: parent.verticalCenter

                // Volume icon: headset or speakers depending on the output; muted icon when muted.
                // Click to pick the output.
                Image {
                    id: volIconImg
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: 18
                    sourceSize: Qt.size(36, 36)
                    source: Quickshell.iconPath(root.volIcon)

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: sinkPicker.visible = !sinkPicker.visible
                    }
                }

                // Volume %: scroll to change by 5%, click to toggle mute
                Text {
                    id: volText
                    anchors.verticalCenter: parent.verticalCenter
                    text: !root.sink?.audio ? "--"
                        : root.sink.audio.muted ? "muted"
                        : Math.round(root.sink.audio.volume * 100) + "%"
                    color: root.sink?.audio?.muted ? Theme.textDim : Theme.text
                    font.pixelSize: Theme.fontBar
                    font.family: Theme.font

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.sink?.audio) root.sink.audio.muted = !root.sink.audio.muted
                        onWheel: wheel => root.stepVolume(wheel.angleDelta.y > 0 ? 1 : -1)
                    }
                }
                }

                // Network: icon only (hover the pill for IP and details)
                Pill {
                    id: netPill
                    anchors.verticalCenter: parent.verticalCenter
                    padding: 10

                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 18
                        height: 18
                        sourceSize: Qt.size(36, 36)
                        source: Quickshell.iconPath(root.netIcon)
                    }
                }

                // System: one gauge icon (hover for CPU / RAM / GPU / disk and the busiest processes).
                // Turns orange / red when CPU, RAM or GPU load is high (disk fullness isn't load).
                Pill {
                    id: statsPill
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.stats !== null
                    padding: 10

                    readonly property real peak: Math.max(root.stats?.cpu ?? 0,
                                                          root.stats?.ram?.pct ?? 0,
                                                          root.stats?.gpu?.util ?? 0)

                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 18
                        height: 18
                        sourceSize: Qt.size(36, 36)
                        source: Quickshell.iconPath("speedometer", "utilities-system-monitor")
                        layer.enabled: statsPill.peak >= 60
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: root.loadColor(statsPill.peak)
                        }
                    }
                }

                // apt updates: logo + number of pending updates (click to upgrade).
                // Hidden when there is nothing to update (kept while an upgrade runs).
                Pill {
                    id: updatesPill
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.updateCount > 0 || upgradeProc.running
                    spacing: 6

                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16
                        height: 16
                        sourceSize: Qt.size(32, 32)
                        source: Quickshell.iconPath("distributor-logo-debian")
                        opacity: root.updateCount > 0 ? 1 : 0.5
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: upgradeProc.running ? "…" : root.updateCount
                        color: root.updateCount > 0 ? Theme.text : Theme.textDim
                        font.pixelSize: Theme.fontBar
                        font.family: Theme.font
                    }

                    MouseArea {
                        parent: updatesPill
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (!upgradeProc.running) upgradeProc.running = true
                    }
                }

                // Notifications: bell + unread count; crossed-out bell in do-not-disturb. Click for the list.
                Pill {
                    id: notifPill
                    anchors.verticalCenter: parent.verticalCenter
                    padding: root.notifUnread > 0 ? 12 : 10
                    spacing: 6
                    border.color: root.notifUnread > 0 && !root.dnd ? Theme.accent : Theme.border

                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16
                        height: 16
                        sourceSize: Qt.size(32, 32)
                        source: Quickshell.iconPath(root.dnd ? "notifications-disabled"
                                                  : root.notifUnread > 0 ? "notification-active" : "notification-inactive")
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.notifUnread > 0
                        text: root.notifUnread
                        color: Theme.text
                        font.pixelSize: Theme.fontBar
                        font.family: Theme.font
                    }

                    MouseArea {
                        parent: notifPill
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            notifMenu.visible = !notifMenu.visible;
                            if (notifMenu.visible) root.notifSeenId = root.notifMaxId;
                        }
                    }
                }
            }

            // Notification list (click the notification pill)
            PopupWindow {
                id: notifMenu
                anchor.item: notifPill
                anchor.edges: Edges.Bottom | Edges.Right
                anchor.gravity: Edges.Bottom | Edges.Left
                anchor.margins.bottom: -Theme.popupGap // sit just below the bar
                visible: false
                implicitWidth: 420
                implicitHeight: notifContent.implicitHeight + 28
                color: "transparent"

                // Close when clicking anywhere else
                HyprlandFocusGrab {
                    windows: [notifMenu]
                    active: notifMenu.visible
                    onCleared: notifMenu.visible = false
                }

                Card {
                    anchors.fill: parent

                    Column {
                        id: notifContent
                        anchors.top: parent.top
                        anchors.topMargin: 14
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width - 32
                        spacing: 10

                        // Header: title, do-not-disturb toggle, clear
                        Item {
                            width: parent.width
                            height: 30

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Notifications"
                                color: Theme.textStrong
                                font.pixelSize: Theme.fontLarge
                                font.bold: true
                                font.family: Theme.font
                            }

                            Row {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6

                                SmallButton {
                                    round: true
                                    text: root.dnd ? "Do not disturb: on" : "Do not disturb: off"
                                    border.color: root.dnd ? Theme.accent : Theme.border
                                    onClicked: root.toggleDnd()
                                }

                                SmallButton {
                                    round: true
                                    text: "Clear"
                                    visible: root.notifShown.length > 0
                                    onClicked: root.notifClear()
                                }
                            }
                        }

                        Text {
                            visible: root.notifShown.length === 0
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            topPadding: 10
                            bottomPadding: 14
                            text: "No notifications"
                            color: Theme.textDim
                            font.pixelSize: Theme.fontBody
                            font.family: Theme.font
                        }

                        // Newest first, at most 15
                        Repeater {
                            model: root.notifShown.slice(0, 15)

                            Rectangle {
                                required property var modelData
                                width: notifContent.width
                                height: notifRow.implicitHeight + 20
                                radius: Theme.radiusSmall
                                color: Theme.surfaceSunken
                                border.width: 1
                                border.color: modelData.urgency === "critical" ? Theme.danger : Theme.border

                                Row {
                                    id: notifRow
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: 10
                                    spacing: 10

                                    Image {
                                        width: 28
                                        height: 28
                                        sourceSize: Qt.size(56, 56)
                                        source: Quickshell.iconPath(modelData.app_icon || modelData.desktop_entry || "", "dialog-information")
                                    }

                                    Column {
                                        width: notifContent.width - 68
                                        spacing: 2

                                        Text {
                                            width: parent.width
                                            elide: Text.ElideRight
                                            textFormat: Text.PlainText
                                            text: modelData.app_name ?? ""
                                            visible: text !== ""
                                            color: Theme.textDim
                                            font.pixelSize: Theme.fontSmall
                                            font.family: Theme.font
                                        }

                                        Text {
                                            width: parent.width
                                            elide: Text.ElideRight
                                            textFormat: Text.PlainText
                                            text: modelData.summary ?? ""
                                            color: Theme.textStrong
                                            font.pixelSize: Theme.fontBody
                                            font.bold: true
                                            font.family: Theme.font
                                        }

                                        Text {
                                            width: parent.width
                                            wrapMode: Text.Wrap
                                            maximumLineCount: 3
                                            elide: Text.ElideRight
                                            textFormat: Text.StyledText // mako bodies may contain <b>/<i>
                                            text: modelData.body ?? ""
                                            visible: text !== ""
                                            color: Theme.textMuted
                                            font.pixelSize: Theme.fontSmall
                                            font.family: Theme.font
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // System details (hover the stats pill)
            PopupWindow {
                anchor.item: statsPill
                anchor.edges: Edges.Bottom | Edges.Right
                anchor.gravity: Edges.Bottom | Edges.Left
                anchor.margins.bottom: -Theme.popupGap // sit just below the bar
                visible: statsPill.hovered && root.stats !== null
                implicitWidth: statsInfo.implicitWidth + 32
                implicitHeight: statsInfo.implicitHeight + 28
                color: "transparent"

                Card {
                    anchors.fill: parent

                    Column {
                        id: statsInfo
                        anchors.centerIn: parent
                        spacing: 10

                        // One row per resource: name, detail, usage bar
                        Repeater {
                            model: {
                                const s = root.stats;
                                if (!s) return [];
                                const rows = [
                                    { label: "CPU", pct: s.cpu,
                                      detail: s.cpuTemp !== null ? Math.round(s.cpuTemp) + "°C" : "" },
                                    { label: "RAM", pct: s.ram.pct,
                                      detail: s.ram.used + " / " + s.ram.total + " GiB" },
                                ];
                                if (s.gpu) rows.push({ label: "GPU", pct: s.gpu.util,
                                      detail: s.gpu.temp + "°C · " + s.gpu.memUsed + " / " + s.gpu.memTotal + " GiB" });
                                for (const d of s.disks) rows.push({ label: d.mount === "/" ? "Disk /" : "Disk " + d.mount, pct: d.pct,
                                      detail: d.used + " / " + d.total + " GB" });
                                return rows;
                            }

                            Column {
                                required property var modelData
                                spacing: 4

                                Row {
                                    Text {
                                        width: 110
                                        text: modelData.label
                                        color: Theme.textStrong
                                        font.pixelSize: Theme.fontBody
                                        font.bold: true
                                        font.family: Theme.font
                                    }
                                    Text {
                                        width: 170
                                        text: modelData.detail
                                        color: Theme.textMuted
                                        font.pixelSize: Theme.fontSmall
                                        font.family: Theme.font
                                    }
                                    Text {
                                        width: 60
                                        horizontalAlignment: Text.AlignRight
                                        text: Math.round(modelData.pct) + "%"
                                        color: root.loadColor(modelData.pct)
                                        font.pixelSize: Theme.fontBody
                                        font.family: Theme.font
                                    }
                                }

                                Rectangle {
                                    width: 340
                                    height: 4
                                    radius: 2
                                    color: Theme.surfaceSelected

                                    Rectangle {
                                        height: parent.height
                                        radius: 2
                                        width: parent.width * Math.min(1, modelData.pct / 100)
                                        color: modelData.pct >= 85 ? Theme.danger : modelData.pct >= 60 ? Theme.warning : Theme.accent
                                    }
                                }
                            }
                        }

                        // Busiest processes
                        Rectangle { width: 340; height: 1; color: Theme.border }

                        Text {
                            text: "Top processes"
                            color: Theme.textMuted
                            font.pixelSize: Theme.fontSmall
                            font.family: Theme.font
                        }

                        Repeater {
                            model: root.stats?.top ?? []

                            Row {
                                required property var modelData
                                Text {
                                    width: 170
                                    elide: Text.ElideRight
                                    text: modelData.name
                                    color: Theme.text
                                    font.pixelSize: Theme.fontSmall
                                    font.family: Theme.font
                                }
                                Text {
                                    width: 70
                                    horizontalAlignment: Text.AlignRight
                                    text: modelData.cpu.toFixed(1) + "%"
                                    color: Theme.text
                                    font.pixelSize: Theme.fontSmall
                                    font.family: Theme.font
                                }
                                Text {
                                    width: 100
                                    horizontalAlignment: Text.AlignRight
                                    text: modelData.mem.toFixed(1) + "% mem"
                                    color: Theme.textMuted
                                    font.pixelSize: Theme.fontSmall
                                    font.family: Theme.font
                                }
                            }
                        }
                    }
                }
            }

            // Track details (hover the media pill): cover art, title, artist, album, position / duration
            PopupWindow {
                id: trackPopup
                anchor.item: mediaPill
                anchor.edges: Edges.Bottom
                anchor.gravity: Edges.Bottom
                anchor.margins.bottom: -Theme.popupGap // sit just below the bar
                visible: mediaPill.hovered && root.track !== ""
                implicitWidth: trackInfo.implicitWidth + 28
                implicitHeight: trackInfo.implicitHeight + 24
                color: "transparent"

                // MPRIS doesn't push position updates; poll while the popup is open
                Timer {
                    interval: 1000
                    running: trackPopup.visible
                    repeat: true
                    triggeredOnStart: true
                    onTriggered: root.player?.positionChanged()
                }

                Card {
                    anchors.fill: parent

                    Row {
                        id: trackInfo
                        anchors.centerIn: parent
                        spacing: 14

                        // Cover art with rounded corners
                        Rectangle {
                            width: 96
                            height: 96
                            radius: Theme.radiusSmall
                            color: Theme.surfaceSunken
                            clip: true

                            Image {
                                anchors.fill: parent
                                source: root.player?.trackArtUrl ?? ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                sourceSize: Qt.size(192, 192)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    maskEnabled: true
                                    maskSource: artMask
                                }
                            }

                            Rectangle {
                                id: artMask
                                anchors.fill: parent
                                radius: Theme.radiusSmall
                                visible: false
                                layer.enabled: true
                            }
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4

                            Text {
                                width: 300
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                                text: root.track
                                color: Theme.textStrong
                                font.pixelSize: Theme.fontLarge
                                font.bold: true
                                font.family: Theme.font
                            }

                            Text {
                                width: 300
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                                text: root.player?.trackArtist ?? ""
                                color: Theme.text
                                font.pixelSize: Theme.fontBody
                                font.family: Theme.font
                            }

                            Text {
                                width: 300
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                                text: root.player?.trackAlbum ?? ""
                                color: Theme.textMuted
                                font.pixelSize: Theme.fontBody
                                font.italic: true
                                font.family: Theme.font
                            }

                            Item { width: 1; height: 4 }

                            // Progress bar + position / duration
                            Rectangle {
                                width: 300
                                height: 4
                                radius: 2
                                color: Theme.surfaceSelected

                                Rectangle {
                                    height: parent.height
                                    radius: 2
                                    color: Theme.accent
                                    width: (root.player?.length > 0)
                                        ? parent.width * Math.min(1, root.player.position / root.player.length) : 0
                                }
                            }

                            Text {
                                text: root.formatDuration(root.player?.position) + " / " + root.formatDuration(root.player?.length)
                                      + (root.player?.isPlaying ? "" : "   (paused)")
                                color: Theme.textMuted
                                font.pixelSize: Theme.fontSmall
                                font.family: Theme.font
                            }
                        }
                    }
                }
            }

            // Latest GitHub issues and PRs (hover the GitHub pill). Stays open while the mouse is on the pill
            // or on the list, with a short grace period to cross the gap between them.
            PopupWindow {
                id: ghPopup
                anchor.item: ghPill
                anchor.edges: Edges.Bottom | Edges.Left
                anchor.gravity: Edges.Bottom | Edges.Right
                anchor.margins.bottom: -Theme.popupGap // sit just below the bar
                readonly property bool hot: ghPill.hovered || ghListHover.hovered
                onHotChanged: if (!hot) ghLinger.restart()
                visible: hot || ghLinger.running
                implicitWidth: 560
                implicitHeight: ghList.implicitHeight + 28
                color: "transparent"

                Timer { id: ghLinger; interval: 300 }

                Card {
                    anchors.fill: parent

                    HoverHandler { id: ghListHover }

                    Column {
                        id: ghList
                        anchors.top: parent.top
                        anchors.topMargin: 14
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width - 28
                        spacing: 4

                        Repeater {
                            model: [
                                { title: "Issues",        icon: "issue-opened",     count: root.gh.issues, items: root.gh.issueItems ?? [],
                                  empty: "No open issues" },
                                { title: "Pull requests", icon: "git-pull-request", count: root.gh.prs,    items: root.gh.prItems ?? [],
                                  empty: "No open pull requests" },
                            ]

                            Column {
                                required property var modelData
                                required property int index
                                width: ghList.width
                                spacing: 2
                                topPadding: index > 0 ? 8 : 0

                                Text {
                                    leftPadding: 6
                                    bottomPadding: 2
                                    text: modelData.title + (modelData.count > 0 ? "  ·  " + modelData.count + " open" : "")
                                    color: Theme.accent
                                    font.pixelSize: Theme.fontSmall
                                    font.family: Theme.font
                                }

                                Text {
                                    visible: modelData.items.length === 0
                                    leftPadding: 6
                                    text: modelData.empty
                                    color: Theme.textDim
                                    font.pixelSize: Theme.fontBody
                                    font.family: Theme.font
                                }

                                // One clickable row per issue / PR
                                Repeater {
                                    model: modelData.items

                                    Rectangle {
                                        id: ghRow
                                        required property var modelData
                                        property string icon: parent.modelData?.icon ?? "issue-opened"
                                        width: ghList.width
                                        height: 46
                                        radius: Theme.radiusSmall
                                        color: ghRowArea.containsMouse ? Theme.surfaceHover : "transparent"

                                        Image {
                                            id: ghRowIcon
                                            anchors.left: parent.left
                                            anchors.leftMargin: 8
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 14
                                            height: 14
                                            sourceSize: Qt.size(28, 28)
                                            source: Quickshell.shellDir + "/common/icons/" + ghRow.icon + ".svg"
                                        }

                                        Column {
                                            anchors.left: ghRowIcon.right
                                            anchors.leftMargin: 10
                                            anchors.right: parent.right
                                            anchors.rightMargin: 8
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 1

                                            Text {
                                                width: parent.width
                                                elide: Text.ElideRight
                                                textFormat: Text.PlainText
                                                text: modelData.title
                                                color: ghRowArea.containsMouse ? Theme.textStrong : Theme.text
                                                font.pixelSize: Theme.fontBody
                                                font.family: Theme.font
                                            }

                                            Text {
                                                width: parent.width
                                                elide: Text.ElideRight
                                                textFormat: Text.PlainText
                                                text: modelData.repo + " #" + modelData.number
                                                color: Theme.textDim
                                                font.pixelSize: Theme.fontSmall
                                                font.family: Theme.font
                                            }
                                        }

                                        MouseArea {
                                            id: ghRowArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.openInBrowser(modelData.url)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Month calendar (hover the clock)
            PopupWindow {
                anchor.item: clockPill
                anchor.edges: Edges.Bottom | Edges.Left
                anchor.gravity: Edges.Bottom | Edges.Right
                anchor.margins.bottom: -Theme.popupGap // sit just below the bar
                visible: clockPill.hovered
                implicitWidth: calendar.implicitWidth + 32
                implicitHeight: calendar.implicitHeight + 28
                color: "transparent"

                Card {
                    anchors.fill: parent

                    Column {
                        id: calendar
                        anchors.centerIn: parent
                        spacing: 6

                        // "December 2026"
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Qt.formatDate(clock.date, "MMMM yyyy")
                            color: Theme.textStrong
                            font.pixelSize: Theme.fontLarge
                            font.bold: true
                            font.family: Theme.font
                            bottomPadding: 4
                        }

                        // Weekday header: week-number column, then Mo … Su
                        Row {
                            spacing: 2
                            Repeater {
                                model: ["Wk", "Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                                Text {
                                    required property string modelData
                                    required property int index
                                    width: 34
                                    horizontalAlignment: Text.AlignHCenter
                                    text: modelData
                                    color: index === 0 ? Theme.textFaint : (index >= 6 ? Theme.textDim : Theme.textMuted)
                                    font.pixelSize: Theme.fontSmall
                                    font.family: Theme.font
                                }
                            }
                        }

                        Repeater {
                            model: root.monthGrid

                            Row {
                                required property var modelData
                                spacing: 2

                                Text {
                                    width: 34
                                    height: 30
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    text: modelData.week
                                    color: Theme.textFaint
                                    font.pixelSize: Theme.fontSmall
                                    font.family: Theme.font
                                }

                                Repeater {
                                    model: modelData.days

                                    Rectangle {
                                        required property var modelData
                                        width: 34
                                        height: 30
                                        radius: Theme.radiusSmall
                                        color: modelData.today ? Theme.accent : "transparent"

                                        Text {
                                            anchors.centerIn: parent
                                            text: modelData.day
                                            color: modelData.today ? Theme.bg
                                                 : !modelData.inMonth ? Theme.textFaint
                                                 : modelData.weekend ? Theme.textMuted : Theme.text
                                            font.pixelSize: Theme.fontBody
                                            font.bold: modelData.today
                                            font.family: Theme.font
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Daily forecast (hover the weather pill)
            PopupWindow {
                anchor.item: weatherPill
                anchor.edges: Edges.Bottom | Edges.Left
                anchor.gravity: Edges.Bottom | Edges.Right
                anchor.margins.bottom: -Theme.popupGap // sit just below the bar
                visible: weatherPill.hovered && root.forecast.length > 0
                implicitWidth: forecastList.implicitWidth + 28
                implicitHeight: forecastList.implicitHeight + 20
                color: "transparent"

                Card {
                    anchors.fill: parent

                    Column {
                        id: forecastList
                        anchors.centerIn: parent
                        spacing: 6

                        // Current conditions ("Now: few clouds, 6°C")
                        Text {
                            text: "Now: " + (root.weather?.desc ?? "") + ", " + (root.weather?.temp ?? "") + "°" + (root.weather?.unit ?? "")
                            color: Theme.textStrong
                            font.pixelSize: Theme.fontBody
                            font.bold: true
                            font.family: Theme.font
                            bottomPadding: 4
                        }

                        Repeater {
                            model: root.forecast

                            Row {
                                required property var modelData
                                required property int index
                                spacing: 12

                                // Day ("Today" for the first row) and date, each in a fixed-width column
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 58
                                    text: index === 0 ? "Today" : modelData.day
                                    color: index === 0 ? Theme.textStrong : Theme.text
                                    font.pixelSize: Theme.fontBody
                                    font.bold: index === 0
                                    font.family: Theme.font
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 60
                                    text: modelData.date
                                    color: index === 0 ? Theme.textStrong : Theme.textMuted
                                    font.pixelSize: Theme.fontBody
                                    font.family: Theme.font
                                }

                                Image {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 18
                                    height: 18
                                    sourceSize: Qt.size(36, 36)
                                    source: Quickshell.iconPath(root.weatherIcon(modelData.icon))
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 170
                                    elide: Text.ElideRight
                                    text: modelData.desc
                                    color: Theme.textMuted
                                    font.pixelSize: Theme.fontBody
                                    font.family: Theme.font
                                }

                                // Min / max, each coloured on the temperature scale
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 44
                                    horizontalAlignment: Text.AlignRight
                                    text: modelData.min + "°"
                                    color: root.tempColor(modelData.min, root.weather?.unit)
                                    font.pixelSize: Theme.fontBody
                                    font.family: Theme.font
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "/"
                                    color: Theme.textFaint
                                    font.pixelSize: Theme.fontBody
                                    font.family: Theme.font
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 44
                                    text: modelData.max + "°"
                                    color: root.tempColor(modelData.max, root.weather?.unit)
                                    font.pixelSize: Theme.fontBody
                                    font.bold: true
                                    font.family: Theme.font
                                }
                            }
                        }
                    }
                }
            }

            // Pomodoro settings (right-click the pomodoro pill)
            PopupWindow {
                id: pomoMenu
                anchor.item: pomoPill
                anchor.edges: Edges.Bottom
                anchor.gravity: Edges.Bottom
                anchor.margins.bottom: -Theme.popupGap // sit just below the bar
                visible: false
                implicitWidth: pomoSettings.implicitWidth + 32
                implicitHeight: pomoSettings.implicitHeight + 28
                color: "transparent"

                // Close when clicking anywhere else
                HyprlandFocusGrab {
                    windows: [pomoMenu]
                    active: pomoMenu.visible
                    onCleared: pomoMenu.visible = false
                }

                Card {
                    anchors.fill: parent

                    Column {
                        id: pomoSettings
                        anchors.centerIn: parent
                        spacing: 10

                        // Status: "Focus · 2 done" + big time
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: root.pomoLabel(root.pomoPhase) + (root.pomoRunning ? "" : root.pomoStarted ? " · paused" : " · ready")
                                  + "   ·   " + root.pomoDone + " done"
                            color: Theme.textMuted
                            font.pixelSize: Theme.fontSmall
                            font.family: Theme.font
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: root.pomoText
                            color: root.pomoPhase === "work" ? Theme.textStrong : Theme.success
                            font.pixelSize: 32
                            font.bold: true
                            font.family: Theme.font
                        }

                        // Duration steppers
                        Repeater {
                            model: [
                                { key: "work",  label: "Focus", value: root.pomoWork,  unit: "min", step: 1 },
                                { key: "break", label: "Break", value: root.pomoBreak, unit: "min", step: 1 },
                            ]

                            Row {
                                required property var modelData
                                spacing: 8

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 80
                                    text: modelData.label
                                    color: Theme.text
                                    font.pixelSize: Theme.fontBody
                                    font.family: Theme.font
                                }

                                SmallButton {
                                    text: "−"
                                    onClicked: root.pomoSet(modelData.key, -modelData.step)
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 70
                                    horizontalAlignment: Text.AlignHCenter
                                    text: modelData.value + (modelData.unit ? " " + modelData.unit : "")
                                    color: Theme.textStrong
                                    font.pixelSize: Theme.fontBody
                                    font.family: Theme.font
                                }

                                SmallButton {
                                    text: "+"
                                    onClicked: root.pomoSet(modelData.key, modelData.step)
                                }
                            }
                        }

                        // Actions
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 8
                            topPadding: 4

                            Repeater {
                                model: [
                                    { label: root.pomoRunning ? "Pause" : "Start", act: () => root.pomoToggle() },
                                    { label: "Skip",  act: () => root.pomoNext(false) },
                                    { label: "Reset", act: () => root.pomoReset() },
                                ]

                                SmallButton {
                                    required property var modelData
                                    round: true
                                    implicitWidth: 84
                                    implicitHeight: 30
                                    text: modelData.label
                                    onClicked: modelData.act()
                                }
                            }
                        }
                    }
                }
            }

            // Output picker (opened by clicking the volume icon)
            PopupWindow {
                id: sinkPicker
                anchor.item: volIconImg
                anchor.edges: Edges.Bottom | Edges.Right
                anchor.gravity: Edges.Bottom | Edges.Left
                anchor.margins.bottom: -Theme.popupGap // sit just below the bar
                visible: false
                implicitWidth: sinkList.implicitWidth + 32
                implicitHeight: sinkList.implicitHeight + 28
                color: "transparent"

                // Close when clicking anywhere else
                HyprlandFocusGrab {
                    windows: [sinkPicker]
                    active: sinkPicker.visible
                    onCleared: sinkPicker.visible = false
                }

                Card {
                    anchors.fill: parent

                    Column {
                        id: sinkList
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            text: "Audio output"
                            color: Theme.textStrong
                            font.pixelSize: Theme.fontLarge
                            font.bold: true
                            font.family: Theme.font
                            bottomPadding: 4
                        }

                        Repeater {
                            model: root.sinks

                            // One card per output; the current one has an accent border and a check mark
                            Rectangle {
                                required property var modelData
                                readonly property bool current: modelData === root.sink

                                width: Math.max(sinkRow.implicitWidth + 24, 340)
                                height: 44
                                radius: Theme.radiusSmall
                                color: sinkHover.containsMouse ? Theme.surfaceHover : Theme.surfaceSunken
                                border.width: 1
                                border.color: current ? Theme.accent : Theme.border

                                Row {
                                    id: sinkRow
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.leftMargin: 12
                                    spacing: 12

                                    Image {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 22
                                        height: 22
                                        sourceSize: Qt.size(44, 44)
                                        source: Quickshell.iconPath(root.isHeadset(modelData) ? "audio-headset" : "audio-speakers")
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.sinkLabel(modelData)
                                        color: current ? Theme.textStrong : Theme.text
                                        font.pixelSize: Theme.fontBody
                                        font.bold: current
                                        font.family: Theme.font
                                    }
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.right: parent.right
                                    anchors.rightMargin: 14
                                    visible: current
                                    text: "✓"
                                    color: Theme.accent
                                    font.pixelSize: Theme.fontLarge
                                    font.bold: true
                                }

                                MouseArea {
                                    id: sinkHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Pipewire.preferredDefaultAudioSink = modelData;
                                        sinkPicker.visible = false;
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Bluetooth hover info
            PopupWindow {
                anchor.item: btPill
                anchor.edges: Edges.Bottom | Edges.Right
                anchor.gravity: Edges.Bottom | Edges.Left
                anchor.margins.bottom: -Theme.popupGap // sit just below the bar
                visible: btPill.hovered && !btPicker.visible
                implicitWidth: btInfo.implicitWidth + 32
                implicitHeight: btInfo.implicitHeight + 28
                color: "transparent"

                Card {
                    anchors.fill: parent

                    Column {
                        id: btInfo
                        anchors.centerIn: parent
                        spacing: 4

                        Text {
                            text: !root.btAdapter ? "No Bluetooth adapter"
                                : !root.btOn ? "Bluetooth off"
                                : root.btConnected.length === 0 ? "Bluetooth on, nothing connected"
                                : "Connected"
                            color: Theme.textStrong
                            font.pixelSize: Theme.fontBody
                            font.bold: true
                            font.family: Theme.font
                        }

                        Repeater {
                            model: root.btConnected

                            Text {
                                required property var modelData
                                text: modelData.name + (modelData.batteryAvailable ? "  " + Math.round(modelData.battery * 100) + "%" : "")
                                color: Theme.text
                                font.pixelSize: Theme.fontBody
                                font.family: Theme.font
                            }
                        }

                        Text {
                            text: "Click: headset · Right-click: devices · Middle-click: power"
                            color: Theme.textMuted
                            font.pixelSize: Theme.fontSmall
                            font.family: Theme.font
                        }
                    }
                }
            }

            // Bluetooth device picker (right-click the Bluetooth pill)
            PopupWindow {
                id: btPicker
                anchor.item: btPill
                anchor.edges: Edges.Bottom | Edges.Right
                anchor.gravity: Edges.Bottom | Edges.Left
                anchor.margins.bottom: -Theme.popupGap // sit just below the bar
                visible: false
                implicitWidth: btList.implicitWidth + 32
                implicitHeight: btList.implicitHeight + 28
                color: "transparent"

                // Close when clicking anywhere else
                HyprlandFocusGrab {
                    windows: [btPicker]
                    active: btPicker.visible
                    onCleared: btPicker.visible = false
                }

                Card {
                    anchors.fill: parent

                    Column {
                        id: btList
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            text: "Bluetooth"
                            color: Theme.textStrong
                            font.pixelSize: Theme.fontLarge
                            font.bold: true
                            font.family: Theme.font
                            bottomPadding: 4
                        }

                        Text {
                            visible: root.btDevices.length === 0
                            text: "No paired devices"
                            color: Theme.textMuted
                            font.pixelSize: Theme.fontBody
                            font.family: Theme.font
                        }

                        Repeater {
                            model: root.btDevices

                            // One card per paired device; connected ones have an accent border and a check mark
                            Rectangle {
                                required property var modelData

                                width: Math.max(btRow.implicitWidth + 60, 340)
                                height: 44
                                radius: Theme.radiusSmall
                                color: btHover.containsMouse ? Theme.surfaceHover : Theme.surfaceSunken
                                border.width: 1
                                border.color: modelData.connected ? Theme.accent : Theme.border

                                Row {
                                    id: btRow
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.leftMargin: 12
                                    spacing: 12

                                    Image {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 22
                                        height: 22
                                        sourceSize: Qt.size(44, 44)
                                        source: Quickshell.iconPath(modelData.connected ? "bluetooth-active" : "bluetooth")
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.name
                                        color: modelData.connected ? Theme.textStrong : Theme.text
                                        font.pixelSize: Theme.fontBody
                                        font.bold: modelData.connected
                                        font.family: Theme.font
                                    }
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.right: parent.right
                                    anchors.rightMargin: 14
                                    visible: modelData.connected
                                    text: "✓"
                                    color: Theme.accent
                                    font.pixelSize: Theme.fontLarge
                                    font.bold: true
                                }

                                MouseArea {
                                    id: btHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.btToggle(modelData);
                                        btPicker.visible = false;
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Hover popup with network details
            PopupWindow {
                anchor.item: netPill
                anchor.edges: Edges.Bottom | Edges.Right
                anchor.gravity: Edges.Bottom | Edges.Left
                anchor.margins.bottom: -Theme.popupGap // sit just below the bar
                visible: netPill.hovered
                implicitWidth: netInfo.implicitWidth + 32
                implicitHeight: netInfo.implicitHeight + 28
                color: "transparent"

                Card {
                    anchors.fill: parent

                    Column {
                        id: netInfo
                        anchors.centerIn: parent
                        spacing: 6

                        // Title: icon + connection type
                        Row {
                            spacing: 10
                            bottomPadding: 4

                            Image {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 20
                                height: 20
                                sourceSize: Qt.size(40, 40)
                                source: Quickshell.iconPath(root.netIcon)
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.net.type === "none" ? "Not connected"
                                    : root.net.type === "wifi" ? "Wi-Fi" : "Ethernet"
                                color: Theme.textStrong
                                font.pixelSize: Theme.fontLarge
                                font.bold: true
                                font.family: Theme.font
                            }
                        }

                        // Label / value rows
                        Repeater {
                            model: {
                                const n = root.net;
                                if (n.type === "none") return [];
                                const rows = [];
                                if (n.type === "wifi") {
                                    rows.push(["Network", n.ssid || "?"]);
                                    if (n.signal) rows.push(["Signal", n.signal + "%"]);
                                } else if (n.speed && n.speed > 0) {
                                    rows.push(["Link speed", n.speed + " Mb/s"]);
                                }
                                rows.push(["Interface", n.iface || "—"]);
                                rows.push(["Local IP", (n.ip || "—").split("/")[0]]);
                                rows.push(["Gateway", n.gateway || "—"]);
                                return rows;
                            }

                            Row {
                                required property var modelData
                                Text {
                                    width: 110
                                    text: modelData[0]
                                    color: Theme.textMuted
                                    font.pixelSize: Theme.fontBody
                                    font.family: Theme.font
                                }
                                Text {
                                    width: 190
                                    text: modelData[1]
                                    color: Theme.text
                                    font.pixelSize: Theme.fontBody
                                    font.family: Theme.font
                                }
                            }
                        }

                        Rectangle {
                            visible: root.net.type !== "none"
                            width: 300
                            height: 1
                            color: Theme.border
                        }

                        // Traffic: current rate + total since boot
                        Repeater {
                            model: root.net.type === "none" ? [] : [
                                { arrow: "↓", label: "Download", rate: root.rxRate, total: root.net.rx, color: Theme.success },
                                { arrow: "↑", label: "Upload",   rate: root.txRate, total: root.net.tx, color: Theme.accent },
                            ]

                            Row {
                                required property var modelData
                                Text {
                                    width: 110
                                    text: modelData.arrow + " " + modelData.label
                                    color: modelData.color
                                    font.pixelSize: Theme.fontBody
                                    font.family: Theme.font
                                }
                                Text {
                                    width: 100
                                    text: root.formatBytes(modelData.rate) + "/s"
                                    color: Theme.textStrong
                                    font.pixelSize: Theme.fontBody
                                    font.family: Theme.font
                                }
                                Text {
                                    width: 90
                                    horizontalAlignment: Text.AlignRight
                                    text: root.formatBytes(modelData.total)
                                    color: Theme.textDim
                                    font.pixelSize: Theme.fontSmall
                                    font.family: Theme.font
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
