//@ pragma IconTheme Papirus-Dark
// Power menu — run with: quickshell -c powermenu
// Click an option, or press Esc / click outside to cancel.
// Colours and sizes come from the shared theme (common/Theme.qml).

import QtQuick
import Quickshell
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
        WlrLayershell.namespace: "powermenu"

        color: Theme.scrim // dimmed backdrop

        readonly property var actions: [
            { label: "Logout",   icon: "system-log-out",  cmd: ["hyprctl", "dispatch", "hl.dsp.exit()"] },
            { label: "Reboot",   icon: "system-reboot",   cmd: ["systemctl", "reboot"] },
            { label: "Shutdown", icon: "system-shutdown", cmd: ["systemctl", "poweroff"] },
            { label: "Cancel",   icon: "",                cmd: null },
        ]

        function run(cmd) {
            if (cmd) Quickshell.execDetached(cmd);
            Qt.quit();
        }

        // Click on the backdrop = cancel
        MouseArea {
            anchors.fill: parent
            onClicked: Qt.quit()
        }

        Item {
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: Qt.quit()
        }

        Row {
            anchors.centerIn: parent
            spacing: 24

            Repeater {
                model: win.actions

                Rectangle {
                    required property var modelData

                    width: 160
                    height: 160
                    radius: Theme.radius
                    color: area.containsMouse ? Theme.surfaceSelected : Theme.surface
                    border.width: 1
                    border.color: area.containsMouse ? Theme.accent : Theme.border

                    Column {
                        anchors.centerIn: parent
                        spacing: 14

                        // Icon (Cancel has none: a large × instead)
                        Item {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 56
                            height: 56

                            Image {
                                anchors.fill: parent
                                visible: modelData.icon !== ""
                                sourceSize: Qt.size(112, 112)
                                source: modelData.icon !== "" ? Quickshell.iconPath(modelData.icon) : ""
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: modelData.icon === ""
                                text: "✕"
                                color: Theme.textMuted
                                font.pixelSize: 40
                            }
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData.label
                            color: area.containsMouse ? Theme.textStrong : Theme.text
                            font.pixelSize: Theme.fontTitle
                            font.family: Theme.font
                        }
                    }

                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.run(modelData.cmd)
                    }
                }
            }
        }
    }
}
