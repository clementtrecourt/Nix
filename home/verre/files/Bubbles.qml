import QtQuick

// What takes the room: every entry of the folder as a ball of glass, sized by all it holds. They
// swell as du finds out.
Item {
    id: b
    required property var folder
    property bool on: false
    visible: folder.mode === "weight"
    property var sizes: ({})
    property real total: 0
    property bool done: false
    property var laid: []                // {item, size, x, y, r}, in px
    readonly property int most: 36
    function ball(path) { for (let i = 0; i < all.count; i++) if (all.itemAt(i).path === path) return all.itemAt(i); return null }

    onOnChanged: if (on) weigh()
    Connections { target: b.folder; function onItemsChanged() { if (b.on) b.weigh() } function onAtChanged() {} }
    onWidthChanged: lay.restart()
    onHeightChanged: lay.restart()
    function weigh() {
        sizes = ({}); total = 0; done = false
        for (const i of folder.items) if (!i.dir) sizes[i.path] = i.size
        lay.restart()
        Hands.ask({ do: "weights", window: folder.windowKey, path: folder.path })
    }
    Connections {
        target: Hands
        enabled: b.on
        function onWeighed(window, path, entry, size, whole) {
            if (window !== b.folder.windowKey || path !== b.folder.path) return
            if (whole) { b.total = size; b.done = true } else b.sizes[entry] = size
            lay.running || lay.start()
        }
    }
    Timer { id: lay; interval: 140; onTriggered: b.pack() }
    // Largest in the middle, each next one touching two that are there, as near as it fits.
    function pack() {
        if (width < 50 || height < 50) return
        const known = folder.rows.filter(i => sizes[i.path] > 0).map(i => ({ item: i, size: sizes[i.path] })).sort((p, q) => q.size - p.size)
        const shown = known.slice(0, most), rest = known.slice(most)
        if (rest.length) shown.push({ item: { path: "", name: rest.length + " smaller ones", dir: false, kind: "file", size: 0, time: 0 }, size: rest.reduce((t, i) => t + i.size, 0) })
        if (!shown.length) { laid = []; return }
        const top = Math.sqrt(shown[0].size), wide = width / height, put = []
        for (const s of shown) {
            const r = Math.max(.085, Math.sqrt(s.size) / top) + .012
            let best = null
            if (!put.length) best = { x: 0, y: 0 }
            else if (put.length === 1) best = { x: put[0].r + r, y: 0 }
            else for (let i = 0; i < put.length; i++) for (let j = i + 1; j < put.length; j++) {
                const p = put[i], q = put[j], a = p.r + r, c = q.r + r, dx = q.x - p.x, dy = q.y - p.y, d = Math.hypot(dx, dy)
                if (d > a + c || d < 1e-6) continue
                const t = (a * a - c * c + d * d) / (2 * d), hh = a * a - t * t
                if (hh < 0) continue
                for (const sgn of [1, -1]) {
                    const x = p.x + (t * dx - sgn * Math.sqrt(hh) * dy) / d, y = p.y + (t * dy + sgn * Math.sqrt(hh) * dx) / d
                    const far = Math.hypot(x / wide, y)
                    if (best && far >= best.far) continue
                    if (put.every(o => Math.hypot(o.x - x, o.y - y) > o.r + r - 1e-4)) best = { x, y, far }
                }
            }
            if (best) put.push({ x: best.x, y: best.y, r, item: s.item, size: s.size })
        }
        const l = Math.min(...put.map(o => o.x - o.r)), rr = Math.max(...put.map(o => o.x + o.r)), t = Math.min(...put.map(o => o.y - o.r)), bb = Math.max(...put.map(o => o.y + o.r))
        const k = Math.min((width - 50) / (rr - l), (height - 96) / (bb - t), Math.min(width, height) * .30)
        laid = put.map(o => ({ item: o.item, size: o.size, x: width / 2 + (o.x - (l + rr) / 2) * k, y: height / 2 + 18 + (o.y - (t + bb) / 2) * k, r: (o.r - .012) * k }))
    }
    property real phase: 0
    NumberAnimation on phase { running: b.on; from: 0; to: 2 * Math.PI; duration: 5000; loops: Animation.Infinite }
    Repeater {
        id: all
        model: b.laid.length
        delegate: Item {
            id: ball
            required property int index
            readonly property var it: b.laid[index]
            readonly property string path: it?.item.path ?? ""
            readonly property bool chosen: b.folder.active && path !== "" && b.folder.here?.path === path
            readonly property bool taken: !!b.folder.picked[path]
            property real r: it?.r ?? 0
            property real cx: it?.x ?? b.width / 2
            property real cy: it?.y ?? b.height / 2
            Behavior on r { SpringAnimation { spring: 3; damping: .34 } }
            Behavior on cx { SpringAnimation { spring: 2.6; damping: .36 } }
            Behavior on cy { SpringAnimation { spring: 2.6; damping: .36 } }
            property real born: 0
            NumberAnimation on born { from: 0; to: 1; duration: Verre.ms(520); easing.type: Easing.OutBack }
            width: 2 * Math.max(0, r) * born; height: width; x: cx - width / 2; y: cy - height / 2
            property var info: null
            function look() { info = it && path ? Object.assign({}, Hands.peek(it.item)) : null }
            onPathChanged: look()
            Component.onCompleted: look()
            Connections { target: Hands; function onPeeked(p) { if (p === ball.path) ball.look() } }
            Image { id: pic; visible: false; asynchronous: true; mipmap: true; cache: false; source: ball.info?.thumb || ball.info?.inside?.[0] ? Hands.url(ball.info.thumb || ball.info.inside[0]) : ""; sourceSize.width: 512; fillMode: Image.PreserveAspectCrop; width: 256; height: 256 }
            ShaderEffectSource { id: skin; sourceItem: pic.status === Image.Ready ? pic : null; live: false; mipmap: true; visible: false; onSourceItemChanged: scheduleUpdate() }
            ShaderEffect {
                anchors.fill: parent
                property var source: skin
                property color accent: Verre.accent
                property size full: Qt.size(width, height)
                property vector2d sun: Verre.sun
                property real hot: touch.containsMouse || ball.chosen || ball.taken ? 1 : 0
                Behavior on hot { NumberAnimation { duration: 160 } }
                property real has: pic.status === Image.Ready ? .75 : 0
                property real deep: ball.it?.item.dir ? 1 : .35
                property real phase: b.phase + ball.index
                fragmentShader: Qt.resolvedUrl("shaders/bubble.frag.qsb")
            }
            Rectangle { anchors { fill: parent; margins: -3 } radius: width / 2; color: "transparent"; border { width: 2; color: Verre.accent } visible: ball.chosen || ball.taken }
            Column {
                anchors.centerIn: parent
                width: parent.width * .82
                visible: ball.r > 34
                Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideMiddle; textFormat: Text.PlainText; text: ball.it?.item.name ?? ""; color: Verre.ink; font.family: Verre.face; font.pixelSize: Math.max(11, Math.min(20, ball.r * .19)); font.weight: Font.Medium; style: Text.Outline; styleColor: Qt.alpha("#000000", .45) }
                Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: Hands.weight(ball.it?.size ?? 0); color: Qt.alpha(Verre.ink, .9); font.family: Verre.face; font.pixelSize: Math.max(10, Math.min(16, ball.r * .15)); style: Text.Outline; styleColor: Qt.alpha("#000000", .45) }
            }
            MouseArea {
                id: touch
                anchors.fill: parent; hoverEnabled: true
                enabled: ball.path !== ""
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                readonly property int row: b.folder.rows.findIndex(i => i.path === ball.path)
                onPressed: e => {
                    if (e.button === Qt.RightButton) { b.folder.go(row); const p = mapToItem(b.folder, e.x, e.y); b.folder.asked(ball.it.item, p.x, p.y) }
                    else if (e.modifiers & Qt.ControlModifier) b.folder.flip(row)
                    else b.folder.go(row)
                }
                onDoubleClicked: e => { if (e.button === Qt.LeftButton) b.folder.opened(ball.it.item) }
            }
        }
    }
    Text {
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 16 }
        text: b.done ? Hands.weight(b.total) + " in here" : "Weighing…"
        color: Qt.alpha(Verre.ink, .82); font.family: Verre.face; font.pixelSize: 15
    }
}
