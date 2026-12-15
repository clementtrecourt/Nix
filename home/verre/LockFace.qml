import QtQuick
import QtQuick.Effects
import Quickshell

// What the lock looks like: blurred wallpaper, clock, password field. Drawn both on the
// overlay that plays the entrance and exit over the desktop, and on the session-lock
// surface itself, so swapping one for the other is invisible.
Item {
    id: f
    required property var lock
    property real enter: 1   // 0 -> 1: comes in, passing its place and settling
    property real leave: 0   // 0 -> 1: winds up, then shrinks away
    anchors.fill: parent

    function at(v, a, b) { return Math.max(0, Math.min(1, (v - a) / (b - a))) }
    function out(a, b) { return 1 - Math.pow(1 - at(enter, a, b), 3) }
    // Ease-out-back: overshoots then settles (the bounce in).
    function back(a, b) { const t = at(enter, a, b) - 1; return 1 + 2.9 * t * t * t + 1.9 * t * t }
    // Ease-in-back: pulls back first, then goes (the bounce out).
    function away(a, b) { const t = at(leave, a, b); return 2.9 * t * t * t - 1.9 * t * t }
    function gone(a, b) { const t = at(leave, a, b); return t * t }

    SystemClock { id: clock; precision: SystemClock.Seconds }

    Item {
        anchors.fill: parent
        opacity: f.out(0, .55) * (1 - f.gone(.25, 1))
        scale: 1.12 - .1 * f.back(0, .8) + .1 * f.away(.2, 1)
        Image {
            id: blurSource
            anchors.fill: parent
            visible: false
            // The 400 px thumbnail: blurred anyway, and decodes in a few ms, so it loads with
            // the window's first frame (async left the lock surface black at the swap).
            // Not cached: same-sized screens would share one transient texture (one stays black).
            source: "file://" + (Verre.cfg.wallpaperThumb || Verre.cfg.wallpaper)
            sourceSize.width: 480
            fillMode: Image.PreserveAspectCrop
            asynchronous: false
            cache: false
        }
        MultiEffect {
            anchors.fill: parent
            source: blurSource
            blurEnabled: true
            blur: 1
            blurMax: 64
            saturation: .15
        }
        Rectangle { anchors.fill: parent; color: "#000000"; opacity: .38 }
    }

    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -40
        spacing: 6
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(clock.date, "HH:mm")
            color: Verre.accent
            font.family: Verre.face
            font.pixelSize: 150
            font.weight: Font.Light
            font.letterSpacing: 36 * (1 - f.back(.05, .8))
            scale: (.86 + .14 * f.back(.05, .8)) * (1 - .14 * f.away(.05, .7))
            opacity: f.out(.05, .45) * (1 - f.gone(.15, .7))
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.locale("fr_FR").toString(clock.date, "dddd d MMMM")
            opacity: f.out(.25, .65) * (1 - f.gone(.08, .5))
            color: Verre.mute
            font.family: Verre.face
            font.pixelSize: 20
        }
        Item { width: 1; height: 48 }
        Rectangle {
            id: pill
            anchors.horizontalCenter: parent.horizontalCenter
            opacity: f.out(.32, .7) * (1 - f.gone(0, .5))
            scale: (.8 + .2 * f.back(.32, 1)) * (1 - .2 * f.away(0, .55))
            // Follows the dots' own animated widths, so it glides in both directions.
            width: Math.max(220, dots.width + 52)
            height: 56
            radius: 28
            color: Verre.raised
            border.width: 1.5
            border.color: f.lock.phase === "wrong" ? "#ff8a80" : Qt.alpha(Verre.accent, f.lock.typed ? .7 : .3)
            Behavior on border.color { ColorAnimation { duration: Verre.ms(320) } }
            SequentialAnimation on anchors.horizontalCenterOffset {
                running: f.lock.phase === "wrong"
                loops: 1
                NumberAnimation { to: -9; duration: 90; easing.type: Easing.OutSine }
                NumberAnimation { to: 7; duration: 140; easing.type: Easing.InOutSine }
                NumberAnimation { to: -4; duration: 140; easing.type: Easing.InOutSine }
                NumberAnimation { to: 0; duration: 160; easing.type: Easing.InOutSine }
            }
            // Fixed slots: a key press grows one slot and fades its dot in, a deletion
            // folds it back, instead of dots popping in and vanishing at once.
            Row {
                id: dots
                anchors.centerIn: parent
                Repeater {
                    model: 28
                    delegate: Item {
                        required property int index
                        readonly property bool on: index < f.lock.typed.length
                        width: on ? 18 : 0
                        height: 10
                        Behavior on width { NumberAnimation { duration: Verre.ms(340); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.decel } }
                        Rectangle {
                            anchors.centerIn: parent
                            width: 10; height: 10; radius: 5
                            color: Verre.accent
                            opacity: parent.on ? 1 : 0
                            scale: parent.on ? 1 : .5
                            Behavior on opacity { NumberAnimation { duration: Verre.ms(220) } }
                            Behavior on scale { NumberAnimation { duration: Verre.ms(340); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.decel } }
                        }
                    }
                }
            }
            Text {
                anchors.centerIn: parent
                opacity: f.lock.typed ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: Verre.ms(220) } }
                text: f.lock.phase === "wrong" ? "Mot de passe incorrect" : f.lock.phase === "checking" ? "Vérification…" : "Mot de passe"
                color: f.lock.phase === "wrong" ? "#ff8a80" : Verre.mute
                font.family: Verre.face
                font.pixelSize: 16
            }
        }
    }
}
