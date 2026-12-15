import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Pam

// Lock: the frame closes over the desktop toward the centre, the session lock engages on
// the black it leaves, and unlocking reopens it. Typed keys live here so every screen
// shows the same dots.
Scope {
    id: l
    property bool locked: false
    property string typed: ""
    property string phase: "idle"   // idle | closing | checking | wrong | opening
    property real shut: 0           // 0 = frame at rest, 1 = closed in the middle

    function lock(instant) {
        if (locked || phase === "closing") return
        typed = ""
        reopen.stop()
        if (instant) { shut = 1; locked = true; phase = "idle"; return }
        phase = "closing"
        close.restart()
    }
    function submit() {
        if (!typed.length || pam.active) return
        phase = "checking"
        pam.start()
    }

    NumberAnimation {
        id: close
        target: l; property: "shut"; to: 1
        duration: Verre.ms(620)
        easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.emphasized
        // The session lock only goes up once the screen is fully black, so the swap is invisible.
        onFinished: { l.locked = true; l.phase = "idle" }
    }
    SequentialAnimation {
        id: reopen
        // Lock content has faded; drop the lock, the black shutter is still covering.
        PauseAnimation { duration: Verre.ms(280) }
        ScriptAction { script: l.locked = false }
        PauseAnimation { duration: 60 }
        NumberAnimation {
            target: l; property: "shut"; to: 0
            duration: Verre.ms(720)
            easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial
        }
        ScriptAction { script: l.phase = "idle" }
    }

    PamContext {
        id: pam
        // /etc/pam.d/verre, declared in modules/hyprland-work.nix.
        config: "verre"
        onPamMessage: if (responseRequired) respond(l.typed)
        onCompleted: result => {
            l.typed = ""
            if (result === PamResult.Success) { l.phase = "opening"; reopen.restart() }
            else l.phase = "wrong"
        }
    }

    Variants {
        model: Quickshell.screens
        delegate: PanelWindow {
            id: shutter
            required property var modelData
            screen: modelData
            visible: l.shut > 0.001
            color: "transparent"
            WlrLayershell.namespace: "verre-shutter"
            WlrLayershell.layer: WlrLayer.Overlay
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            mask: Region {}
            // The hole starts as the frame's opening, then shrinks around the centre and
            // rounds into a pill before vanishing.
            readonly property real e: Verre.cfg.edge
            readonly property real q: Math.max(0, 1 - l.shut)
            readonly property real hw: Math.max(0, (width - 2 * e) * q)
            readonly property real hh: Math.max(0, (height - 2 * e) * q)
            readonly property real rad: Math.min(hw, hh) / 2 * Math.min(1, l.shut * 1.6)
                + Math.min(Verre.cfg.radius, Math.min(hw, hh) / 2) * Math.max(0, 1 - l.shut * 1.6)
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    fillColor: Verre.surface
                    fillRule: ShapePath.OddEvenFill
                    strokeWidth: 0
                    strokeColor: "transparent"
                    PathRectangle { x: -2; y: -2; width: shutter.width + 4; height: shutter.height + 4 }
                    PathRectangle {
                        x: (shutter.width - shutter.hw) / 2
                        y: (shutter.height - shutter.hh) / 2
                        width: shutter.hw
                        height: shutter.hh
                        radius: shutter.rad
                    }
                }
            }
        }
    }

    WlSessionLock {
        locked: l.locked
        WlSessionLockSurface {
            color: Verre.surface
            SystemClock { id: clock; precision: SystemClock.Seconds }
            // The wallpaper, blurred and dimmed, fades in on the black the shutter leaves.
            Item {
                anchors.fill: parent
                opacity: page.shown ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Verre.ms(l.phase === "opening" ? 260 : 900); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.decel } }
                Image {
                    id: blurSource
                    anchors.fill: parent
                    visible: false
                    // The 400 px thumbnail: blurred anyway, and decodes in a few ms. Not cached:
                    // same-sized screens would share one transient texture (one stays black).
                    source: "file://" + (Verre.cfg.wallpaperThumb || Verre.cfg.wallpaper)
                    sourceSize.width: 480
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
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
            Item {
                id: page
                anchors.fill: parent
                focus: true
                // Grows out of the point where the shutter closed.
                property bool ready: false
                Component.onCompleted: ready = true
                readonly property bool shown: ready && l.phase !== "opening"
                opacity: shown ? 1 : 0
                scale: shown ? 1 : .82
                Behavior on opacity { NumberAnimation { duration: Verre.ms(l.phase === "opening" ? 260 : 420) } }
                Behavior on scale { NumberAnimation { duration: Verre.ms(l.phase === "opening" ? 260 : 560); easing.type: Easing.BezierSpline; easing.bezierCurve: l.phase === "opening" ? Verre.accel : Verre.spatial } }
                Keys.onPressed: event => {
                    if (l.phase === "checking" || l.phase === "opening") return
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) l.submit()
                    else if (event.key === Qt.Key_Backspace) l.typed = l.typed.slice(0, -1)
                    else if (event.key === Qt.Key_Escape) l.typed = ""
                    else if (event.text && event.text.charCodeAt(0) >= 32) { l.typed += event.text; l.phase = "idle" }
                    event.accepted = true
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
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.locale("fr_FR").toString(clock.date, "dddd d MMMM")
                        color: Verre.mute
                        font.family: Verre.face
                        font.pixelSize: 20
                    }
                    Item { width: 1; height: 48 }
                    Rectangle {
                        id: pill
                        anchors.horizontalCenter: parent.horizontalCenter
                        // Follows the dots' own animated widths, so it glides in both directions.
                        width: Math.max(220, dots.width + 52)
                        height: 56
                        radius: 28
                        color: Verre.raised
                        border.width: 1.5
                        border.color: l.phase === "wrong" ? "#ff8a80" : Qt.alpha(Verre.accent, l.typed ? .7 : .3)
                        Behavior on border.color { ColorAnimation { duration: Verre.ms(320) } }
                        SequentialAnimation on anchors.horizontalCenterOffset {
                            running: l.phase === "wrong"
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
                                    readonly property bool on: index < l.typed.length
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
                            opacity: l.typed ? 0 : 1
                            Behavior on opacity { NumberAnimation { duration: Verre.ms(220) } }
                            text: l.phase === "wrong" ? "Mot de passe incorrect" : l.phase === "checking" ? "Vérification…" : "Mot de passe"
                            color: l.phase === "wrong" ? "#ff8a80" : Verre.mute
                            font.family: Verre.face
                            font.pixelSize: 16
                        }
                    }
                }
            }
        }
    }
}
