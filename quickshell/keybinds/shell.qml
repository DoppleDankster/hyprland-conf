// Shortcut list — run with: quickshell -c keybinds   (MOD+SHIFT+H)
// Reads the live binds from `hyprctl binds -j`, so it always matches hyprland.lua.
// Descriptions are "Category: text"; binds whose text differs only by a {word} are merged into one line.
// Esc, MOD+SHIFT+H again, or a click anywhere closes it.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "common"

ShellRoot {
    PanelWindow {
        id: win

        // Open on the monitor that currently has focus
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]

        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        WlrLayershell.namespace: "keybinds"
        color: Theme.scrim

        // Display order of the categories (anything else goes at the end)
        readonly property var order: ["Apps", "Windows", "Resize mode", "Workspaces", "Monitors", "Media", "System"]

        // [{name, items: [{text, keys}]}]
        property var sections: []

        // ---- Turning binds into readable lines ----
        function modNames(mask) {
            const names = [];
            if (mask & 64) names.push("Super");
            if (mask & 4) names.push("Ctrl");
            if (mask & 8) names.push("Alt");
            if (mask & 1) names.push("Shift");
            return names;
        }

        function keyName(key) {
            const map = {
                "Return": "Enter", "SPACE": "Space", "TAB": "Tab", "Escape": "Esc",
                "mouse:272": "Left drag", "mouse:273": "Right drag",
                "XF86AudioPlay": "Play", "XF86AudioPause": "Pause",
                "XF86AudioNext": "Next", "XF86AudioPrev": "Prev",
                "XF86AudioRaiseVolume": "Vol+", "XF86AudioLowerVolume": "Vol−",
                "XF86AudioMute": "Mute", "XF86AudioMicMute": "Mic mute",
            };
            return map[key] ?? key;
        }

        // Several keys for one line: "1 … 0" for long runs, otherwise "H / J / K / L"
        function joinKeys(keys) {
            const unique = [...new Set(keys)];
            return unique.length > 4 ? unique[0] + " … " + unique[unique.length - 1] : unique.join(" / ");
        }

        function build(binds) {
            const groups = {}; // "category|template" -> {category, template, variants, mods, keys}
            const seen = [];
            for (const b of binds) {
                const d = b.description ?? "";
                const sep = d.indexOf(": ");
                if (sep < 0) continue;
                const category = d.slice(0, sep);
                const text = d.slice(sep + 2);
                const m = text.match(/\{([^}]*)\}/);
                const template = m ? text.replace(m[0], "{}") : text;
                const id = category + "|" + template + "|" + b.modmask;
                if (!groups[id]) {
                    groups[id] = { category, template, variants: [], mods: modNames(b.modmask), keys: [] };
                    seen.push(id);
                }
                const g = groups[id];
                if (m && !g.variants.includes(m[1])) g.variants.push(m[1]);
                g.keys.push(keyName(b.key));
            }

            const byCat = {};
            for (const id of seen) {
                const g = groups[id];
                let text = g.template;
                if (g.variants.length > 0) {
                    const v = g.variants.length > 4 ? g.variants[0] + "–" + g.variants[g.variants.length - 1]
                                                    : g.variants.join(" / ");
                    text = text.replace("{}", v);
                }
                if (!byCat[g.category]) byCat[g.category] = [];
                byCat[g.category].push({ text: text, keys: [...g.mods, joinKeys(g.keys)] });
            }

            const cats = Object.keys(byCat).sort((a, b) => {
                const ia = order.indexOf(a), ib = order.indexOf(b);
                return (ia < 0 ? 99 : ia) - (ib < 0 ? 99 : ib);
            });
            sections = cats.map(c => ({ name: c, items: byCat[c] }));
        }

        Process {
            running: true
            command: ["hyprctl", "binds", "-j"]
            stdout: StdioCollector {
                onStreamFinished: { try { win.build(JSON.parse(text)); } catch (e) { console.warn(e); } }
            }
        }

        // ---- UI ----
        MouseArea {
            anchors.fill: parent
            onClicked: Qt.quit()
        }

        Item {
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: Qt.quit()
        }

        Card {
            anchors.centerIn: parent
            width: content.implicitWidth + 56
            height: content.implicitHeight + 48

            Column {
                id: content
                anchors.centerIn: parent
                spacing: 18

                Text {
                    text: "Keyboard shortcuts"
                    color: Theme.textStrong
                    font.pixelSize: Theme.fontTitle + 4
                    font.bold: true
                    font.family: Theme.font
                }

                // Categories laid out in columns, wrapping to the next row when the screen is full
                Flow {
                    width: Math.min(win.width - 160, 3 * 520 + 2 * 36)
                    spacing: 36

                    Repeater {
                        model: win.sections

                        Column {
                            required property var modelData
                            width: 520
                            spacing: 6

                            Text {
                                text: modelData.name
                                color: Theme.accent
                                font.pixelSize: Theme.fontLarge
                                font.bold: true
                                font.family: Theme.font
                                bottomPadding: 2
                            }

                            Repeater {
                                model: modelData.items

                                // One line: description on the left, key chips on the right
                                Item {
                                    required property var modelData
                                    width: 520
                                    height: 28

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - keyRow.width - 12
                                        elide: Text.ElideRight
                                        text: modelData.text
                                        color: Theme.text
                                        font.pixelSize: Theme.fontBody
                                        font.family: Theme.font
                                    }

                                    Row {
                                        id: keyRow
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 4

                                        Repeater {
                                            model: modelData.keys

                                            Rectangle {
                                                required property string modelData
                                                width: keyText.implicitWidth + 14
                                                height: 22
                                                radius: 6
                                                color: Theme.surfaceSunken
                                                border.width: 1
                                                border.color: Theme.borderStrong

                                                Text {
                                                    id: keyText
                                                    anchors.centerIn: parent
                                                    text: modelData
                                                    color: Theme.textStrong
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

                Text {
                    text: "Esc or Super+Shift+H to close"
                    color: Theme.textDim
                    font.pixelSize: Theme.fontSmall
                    font.family: Theme.font
                }
            }
        }
    }
}
