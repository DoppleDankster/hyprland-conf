// A rounded "pill" container (bar widgets). Colours come from Theme.
// Children are laid out in a horizontal row, centred, with padding on both sides.
//   Pill { Image {…}  Text {…} }
// Optional animated background, drawn under the row and clipped to the rounded shape:
//   Pill { backdrop: [ WeatherScene {…} ]  Image {…} }
import QtQuick
import QtQuick.Effects
import "."

Rectangle {
    id: pill

    default property alias content: row.data
    property alias spacing: row.spacing
    property int padding: 12
    // Items drawn behind the content, inside the border, clipped to the pill's shape
    property alias backdrop: backdropItem.data
    // True while the mouse is anywhere over the pill (clicks still reach the children)
    readonly property alias hovered: hoverArea.containsMouse

    implicitWidth: row.implicitWidth + 2 * padding
    implicitHeight: Theme.pillHeight
    radius: height / 2
    color: Theme.surface
    border.width: 1
    border.color: Theme.border

    // Backdrop, masked to the inside of the border. The mask (and its offscreen layer)
    // only exists when something is in the backdrop, so plain pills cost nothing extra.
    Item {
        id: backdropClip
        anchors.fill: parent
        anchors.margins: pill.border.width
        visible: backdropItem.children.length > 0
        layer.enabled: visible
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: backdropMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }

        Item {
            id: backdropItem
            anchors.fill: parent
        }
    }

    Rectangle {
        id: backdropMask
        anchors.fill: backdropClip
        radius: height / 2
        visible: false
        layer.enabled: backdropClip.visible
    }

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
