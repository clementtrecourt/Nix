import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets

// One bead on the frame: a window put away, something the frame keeps, or an agent at work.
// Click or pull it out to get it back, throw it to send it across the screens.
Item {
    id: b
    required property var modelData
    required property var host
    readonly property var item: modelData
    readonly property string kind: item.kind
    readonly property var agent: item.agent ?? null
    readonly property bool running: agent?.state === "running"
    readonly property var flight: Sea.flying[item.id] ?? null
    readonly property var spot: Sea.spot(item, Verre.screen)
    readonly property real ox: host.modelData.x
    readonly property real oy: host.modelData.y
    readonly property bool here: flight ? Math.abs(flight.x - ox - host.width / 2) < host.width / 2 + 40 && Math.abs(flight.y - oy - host.height / 2) < host.height / 2 + 40
        : spot.screen === host.modelData.name
    readonly property bool shown: here && !Sea.pending[item.id] && !(host.here && Verre.modal) && !held
    property bool held: false              // being pulled: the thread of glass stands in for it

    // Place on the inner edge of the frame. A lap goes around its rectangle, clockwise from the top left.
    readonly property real e: Verre.frame
    readonly property point home: {
        const w = host.width - 2 * e, h = host.height - 2 * e
        if (spot.side === "lap") {
            let s = spot.at * 2 * (w + h)
            if (s < w) return Qt.point(e + s, e)
            if ((s -= w) < h) return Qt.point(e + w, e + s)
            if ((s -= h) < w) return Qt.point(e + w - s, e + h)
            return Qt.point(e, e + h - (s - w))
        }
        return spot.side === "left" || spot.side === "right" ? Qt.point(spot.side === "left" ? e : e + w, spot.at * host.height)
            : Qt.point(spot.at * host.width, spot.side === "top" ? e : e + h)
    }
    // Slides when its neighbours make room; an agent on its lap already moves by itself.
    property real sx: home.x
    property real sy: home.y
    Behavior on sx { enabled: !b.running; NumberAnimation { duration: Verre.ms(420); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
    Behavior on sy { enabled: !b.running; NumberAnimation { duration: Verre.ms(420); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
    readonly property real cx: flight ? flight.x - ox : sx
    readonly property real cy: flight ? flight.y - oy : sy
    readonly property string side: flight ? "" : spot.side === "lap" ? (cy <= e + 1 ? "top" : cy >= host.height - e - 1 ? "bottom" : cx <= e + 1 ? "left" : "right") : spot.side
    property real size: !shown ? 0 : flight ? 20 : (running ? 8 : 20) + (hover.containsMouse ? 4 : 0)
    Behavior on size { NumberAnimation { duration: Verre.ms(460); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
    // Agents glow; one that waits for its human breathes.
    property real breath: 1
    SequentialAnimation on breath {
        running: b.agent?.state === "waiting" && b.shown && !Verre.quiet
        loops: Animation.Infinite
        NumberAnimation { to: .35; duration: 900; easing.type: Easing.InOutSine }
        NumberAnimation { to: 1; duration: 900; easing.type: Easing.InOutSine }
    }
    readonly property real light: !agent ? 0 : running ? 1 : agent.state === "waiting" ? .55 * breath : .16

    x: cx - 24; y: cy - 24
    // Kept while held, though the bead itself has shrunk: losing its input area would end the grab.
    width: size > 1 || hover.pressed ? 48 : 0; height: width
    readonly property alias hot: hover.containsMouse

    // Over the desktop there is no frame to merge with: it carries its own glass.
    Rectangle {
        id: drop
        anchors.centerIn: parent
        visible: b.flight !== null && b.size > 1
        width: b.size * 2; height: width; radius: width / 2
        color: Verre.surface
        border.color: Qt.alpha(Verre.accent, .55)
        readonly property real speed: b.flight ? Math.hypot(b.flight.vx, b.flight.vy) : 0
        // Drawn out along its path.
        rotation: b.flight ? Math.atan2(b.flight.vy, b.flight.vx) * 180 / Math.PI : 0
        transform: Scale { origin.x: b.size; origin.y: b.size; xScale: 1 + Math.min(.45, drop.speed / 6000); yScale: 1 / (1 + Math.min(.45, drop.speed / 6000)) }
    }
    Item {
        id: face
        anchors.centerIn: parent
        width: 24; height: 24
        // Towards the inside of the screen, where the bead stands out.
        anchors.horizontalCenterOffset: b.side === "left" ? 6 : b.side === "right" ? -6 : 0
        anchors.verticalCenterOffset: b.side === "top" ? 6 : b.side === "bottom" ? -6 : 0
        visible: !b.running
        opacity: Math.max(0, (b.size - 10) / 10); scale: b.size / 20
        ClippingRectangle {
            anchors.fill: parent; color: "transparent"
            // Pictures are round like the drop; program icons keep their shape.
            radius: b.item.file?.kind === "picture" ? width / 2 : 0
            Image {
                id: art
                anchors.fill: parent
                sourceSize: Qt.size(48, 48); asynchronous: true; cache: false
                fillMode: Image.PreserveAspectCrop
                source: b.kind === "window" ? Quickshell.iconPath(DesktopEntries.heuristicLookup(b.item.app)?.icon || b.item.app, true)
                    : b.item.file?.kind === "picture" ? "file://" + b.item.file.path : ""
            }
        }
        Text {
            anchors.centerIn: parent
            visible: art.status !== Image.Ready
            text: b.kind === "window" ? "web_asset" : b.agent ? ({ waiting: "front_hand", done: "check", failed: "priority_high" })[b.agent.state] ?? "" : ({ folder: "folder", text: "notes", link: "link", picture: "image" })[b.item.file?.kind] ?? "draft"
            font.family: Verre.icons; font.pixelSize: 20
            color: b.agent?.state === "failed" ? "#ff8a80" : Verre.accent
        }
    }
    Rectangle {
        readonly property bool up: b.side === "bottom"
        x: b.side === "left" ? 58 : b.side === "right" ? -width - 10 : (48 - width) / 2
        y: b.side === "top" ? 58 : up ? -height - 10 : (48 - height) / 2
        width: Math.min(320, tip.implicitWidth + 24); height: 32; radius: 16
        color: Verre.surface; border.color: Qt.alpha(Verre.accent, .3)
        opacity: hover.containsMouse && !hover.pressed ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Verre.ms(160) } }
        Text { id: tip; anchors { fill: parent; leftMargin: 12; rightMargin: 12 } verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight; textFormat: Text.PlainText; text: b.item.name; color: Verre.ink; font.family: Verre.face; font.pixelSize: 13 }
    }

    // A file leaves as a real drag, so any program takes it.
    Item {
        id: parcel
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction
        Drag.mimeData: b.item.file ? ({ "text/uri-list": "file://" + encodeURI(b.item.file.path).replace(/#/g, "%23") + "\r\n", "text/plain": b.item.file.path }) : ({})
        Drag.onDragFinished: { Sea.giving = false; b.held = false }
    }
    MouseArea {
        id: hover
        anchors.fill: parent
        enabled: b.shown || pressed
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        property point last
        property real at: 0
        property real vx: 0
        property real vy: 0
        property bool pulled: false
        onPressedChanged: b.host.holding = pressed && b.kind !== "file"
        onPressed: event => { pulled = false; vx = vy = 0; at = Date.now(); last = mapToItem(b.host.contentItem, event.x, event.y) }
        onPositionChanged: event => {
            if (!pressed || pressedButtons & Qt.RightButton) return
            const p = mapToItem(b.host.contentItem, event.x, event.y), t = Date.now(), dt = Math.max(4, t - at) / 1000
            vx = vx * .6 + (p.x - last.x) / dt * .4; vy = vy * .6 + (p.y - last.y) / dt * .4
            last = p; at = t
            const far = Math.hypot(p.x - b.sx, p.y - b.sy)
            if (!pulled && far < 14) return
            pulled = true
            if (b.kind === "file") {
                if (far > 34 && !Sea.giving) { Sea.giving = true; b.held = true; parcel.Drag.active = true }
                return
            }
            b.held = true
            b.host.stretch(b.side, Qt.point(b.sx, b.sy), p, b.kind === "window" ? "web_asset" : "forum", b.kind === "window" ? art.source : "")
        }
        onReleased: event => {
            parcel.Drag.active = false
            if (!pulled) return
            const speed = Math.hypot(vx, vy), ripe = b.host.ripe
            b.host.letGo()
            b.held = false
            if (b.kind === "file") return
            // Thrown: it flies. Pulled out far enough: it opens.
            if (speed > 1300 && b.kind === "window") Sea.toss(b.item.id, last.x + b.ox, last.y + b.oy, vx, vy)
            else if (ripe) b.open()
        }
        onCanceled: { if (pulled) b.host.letGo(); b.held = false }
        onClicked: event => {
            if (pulled) return
            if (event.button === Qt.LeftButton) b.open()
            else if (b.kind === "file") Sea.forget(b.item.id)
            else if (b.kind === "window") b.item.window.wayland?.close()
        }
    }
    function open() {
        if (kind === "window") host.rise(item)
        else if (kind === "file") Verre.launch(["xdg-open", item.file.path])
        else { Sea.agentShown = agent.id; Verre.open("agents", host.modelData.name) }
    }
}
