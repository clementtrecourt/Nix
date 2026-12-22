import QtQuick
import Quickshell.Hyprland

// Left drawer: what each coding agent last said, the one that needs an answer first.
Item {
    id: a
    property bool active: false
    anchors.fill: parent
    readonly property real wanted: Math.max(130, col.implicitHeight + 48)
    onActiveChanged: if (active) forceActiveFocus()
    Keys.onEscapePressed: Verre.stage = ""
    Keys.onReturnPressed: go()
    readonly property var shown: Sea.agents.find(x => x.id === Sea.agentShown) ?? Sea.agents[0] ?? null
    function ago(t) { const m = Math.round((Date.now() / 1000 - t) / 60); return m < 1 ? "just now" : m < 60 ? m + " min" : Math.floor(m / 60) + " h " + m % 60 }
    readonly property var words: ({ waiting: "Needs you", done: "Done", failed: "Failed", running: "Working" })
    // T3 Code has no link to one thread: bring its window forward, or start it.
    function go() {
        const w = Hyprland.toplevels.values.find(t => /t3code/i.test(t.wayland?.appId ?? ""))
        if (w) Verre.leave('hl.dsp.focus({ window = "address:' + Sea.address(w) + '" })')
        else { Verre.stage = ""; Verre.launch(["t3code"]) }
    }
    Column {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 24 }
        spacing: 12
        Text { text: "Agents"; color: Verre.ink; font.family: Verre.face; font.pixelSize: 20; font.weight: Font.Medium }
        Text { visible: !Sea.agents.length; text: "Nobody at work"; color: Verre.mute; font.family: Verre.face; font.pixelSize: 14 }
        Repeater {
            model: Sea.agents
            delegate: MouseArea {
                id: row
                required property var modelData
                readonly property bool open: a.shown?.id === modelData.id
                width: col.width; height: box.implicitHeight + 24
                hoverEnabled: true
                onClicked: open ? a.go() : Sea.agentShown = modelData.id
                Rectangle { anchors.fill: parent; radius: 20; color: row.open || row.containsMouse ? Qt.alpha(Verre.accent, .10) : Verre.raised; Behavior on color { ColorAnimation { duration: Verre.ms(160) } } }
                Rectangle { x: 16; y: 20; width: 9; height: 9; radius: 5; color: row.modelData.state === "failed" ? "#ff8a80" : Verre.accent; opacity: row.modelData.state === "running" ? .5 : 1 }
                Column {
                    id: box
                    anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 38; rightMargin: 16; topMargin: 12 }
                    spacing: 4
                    Text { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: row.modelData.title; color: Verre.ink; font.family: Verre.face; font.pixelSize: 15 }
                    Text { text: a.words[row.modelData.state] + " · " + a.ago(row.modelData.since); color: row.modelData.state === "waiting" ? Verre.accent : Verre.mute; font.family: Verre.face; font.pixelSize: 12 }
                    Text { visible: row.open && text !== ""; width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 9; elide: Text.ElideRight; textFormat: Text.MarkdownText; text: Verre.wordsOnly(row.modelData.text); color: Qt.alpha(Verre.ink, .8); font.family: Verre.face; font.pixelSize: 13 }
                }
            }
        }
        Pill { visible: Sea.agents.length > 0; icon: "forum"; text: "Answer in T3 Code"; on: a.shown?.state === "waiting"; onClicked: a.go() }
    }
}
