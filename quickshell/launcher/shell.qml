//@ pragma IconTheme Papirus-Dark
// App launcher — run with: quickshell -c launcher
// Type to filter, Up/Down to select, Enter to launch, Esc (or click outside) to close.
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
        WlrLayershell.namespace: "launcher"

        color: Theme.scrim // dimmed backdrop

        // GUI apps matching the query (name, generic name, keywords), sorted by name.
        // Terminal=true entries (htop, nvim, ranger…) are skipped: they're TUI programs.
        readonly property var apps: {
            const q = search.text.trim().toLowerCase();
            return DesktopEntries.applications.values
                .filter(a => !a.noDisplay && !a.runInTerminal)
                .filter(a => q === ""
                    || a.name.toLowerCase().includes(q)
                    || (a.genericName ?? "").toLowerCase().includes(q)
                    || (a.keywords ?? []).some(k => k.toLowerCase().includes(q)))
                .sort((a, b) => a.name.localeCompare(b.name));
        }

        function launch(app) {
            if (!app) return;
            app.execute();
            Qt.quit();
        }

        // Click on the backdrop = close
        MouseArea {
            anchors.fill: parent
            onClicked: Qt.quit()
        }

        Rectangle {
            id: box
            anchors.centerIn: parent
            width: 600
            height: 420
            radius: Theme.radius
            color: Theme.surface
            border.width: 1
            border.color: Theme.border

            // Swallow clicks inside the box so they don't close the launcher
            MouseArea { anchors.fill: parent }

            // Search field
            Rectangle {
                id: searchBox
                anchors { top: parent.top; left: parent.left; right: parent.right; margins: 14 }
                height: 42
                radius: height / 2
                color: Theme.surfaceSunken
                border.width: 1
                border.color: search.activeFocus ? Theme.borderStrong : Theme.border
            }

            TextInput {
                id: search
                anchors { fill: searchBox; leftMargin: 18; rightMargin: 18 }
                focus: true
                color: Theme.textStrong
                font.pixelSize: Theme.fontTitle
                font.family: Theme.font
                selectionColor: Theme.surfaceSelected
                clip: true
                verticalAlignment: TextInput.AlignVCenter

                Text {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    text: "Search apps…"
                    color: Theme.textDim
                    font: search.font
                    visible: search.text === ""
                }

                onTextChanged: list.currentIndex = 0
                Keys.onEscapePressed: Qt.quit()
                Keys.onReturnPressed: win.launch(win.apps[list.currentIndex])
                Keys.onEnterPressed: win.launch(win.apps[list.currentIndex])
                Keys.onUpPressed: list.decrementCurrentIndex()
                Keys.onDownPressed: list.incrementCurrentIndex()
            }

            ListView {
                id: list
                anchors { top: searchBox.bottom; left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14; topMargin: 10 }
                clip: true
                spacing: 2
                model: win.apps
                highlightMoveDuration: 0

                delegate: Rectangle {
                    required property var modelData
                    required property int index

                    width: ListView.view.width
                    height: 34
                    radius: Theme.radiusSmall
                    color: ListView.isCurrentItem ? Theme.surfaceSelected : (hover.containsMouse ? Theme.surfaceHover : "transparent")

                    Image {
                        id: icon
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        width: 24
                        height: 24
                        sourceSize: Qt.size(48, 48) // crisp at 150% scale
                        source: Quickshell.iconPath(modelData.icon, "application-x-executable")
                        asynchronous: true
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: icon.right
                        anchors.leftMargin: 10
                        text: modelData.name
                        color: ListView.isCurrentItem ? Theme.textStrong : Theme.text
                        font.pixelSize: Theme.fontLarge
                        font.family: Theme.font
                    }

                    MouseArea {
                        id: hover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.launch(modelData)
                    }
                }
            }
        }
    }
}
