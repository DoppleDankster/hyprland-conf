// A rounded "pill" container (bar widgets). Colours come from Theme.
// Children are laid out in a horizontal row, centred, with padding on both sides.
//   Pill { Image {…}  Text {…} }
import QtQuick
import "."

Rectangle {
    id: pill

    default property alias content: row.data
    property alias spacing: row.spacing
    property int padding: 12
    // True while the mouse is anywhere over the pill (clicks still reach the children)
    readonly property alias hovered: hoverArea.containsMouse

    implicitWidth: row.implicitWidth + 2 * padding
    implicitHeight: Theme.pillHeight
    radius: height / 2
    color: Theme.surface
    border.width: 1
    border.color: Theme.border

    MouseArea {
        id: hoverArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 8
    }
}
