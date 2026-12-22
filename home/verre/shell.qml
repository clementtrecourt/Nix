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
import Quickshell.Widgets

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
    Connections { target: Verre; function onLockNow() { locker.lock(false, "menu") } }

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
        dnd: () => { Verre.cfg.dnd = !Verre.cfg.dnd; Verre.say(Verre.cfg.dnd ? "Do not disturb" : "Notifications on") },
        lock: () => locker.lock(false, "key"), shot: () => shooter.start(false), draw: () => shooter.start(true), night: () => Verre.toggleNight(), mode: () => Verre.nextMode(), switchNext: () => Sea.flip(1), switchPrev: () => Sea.flip(-1), games: () => Play.summon(), sink: () => Sea.sinkActive(), surface: () => { const w = Sea.sunk[Sea.sunk.length - 1]; if (w) Sea.riseNow(w) }, screen: () => Verre.captureNow("screen")
    })
    Instantiator {
        model: [...Verre.drawers.filter(d => !root.actions[d]), ...Object.keys(root.actions)]
        delegate: GlobalShortcut {
            required property string modelData
            appid: "verre"
            name: modelData
            onPressed: root.actions[modelData] ? root.actions[modelData]() : Verre.toggle(modelData)
        }
    }
    // Bound to Alt being let go, which arrives here as a release.
    GlobalShortcut { appid: "verre"; name: "switchEnd"; onPressed: Sea.land(true); onReleased: Sea.land(true) }
    // Held while a window is dragged with Super + mouse: shaking it makes waves.
    GlobalShortcut { appid: "verre"; name: "grab"; onPressed: Sea.grabbing = Verre.cfg.physics; onReleased: Sea.grabbing = false }
    IpcHandler {
        target: "verre"
        function open(name: string): void { Verre.open(name) }
        function close(): void { Verre.stage = "" }
        function lock(): void { locker.lock(false, "ipc") }
        function sink(): void { Sea.sinkActive() }
        function surface(): void { root.actions.surface() }
        function splash(x: real, y: real, height: real): void { Sea.splash(x, y, height) }
        // To see them without waiting for the sky.
        function weather(amount: real): void { Sea.rain = amount }
        function toss(vx: real, vy: real): void { const i = Sea.sunk[0], s = Verre.screen; if (i) Sea.toss(i.id, s.x + s.width / 2, s.y + s.height - 60, vx, vy) }
        function play(name: string): void { const q = name.toLowerCase(); Play.play(Play.games.find(g => g.name.toLowerCase().includes(q))) }
        function pad(name: string): void { Play.pad(name) }
        function wish(text: string): void { Sea.wish(text) }
        function mode(name: string): void { Verre.setMode(name) }
        function timer(minutes: int): void { minutes > 0 ? Verre.startTimer(minutes) : Verre.stopTimer() }
// value: 0..100, "run" while the length is unknown, "fail". Words, because the ipc command
        // line takes a negative number for an option. Used by control/cli.py.
        function progress(id: string, value: string, label: string): void {
            const n = value === "run" ? -1 : value === "fail" ? -2 : parseFloat(value)
            if (!isNaN(n)) Verre.progress(id, n, label)
        }
        function status(): string {
            return [root.target.name, root.edge + "px", "r" + root.radius, "ws=" + root.desk, "stage=" + Verre.stage, "mode=" + Verre.mode,
                    "accent=" + Verre.accent, "lock=" + locker.locked + "/" + locker.phase, "locked-by=" + (locker.cause || "-"), "rec=" + Verre.recording, "idlelock=" + (Verre.idleHeld ? "held" : "10min"),
                    "wall=" + Verre.cfg.wallpaper.split("/").pop()].join(" ")
        }
    }

    // The music ripple, on the main screen. A fresh window per screen object, like the frame.
    Variants {
        model: root.target ? [root.target] : []
        delegate: Wave { required property var modelData; screen: modelData; player: root.player }
    }
    property bool trackShown: false
    readonly property string track: player?.isPlaying ? player.trackTitle : ""
    property string lastTrack: ""
    // Players clear and refill their tags between songs: wait for them to settle.
    onTrackChanged: if (track && track !== lastTrack) settle.restart()
    Timer { id: settle; interval: 500; onTriggered: { if (!root.track || root.track === root.lastTrack) return; root.trackShown = root.lastTrack !== ""; root.lastTrack = root.track; trackAway.restart() } }
    Timer { id: trackAway; interval: 3400; onTriggered: root.trackShown = false }
    // Over a game. A window only while it shows: an overlay keeps the game off the direct path.
    property bool pausing: false
    Timer { running: !Play.paused && root.pausing; interval: Verre.ms(320); onTriggered: root.pausing = false }
    Connections { target: Play; function onPausedChanged() { if (Play.paused) root.pausing = true } }
    Variants {
        model: root.pausing ? Quickshell.screens.filter(s => s.name === Verre.focusName) : []
        delegate: Pause { required property var modelData; screen: modelData }
    }
    // Hover drawers close once the pointer has left both the corner and the drawer.
    readonly property bool hovering: ["music", "sound"].includes(Verre.stage)
    property bool inside: false
    Timer { running: root.hovering && !root.inside && !Verre.dragging; interval: 280; onTriggered: Verre.stage = "" }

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
            readonly property real k: Verre.scaleFor(height)
            readonly property var monitor: Hyprland.monitorFor(modelData)
            readonly property string desk: monitor?.activeWorkspace?.name ?? "·"
            readonly property var desksHere: Hyprland.workspaces.values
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
            // Also while something is held: the compositor ends a grab when the area changes under
            // the pointer, and moving beads change it all the time.
            property bool holding: false
            mask: Verre.modal || holding || (Sea.flipping && focused) ? null : rest
            property Region rest: Region {
                Region { item: desks.hit }
                Region { item: time.hit }
                Region { item: music.hit }
                Region { item: sound.hit }
                Region { item: recDrawer }
                Region { item: popDrawer }
                Region { item: Verre.noticeUndo ? noticeDrawer : null }
                Region { item: musicDrawer }
                Region { item: soundDrawer }
                Region { item: bandTop }
                Region { regions: holes.instances }
                Region { item: bandBottom }
                Region { item: bandLeft }
                Region { item: bandRight }
            }

            MouseArea {
                anchors.fill: parent
                enabled: Verre.modal
                onClicked: Verre.stage = ""
            }

            Item { id: bandTop; width: panel.width; height: root.edge }
            Item { id: bandBottom; width: panel.width; height: root.edge; y: panel.height - height }
            Item { id: bandLeft; width: root.edge; height: panel.height }
            Item { id: bandRight; width: root.edge; height: panel.height; x: panel.width - width }
            // The frame beads up under the pointer. Wheel on the right side: volume; left: workspaces.
            HoverHandler { id: touch }
            // Pull the frame anywhere and let go: the drawer of that side grows out of what was pulled.
            property string pullSide: ""
            property point root0
            property point hand
            property real taut: 0
            readonly property bool ripe: taut > 78
            property string pullIcon: ""           // set while a bead is pulled instead of the bare frame
            property url pullArt: ""
            function stretch(side, from, hand_, icon, art) {
                snapBack.stop()
                pullSide = side; pullIcon = icon; pullArt = art
                root0 = Qt.point(side === "left" ? 0 : side === "right" ? width : from.x, side === "top" ? 0 : side === "bottom" ? height : from.y)
                hand = hand_
                const far = side === "left" ? hand.x : side === "right" ? width - hand.x : side === "top" ? hand.y : height - hand.y
                taut = 190 * (1 - Math.exp(-Math.max(0, far - root.edge) / 190))
            }
            function letGo() { snapBack.restart() }
            function rise(item) { if (![melt, melt2, melt3].some(m => m.stage && m.key === item.id)) idleMelt()?.rise(item) }
            readonly property var pullGoal: pullIcon ? { name: "", icon: pullIcon.trim() } : pullSide === "top" ? { name: "launcher", icon: "search" } : pullSide === "bottom" ? { name: "overview", icon: "grid_view" }
                : pullSide === "left" ? (root0.y < height * .6 ? { name: "system", icon: "monitoring" } : { name: "rewind", icon: "history" }) : root0.y < height * .5 ? { name: "notifs", icon: "calendar_month" } : { name: "settings", icon: "tune" }
            readonly property bool pullAcross: pullSide === "left" || pullSide === "right"
            readonly property point pullTip: {
                const inward = pullSide === "left" || pullSide === "top" ? 1 : -1
                // Along the edge it follows the hand less and less: the root holds it.
                const slide = (pullAcross ? hand.y - root0.y : hand.x - root0.x), along = 90 * Math.tanh(slide / 160) * Math.min(1, taut / 60)
                return pullAcross ? Qt.point(root0.x + inward * taut, root0.y + along) : Qt.point(root0.x + along, root0.y + inward * taut)
            }
            NumberAnimation { id: snapBack; target: panel; property: "taut"; to: 0; duration: Verre.ms(900); easing.type: Easing.OutElastic; easing.amplitude: 1; easing.period: .45 }
            MouseArea {
                anchors.fill: parent
                enabled: !Verre.modal
                onPressedChanged: panel.holding = pressed
                onPressed: event => {
                    const e = root.edge, x = event.x, y = event.y
                    const side = x < e ? "left" : x >= width - e ? "right" : y < e ? "top" : y >= height - e ? "bottom" : ""
                    if (!side) { event.accepted = false; return }
                    snapBack.stop()
                    panel.pullSide = side; panel.pullIcon = ""; panel.pullArt = ""; panel.taut = 0
                    panel.root0 = Qt.point(side === "left" ? 0 : side === "right" ? width : x, side === "top" ? 0 : side === "bottom" ? height : y)
                    panel.hand = Qt.point(x, y)
                }
                onPositionChanged: event => {
                    if (!pressed || !panel.pullSide) return
                    panel.hand = Qt.point(event.x, event.y)
                    const far = panel.pullSide === "left" ? event.x : panel.pullSide === "right" ? width - event.x : panel.pullSide === "top" ? event.y : height - event.y
                    // The further, the harder it pulls back.
                    panel.taut = 190 * (1 - Math.exp(-Math.max(0, far - root.edge) / 190))
                }
                onReleased: {
                    if (panel.ripe) {
                        stage.pulled = { edge: panel.pullSide, len: 62, dep: Math.max(1, panel.taut + 26 - root.edge), mid: panel.pullAcross ? panel.pullTip.y : panel.pullTip.x }
                        const goal = panel.pullGoal.name
                        panel.taut = 0
                        Verre.open(goal, panel.modelData.name)
                    } else snapBack.restart()
                }
                onCanceled: snapBack.restart()
            }
            Text {
                z: 5
                x: panel.pullTip.x - width / 2; y: panel.pullTip.y - height / 2
                visible: panel.taut > 20
                opacity: Math.min(1, (panel.taut - 20) / 45); scale: panel.ripe ? 1.15 : .8
                Behavior on scale { NumberAnimation { duration: Verre.ms(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                text: panel.pullArt != "" ? "" : panel.pullGoal.icon
                Image { anchors.centerIn: parent; width: 26; height: 26; sourceSize: Qt.size(52, 52); source: panel.pullArt; cache: false }
                font.family: Verre.icons; font.pixelSize: 24; color: panel.ripe ? Verre.accent : Verre.mute
            }
            // A screenshot shrinks into the edge and stays there as a drop.
            Rectangle {
                id: catcher
                property rect from
                property var item: null
                property real t: 1
                readonly property var spot: item ? Sea.spot({ id: item.id, kind: "file" }, Verre.screen) : ({ at: .68 })
                readonly property point goal: Qt.point(panel.width - root.edge, spot.at * panel.height)
                // Shrinks first, then falls away to the side.
                readonly property real small: Math.min(1, t * 1.7)
                readonly property real run: Math.max(0, t * 1.5 - .5)
                readonly property real wide: from.width + (40 - from.width) * small
                visible: item !== null; z: 8
                width: wide; height: from.height + (40 - from.height) * small
                x: (from.x + from.width / 2) * (1 - run) + goal.x * run - width / 2
                y: (from.y + from.height / 2) * (1 - run * run) + goal.y * run * run - height / 2
                radius: Math.min(width, height) / 2 * small; color: Verre.surface
                border.width: 1.5; border.color: Qt.alpha(Verre.accent, .8)
                ClippingRectangle { anchors { fill: parent; margins: 1.5 } radius: catcher.radius; color: "transparent"
                    Image { anchors.fill: parent; source: catcher.item ? "file://" + catcher.item.path : ""; sourceSize.width: 960; fillMode: Image.PreserveAspectCrop; cache: false } }
                NumberAnimation {
                    id: catching
                    target: catcher; property: "t"; from: 0; to: 1; duration: Verre.ms(780); easing.type: Easing.InOutCubic
                    onFinished: {
                        Sea.pending = Object.assign({}, Sea.pending, { [catcher.item.id]: false })
                        Sea.splash(panel.modelData.x + catcher.goal.x, panel.modelData.y + catcher.goal.y, 9)
                        catcher.item = null
                    }
                }
                Connections {
                    target: Sea
                    function onCaught(screen, area, item) {
                        if (screen !== panel.modelData.name) return
                        if (catcher.item) Sea.pending = Object.assign({}, Sea.pending, { [catcher.item.id]: false })
                        catcher.from = area
                        catcher.item = item
                        catching.restart()
                    }
                }
            }
            // Several windows can open at once.
            Melt { id: melt; panel: panel }
            Melt { id: melt2; panel: panel }
            Melt { id: melt3; panel: panel }
            function idleMelt() { return [melt, melt2, melt3].find(m => !m.stage) ?? null }
            Connections {
                target: Sea
                function onSinkNow(info) { if (panel.monitor?.id === info.monitor && ![melt, melt2, melt3].some(m => m.stage && m.key === "win:" + info.address)) panel.idleMelt()?.sink(info) }
                function onPourNow(address, monitor, place) { if (panel.monitor?.id !== monitor) return; const m = panel.idleMelt(); if (m) m.pour(address, place); else Sea.seen(address) }
                function onRiseNow(item) { if (panel.focused) panel.rise(item) }
            }
            Connections {
                target: Verre
                function onFalling(land) { if (panel.focused) Sea.fall(panel.modelData.x + panel.width - root.edge, panel.modelData.y + root.edge, panel.modelData.y + panel.alertTop + 46, land) }
            }
            // Drops in free fall along the edge.
            readonly property var falls: Object.keys(Sea.flying).filter(k => k.startsWith("fall:")).map(k => Sea.flying[k])
                .filter(f => f.x >= modelData.x && f.x < modelData.x + width && f.y >= modelData.y && f.y < modelData.y + height)
                .map(f => ({ cx: f.x - modelData.x, cy: f.y - modelData.y, size: 11, light: .5, side: f.x - modelData.x > width - 60 ? "right" : "" }))
            Repeater {
                model: panel.falls.filter(f => !f.side)
                delegate: Rectangle { required property var modelData; x: modelData.cx - 4; y: modelData.cy - 9; width: 8; height: 18; radius: 4; color: Verre.surface; border.color: Qt.alpha(Verre.accent, .5) }
            }
            property var beadItems: []
            Repeater {
                id: beadView
                model: ScriptModel { values: Sea.items; objectProp: "id" }
                delegate: Bead { host: panel; z: 6 }
                onItemAdded: (i, item) => panel.beadItems = [...panel.beadItems, item]
                onItemRemoved: (i, item) => panel.beadItems = panel.beadItems.filter(b => b !== item)
            }
            Variants {
                id: holes
                model: panel.beadItems
                delegate: Region { required property var modelData; item: modelData }
            }
            readonly property var bulge: {
                const out = {}
                for (const b of [...beadItems, ...falls]) if (b.size > .5 && b.side) out[b.side] = Math.max(out[b.side] ?? 0, b.size + 40)
                return out
            }
            // Something dragged onto the frame: a mouth opens there. Our own file going out is not food.
            property string mouthSide: "right"
            property real mouthAt: 0
            DropArea {
                anchors.fill: parent
                enabled: !Sea.giving
                onExited: spit.restart()
                // Not on entering: the compositor first reports the middle of the screen.
                onPositionChanged: drag => {
                    const x = drag.x, y = drag.y
                    if (panel.here && Verre.stage === "mouth") {
                        const d = mouthDrawer
                        if (x < d.x - 60 || x > d.x + d.width + 60 || y < d.y - 60 || y > d.y + d.height + 60) spit.running || spit.restart()
                        else spit.stop()
                        return
                    }
                    const e = Sea.nearest({ x: 0, y: 0, width: panel.width, height: panel.height }, x, y)
                    const depth = Math.min(x, y, panel.width - x, panel.height - y)
                    if (Sea.giving || Verre.modal || depth > root.edge + 4 || !(drag.hasUrls || drag.hasText)) return
                    panel.mouthSide = e.side; panel.mouthAt = e.side === "left" || e.side === "right" ? y : x
                    Verre.open("mouth", panel.modelData.name)
                }
            }
            Timer { id: spit; interval: 260; onTriggered: if (panel.here && Verre.stage === "mouth" && !mouth.inside) Verre.stage = "" }
            // The frame leans when the desktop slides to another workspace, then settles.
            property real slosh: 0
            property int lastDesk: 0
            readonly property int deskId: monitor?.activeWorkspace?.id ?? 0
            onDeskIdChanged: {
                if (lastDesk > 0 && deskId > 0 && deskId !== lastDesk && root.edge >= 6) { lean.to = Math.min(8, root.edge * .5) * (deskId > lastDesk ? 1 : -1); sway.restart() }
                lastDesk = deskId
            }
            SequentialAnimation {
                id: sway
                NumberAnimation { id: lean; target: panel; property: "slosh"; duration: Verre.ms(150); easing.type: Easing.OutQuad }
                NumberAnimation { target: panel; property: "slosh"; to: 0; duration: Verre.ms(1300); easing.type: Easing.OutElastic; easing.amplitude: 1; easing.period: .38 }
            }
            readonly property bool onBand: {
                const p = touch.point.position, e = root.edge
                return touch.hovered && !Verre.modal && (p.x < e || p.y < e || p.x >= width - e || p.y >= height - e)
            }
            property point last
            Connections { target: touch; function onPointChanged() { if (panel.onBand) panel.last = touch.point.position } }
            property real swell: onBand && taut === 0 && Verre.cfg.bead && !root.hovering ? 1 : 0
            Behavior on swell { NumberAnimation { duration: Verre.ms(520); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
            WheelHandler {
                enabled: panel.onBand
                acceptedDevices: PointerDevice.AllDevices
                onWheel: event => {
                    if (panel.last.x >= panel.width - root.edge) root.nudge(Math.sign(event.angleDelta.y) * .02)
                    else if (panel.last.x < root.edge) Hyprland.dispatch('hl.dsp.focus({ workspace = "' + (event.angleDelta.y < 0 ? "m+1" : "m-1") + '" })')
                }
            }
            // The desktop steps back while its workspaces are laid out.
            Rectangle {
                anchors.fill: parent
                color: "#000000"
                opacity: Math.max(overviewDrawer.reveal, rewindDrawer.reveal) * .45
                visible: opacity > 0
            }
            Switch { id: flipper; panel: panel }
            Arcade { id: arcade; panel: panel; active: panel.here && Verre.stage === "games" }
            Blob {
                id: blob
                edge: Verre.frame
                radius: root.radius
                drawers: [launcherDrawer, wallsDrawer, captureDrawer, recDrawer, clipDrawer, powerDrawer, settingsDrawer, notifsDrawer,
                          osdDrawer, noticeDrawer, popDrawer, musicDrawer, soundDrawer, overviewDrawer, systemDrawer, trackDrawer, agentsDrawer, rewindDrawer, mouthDrawer, arcade.stand, flipper.stand, guideTop, guideLeft, guideRight, guideBottom]
                // One line along the frame: a running job first, else the timer.
                readonly property var task: Verre.task
                readonly property bool main: panel.modelData === root.target
                line: main && (task || Verre.timing) ? 1 : 0
                progress: task ? Math.max(0, task.value) / 100 : Verre.cfg.timerSpan > 0 ? 1 - Verre.timerLeft / Verre.cfg.timerSpan : 0
                Behavior on progress { NumberAnimation { duration: 400 } }
                Behavior on line { NumberAnimation { duration: 400 } }
                // Stepped at 30 fps: a build can last an hour.
                Timer {
                    interval: 33; repeat: true
                    running: blob.main && blob.task !== null && blob.task.value < 0
                    onTriggered: blob.comet = (Math.max(0, blob.comet) + .0035) % 1
                    onRunningChanged: if (!running) blob.comet = -1
                }
                beads: [...panel.beadItems, ...panel.falls].filter(b => b.size > .5)
                bulge: panel.bulge
                waves: Sea.wavesFor(panel.modelData.x, panel.modelData.y)
                rain: Verre.cfg.rain ? Sea.rain : 0; seed: Sea.drops
                pullSide: panel.pullSide; taut: Math.max(0, panel.taut); slosh: panel.slosh
                pull: Qt.vector4d(panel.root0.x, panel.root0.y, panel.pullTip.x, panel.pullTip.y)
                bead: Qt.vector4d(panel.last.x, panel.last.y, Math.max(0, panel.swell) * 15, 0)
                property bool bad: false
                glow: bad ? "#ff6b60" : Verre.accent
                property real age: 1
                pulse: Qt.vector4d(width - Verre.frame, panel.alertTop + 40, age, age < 1 ? 1 : 0)
                NumberAnimation {
                    id: ring
                    target: blob; property: "age"; from: 0; to: 1
                    duration: 1100
                    onFinished: blob.bad = false
                }
                Connections { target: Verre; function onPulse(bad) { if (panel.focused) { blob.bad = bad; ring.restart() } } }
            }

            // Grows and shrinks with the number of matches.
            QtObject {
                id: stage
                property var current: null
                property var pulled: null   // what the hand pulled out: the drawer grows from it
            }
            Drawer {
                id: launcherDrawer; host: stage
                edge: "top"; open: panel.here && Verre.stage === "launcher"; length: 560; depth: launcher.wanted
                Behavior on depth { NumberAnimation { duration: Verre.ms(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                Launcher { id: launcher; active: panel.here && Verre.stage === "launcher" }
            }
            Drawer { id: wallsDrawer; host: stage; edge: "top"; open: panel.here && Verre.stage === "walls"; length: 1180; depth: gallery.wanted
                Behavior on depth { NumberAnimation { duration: Verre.ms(380); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                Walls { id: gallery; output: panel.modelData; active: panel.here && Verre.stage === "walls" } }
            Drawer { id: clipDrawer; host: stage; edge: "left"; open: panel.here && Verre.stage === "clipboard"; length: Math.min((panel.height - 160) / panel.k, 760, copies.wanted); depth: 440
                Behavior on length { NumberAnimation { duration: Verre.ms(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                Clipboard { id: copies; active: panel.here && Verre.stage === "clipboard" } }
            Drawer { id: powerDrawer; host: stage; edge: "right"; open: panel.here && Verre.stage === "power"; length: 410; depth: session.wanted
                Behavior on depth { NumberAnimation { duration: Verre.ms(420); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                Power { id: session; active: panel.here && Verre.stage === "power" } }
            Drawer { id: settingsDrawer; host: stage; edge: "right"; open: panel.here && Verre.stage === "settings"; length: Math.min((panel.height - 90) / panel.k, prefs.wanted); depth: 460
                Settings { id: prefs; active: panel.here && Verre.stage === "settings" } }
            Drawer { id: notifsDrawer; host: stage; edge: "right"; open: panel.here && Verre.stage === "notifs"; start: panel.alertTop; length: Math.min((panel.height - panel.alertTop - 60) / panel.k, history.wanted); depth: 420
                Behavior on length { NumberAnimation { duration: Verre.ms(380); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                Notifs { id: history; active: panel.here && Verre.stage === "notifs" } }
            // Vertical volume gauge in the notification spot under the clock; popups slide
            // below it while it shows.
            readonly property real alertTop: root.radius + root.edge + 20
            Drawer {
                id: osdDrawer
                edge: "right"; start: panel.alertTop
                open: panel.focused && Verre.osdShown && !(panel.here && Verre.stage === "notifs")
                length: 230; depth: 62; round: 24
                Item {
                    anchors { fill: parent; margins: 14 }
                    Text {
                        id: osdText
                        anchors { top: parent.top; horizontalCenter: parent.horizontalCenter }
                        text: Math.round(Verre.osdValue * 100)
                        color: Verre.ink; font.family: Verre.face; font.pixelSize: 13
                    }
                    ShaderEffect {
                        anchors { top: osdText.bottom; bottom: osdGlyph.top; horizontalCenter: parent.horizontalCenter; margins: 7 }
                        width: 30
                        property color accent: Verre.accent
                        property size full: Qt.size(width, height)
                        property real level: Verre.osdValue
                        Behavior on level { NumberAnimation { duration: Verre.ms(420); easing.type: Easing.OutBack; easing.overshoot: 1.4 } }
                        // Tosses with each step, still when it hides.
                        property real swing: .15
                        property real phase: 0
                        NumberAnimation on phase { running: osdDrawer.live; from: 0; to: 40 * Math.PI; duration: 42000; loops: Animation.Infinite }
                        fragmentShader: Qt.resolvedUrl("shaders/vial.frag.qsb")
                    }
                    Text {
                        id: osdGlyph
                        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                        text: Verre.osdIcon
                        font.family: Verre.icons; font.pixelSize: 22; color: Verre.accent
                    }
                }
            }
            // Short confirmations ("Screenshot copied"…), in the same spot as notifications.
            Drawer {
                id: noticeDrawer
                edge: "right"; open: panel.focused && Verre.noticeShown && !(panel.here && Verre.stage === "notifs")
                start: panel.alertTop + (osdDrawer.open ? osdDrawer.fullLen + 4 : 0)
                Behavior on start { NumberAnimation { duration: Verre.ms(380); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                length: 52; depth: noteRow.width + 44; round: 22
                Row {
                    id: noteRow
                    anchors.centerIn: parent; spacing: 12
                    Text { anchors.verticalCenter: parent.verticalCenter; text: Verre.notice; color: Verre.ink; font.family: Verre.face; font.pixelSize: 14; textFormat: Text.PlainText }
                    Pill { visible: Verre.noticeUndo !== null; size: 32; icon: "undo"; text: "Undo"; onClicked: { const back = Verre.noticeUndo; Verre.noticeUndo = null; Verre.noticeShown = false; back() } }
                }
            }
            // Notification popups; the history drawer replaces them when open.
            Drawer {
                id: popDrawer
                edge: "right"
                start: panel.alertTop + (osdDrawer.open ? osdDrawer.fullLen + 4 : 0) + (noticeDrawer.open ? noticeDrawer.fullLen + 4 : 0)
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
            Drawer { id: captureDrawer; host: stage; edge: "top"; open: panel.here && Verre.stage === "capture"; length: 596; depth: 120
                Capture { id: capture; active: panel.here && Verre.stage === "capture" } }
            Connections { target: Verre; function onCaptureNow(key) { if (panel.focused) capture.run(key) } }
            Drawer {
                id: recDrawer
                edge: "top"; open: panel.focused && Verre.recording && !(panel.here && Verre.stage === "capture"); length: 150; depth: 40; round: 18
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
                        Text { text: "Stop"; color: Verre.ink; font.family: Verre.face; font.pixelSize: 14 }
                    }
                }
            }

            Drawer {
                id: musicDrawer
                edge: "bottom"; start: 0; pin: 0; round: 40
                open: panel.here && Verre.stage === "music"
                length: 440; depth: tune.wanted
                Behavior on depth { NumberAnimation { duration: Verre.ms(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.decel } }
                Music { id: tune; player: root.player; active: panel.here && Verre.stage === "music" }
            }
            // A new track shows itself for a moment in the music corner.
            Drawer {
                id: trackDrawer
                edge: "bottom"; start: 0; pin: 0; round: 34
                open: panel.focused && root.trackShown && Verre.stage === ""
                length: Math.min(380, 108 + Math.max(songTitle.implicitWidth, songArtist.implicitWidth)); depth: 74
                ClippingRectangle {
                    id: sleeve
                    x: 18; anchors.verticalCenter: parent.verticalCenter
                    width: 48; height: 48; radius: 14; color: Verre.raised
                    Image { anchors.fill: parent; source: trackDrawer.live ? root.player?.trackArtUrl ?? "" : ""; sourceSize: Qt.size(96, 96); fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: false }
                }
                Column {
                    anchors { left: sleeve.right; leftMargin: 14; right: parent.right; rightMargin: 24; verticalCenter: parent.verticalCenter }
                    Text { id: songTitle; width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: root.player?.trackTitle ?? ""; color: Verre.ink; font.family: Verre.face; font.pixelSize: 15 }
                    Text { id: songArtist; width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: root.player?.trackArtist ?? ""; color: Verre.mute; font.family: Verre.face; font.pixelSize: 12 }
                }
            }
            Drawer {
                id: soundDrawer
                edge: "bottom"; start: panel.width - fullLen; pin: 1; round: 40
                open: panel.here && Verre.stage === "sound"
                length: 400; depth: Math.min((panel.height - 160) / panel.k, mixer.wanted)
                Behavior on depth { NumberAnimation { duration: Verre.ms(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.decel } }
                Sound { id: mixer; active: panel.here && Verre.stage === "sound" }
            }
            Drawer {
                id: systemDrawer; host: stage
                edge: "left"; length: 400 + 26 * busy.busiest.length + (busy.busiest.length ? 16 : 0); depth: 430
                open: panel.here && Verre.stage === "system"
                System { id: busy; active: panel.here && Verre.stage === "system" }
            }
            Drawer {
                id: agentsDrawer; host: stage
                edge: "left"; depth: 440; length: Math.min((panel.height - 120) / panel.k, crew.wanted)
                Behavior on length { NumberAnimation { duration: Verre.ms(380); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                open: panel.here && Verre.stage === "agents"
                Agents { id: crew; active: panel.here && Verre.stage === "agents" }
            }
            Drawer {
                id: rewindDrawer; host: stage
                edge: "bottom"; length: Math.min((panel.width - 200) / panel.k, 1240); depth: 320; round: 36
                open: panel.here && Verre.stage === "rewind"
                Rewind { id: past; active: panel.here && Verre.stage === "rewind" }
            }
            Drawer {
                id: mouthDrawer
                edge: panel.mouthSide
                readonly property real wide: 24 + mouth.goals.length * 104
                start: Math.max(60, Math.min((vertical ? panel.height : panel.width) - fullLen - 60, panel.mouthAt - fullLen / 2))
                length: wide; depth: 124; round: 44
                open: panel.here && Verre.stage === "mouth"
                Mouth { id: mouth; active: panel.here && Verre.stage === "mouth"; onTook: { Sea.splash(panel.modelData.x + mouthDrawer.x + mouthDrawer.width / 2, panel.modelData.y + mouthDrawer.y + mouthDrawer.height / 2, 12); Verre.stage = "" } }
            }
            // Super+/ : every side of the frame says what it holds.
            Drawer {
                id: guideTop; edge: "top"; open: panel.here && Verre.stage === "guide"
                length: g1.wide; depth: g1.tall
                GuideSide { id: g1; columns: 2; pull: "Pull down: launcher"; rows: [["Super Space", "Launch, find, compute"], ["Super P", "Screenshot"], ["Super Y", "Wallpapers"], ["Super ⇧ P", "Screenshot and draw"]] }
            }
            Drawer {
                id: guideLeft; edge: "left"; open: guideTop.open
                length: g2.tall; depth: g2.wide
                GuideSide { id: g2; pull: "Pull high: system · low: rewind"; rows: [["Super V", "Clipboard"], ["Super Z", "Rewind the day"], ["Super ⇧ G", "Agents"]] }
            }
            Drawer {
                id: guideRight; edge: "right"; open: guideTop.open
                length: g3.tall; depth: g3.wide
                GuideSide { id: g3; pull: "Pull high: calendar · low: settings"; rows: [["Super Ctrl N", "Calendar, notifications"], ["Super N", "Do not disturb"], ["Super S", "Settings"], ["Super M", "Next mode"], ["Super X", "Power"], ["Super Alt L", "Lock"]] }
            }
            Drawer {
                id: guideBottom; edge: "bottom"; open: guideTop.open
                length: g4.wide; depth: g4.tall
                GuideSide { id: g4; columns: 2; pull: "Pull up: workspaces · corners: music and sound"; rows: [["Super Tab", "Workspaces and windows"], ["Alt Tab", "Switch window"], ["Super D", "Window into the frame"], ["Super ⇧ D", "And out again"], ["Super G", "Games, or the game's menu"], ["Super E", "Files"], ["Super T", "Terminal"], ["Super /", "This"]] }
            }
            Rectangle { anchors.fill: parent; z: -1; color: "#000000"; opacity: guideTop.reveal * .55; visible: opacity > 0 }
            Column {
                anchors.centerIn: parent
                visible: guideTop.live; opacity: Math.min(1, guideTop.reveal)
                spacing: 8
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Pull the frame, or press"; color: Verre.ink; font.family: Verre.face; font.pixelSize: 30 * panel.k; font.weight: Font.Medium }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Throw a drop to send its window across. Drop a file on the edge to keep it."; color: Qt.alpha(Verre.ink, .7); font.family: Verre.face; font.pixelSize: 15 * panel.k }
            }
            Item { focus: guideTop.open; Keys.onPressed: event => { Verre.stage = ""; event.accepted = true } }
            Drawer {
                id: overviewDrawer
                edge: "bottom"
                open: panel.here && Verre.stage === "overview"
                length: spaces.wantedWidth; depth: spaces.wantedHeight; round: 36
                Overview { id: spaces; room: (panel.width - 160) / panel.k; active: panel.here && Verre.stage === "overview" }
            }
            Binding {
                target: root; property: "inside"; when: panel.here && root.hovering
                value: music.containsMouse || sound.containsMouse || musicDrawer.hovered || soundDrawer.hovered
            }

            component Corner: MouseArea {
                id: corner
                property alias hit: area
                Item {
                    id: area
                    width: 28; height: 28
                    x: corner.onRight ? corner.width - width : 0
                    y: corner.lower ? corner.height - height : 0
                }
                required property string key
                required property string label
                // Bottom corners open their drawer on hover; the top ones only react to clicks.
                readonly property bool card: lower
                property bool onRight: false
                property bool lower: false
                readonly property bool opened: panel.here && Verre.stage === key
                readonly property int size: root.radius + root.edge
                x: onRight ? panel.width - width : 0
                y: lower ? panel.height - height : 0
                width: size
                height: size
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onEntered: if (card && !Verre.modal) Verre.open(key, panel.modelData.name)
                function stepDesk(next) { Hyprland.dispatch('hl.dsp.focus({ workspace = "' + (next ? "m+1" : "m-1") + '" })') }
                onClicked: event => {
                    if (key === "desks") Verre.open(event.button === Qt.RightButton ? "system" : "launcher", panel.modelData.name)
                    else if (key === "time") Verre.open(event.button === Qt.RightButton ? "capture" : "notifs", panel.modelData.name)
                    else if (key === "music") event.button === Qt.RightButton ? root.player?.next() : root.player?.togglePlaying()
                    else if (key === "sound") Verre.open(event.button === Qt.RightButton ? "power" : "settings", panel.modelData.name)
                }
                onWheel: event => {
                    if (key === "desks") stepDesk(event.angleDelta.y < 0)
                    else if (key === "sound") root.nudge(Math.sign(event.angleDelta.y) * .02)
                }
                Repeater {
                    model: corner.key === "desks" ? panel.desksHere.length : corner.label.length
                    delegate: Item {
                        required property int index
                        readonly property bool dot: corner.key === "desks"
                        readonly property bool active: dot && panel.desksHere[index] === panel.desk
                        readonly property int count: dot ? panel.desksHere.length : corner.label.length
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
            Corner { id: music; key: "music"; lower: true; label: "" }
            Corner { id: sound; key: "sound"; lower: true; onRight: true; label: "" }
        }
    }
}
