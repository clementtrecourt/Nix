import QtQuick
import Quickshell

// Top drawer: search field against the frame, best match right below it.
Item {
    id: l
    property bool active: false
    anchors.fill: parent
    // Height the drawer should take: field, then one row per match (one row for "no match").
    readonly property real wanted: 18 + 46 + 10 + Math.max(1, list.count) * 52 + Math.max(0, list.count - 1) * 2 + 18
    onActiveChanged: if (active) { field.text = ""; list.currentIndex = 0; field.input.forceActiveFocus() }

    readonly property var apps: DesktopEntries.applications.values.filter(a => !a.noDisplay)
    function used(a) { return Verre.cfg.launches[a.id] || 0 }
    function score(a, q) {
        const name = a.name.toLowerCase()
        if (!q) return 1
        if (name.startsWith(q)) return 6
        if (name.split(/[\s\-_.]+/).some(w => w.startsWith(q))) return 5
        if (name.includes(q)) return 4
        const extra = [a.genericName, a.id, ...(a.keywords || [])].join(" ").toLowerCase()
        if (extra.includes(q)) return 3
        let i = 0
        for (const c of name) if (c === q[i]) i++
        return i === q.length ? 2 : 0
    }
    readonly property var results: {
        const q = field.text.trim().toLowerCase()
        return apps.map(a => ({ a, s: score(a, q) })).filter(r => r.s > 0)
            .sort((x, y) => y.s - x.s || used(y.a) - used(x.a) || x.a.name.localeCompare(y.a.name))
            .slice(0, 8).map(r => r.a)
    }
    function start(app) {
        if (!app) return
        const counts = Object.assign({}, Verre.cfg.launches)
        counts[app.id] = (counts[app.id] || 0) + 1
        Verre.cfg.launches = counts
        Verre.launch(app.runInTerminal ? ["kitty", "-e", ...app.command] : app.command, app.workingDirectory)
        Verre.stage = ""
    }

    ListView {
        id: list
        anchors { left: parent.left; right: parent.right; top: field.bottom; bottom: parent.bottom; margins: 18; topMargin: 10 }
        model: l.results
        spacing: 2
        clip: true
        highlightMoveDuration: Verre.ms(220)
        highlight: Rectangle { radius: 18; color: Qt.alpha(Verre.accent, .14); border.color: Qt.alpha(Verre.accent, .35) }
        delegate: MouseArea {
            id: row
            required property var modelData
            required property int index
            width: list.width
            height: 52
            hoverEnabled: true
            onEntered: list.currentIndex = index
            onClicked: l.start(modelData)
            Image {
                id: icon
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                width: 30; height: 30
                sourceSize: Qt.size(60, 60)
                source: Quickshell.iconPath(row.modelData.icon, "application-x-executable")
                asynchronous: true
            }
            Column {
                anchors { left: icon.right; leftMargin: 14; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                Text { width: parent.width; elide: Text.ElideRight; text: row.modelData.name; color: Verre.ink; font.family: Verre.face; font.pixelSize: 16 }
                Text {
                    width: parent.width; elide: Text.ElideRight
                    visible: text !== ""
                    text: row.modelData.genericName || row.modelData.comment || ""
                    color: Verre.mute; font.family: Verre.face; font.pixelSize: 12
                }
            }
        }
        Text {
            anchors.centerIn: parent
            visible: list.count === 0
            text: "Rien ne correspond"
            color: Verre.mute; font.family: Verre.face; font.pixelSize: 15
        }
    }

    Field {
        id: field
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
        hint: "Lancer une application"
        input.onTextChanged: list.currentIndex = 0
        input.Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) Verre.stage = ""
            else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) list.currentIndex = Math.min(list.count - 1, list.currentIndex + 1)
            else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) list.currentIndex = Math.max(0, list.currentIndex - 1)
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) l.start(l.results[list.currentIndex])
            else return
            event.accepted = true
        }
    }
}
