import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Bottom drawer: the day as a line. Slide along it to see how the desktop was laid out, let go
// or press Enter to have it back. Windows opened since are left alone.
Item {
    id: r
    property bool active: false
    anchors.fill: parent
    property var notes: []
    property int at: 0
    readonly property var note: notes[at] ?? null
    readonly property real opens: notes.length ? notes[0].at : 0
    readonly property real span: Math.max(600, (notes.length, Date.now() / 1000) - opens)
    onActiveChanged: if (active) { forceActiveFocus(); reader.running = true }
    Process {
        id: reader
        command: ["python3", Quickshell.shellDir + "/control/history.py", "day"]
        stdout: StdioCollector { onStreamFinished: { r.notes = JSON.parse(text || "[]"); r.at = Math.max(0, r.notes.length - 1) } }
    }
    Process {
        id: worker
        stdout: StdioCollector {
            onStreamFinished: {
                const got = JSON.parse(text || "{}")
                for (const w of got.launch ?? []) {
                    const app = DesktopEntries.heuristicLookup(w.c)
                    if (!app) { console.log("rewind: no launcher for", w.c); continue }
                    const dir = w.d && w.c === "kitty" ? ["kitty", "-d", w.d] : app.command
                    // Started by the compositor, which puts it straight in its workspace.
                    const line = Array.from(dir).map(p => "'" + p.replace(/'/g, "'\\''") + "'").join(" ")
                    Hyprland.dispatch('hl.dsp.exec_cmd("' + line.replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '", { workspace = "' + (w.w > 0 ? w.w : w.n) + ' silent" })')
                }
                Verre.say("Back to " + r.clock(r.landed) + (got.launch?.length ? " · reopening " + got.launch.length : ""))
            }
        }
    }
    property real landed: 0
    function clock(t) { return Qt.formatTime(new Date(t * 1000), "HH:mm") }
    function back() {
        if (!note) return
        landed = note.at
        worker.command = ["python3", Quickshell.shellDir + "/control/history.py", "back", String(note.at)]
        worker.running = true
        Verre.stage = ""
    }
    function step(n) { at = Math.max(0, Math.min(notes.length - 1, at + n)) }
    function seek(x) {
        const t = opens + span * Math.max(0, Math.min(1, x / line.width))
        let i = 0
        while (i + 1 < notes.length && notes[i + 1].at <= t) i++
        at = i
    }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) Verre.stage = ""
        else if (event.key === Qt.Key_Left) step(-1)
        else if (event.key === Qt.Key_Right) step(1)
        else if (event.key === Qt.Key_Home) at = 0
        else if (event.key === Qt.Key_End) at = notes.length - 1
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) back()
        else return
        event.accepted = true
    }
    Text {
        id: hour
        anchors { left: parent.left; leftMargin: 30; top: parent.top; topMargin: 14 }
        text: r.note ? r.clock(r.note.at) : "--:--"
        color: Verre.accent; font.family: Verre.face; font.pixelSize: 58; font.weight: Font.Light; font.letterSpacing: -2
    }
    Text {
        anchors { right: parent.right; rightMargin: 30; baseline: hour.baseline }
        text: r.notes.length ? "Enter brings it back" : "The day starts being remembered now"
        color: Verre.mute; font.family: Verre.face; font.pixelSize: 13
    }
    // The desktop as it was: one card per workspace, windows as panes with their app.
    readonly property var desks: {
        const by = {}
        for (const w of note?.windows ?? []) (by[w.n] = by[w.n] ?? []).push(w)
        return Object.keys(by).sort((a, b) => (parseInt(a) || 99) - (parseInt(b) || 99)).map(n => ({ name: n, windows: by[n] }))
    }
    Row {
        id: cards
        anchors { horizontalCenter: parent.horizontalCenter; top: hour.bottom; topMargin: 8 }
        spacing: 14
        readonly property real cell: Math.min(236, (r.width - 60 - (r.desks.length - 1) * 14) / Math.max(1, r.desks.length))
        Repeater {
            model: r.desks
            delegate: Rectangle {
                id: card
                required property var modelData
                width: cards.cell; height: cards.cell * 9 / 16
                radius: 16; color: Verre.raised; clip: true
                // Panes are placed inside the box their monitor's windows span.
                readonly property var box: {
                    const s = Quickshell.screens.find(s => modelData.windows[0].p[0] >= s.x && modelData.windows[0].p[0] < s.x + s.width) ?? Quickshell.screens[0]
                    return { x: s.x, y: s.y, k: width / s.width }
                }
                Repeater {
                    model: card.modelData.windows
                    delegate: Rectangle {
                        id: pane
                        required property var modelData
                        x: Math.max(3, (modelData.p[0] - card.box.x) * card.box.k); y: Math.max(3, (modelData.p[1] - card.box.y) * card.box.k)
                        width: Math.min(card.width - x - 3, modelData.s[0] * card.box.k); height: Math.min(card.height - y - 3, modelData.s[1] * card.box.k)
                        radius: 8; color: Qt.alpha(Verre.accent, .13); border.color: Qt.alpha(Verre.accent, .4)
                        // Dimmed when it has been closed since.
                        opacity: Hyprland.toplevels.values.some(t => Sea.address(t) === modelData.a) ? 1 : .5
                        Text { anchors.centerIn: parent; anchors.verticalCenterOffset: parent.height > 60 ? -8 : 0; visible: app.status !== Image.Ready; text: "web_asset"; font.family: Verre.icons; font.pixelSize: 24; color: Verre.accent }
                        Image { id: app; anchors.centerIn: parent; anchors.verticalCenterOffset: parent.height > 60 ? -8 : 0; width: Math.min(28, parent.width * .6, parent.height * .6); height: width; sourceSize: Qt.size(56, 56); asynchronous: true; cache: false; source: Quickshell.iconPath(DesktopEntries.heuristicLookup(pane.modelData.c)?.icon || pane.modelData.c, true) }
                        Text { visible: parent.height > 60 && parent.width > 50; anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 6 } horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; textFormat: Text.PlainText; text: pane.modelData.t; color: Verre.mute; font.family: Verre.face; font.pixelSize: 10 }
                    }
                }
            }
        }
    }
    MouseArea {
        id: line
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 30; rightMargin: 30; bottomMargin: 14 }
        height: 56
        hoverEnabled: true
        onPositionChanged: event => r.seek(event.x)
        onClicked: r.back()
        onWheel: event => r.step(event.angleDelta.y < 0 ? 1 : -1)
        // Height of a bar: how many windows were open.
        Repeater {
            model: r.active ? r.notes : []
            delegate: Rectangle {
                required property var modelData
                required property int index
                x: (modelData.at - r.opens) / r.span * line.width
                width: Math.max(2, ((r.notes[index + 1]?.at ?? r.opens + r.span) - modelData.at) / r.span * line.width - 1)
                height: Math.min(34, 6 + modelData.windows.length * 4)
                anchors.bottom: parent.bottom; anchors.bottomMargin: 18
                radius: Math.min(3, width / 2)
                color: index === r.at ? Verre.accent : Qt.alpha(Verre.accent, index < r.at ? .45 : .16)
            }
        }
        Text { anchors.bottom: parent.bottom; text: r.opens ? r.clock(r.opens) : ""; color: Verre.mute; font.family: Verre.face; font.pixelSize: 11 }
        Text { anchors { bottom: parent.bottom; right: parent.right } text: "now"; color: Verre.mute; font.family: Verre.face; font.pixelSize: 11 }
    }
}
