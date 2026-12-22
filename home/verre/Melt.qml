import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland

// Turns a window into a drop of the frame, and back. The real window waits in a hidden
// workspace; what moves here is a picture of it.
Item {
    id: m
    required property var panel
    anchors.fill: parent
    property string stage: ""              // "" | sinking | rising | pouring
    property var subject: null             // toplevel
    property string key: ""
    property rect place
    property point to
    property string side: "bottom"
    property real t: 0

    function local(at) { return Qt.point(at[0] - panel.modelData.x, at[1] - panel.modelData.y) }
    // Never longer than the second and a half after which the compositor shows the window anyway.
    function glide(time, curve) { move.duration = Math.min(900, Verre.ms(time)); move.easing.bezierCurve = curve }
    function hypr(order) { Hyprland.dispatch(order) }

    // info: a window as hyprctl describes it.
    function sink(info) {
        const w = Hyprland.toplevels.values.find(t => Sea.address(t) === info.address)
        if (!w || stage) return
        const p = local(info.at), n = Sea.sunk.length
        subject = w; key = "win:" + info.address
        place = Qt.rect(p.x, p.y, info.size[0], info.size[1])
        side = "bottom"
        to = Qt.point(panel.width * .5 + n * 26, panel.height - Verre.frame)
        Sea.pending = Object.assign({}, Sea.pending, { [key]: true })
        t = 0; stage = "sinking"
        patience.restart()
        if (view.hasContent) begin()
    }
    function rise(item) {
        if (stage) return
        const spot = Sea.spot(item, Verre.screen), side_ = spot.side
        subject = item.window; key = item.id; side = side_
        to = side_ === "left" || side_ === "right" ? Qt.point(side_ === "left" ? Verre.frame : panel.width - Verre.frame, spot.at * panel.height)
            : Qt.point(spot.at * panel.width, side_ === "top" ? Verre.frame : panel.height - Verre.frame)
        t = 1; stage = "rising"
        patience.restart()
        if (view.hasContent) begin()
    }
    // A window that has just opened, hidden where it belongs.
    function pour(address, at) {
        const w = Hyprland.toplevels.values.find(t => Sea.address(t) === "0x" + address.replace(/^0x/, ""))
        const top = Date.now() - Verre.launched < 6000, p = local([at.x, at.y])
        subject = w ?? null; key = "win:" + address
        place = Qt.rect(p.x, p.y, at.width, at.height)
        side = top ? "top" : "bottom"
        // From the launcher, or straight below where it will stand.
        to = Qt.point(top ? panel.width / 2 : Math.max(80, Math.min(panel.width - 80, p.x + at.width / 2)), top ? Verre.frame : panel.height - Verre.frame)
        t = 1; stage = "pouring"
        patience.restart()
        if (view.hasContent) begin()
    }
    // Others opening at the same time push it around: it follows its place in the layout.
    Timer { interval: 70; repeat: true; running: m.stage === "pouring"; onTriggered: Hyprland.refreshToplevels() }
    readonly property var facts: stage === "pouring" ? subject?.lastIpcObject ?? null : null
    onFactsChanged: {
        if (!facts?.at || !facts.size?.[0]) return
        const p = local(facts.at)
        if (p.x !== place.x || p.y !== place.y || facts.size[0] !== place.width || facts.size[1] !== place.height) place = Qt.rect(p.x, p.y, facts.size[0], facts.size[1])
    }
    Behavior on place { enabled: m.stage === "pouring" && m.begun; PropertyAnimation { duration: 170; easing.type: Easing.OutCubic } }
    // A picture that never comes must not hold the window back.
    Timer { id: patience; interval: m.stage === "pouring" ? 16 : 260; onTriggered: m.begin() }
    property bool begun: false
    function begin() {
        if (begun || !stage) return
        begun = true
        patience.stop()
        const who = key.slice(4)
        if (stage === "sinking") {
            Verre.sound("sink")
            hypr('hl.dsp.window.move({ window = "address:' + who + '", workspace = "' + Sea.deep + '", follow = false })')
            move.from = 0; move.to = 1; glide(680, [.45, 0, .25, 1, 1, 1])
            move.restart()
        } else if (stage === "pouring") {
            Verre.sound("pour")
            Sea.splash(to.x + panel.modelData.x, to.y + panel.modelData.y, 7, true)
            move.from = 1; move.to = 0; glide(330, [.3, .3, .15, 1, 1, 1])
            move.restart()
        } else {
            // Where will the layout put it? Tried and undone within one compositor step, so
            // nothing of it is ever drawn; the window itself only comes at the end.
            const w = 'window = "address:' + who + '"'
            probe.command = ["sh", "-c", 'hyprctl eval "$1" >/dev/null && cat "$XDG_RUNTIME_DIR/verre-rise"', "sh",
                'hl.dispatch(hl.dsp.window.move({ ' + w + ', workspace = ' + desk + ', follow = false })); local w = hl.get_window("address:' + who + '"); '
                + 'local f = io.open(os.getenv("XDG_RUNTIME_DIR") .. "/verre-rise", "w"); f:write(w.at.x, " ", w.at.y, " ", w.size.x, " ", w.size.y); f:close(); '
                + 'hl.dispatch(hl.dsp.window.move({ ' + w + ', workspace = "' + Sea.deep + '", follow = false }))']
            probe.running = true
        }
    }
    readonly property int desk: panel.monitor?.activeWorkspace?.id ?? 1
    Process {
        id: probe
        stdout: StdioCollector {
            onStreamFinished: {
                const g = text.trim().split(" ").map(Number)
                if (g.length === 4 && g.every(isFinite)) { const p = m.local(g); m.place = Qt.rect(p.x, p.y, g[2], g[3]) }
                else m.place = Qt.rect(m.panel.width * .2, m.panel.height * .2, m.panel.width * .6, m.panel.height * .6)
                Sea.pending = Object.assign({}, Sea.pending, { [m.key]: true })
                Verre.sound("pour")
                Sea.splash(m.to.x + m.panel.modelData.x, m.to.y + m.panel.modelData.y, 6, true)
                move.from = 1; move.to = 0; glide(660, [.3, 0, .1, 1, 1, 1])
                move.restart()
            }
        }
    }
    NumberAnimation {
        id: move
        target: m; property: "t"
        easing.type: Easing.BezierSpline
        onFinished: {
            const who = m.key.slice(4)
            if (m.stage === "sinking") {
                Sea.pending = Object.assign({}, Sea.pending, { [m.key]: false })
                Sea.splash(m.to.x + m.panel.modelData.x, m.to.y + m.panel.modelData.y, 11, true)
                m.done()
            } else if (m.stage === "pouring") {
                // The window takes over at once: any longer and one waits for an animation.
                Sea.seen(who)
                jelly.restart(); fade.restart()
            } else {
                // The window arrives under its picture, which then fades.
                Quickshell.execDetached(["hyprctl", "eval", 'hl.dispatch(hl.dsp.window.move({ window = "address:' + who + '", workspace = ' + m.desk + ', follow = false })); hl.dispatch(hl.dsp.focus({ window = "address:' + who + '" }))'])
                fade.restart()
            }
        }
    }
    // It lands with weight: spreads a little, springs back.
    property real squash: 0
    SequentialAnimation {
        id: jelly
        NumberAnimation { target: m; property: "squash"; to: 1; duration: Math.min(70, Verre.ms(60)); easing.type: Easing.OutQuad }
        NumberAnimation { target: m; property: "squash"; to: 0; duration: Math.min(200, Verre.ms(170)); easing.type: Easing.OutBack; easing.overshoot: 2.6 }
    }
    SequentialAnimation {
        id: fade
        PauseAnimation { duration: m.stage === "pouring" ? 40 : 240 }
        NumberAnimation { target: shape; property: "opacity"; to: 0; duration: m.stage === "pouring" ? 130 : 180; easing.type: Easing.InOutQuad }
        ScriptAction { script: { Sea.pending = Object.assign({}, Sea.pending, { [m.key]: false }); m.done() } }
    }
    function done() { stage = ""; turn = 0; blank = false; begun = false; subject = null; t = 0; squash = 0; shape.opacity = 1 }

    // Two pictures taking turns. While it pours the program is still drawing its first frames, and
    // one view kept live only fills in what changed since, on top of nothing: each is taken anew,
    // whole, and shown once it is there.
    property int turn: 0
    property bool blank: false
    component Shot: ScreencopyView {
        property bool on: false
        width: Math.max(1, m.place.width); height: Math.max(1, m.place.height)
        captureSource: m.stage && on ? m.subject?.wayland ?? null : null
        live: false; visible: false
    }
    Shot { id: view; on: m.turn === 0 || !m.blank; onHasContentChanged: if (hasContent && m.stage) { if (m.begun) m.turn = 0; else m.begin() } }
    Shot { id: second; on: m.stage === "pouring" && m.begun && (m.turn === 1 || !m.blank); onHasContentChanged: if (hasContent && m.stage === "pouring") m.turn = 1 }
    Timer { interval: 60; repeat: true; running: m.stage === "pouring" && m.begun && !fade.running; onTriggered: { m.blank = true; m.blank = false } }
    // Not cached: two screens sharing one texture take the whole shell down.
    Image { id: light; visible: false; width: 400; height: 225; asynchronous: true; cache: false; fillMode: Image.PreserveAspectCrop; source: Verre.cfg.wallpaperThumb ? "file://" + Verre.cfg.wallpaperThumb : "" }
    ShaderEffectSource { id: wall; sourceItem: light; live: false; mipmap: true; visible: false; Connections { target: light; function onStatusChanged() { wall.scheduleUpdate() } } }
    ShaderEffectSource { id: picture; sourceItem: !m.stage ? null : m.turn ? second : view; live: true; mipmap: true; visible: false; width: 1; height: 1 }
    ShaderEffect {
        id: shape
        anchors.fill: parent
        visible: m.begun && m.stage !== "" && !(m.stage !== "sinking" && !move.running && m.t === 1)
        mesh: GridMesh { resolution: Qt.size(36, 36) }
        property var source: picture
        property color surface: Verre.surface
        property color accent: Verre.accent
        property vector4d rect: Qt.vector4d(m.place.x, m.place.y, m.place.width, m.place.height)
        property point to: m.to
        property real t: m.t
        property real squash: m.squash
        property var behind: wall
        property real glass: m.stage === "pouring" ? 1 : 0
        property size full: Qt.size(m.width, m.height)
        property real side: ["top", "bottom", "left", "right"].indexOf(m.side)
        vertexShader: Qt.resolvedUrl("shaders/melt.vert.qsb")
        fragmentShader: Qt.resolvedUrl("shaders/melt.frag.qsb")
    }
    // Its icon rides in the glass until the program has something to show.
    Image {
        readonly property string app: m.subject?.wayland?.appId ?? ""
        // Same path as the middle of the melting shape (shaders/melt.vert).
        readonly property real run: { const k = Math.max(0, Math.min(1, m.t * 1.6 - .3)), s = Math.max(0, Math.min(1, (m.t - .12) / .38)); return k * k * (3 - 2 * k) * s * s * (3 - 2 * s) }
        readonly property real big: Math.min(84, m.place.height * .3)
        x: (m.place.x + m.place.width / 2) * (1 - run) + m.to.x * run - width / 2
        y: (m.place.y + m.place.height / 2) * (1 - run) + m.to.y * run - height / 2
        width: big; height: big
        scale: .25 + .75 * Math.min(1, (1 - m.t) * 1.7)
        visible: shape.visible && opacity > 0
        opacity: m.stage === "pouring" ? Math.min(1, Math.max(0, (m.t - .10) * 5)) : m.stage === "sinking" ? Math.min(1, Math.max(0, (m.t - .35) * 4)) * (1 - Math.max(0, m.t - .9) * 10) : 0
        sourceSize: Qt.size(168, 168); asynchronous: true; cache: false
        source: m.stage && app ? Quickshell.iconPath(DesktopEntries.heuristicLookup(app)?.icon || app, true) : ""
    }
}
