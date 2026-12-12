import QtQuick

// Right drawer. Every change is live and saved to ~/.config/verre/settings.json.
Item {
    id: s
    property bool active: false
    anchors.fill: parent
    onActiveChanged: if (active) forceActiveFocus()
    Keys.onEscapePressed: Verre.stage = ""

    readonly property var faces: ["Google Sans Flex", "Inter", "SF Pro Rounded", "Rubik"].filter(f => Qt.fontFamilies().includes(f))
    readonly property var rows: [
        { key: "edge", name: "Cadre", low: 0, high: 24, step: 1, unit: " px" },
        { key: "radius", name: "Coins", low: 16, high: 120, step: 1, unit: " px" },
        { key: "inset", name: "Retrait des infos", low: 0, high: 24, step: 1, unit: " px" },
        { key: "accentLightness", name: "Lumière de l’accent", low: .4, high: .95, step: .01, unit: " %", scale: 100 },
        { key: "speed", name: "Vitesse des animations", low: .5, high: 2, step: .05, unit: "×" },
        { key: "nightTemp", name: "Filtre de lumière bleue", low: 2500, high: 6000, step: 100, unit: " K" },
        { key: "nightFrom", name: "Filtre dès", low: 0, high: 23, step: 1, unit: " h" },
        { key: "nightTo", name: "Filtre jusqu’à", low: 0, high: 23, step: 1, unit: " h" }
    ]

    Column {
        anchors { fill: parent; margins: 26 }
        spacing: 14
        Row {
            spacing: 10
            Text { text: "tune"; font.family: Verre.icons; font.pixelSize: 24; color: Verre.accent }
            Text { text: "Verre"; font.family: Verre.face; font.pixelSize: 20; color: Verre.ink; anchors.verticalCenter: parent.verticalCenter }
        }
        Repeater {
            model: s.rows
            delegate: Column {
                id: row
                required property var modelData
                readonly property real value: Verre.cfg[modelData.key]
                readonly property real ratio: (value - modelData.low) / (modelData.high - modelData.low)
                width: parent.width
                spacing: 6
                Item {
                    width: parent.width; height: 18
                    Text { text: row.modelData.name; color: Verre.ink; font.family: Verre.face; font.pixelSize: 14 }
                    Text {
                        anchors.right: parent.right
                        text: (row.modelData.scale ? Math.round(row.value * row.modelData.scale) : +row.value.toFixed(2)) + row.modelData.unit
                        color: Verre.accent; font.family: Verre.face; font.pixelSize: 14
                    }
                }
                MouseArea {
                    width: parent.width; height: 22
                    function set(px) {
                        const m = row.modelData
                        const raw = m.low + (m.high - m.low) * Math.max(0, Math.min(1, px / width))
                        Verre.cfg[m.key] = Math.round(raw / m.step) * m.step
                    }
                    onPressed: event => set(event.x)
                    onPositionChanged: event => { if (pressed) set(event.x) }
                    onWheel: event => {
                        const m = row.modelData
                        Verre.cfg[m.key] = Math.max(m.low, Math.min(m.high, row.value + Math.sign(event.angleDelta.y) * m.step))
                    }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width; height: 6; radius: 3
                        color: Verre.raised
                        Rectangle { width: Math.max(height, parent.width * row.ratio); height: parent.height; radius: 3; color: Verre.accent }
                    }
                    Rectangle {
                        x: parent.width * row.ratio - width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16; height: 16; radius: 8
                        color: Verre.ink
                    }
                }
            }
        }
        Flow {
            width: parent.width
            spacing: 8
            Repeater {
                model: [{ key: "auto", name: "Filtre auto" }, { key: "on", name: "Toujours" }, { key: "off", name: "Jamais" }]
                delegate: MouseArea {
                    required property var modelData
                    readonly property bool on: Verre.cfg.nightMode === modelData.key
                    width: night.implicitWidth + 26; height: 34
                    onClicked: Verre.cfg.nightMode = modelData.key
                    Rectangle { anchors.fill: parent; radius: 17; color: parent.on ? Verre.accent : Verre.raised }
                    Text { id: night; anchors.centerIn: parent; text: parent.modelData.name; font.family: Verre.face; font.pixelSize: 14; color: parent.on ? Verre.surface : Verre.ink }
                }
            }
        }
        Text { text: "Police"; color: Verre.ink; font.family: Verre.face; font.pixelSize: 14 }
        Flow {
            width: parent.width
            spacing: 8
            Repeater {
                model: s.faces
                delegate: MouseArea {
                    required property string modelData
                    readonly property bool on: Verre.cfg.face === modelData
                    width: chip.implicitWidth + 26; height: 34
                    onClicked: Verre.cfg.face = modelData
                    Rectangle { anchors.fill: parent; radius: 17; color: parent.on ? Verre.accent : Verre.raised }
                    Text { id: chip; anchors.centerIn: parent; text: parent.modelData; font.family: parent.modelData; font.pixelSize: 14; color: parent.on ? Verre.surface : Verre.ink }
                }
            }
        }
        Row {
            spacing: 8
            Repeater {
                model: [{ name: "Fonds d’écran", go: "walls" }, { name: "Alimentation", go: "power" }]
                delegate: MouseArea {
                    required property var modelData
                    width: link.implicitWidth + 26; height: 34
                    hoverEnabled: true
                    onClicked: Verre.stage = modelData.go
                    Rectangle { anchors.fill: parent; radius: 17; color: parent.containsMouse ? Qt.alpha(Verre.accent, .18) : Verre.raised }
                    Text { id: link; anchors.centerIn: parent; text: parent.modelData.name; font.family: Verre.face; font.pixelSize: 14; color: Verre.accent }
                }
            }
        }
    }
}
