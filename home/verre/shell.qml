//@ pragma Env QSG_USE_SIMPLE_ANIMATION_DRIVER=1
//@ pragma Env QSG_TRANSIENT_IMAGES=1
// Qt paces animations on the primary screen (60 Hz here), sees the 144 Hz screen as
// "broken vsync" and falls back to a 60 Hz timer; the simple driver follows each window's frames.
// Transient images: drop the CPU copy once a picture is on the GPU (-52 MB with three wallpapers).
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris

ShellRoot {
    id: root
    readonly property int edge: Verre.cfg.edge
    readonly property int radius: Verre.cfg.radius
    readonly property var target: Verre.screen
    readonly property var monitor: Hyprland.monitorFor(target)
    readonly property string desk: monitor?.activeWorkspace?.name ?? "·"
    // The one playing wins; a paused browser tab must not steal the media keys.
    readonly property var player: Mpris.players.values.find(p => p.isPlaying) ?? Mpris.players.values[0] ?? null
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property string volume: !sink?.audio ? "—" : sink.audio.muted ? "×" : Math.round(sink.audio.volume * 100) + "%"
    readonly property var source: Pipewire.defaultAudioSource
    PwObjectTracker { objects: [root.sink, root.source].filter(n => n) }
    SystemClock { id: clock; precision: SystemClock.Minutes }

    Lock { id: locker }
    Shot { id: shooter }
    Night {}
    Theme {}
    Session { lockScreen: locker }
    Connections { target: Verre; function onShootNow() { shooter.start(false) } }
    Connections { target: Verre; function onLockNow() { locker.lock() } }

    // Wallpapers and window margins live in their own process: with the 144 Hz animation
    // driver every window of a process redraws while anything animates (measured: 24 % CPU
    // instead of 11 %, and all three monitors recomposited).
    // Keys are bound in the Hyprland config (hyprland-noctalia.lua) to the globals below.
    Component.onCompleted: Quickshell.execDetached(["systemd-run", "--user", "--unit=verre-backdrop", "--collect", "--quiet", "qs", "-c", "verre-backdrop"])

    function nudge(step) {
        const a = sink?.audio
        if (!a) return
        a.muted = false
        a.volume = Math.max(0, Math.min(1, a.volume + step))
        Verre.osd(a.volume === 0 ? "volume_mute" : "volume_up", a.volume)
    }
    function flipMute(node, off, on) {
        const a = node?.audio
        if (!a) return
        a.muted = !a.muted
        Verre.osd(a.muted ? off : on, a.muted ? 0 : a.volume)
    }
    readonly property var actions: ({
        volumeUp: () => root.nudge(.02), volumeDown: () => root.nudge(-.02),
        mute: () => root.flipMute(root.sink, "volume_off", "volume_up"), micMute: () => root.flipMute(root.source, "mic_off", "mic"),
        play: () => root.player?.togglePlaying(), next: () => root.player?.next(), prev: () => root.player?.previous(),
        dnd: () => { Verre.cfg.dnd = !Verre.cfg.dnd; Verre.say(Verre.cfg.dnd ? "Ne pas déranger" : "Notifications activées") },
        lock: () => locker.lock(), shot: () => shooter.start(false), draw: () => shooter.start(true), night: () => Verre.toggleNight(), screen: () => Verre.captureNow("screen")
    })
    Instantiator {
        model: [...Verre.drawers, ...Object.keys(root.actions)]
        delegate: GlobalShortcut {
            required property string modelData
            appid: "verre"
            name: modelData
            onPressed: root.actions[modelData] ? root.actions[modelData]() : Verre.toggle(modelData)
        }
    }
    IpcHandler {
        target: "verre"
        function open(name: string): void { Verre.open(name) }
        function close(): void { Verre.stage = "" }
        function lock(): void { locker.lock() }
        function status(): string {
            return [root.target.name, root.edge + "px", "r" + root.radius, "ws=" + root.desk, "stage=" + Verre.stage,
                    "accent=" + Verre.accent, "lock=" + locker.locked + "/" + locker.phase, "rec=" + Verre.recording,
                    "wall=" + Verre.cfg.wallpaper.split("/").pop()].join(" ")
        }
    }

    // A frame on every screen. One panel per screen object: a screen that goes away (the work
    // monitor unplugs itself in standby) closes its layer surfaces, and Quickshell 0.3.2 never
    // shows a closed window again when the screen returns.
    Variants {
        model: Quickshell.screens
        delegate: PanelWindow {
            id: panel
            required property var modelData
            screen: modelData
            // The open drawer lives on one screen; alerts follow the focused monitor.
            readonly property bool here: Verre.stageScreen === modelData.name
            readonly property bool focused: Verre.focusName === modelData.name
            readonly property var monitor: Hyprland.monitorFor(modelData)
            readonly property string desk: monitor?.activeWorkspace?.name ?? "·"
            readonly property var spaces: Hyprland.workspaces.values
                .filter(w => w.monitor?.name === modelData.name && w.id > 0)
                .sort((a, b) => a.id - b.id).map(w => w.name)
            color: "transparent"
            WlrLayershell.namespace: "verre"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: here && Verre.modal ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            // At rest only the corners take input; with a drawer open the whole screen does,
            // so a click anywhere else closes it.
            mask: Verre.modal ? null : rest
            property Region rest: Region {
                Region { item: desks.hit }
                Region { item: time.hit }
                Region { item: music.hit }
                Region { item: sound.hit }
                Region { item: recDrawer }
                Region { item: popDrawer }
            }

            MouseArea {
                anchors.fill: parent
                enabled: Verre.modal
                onClicked: Verre.stage = ""
            }

            Repeater {
                model: 2
                delegate: Rectangle {
                    required property int index
                    x: index ? panel.width - width : 0
                    y: root.edge + root.radius
                    width: root.edge
                    height: panel.height - 2 * y
                    color: Verre.surface
                }
            }
            Repeater {
                model: 2
                delegate: Canvas {
                    required property int index
                    width: panel.width
                    height: root.edge + root.radius
                    y: index ? panel.height - height : 0
                    readonly property var shape: [root.edge, root.radius, width]
                    onShapeChanged: requestPaint()
                    onPaint: {
                        const ctx = getContext("2d"), e = root.edge, r = root.radius
                        ctx.reset()
                        if (index) { ctx.translate(0, height); ctx.scale(1, -1) }
                        const bend = e + r * .448
                        ctx.beginPath()
                        ctx.moveTo(e, height)
                        ctx.bezierCurveTo(e, bend, bend, e, height, e)
                        ctx.lineTo(width - height, e)
                        ctx.bezierCurveTo(width - bend, e, width - e, bend, width - e, height)
                        ctx.lineTo(width, height)
                        ctx.lineTo(width, 0)
                        ctx.lineTo(0, 0)
                        ctx.lineTo(0, height)
                        ctx.closePath()
                        ctx.fillStyle = Verre.surface
                        ctx.fill()
                    }
                }
            }

            // Grows and shrinks with the number of matches.
            Drawer {
                edge: "top"; open: panel.here && Verre.stage === "launcher"; length: 560; depth: launcher.wanted
                Behavior on depth { NumberAnimation { duration: Verre.ms(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                Launcher { id: launcher; active: panel.here && Verre.stage === "launcher" }
            }
            Drawer { edge: "top"; open: panel.here && Verre.stage === "walls"; length: 1180; depth: 560
                Walls { output: panel.modelData; active: panel.here && Verre.stage === "walls" } }
            Drawer { edge: "left"; open: panel.here && Verre.stage === "clipboard"; length: 640; depth: 440
                Clipboard { active: panel.here && Verre.stage === "clipboard" } }
            Drawer { edge: "right"; open: panel.here && Verre.stage === "power"; length: 410; depth: 220
                Power { active: panel.here && Verre.stage === "power" } }
            Drawer { edge: "right"; open: panel.here && Verre.stage === "settings"; length: 790; depth: 400
                Settings { active: panel.here && Verre.stage === "settings" } }
            Drawer { edge: "right"; open: panel.here && Verre.stage === "notifs"; start: root.radius + root.edge + 10; length: 620; depth: 420
                Notifs { active: panel.here && Verre.stage === "notifs" } }
            // Vertical volume gauge in the notification spot under the clock; popups slide
            // below it while it shows.
            readonly property real alertTop: root.radius + root.edge + 10
            Drawer {
                id: osdDrawer
                edge: "right"; start: panel.alertTop
                open: panel.focused && Verre.osdShown && !(panel.here && Verre.stage === "notifs")
                length: 220; depth: 58; fillet: 16; round: 24
                Item {
                    anchors { fill: parent; margins: 14 }
                    Text {
                        id: osdText
                        anchors { top: parent.top; horizontalCenter: parent.horizontalCenter }
                        text: Math.round(Verre.osdValue * 100)
                        color: Verre.ink; font.family: Verre.face; font.pixelSize: 13
                    }
                    Rectangle {
                        anchors { top: osdText.bottom; bottom: osdGlyph.top; horizontalCenter: parent.horizontalCenter; margins: 8 }
                        width: 6; radius: 3; color: Verre.raised
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width; radius: 3; color: Verre.accent
                            height: Math.max(width, parent.height * Verre.osdValue)
                            Behavior on height { NumberAnimation { duration: Verre.ms(240); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                        }
                    }
                    Text {
                        id: osdGlyph
                        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                        text: Verre.osdIcon
                        font.family: Verre.icons; font.pixelSize: 22; color: Verre.accent
                    }
                }
            }
            // Short confirmations ("Capture copiée"…), in the same spot as notifications.
            Drawer {
                id: noticeDrawer
                edge: "right"; open: panel.focused && Verre.noticeShown && !(panel.here && Verre.stage === "notifs")
                start: panel.alertTop + (osdDrawer.open ? osdDrawer.span + 6 : 0)
                Behavior on start { NumberAnimation { duration: Verre.ms(380); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                length: 52; depth: note.implicitWidth + 44; fillet: 16; round: 22
                Text { id: note; anchors.centerIn: parent; text: Verre.notice; color: Verre.ink; font.family: Verre.face; font.pixelSize: 14 }
            }
            // Notification popups; the history drawer replaces them when open.
            Drawer {
                id: popDrawer
                edge: "right"
                start: panel.alertTop + (osdDrawer.open ? osdDrawer.span + 6 : 0) + (noticeDrawer.open ? noticeDrawer.span + 6 : 0)
                Behavior on start { NumberAnimation { duration: Verre.ms(380); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                open: panel.focused && Verre.popups.length > 0 && !(panel.here && Verre.stage === "notifs")
                depth: 400; length: Math.max(80, pops.implicitHeight + 28)
                Behavior on length { NumberAnimation { duration: Verre.ms(380); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                Column {
                    id: pops
                    x: 14; y: 14; width: parent.width - 28
                    spacing: 8
                    Repeater {
                        // One screen only: each card's timer drops the notification, and hovering
                    // must pause the only copy.
                    model: panel.focused ? Verre.popups : []
                        delegate: NotifCard { required property var modelData; n: modelData; popup: true; width: pops.width }
                    }
                }
            }
            Drawer { edge: "top"; open: panel.here && Verre.stage === "capture"; length: 480; depth: 120
                Capture { id: capture; active: panel.here && Verre.stage === "capture" } }
            Connections { target: Verre; function onCaptureNow(key) { if (panel.focused) capture.run(key) } }
            Drawer {
                id: recDrawer
                edge: "top"; open: panel.focused && Verre.recording && !(panel.here && Verre.stage === "capture"); length: 150; depth: 40; fillet: 16; round: 18
                MouseArea {
                    anchors.fill: parent
                    onClicked: Verre.act(["stop"])
                    Row {
                        anchors.centerIn: parent
                        spacing: 8
                        Rectangle {
                            width: 10; height: 10; radius: 5; color: "#ff5f57"
                            anchors.verticalCenter: parent.verticalCenter
                            SequentialAnimation on opacity { loops: Animation.Infinite; running: Verre.recording
                                NumberAnimation { to: .25; duration: 700 } NumberAnimation { to: 1; duration: 700 } }
                        }
                        Text { text: "Arrêter"; color: Verre.ink; font.family: Verre.face; font.pixelSize: 14 }
                    }
                }
            }

            component Corner: MouseArea {
                id: corner
                property alias hit: area
                Item {
                    id: area
                    width: corner.opened ? corner.width : 28
                    height: corner.opened ? corner.height : 28
                    x: corner.onRight ? corner.width - width : 0
                    y: corner.lower ? corner.height - height : 0
                }
                required property string key
                required property string label
                // Bottom corners show a card on hover; the top ones only react to clicks.
                property string title: ""
                property string detail: ""
                readonly property bool card: title !== ""
                property bool onRight: false
                property bool lower: false
                readonly property bool opened: panel.here && Verre.stage === key
                readonly property int size: root.radius + root.edge
                x: onRight ? panel.width - width : 0
                y: lower ? panel.height - height : 0
                width: opened ? 274 : size
                height: opened ? 104 : size
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onEntered: if (card && !Verre.modal) Verre.open(key, panel.modelData.name)
                onExited: if (opened) Verre.stage = ""
                function stepDesk(next) { Hyprland.dispatch('hl.dsp.focus({ workspace = "' + (next ? "m+1" : "m-1") + '" })') }
                onClicked: event => {
                    if (key === "desks") Verre.open("launcher", panel.modelData.name)
                    else if (key === "time") Verre.open(event.button === Qt.RightButton ? "capture" : "notifs", panel.modelData.name)
                    else if (key === "music") event.button === Qt.RightButton ? root.player?.next() : root.player?.togglePlaying()
                    else if (key === "sound") Verre.open(event.button === Qt.RightButton ? "power" : "settings", panel.modelData.name)
                }
                onWheel: event => {
                    if (key === "desks") stepDesk(event.angleDelta.y < 0)
                    else if (key === "sound") root.nudge(Math.sign(event.angleDelta.y) * .02)
                }
                Repeater {
                    model: corner.key === "desks" ? panel.spaces.length : corner.label.length
                    delegate: Item {
                        required property int index
                        readonly property bool dot: corner.key === "desks"
                        readonly property bool active: dot && panel.spaces[index] === panel.desk
                        readonly property int count: dot ? panel.spaces.length : corner.label.length
                        readonly property real angle: 45 + (index - (count - 1) / 2) * Math.min(17, 54 / Math.max(1, count - 1)) * (corner.onRight ? -1 : 1)
                        readonly property real distance: corner.size * .62
                        readonly property real dx: Verre.cfg.inset + distance * (1 - Math.cos(angle * Math.PI / 180))
                        readonly property real dy: Verre.cfg.inset + distance * (1 - Math.sin(angle * Math.PI / 180))
                        x: corner.onRight ? corner.width - dx : dx
                        y: corner.lower ? corner.height - dy : dy
                        visible: !corner.opened
                        Rectangle {
                            anchors.centerIn: parent
                            visible: parent.dot
                            width: parent.active ? 8 : 5
                            height: width
                            radius: width / 2
                            color: parent.active ? Verre.accent : "#99ffffff"
                            Behavior on width { NumberAnimation { duration: Verre.ms(260); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: !parent.dot
                            rotation: (corner.onRight !== corner.lower ? 1 : -1) * (90 - parent.angle)
                            text: corner.label[index] ?? ""
                            color: Verre.accent
                            font.family: Verre.face
                            font.pixelSize: Math.min(corner.label.length < 3 ? 15 : 11, corner.size * .28)
                            font.weight: Font.DemiBold
                        }
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    transformOrigin: corner.lower ? (corner.onRight ? Item.BottomRight : Item.BottomLeft) : (corner.onRight ? Item.TopRight : Item.TopLeft)
                    scale: corner.opened ? 1 : 0
                    Behavior on scale { NumberAnimation { duration: Verre.ms(420); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                    radius: 44
                    topLeftRadius: corner.onRight && corner.lower ? 44 : 0
                    topRightRadius: !corner.onRight && corner.lower ? 44 : 0
                    bottomLeftRadius: corner.onRight && !corner.lower ? 44 : 0
                    bottomRightRadius: !corner.onRight && !corner.lower ? 44 : 0
                    border.color: Qt.alpha(Verre.accent, .6)
                    color: Verre.surface
                    Column {
                        anchors.centerIn: parent
                        spacing: 5
                        Text { font.family: Verre.face; text: corner.title; color: Verre.ink; font.pixelSize: 24; width: 218; elide: Text.ElideRight }
                        Text { font.family: Verre.face; text: corner.detail; color: Verre.accent; font.pixelSize: 14; width: 218; elide: Text.ElideRight }
                    }
                }
            }
            // Sits in the frame band next to the clock: filled = unread, ring = do-not-disturb.
            Rectangle {
                readonly property bool show: Verre.unread > 0 || Verre.cfg.dnd
                width: 7; height: 7; radius: 3.5
                x: panel.width - root.edge - root.radius - 16
                y: (root.edge - height) / 2
                visible: root.edge >= 7
                color: Verre.unread > 0 ? Verre.accent : "transparent"
                border.width: Verre.cfg.dnd ? 1.5 : 0
                border.color: Verre.accent
                scale: show ? 1 : 0
                Behavior on scale { NumberAnimation { duration: Verre.ms(360); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
            }
            Corner { id: desks; key: "desks"; label: panel.desk }
            Corner { id: time; key: "time"; onRight: true; label: Qt.formatTime(clock.date, "HH:mm") }
            Corner { id: music; key: "music"; lower: true; label: ""; title: root.player?.trackTitle || "Musique"; detail: root.player?.trackArtist || "Aucune lecture" }
            Corner { id: sound; key: "sound"; lower: true; onRight: true; label: ""; title: "Son  " + root.volume; detail: "Clic : réglages · droit : alimentation" }
        }
    }
}
