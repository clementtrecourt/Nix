import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// Alt+Tab: the windows as slabs of glass standing on the frame, last used first. A quick tap goes
// straight to the previous one and shows nothing.
Item {
    id: w
    required property var panel
    readonly property bool active: Sea.flipping && panel.focused
    anchors.fill: parent
    readonly property real unit: Math.min(width / 1920, height / 1080)
    readonly property real tall: 290 * unit
    property var list: []
    readonly property int at: Sea.flipAt
    property real there: 0
    property bool up: false
    Timer { id: wait; interval: 130; onTriggered: { w.list = Sea.flipList; w.pos = w.at; w.up = true } }
    onActiveChanged: if (active) wait.restart(); else { wait.stop(); up = false }
    onUpChanged: { rise.to = up ? 1 : 0; rise.duration = Verre.ms(up ? 320 : 170); rise.restart() }
    NumberAnimation { id: rise; target: w; property: "there"; easing.type: Easing.OutCubic }
    visible: there > 0
    onVisibleChanged: if (!visible) list = []

    property real pos: 0
    Behavior on pos { enabled: w.up; SpringAnimation { spring: 6; damping: .46; mass: .6; epsilon: .001 } }
    onAtChanged: if (up) pos = at
    function wide(t) { const s = t.lastIpcObject?.size ?? [16, 10]; return tall * Math.max(.62, Math.min(1.85, s[0] / Math.max(1, s[1]))) }
    // Middles of the slabs in a row, however wide each is.
    readonly property var middles: { const out = [0]; for (let i = 1; i < list.length; i++) out.push(out[i - 1] + (wide(list[i - 1]) + wide(list[i])) * .39 + 34 * unit); return out }
    function middle(p) { const i = Math.max(0, Math.min(middles.length - 1, Math.floor(p))), a = middles[i] ?? 0, b = middles[Math.min(middles.length - 1, i + 1)] ?? a; return a + (b - a) * (p - i) }
    readonly property var chosen: list[at] ?? null

    Rectangle { anchors.fill: parent; color: "#000000"; opacity: .5 * w.there }
    MouseArea { anchors.fill: parent; enabled: w.up; onClicked: Sea.land(false); onWheel: event => Sea.flip(event.angleDelta.y < 0 ? 1 : -1) }
    Repeater {
        model: w.list.length
        delegate: Item {
            id: slab
            required property int index
            readonly property var win: w.list[index]
            readonly property real d: index - w.pos
            readonly property real away: Math.min(1, Math.abs(d))
            readonly property bool near: Math.abs(d) < 5
            z: 20 - Math.abs(d)
            visible: near
            width: w.wide(win); height: w.tall
            x: w.width / 2 + w.middle(index) - w.middle(w.pos) - width / 2
            y: w.height - Verre.frame - 20 * w.unit - height + (1 - w.there) * (120 + 60 * Math.abs(d)) * w.unit
            transformOrigin: Item.Bottom
            scale: 1 - .24 * away
            opacity: Math.min(1, 5 - Math.abs(d)) * Math.min(1, w.there * 1.6)
            transform: Rotation { origin.x: slab.width / 2; origin.y: slab.height / 2; axis { x: 0; y: 1; z: 0 } angle: -(slab.d < 0 ? -1 : 1) * slab.away * 14 }
            ScreencopyView { id: view; width: slab.width * 2; height: slab.height * 2; visible: false; captureSource: slab.near ? slab.win?.wayland ?? null : null; live: w.up && slab.index === w.at }
            ShaderEffectSource { id: shot; sourceItem: view; live: true; mipmap: true; visible: false; width: 1; height: 1 }
            ShaderEffect {
                readonly property real pad: 40
                anchors { fill: parent; margins: -pad }
                property var source: shot
                property color accent: Verre.accent
                property size full: Qt.size(width, height)
                property vector2d sun: Verre.sun
                property real tilt: Math.max(-1, Math.min(1, -slab.d * .7))
                property real chosen: 1 - slab.away
                property real has: view.hasContent ? 1 : 0
                fragmentShader: Qt.resolvedUrl("shaders/slab.frag.qsb")
            }
            Image {
                readonly property string app: slab.win?.wayland?.appId ?? ""
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 14 }
                width: 40 * w.unit; height: width; sourceSize: Qt.size(96, 96); asynchronous: true; cache: false
                source: Quickshell.iconPath(DesktopEntries.heuristicLookup(app)?.icon || app, true)
            }
            MouseArea { anchors.fill: parent; enabled: w.up; onClicked: { Sea.flipAt = slab.index; Sea.land(true) } }
        }
    }
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: w.height - Verre.frame - w.tall - 118 * w.unit + 20 * (1 - w.there)
        opacity: w.there; spacing: 4
        Text { anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(implicitWidth, w.width * .6); elide: Text.ElideRight; textFormat: Text.PlainText; text: w.chosen?.title ?? ""; color: Verre.ink; font.family: Verre.face; font.pixelSize: 26 * w.unit; font.weight: Font.Medium }
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: w.chosen ? "Workspace " + (w.chosen.workspace?.name ?? "").replace(/^special:/, "") : ""; color: Verre.mute; font.family: Verre.face; font.pixelSize: 15 * w.unit }
    }
    readonly property var stand: QtObject {
        readonly property string edge: "bottom"
        readonly property bool live: w.visible && w.there > .02 && w.chosen !== null
        readonly property real slip: Math.min(1, Math.abs(w.at - w.pos))
        readonly property real shown: -Verre.fillet + (Verre.fillet + 14 * w.unit) * w.there * (1 - .7 * slip)
        readonly property real bw: (w.chosen ? w.wide(w.chosen) : 300) + 56 - 110 * slip
        readonly property real bh: 200 + Verre.frame + shown
        readonly property real bx: w.width / 2 - bw / 2
        readonly property real by: w.height - Verre.frame - shown
        readonly property real tip: 30
    }
}
