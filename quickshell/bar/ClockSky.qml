// Time-of-day sky for the clock pill (use it as the Pill's backdrop): night, dawn,
// day and dusk colours blended by the hour, drifting slowly, with a light sweep
// across the pill each time the minute changes. `accent` and `edge` colour the
// seconds and the pill border.
import QtQuick

Item {
    id: sky

    property date date: new Date()
    // Set to an hour (0-24) to preview the sky at another time of day; -1 = follow `date`
    property real previewHour: -1

    readonly property real hour: previewHour >= 0 ? previewHour
        : date.getHours() + date.getMinutes() / 60

    // [hour, left colour, right colour]; blended linearly between neighbours
    readonly property var keys: [
        [0.0,  "#141a3a", "#2c1f52"],
        [5.0,  "#1b2450", "#3a2b66"],
        [6.5,  "#ff8a5c", "#7a5cff"],   // dawn
        [8.5,  "#2f72c0", "#62b6ee"],   // morning
        [16.5, "#3a7cc4", "#7fbde8"],   // afternoon
        [18.5, "#ff7a59", "#7a3fa8"],   // dusk
        [20.5, "#1b2450", "#3a2b66"],
        [24.0, "#141a3a", "#2c1f52"],
    ]

    function mix(a, b, t) {
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1);
    }
    function at(side) {
        for (let i = 1; i < keys.length; i++) {
            if (hour <= keys[i][0]) {
                const a = keys[i - 1], b = keys[i];
                const t = (hour - a[0]) / (b[0] - a[0]);
                return mix(Qt.color(a[side]), Qt.color(b[side]), t);
            }
        }
        return Qt.color(keys[0][side]);
    }
    readonly property color skyLeft: at(1)
    readonly property color skyRight: at(2)
    readonly property color accent: Qt.hsla(skyRight.hslHue, Math.min(skyRight.hslSaturation, 0.8), 0.75, 1) // always light enough to read
    readonly property color edge: Qt.rgba(skyRight.r, skyRight.g, skyRight.b, 0.75)

    // A gradient twice the pill's width (left -> right -> left colours) slides sideways over
    // 24 s and back: a slow, calm movement. Moving it is cheap; changing the gradient itself
    // or animating every frame makes the whole bar redraw and costs ~10% of a CPU core.
    // Stepped 4 times a second by a Timer, which is invisible at this speed.
    property real drift: 0 // 0..1
    Timer {
        interval: 250
        running: sky.visible
        repeat: true
        onTriggered: sky.drift = 0.5 - 0.5 * Math.cos(2 * Math.PI * Date.now() / 48000)
    }

    Rectangle {
        width: sky.width * 2
        height: sky.height
        x: -sky.width * sky.drift
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Qt.rgba(sky.skyLeft.r, sky.skyLeft.g, sky.skyLeft.b, 0.40) }
            GradientStop { position: 0.5; color: Qt.rgba(sky.skyRight.r, sky.skyRight.g, sky.skyRight.b, 0.40) }
            GradientStop { position: 1.0; color: Qt.rgba(sky.skyLeft.r, sky.skyLeft.g, sky.skyLeft.b, 0.30) }
        }
    }

    // Light sweep when the minute changes
    readonly property int minute: date.getMinutes()
    onMinuteChanged: sweep.restart()

    Rectangle {
        id: sheen
        width: 40
        height: sky.height
        x: -width
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.22) }
            GradientStop { position: 1.0; color: "transparent" }
        }
        NumberAnimation on x {
            id: sweep
            running: false
            from: -sheen.width
            to: sky.width
            duration: 1100
            easing.type: Easing.InOutQuad
        }
    }
}
