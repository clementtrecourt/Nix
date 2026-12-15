import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.Pam

// Lock: a frozen copy of each screen recedes into the black, the session lock engages on
// it, and the blurred wallpaper comes forward with the clock. Typed keys live here so every screen
// shows the same dots.
Scope {
    id: l
    property bool locked: false
    property string typed: ""
    property string phase: "idle"   // idle | closing | checking | wrong | opening
    property real shut: 0           // 0 = desktop, 1 = all black

    function lock(instant) {
        if (locked || phase === "closing") return
        typed = ""
        reopen.stop()
        if (instant) { shut = 1; locked = true; phase = "idle"; return }
        phase = "closing"
        // Starts once a screen copy has a frame; the timer covers a copy that never comes.
        noCopy.restart()
    }
    function go() { if (phase === "closing" && !close.running && shut === 0) { noCopy.stop(); close.restart() } }
    Timer { id: noCopy; interval: 400; onTriggered: l.go() }
    function submit() {
        if (!typed.length || pam.active) return
        phase = "checking"
        pam.start()
    }

    // Darkening is monotonic; the recede itself bounces (spatial curve overshoots).
    property real recede: 0
    ParallelAnimation {
        id: close
        NumberAnimation { target: l; property: "shut"; from: 0; to: 1; duration: Verre.ms(420); easing.type: Easing.BezierSpline; easing.bezierCurve: [0.3, 0, 0.8, 0.15, 1, 1] }
        NumberAnimation { target: l; property: "recede"; from: 0; to: 1; duration: Verre.ms(420); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial }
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
            visible: l.phase === "closing" || l.shut > 0.001
            color: "transparent"
            WlrLayershell.namespace: "verre-shutter"
            WlrLayershell.layer: WlrLayer.Overlay
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            mask: Region {}
            readonly property bool closing: l.phase === "closing"
            Item {
                anchors.fill: parent
                // Transparent until the copy has a frame (the capture must see the desktop, not
                // this window); without a copy the black simply fades in.
                readonly property bool copied: shutter.closing && !!copy.item && copy.item.hasContent
                Rectangle { anchors.fill: parent; color: Verre.surface; opacity: parent.copied ? 1 : l.shut }
                // A fresh copy for each lock; dropped once the lock is up.
                Loader {
                    id: copy
                    anchors.fill: parent
                    active: shutter.closing
                    sourceComponent: ClippingRectangle {
                        readonly property bool hasContent: view.hasContent
                        anchors.fill: parent
                        color: "transparent"
                        scale: 1 - .12 * l.recede
                        radius: 48 * Math.max(0, l.recede)
                        opacity: Math.pow(1 - l.shut, 1.6)
                        ScreencopyView {
                            id: view
                            anchors.fill: parent
                            captureSource: shutter.modelData
                            live: false
                            onHasContentChanged: if (hasContent) l.go()
                        }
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
                opacity: page.seg(0, .55) * page.opacity
                scale: 1.12 - .1 * page.back(0, .8)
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
                // One timeline for the entrance: the wallpaper settles, the clock tightens,
                // then the date and the field.
                property real enter: 0
                function at(a, b) { return Math.max(0, Math.min(1, (enter - a) / (b - a))) }
                function seg(a, b) { return 1 - Math.pow(1 - at(a, b), 3) }
                // Ease-out-back: passes the target and settles, the bounce of the entrance.
                function back(a, b) { const t = at(a, b) - 1; return 1 + 2.9 * t * t * t + 1.9 * t * t }
                NumberAnimation { id: entry; target: page; property: "enter"; from: 0; to: 1; duration: Verre.ms(640) }
                Component.onCompleted: entry.start()
                opacity: l.phase === "opening" ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: Verre.ms(260) } }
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
                        font.letterSpacing: 36 * (1 - page.back(.05, .8))
                        scale: .86 + .14 * page.back(.05, .8)
                        opacity: page.seg(.05, .45)
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.locale("fr_FR").toString(clock.date, "dddd d MMMM")
                        opacity: page.seg(.25, .65)
                        color: Verre.mute
                        font.family: Verre.face
                        font.pixelSize: 20
                    }
                    Item { width: 1; height: 48 }
                    Rectangle {
                        id: pill
                        anchors.horizontalCenter: parent.horizontalCenter
                        opacity: page.seg(.32, .7)
                        scale: .8 + .2 * page.back(.32, 1)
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
