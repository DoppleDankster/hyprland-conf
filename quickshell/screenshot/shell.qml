//@ pragma IconTheme Papirus-Dark
// Screenshot picker — run with: quickshell -c screenshot   (Super+Shift+S)
// Pick what to capture, an optional delay, and what happens after; the capture itself is done by
// ~/.config/hypr/bin/screenshot (grim + slurp). Choices are remembered in settings.json (git-ignored).
//
// Keys: R / W / M mode · 0 / 3 / 5 / 1 delay (1 = 10 s) · E editor · S save to file · Enter capture · Esc cancel

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "common"

ShellRoot {
    PanelWindow {
        id: win

        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        WlrLayershell.namespace: "screenshot-picker"
        color: Theme.scrim

        // ---- Choices (saved between runs) ----
        property string mode: "region"   // region | window | output
        property int delay: 0            // seconds
        property bool edit: false        // open satty afterwards
        property bool save: true         // false = clipboard only

        readonly property var modes: [
            { id: "region", label: "Region",  icon: "select-rectangular", key: "R" },
            { id: "window", label: "Window",  icon: "window",             key: "W" },
            { id: "output", label: "Monitor", icon: "video-display",      key: "M" },
        ]
        readonly property var delays: [0, 3, 5, 10]

        FileView {
            id: settings
            path: Quickshell.shellDir + "/settings.json"
            printErrors: false
            onLoaded: {
                try {
                    const c = JSON.parse(text());
                    win.mode = c.mode ?? "region";
                    win.delay = c.delay ?? 0;
                    win.edit = c.edit ?? false;
                    win.save = c.save ?? true;
                } catch (e) {}
            }
        }

        function capture() {
            settings.setText(JSON.stringify({ mode: mode, delay: delay, edit: edit, save: save }));
            const args = [Quickshell.env("HOME") + "/.config/hypr/bin/screenshot", mode];
            if (delay > 0) args.push("--delay", String(delay));
            if (edit) args.push("--edit");
            if (!save) args.push("--clipboard-only");
            Quickshell.execDetached(args);
            Qt.quit();
        }

        // Click outside the card = cancel
        MouseArea {
            anchors.fill: parent
            onClicked: Qt.quit()
        }

        // Keyboard shortcuts
        Item {
            anchors.fill: parent
            focus: true
            Keys.onPressed: event => {
                const k = event.key;
                if (k === Qt.Key_Escape) Qt.quit();
                else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) win.capture();
                else if (k === Qt.Key_R) win.mode = "region";
                else if (k === Qt.Key_W) win.mode = "window";
                else if (k === Qt.Key_M) win.mode = "output";
                else if (k === Qt.Key_0) win.delay = 0;
                else if (k === Qt.Key_3) win.delay = 3;
                else if (k === Qt.Key_5) win.delay = 5;
                else if (k === Qt.Key_1) win.delay = 10;
                else if (k === Qt.Key_E) win.edit = !win.edit;
                else if (k === Qt.Key_S) win.save = !win.save;
                else return;
                event.accepted = true;
            }
        }

        // Selectable chip used for delay and options
        component Chip: Rectangle {
            id: chip
            property string text
            property bool selected: false
            signal clicked()
            implicitWidth: Math.max(64, chipText.implicitWidth + 28)
            implicitHeight: 34
            radius: height / 2
            color: selected ? Theme.surfaceSelected : chipArea.containsMouse ? Theme.surfaceHover : Theme.surfaceSunken
            border.width: 1
            border.color: selected ? Theme.accent : Theme.border

            Text {
                id: chipText
                anchors.centerIn: parent
                text: chip.text
                color: chip.selected ? Theme.textStrong : Theme.text
                font.pixelSize: Theme.fontBody
                font.family: Theme.font
            }

            MouseArea {
                id: chipArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: chip.clicked()
            }
        }

        Card {
            anchors.centerIn: parent
            width: content.implicitWidth + 56
            height: content.implicitHeight + 48

            // Swallow clicks inside the card
            MouseArea { anchors.fill: parent }

            Column {
                id: content
                anchors.centerIn: parent
                width: 3 * 164 + 2 * 12
                spacing: 18

                Text {
                    text: "Screenshot"
                    color: Theme.textStrong
                    font.pixelSize: Theme.fontTitle + 4
                    font.bold: true
                    font.family: Theme.font
                }

                // Mode: three big buttons
                Row {
                    spacing: 12

                    Repeater {
                        model: win.modes

                        Rectangle {
                            required property var modelData
                            readonly property bool selected: win.mode === modelData.id
                            width: 164
                            height: 110
                            radius: Theme.radius
                            color: selected ? Theme.surfaceSelected : modeArea.containsMouse ? Theme.surfaceHover : Theme.surfaceSunken
                            border.width: 1
                            border.color: selected ? Theme.accent : Theme.border

                            Column {
                                anchors.centerIn: parent
                                spacing: 10

                                Image {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 36
                                    height: 36
                                    sourceSize: Qt.size(72, 72)
                                    source: Quickshell.iconPath(modelData.icon, "image-x-generic")
                                    opacity: selected ? 1 : 0.7
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: modelData.label
                                    color: selected ? Theme.textStrong : Theme.text
                                    font.pixelSize: Theme.fontLarge
                                    font.bold: selected
                                    font.family: Theme.font
                                }
                            }

                            // Shortcut hint in the corner
                            Text {
                                anchors { top: parent.top; right: parent.right; margins: 8 }
                                text: modelData.key
                                color: Theme.textDim
                                font.pixelSize: Theme.fontSmall
                                font.family: Theme.font
                            }

                            MouseArea {
                                id: modeArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.mode = modelData.id
                                onDoubleClicked: { win.mode = modelData.id; win.capture(); }
                            }
                        }
                    }
                }

                // Delay
                Row {
                    spacing: 8

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 90
                        text: "Delay"
                        color: Theme.textMuted
                        font.pixelSize: Theme.fontBody
                        font.family: Theme.font
                    }

                    Repeater {
                        model: win.delays

                        Chip {
                            required property int modelData
                            text: modelData === 0 ? "Off" : modelData + " s"
                            selected: win.delay === modelData
                            onClicked: win.delay = modelData
                        }
                    }
                }

                // After capture
                Row {
                    spacing: 8

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 90
                        text: "Then"
                        color: Theme.textMuted
                        font.pixelSize: Theme.fontBody
                        font.family: Theme.font
                    }

                    Chip {
                        text: (win.edit ? "✓ " : "") + "Open editor"
                        selected: win.edit
                        onClicked: win.edit = !win.edit
                    }

                    Chip {
                        text: (win.save ? "✓ " : "") + "Save to file"
                        selected: win.save
                        onClicked: win.save = !win.save
                    }
                }

                // Capture
                Rectangle {
                    width: parent.width
                    height: 46
                    radius: height / 2
                    color: captureArea.containsMouse ? Qt.lighter(Theme.accent, 1.1) : Theme.accent

                    Text {
                        anchors.centerIn: parent
                        text: win.delay > 0 ? "Capture in " + win.delay + " s" : "Capture"
                        color: Theme.bg
                        font.pixelSize: Theme.fontLarge
                        font.bold: true
                        font.family: Theme.font
                    }

                    MouseArea {
                        id: captureArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.capture()
                    }
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: "R W M mode · 0 3 5 1 delay · E editor · S save\nEnter capture · Esc cancel"
                    color: Theme.textDim
                    font.pixelSize: Theme.fontSmall
                    font.family: Theme.font
                }
            }
        }
    }
}
