// Small rounded button: SmallButton { text: "+"; onClicked: … }
import QtQuick
import "."

Rectangle {
    id: btn
    property alias text: label.text
    property bool round: false          // true = fully rounded ends (pill-shaped)
    signal clicked()

    implicitWidth: Math.max(28, label.implicitWidth + 24)
    implicitHeight: 28
    radius: round ? height / 2 : Theme.radiusSmall
    color: area.pressed ? Theme.surfaceSelected : area.containsMouse ? Theme.surfaceHover : Theme.surfaceSunken
    border.width: 1
    border.color: area.containsMouse ? Theme.accent : Theme.border

    Text {
        id: label
        anchors.centerIn: parent
        color: Theme.text
        font.pixelSize: Theme.fontBody
        font.family: Theme.font
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: btn.clicked()
    }
}
