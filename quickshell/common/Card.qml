// Rounded panel used as the background of popups and menus: Card { anchors.fill: parent; … }
import QtQuick
import "."

Rectangle {
    radius: Theme.radius
    color: Theme.surface
    border.width: 1
    border.color: Theme.border
}
