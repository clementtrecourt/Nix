import QtQuick

// Opens where a drag touches the frame: keep it here, or send it to another device.
Item {
    id: m
    property bool active: false
    anchors.fill: parent
    onActiveChanged: if (active) Sea.findDevices()
    readonly property var goals: [{ name: "", icon: "water_drop", label: "Keep" }, ...Sea.devices.map(d => ({ name: d.name, icon: d.phone ? "smartphone" : "desktop_windows", label: d.name.replace(/-\d+$/, "") }))]
    readonly property bool upright: parent?.vertical ?? true
    signal took()
    // Urls of a drop, or its text when it has none.
    function parts(drop) { return drop.hasUrls ? Array.from(drop.urls).map(String) : drop.hasText ? [drop.text] : [] }
    readonly property bool inside: { for (let i = 0; i < spots.count; i++) if (spots.itemAt(i)?.over) return true; return false }
    Flow {
        anchors.centerIn: parent
        width: parent.width > parent.height ? m.goals.length * 104 : 96
        spacing: 8
        Repeater {
            id: spots
            model: m.goals
            delegate: DropArea {
                id: spot
                required property var modelData
                readonly property bool over: containsDrag
                width: 96; height: 96
                onDropped: drop => {
                    const values = m.parts(drop)
                    drop.accept(Qt.CopyAction)
                    if (!modelData.name) Sea.swallow(values)
                    else {
                        const files = values.filter(v => v.startsWith("file://")).map(v => decodeURIComponent(v.slice(7)))
                        if (files.length) Sea.sendTo(modelData.name, files); else Verre.say("Only files can be sent")
                    }
                    m.took()
                }
                Rectangle {
                    anchors.fill: parent
                    radius: spot.over ? 48 : 30
                    color: spot.over ? Verre.accent : Verre.raised
                    scale: spot.over ? 1.06 : 1
                    Behavior on radius { NumberAnimation { duration: Verre.ms(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                    Behavior on scale { NumberAnimation { duration: Verre.ms(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                    Behavior on color { ColorAnimation { duration: Verre.ms(160) } }
                }
                Column {
                    anchors.centerIn: parent
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: spot.modelData.icon; font.family: Verre.icons; font.pixelSize: 30; color: spot.over ? Verre.surface : Verre.accent }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: spot.modelData.label; font.family: Verre.face; font.pixelSize: 12; color: spot.over ? Verre.surface : Verre.ink }
                }
            }
        }
    }
}
