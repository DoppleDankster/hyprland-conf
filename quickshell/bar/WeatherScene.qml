// Animated weather background for the weather pill (use it as the Pill's backdrop).
// `code` is OpenWeather's condition code ("01d", "10n"…). Only the layers the
// condition needs are created: sun, stars, clouds, rain, snow, fog, lightning.
// Effects stay faint so the text on top remains readable.
//
// Motion is computed from a clock (`t`, seconds) advanced by a Timer at a low frame
// rate instead of per-frame QML animations: an animation makes the whole bar redraw at
// 60 fps (~10% of a CPU core for two bars), this costs a fraction of that.
import QtQuick

Item {
    id: scene

    property string code: ""

    readonly property bool night: code.endsWith("n")
    readonly property string kind: {
        switch (code.slice(0, 2)) {
        case "01": return night ? "stars" : "sun";
        case "02": return night ? "cloudyNight" : "partly";
        case "03": case "04": return "clouds";
        case "09": case "10": return "rain";
        case "11": return "storm";
        case "13": return "snow";
        case "50": return "fog";
        }
        return "";
    }
    // Colour that sums up the weather (the pill border uses it)
    readonly property color tint: ({
        sun: "#ffb347", stars: "#8fa3ff", cloudyNight: "#8f9bd0", partly: "#e8b46a",
        clouds: "#9aa8b8", rain: "#6fa8dc", storm: "#a58be8", snow: "#d4e9ff", fog: "#a8a8a8",
    })[kind] ?? "#333333"

    function has(...kinds) { return kinds.indexOf(kind) >= 0; }
    function withAlpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a); }
    // 0..1 position in a cycle of `period` seconds, shifted by `phase` (0..1)
    function cycle(period, phase) { return ((t / period + phase) % 1 + 1) % 1; }
    // -1..1 sine wave of `period` seconds
    function wave(period, phase) { return Math.sin(2 * Math.PI * (t / period + phase)); }

    // ---- Clock: falling things need ~30 fps to look smooth, drifting things don't ----
    readonly property int fps: has("rain", "storm", "snow") ? 30 : 10
    readonly property real t0: Date.now()
    property real t: 0
    Timer {
        interval: Math.round(1000 / scene.fps)
        running: scene.visible && scene.kind !== ""
        repeat: true
        onTriggered: scene.t = (Date.now() - scene.t0) / 1000
    }

    // ---- Sky tint: horizontal gradient behind everything ----
    Rectangle {
        anchors.fill: parent
        visible: scene.kind !== ""
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: scene.withAlpha(scene.tint, scene.has("storm") ? 0.40 : 0.30) }
            GradientStop { position: 1.0; color: scene.withAlpha(scene.tint, 0.06) }
        }
    }

    // ---- Sun: soft pulsing glow with slowly turning rays, on the left ----
    Loader {
        anchors.fill: parent
        active: scene.has("sun", "partly")
        sourceComponent: Item {
            id: sun
            readonly property real cx: 14
            readonly property real cy: height / 2

            Item {
                x: sun.cx; y: sun.cy
                rotation: scene.t * 9 // one turn every 40 s
                Repeater {
                    model: 6
                    Rectangle {
                        required property int index
                        x: -width / 2; y: -height / 2
                        width: 1.5; height: 44
                        rotation: index * 30
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 0.5; color: Qt.rgba(1, 0.82, 0.45, 0.35) }
                            GradientStop { position: 1.0; color: "transparent" }
                        }
                    }
                }
            }

            Repeater {
                model: [{ r: 22, a: 0.10 }, { r: 14, a: 0.20 }, { r: 8, a: 0.45 }]
                Rectangle {
                    required property var modelData
                    x: sun.cx - width / 2; y: sun.cy - height / 2
                    width: modelData.r * 2; height: width; radius: width / 2
                    color: Qt.rgba(1, 0.78, 0.35, modelData.a)
                    scale: 1 + 0.1 * scene.wave(5.2, 0)
                }
            }
        }
    }

    // ---- Stars: twinkling dots (clear or cloudy night) ----
    Loader {
        anchors.fill: parent
        active: scene.has("stars", "cloudyNight")
        sourceComponent: Item {
            Repeater {
                model: 14
                Rectangle {
                    readonly property real r1: Math.random()
                    readonly property real r2: Math.random()
                    readonly property real r3: Math.random()
                    x: 4 + r1 * (parent.width - 8)
                    y: 2 + r2 * (parent.height - 4)
                    width: r3 > 0.7 ? 2.5 : 1.5; height: width; radius: width / 2
                    color: "white"
                    opacity: 0.15 + 0.75 * Math.pow(0.5 + 0.5 * scene.wave(2 + r3 * 2.5, r1), 2)
                }
            }
        }
    }

    // ---- Clouds: puffs drifting left to right ----
    Loader {
        anchors.fill: parent
        active: scene.has("partly", "cloudyNight", "clouds", "rain", "storm")
        sourceComponent: Item {
            id: sky
            readonly property real alpha: scene.has("storm") ? 0.16 : scene.has("rain") ? 0.12 : 0.18
            readonly property color shade: scene.has("storm") ? "#8a8fa8" : "#e6ebf2"

            Repeater {
                model: scene.has("partly", "cloudyNight") ? 2 : 4
                Item {
                    id: cloud
                    required property int index
                    readonly property real r: Math.random()
                    width: 30 + r * 14; height: 12
                    x: scene.cycle(22 + r * 14, index / 4 + r * 0.2) * (sky.width + width) - width
                    y: (index % 2 === 0 ? 1 : sky.height * 0.35) + r * 3
                    opacity: sky.alpha

                    Rectangle { x: 0; y: 5; width: cloud.width; height: 7; radius: 3.5; color: sky.shade }
                    Rectangle { x: cloud.width * 0.15; y: 1; width: 11; height: 11; radius: 5.5; color: sky.shade }
                    Rectangle { x: cloud.width * 0.42; y: -2; width: 14; height: 14; radius: 7; color: sky.shade }
                }
            }
        }
    }

    // ---- Rain: slanted streaks ----
    Loader {
        anchors.fill: parent
        active: scene.has("rain", "storm")
        sourceComponent: Item {
            id: rain
            Repeater {
                model: scene.has("storm") ? 22 : 16
                Rectangle {
                    readonly property real r1: Math.random()
                    readonly property real r2: Math.random()
                    x: r1 * rain.width * 1.1
                    y: scene.cycle(0.42 + r2 * 0.32, r1) * (rain.height + 10) - 8
                    width: 1; height: 5 + r2 * 3; radius: 0.5
                    rotation: 15
                    color: Qt.rgba(0.70, 0.84, 1.0, 0.5)
                }
            }
        }
    }

    // ---- Snow: round flakes falling slowly and swaying ----
    Loader {
        anchors.fill: parent
        active: scene.has("snow")
        sourceComponent: Item {
            id: snow
            Repeater {
                model: 16
                Rectangle {
                    readonly property real r1: Math.random()
                    readonly property real r2: Math.random()
                    readonly property real baseX: Math.random() * snow.width
                    x: baseX + 2.5 * scene.wave(2.2 + r1 * 1.8, r2)
                    y: scene.cycle(3.2 + r2 * 2.8, r1) * (snow.height + 6) - 4
                    width: r2 > 0.6 ? 3 : 2; height: width; radius: width / 2
                    color: "white"
                    opacity: 0.55 + r2 * 0.35
                }
            }
        }
    }

    // ---- Fog: soft bands drifting back and forth ----
    Loader {
        anchors.fill: parent
        active: scene.has("fog")
        sourceComponent: Item {
            id: fog
            Repeater {
                model: 3
                Rectangle {
                    required property int index
                    readonly property real r: Math.random()
                    width: fog.width * 0.9; height: 6; radius: 3
                    x: fog.width * (0.05 + 0.3 * scene.wave(14 + r * 8, r))
                    y: 3 + index * (fog.height - 9) / 2
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.22) }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }
            }
        }
    }

    // ---- Lightning: a short double flash at random intervals ----
    Loader {
        anchors.fill: parent
        active: scene.has("storm")
        sourceComponent: Rectangle {
            id: flash
            color: "white"
            opacity: 0

            SequentialAnimation {
                id: strike
                NumberAnimation { target: flash; property: "opacity"; to: 0.45; duration: 50 }
                NumberAnimation { target: flash; property: "opacity"; to: 0.0; duration: 120 }
                PauseAnimation { duration: 80 }
                NumberAnimation { target: flash; property: "opacity"; to: 0.30; duration: 40 }
                NumberAnimation { target: flash; property: "opacity"; to: 0.0; duration: 350 }
            }
            Timer {
                interval: 3000
                running: scene.visible
                repeat: true
                onTriggered: { strike.restart(); interval = 2500 + Math.random() * 5500; }
            }
        }
    }
}
