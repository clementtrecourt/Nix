import QtQuick

// Rows of named sliders bound to settings: {key, name, low, high, step, unit, scale?}.
Column {
    id: col
    property alias model: rows.model
    spacing: 10
    Repeater {
        id: rows
        delegate: Item {
            id: row
            required property var modelData
            readonly property var m: modelData
            readonly property real value: Verre.cfg[m.key]
            width: col.width; height: 24
            Text { anchors.verticalCenter: parent.verticalCenter; text: row.m.name; color: Verre.ink; font.family: Verre.face; font.pixelSize: 14 }
            Bar {
                x: 150; width: parent.width - x - 66
                anchors.verticalCenter: parent.verticalCenter
                value: (row.value - row.m.low) / (row.m.high - row.m.low)
                step: row.m.step / (row.m.high - row.m.low)
                onMoved: to => Verre.cfg[row.m.key] = Math.round((row.m.low + (row.m.high - row.m.low) * to) / row.m.step) * row.m.step
            }
            Text {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                text: (row.m.scale ? Math.round(row.value * row.m.scale) : +row.value.toFixed(2)) + row.m.unit
                color: Verre.accent; font.family: Verre.face; font.pixelSize: 14
            }
        }
    }
}
