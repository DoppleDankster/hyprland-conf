// Clipboard history picker — run with: quickshell -c clipboard
// Lists cliphist entries (newest first). Type to filter, Up/Down to select,
// Enter or click to copy it back to the clipboard, Esc / click outside to close.
// "Clear" (click twice) wipes the whole history.
// Colours and sizes come from the shared theme (common/Theme.qml).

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
        WlrLayershell.namespace: "clipboard"

        color: Theme.scrim // dimmed backdrop

        // Raw cliphist lines: "<id>\t<preview>"
        property var entries: []

        readonly property var filtered: {
            const q = search.text.trim().toLowerCase();
            return q === "" ? entries : entries.filter(e => e.toLowerCase().includes(q));
        }

        function preview(line) {
            const tab = line.indexOf("\t");
            return tab < 0 ? line : line.slice(tab + 1);
        }

        // Decode the selected entry and put it back on the clipboard
        function pick(line) {
            if (!line) return;
            Quickshell.execDetached(["bash", "-c", "printf '%s' \"$1\" | cliphist decode | wl-copy", "_", line]);
            Qt.quit();
        }

        // Wipe the whole history. First click arms it, a second click within 3 s confirms.
        property bool confirmClear: false

        Timer {
            id: disarm
            interval: 3000
            onTriggered: win.confirmClear = false
        }

        function clearHistory() {
            if (!confirmClear) {
                confirmClear = true;
                disarm.restart();
                return;
            }
            Quickshell.execDetached(["cliphist", "wipe"]);
            entries = [];
            confirmClear = false;
            search.forceActiveFocus();
        }

        Process {
            running: true
            command: ["cliphist", "list"]
            stdout: StdioCollector {
                onStreamFinished: win.entries = text.split("\n").filter(l => l !== "")
            }
        }

        // Click on the backdrop = close
        MouseArea {
            anchors.fill: parent
            onClicked: Qt.quit()
        }

        Rectangle {
            anchors.centerIn: parent
            width: 800
            height: 520
            radius: Theme.radius
            color: Theme.surface
            border.width: 1
            border.color: Theme.border

            // Swallow clicks inside the box so they don't close the picker
            MouseArea { anchors.fill: parent }

            // Search field
            Rectangle {
                id: searchBox
                anchors { top: parent.top; left: parent.left; right: clearButton.left; margins: 14; rightMargin: 8 }
                height: 42
                radius: height / 2
                color: Theme.surfaceSunken
                border.width: 1
                border.color: search.activeFocus ? Theme.borderStrong : Theme.border
            }

            SmallButton {
                id: clearButton
                anchors { verticalCenter: searchBox.verticalCenter; right: parent.right; rightMargin: 14 }
                round: true
                implicitHeight: 42
                text: win.confirmClear ? "Click again to clear" : "Clear"
                border.color: win.confirmClear ? Theme.danger : Theme.border
                visible: win.entries.length > 0 || win.confirmClear
                onClicked: win.clearHistory()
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
                    text: "Search clipboard history…"
                    color: Theme.textDim
                    font: search.font
                    visible: search.text === ""
                }

                onTextChanged: list.currentIndex = 0
                Keys.onEscapePressed: Qt.quit()
                Keys.onReturnPressed: win.pick(win.filtered[list.currentIndex])
                Keys.onEnterPressed: win.pick(win.filtered[list.currentIndex])
                Keys.onUpPressed: list.decrementCurrentIndex()
                Keys.onDownPressed: list.incrementCurrentIndex()
            }

            ListView {
                id: list
                anchors { top: searchBox.bottom; left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14; topMargin: 10 }
                clip: true
                spacing: 2
                model: win.filtered
                highlightMoveDuration: 0

                delegate: Rectangle {
                    required property var modelData

                    width: ListView.view.width
                    height: 34
                    radius: Theme.radiusSmall
                    color: ListView.isCurrentItem ? Theme.surfaceSelected : (hover.containsMouse ? Theme.surfaceHover : "transparent")

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        text: win.preview(modelData)
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        textFormat: Text.PlainText
                        color: ListView.isCurrentItem ? Theme.textStrong : Theme.text
                        font.pixelSize: Theme.fontBar
                        font.family: Theme.font
                    }

                    MouseArea {
                        id: hover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.pick(modelData)
                    }
                }
            }
        }
    }
}
