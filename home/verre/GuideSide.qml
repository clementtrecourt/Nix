import QtQuick

// One side of the guide: what comes out there, by which keys, and what pulling does.
Item {
    id: g
    property string pull: ""
    property var rows: []                  // [keys, what]
    property int columns: 1
    readonly property real wide: grid.implicitWidth + 56
    readonly property real tall: col.implicitHeight + 44
    anchors.fill: parent
    Column {
        id: col
        anchors.centerIn: parent
        spacing: 14
        Row {
            spacing: 8
            Text { anchors.verticalCenter: parent.verticalCenter; text: "swipe"; font.family: Verre.icons; font.pixelSize: 18; color: Verre.accent }
            Text { anchors.verticalCenter: parent.verticalCenter; text: g.pull; color: Verre.mute; font.family: Verre.face; font.pixelSize: 13 }
        }
        Grid {
            id: grid
            columns: g.columns; columnSpacing: 34; rowSpacing: 9
            Repeater {
                model: g.rows
                delegate: Row {
                    id: line
                    required property var modelData
                    spacing: 12
                    Item {
                        width: 128; height: 26
                        Row {
                            anchors.right: parent.right; spacing: 4
                            Repeater {
                                model: line.modelData[0].split(" ")
                                delegate: Rectangle {
                                    required property string modelData
                                    width: Math.max(26, cap.implicitWidth + 14); height: 26; radius: 9
                                    color: Verre.raised; border.color: Qt.alpha(Verre.accent, .35)
                                    Text { id: cap; anchors.centerIn: parent; text: parent.modelData; color: Verre.accent; font.family: Verre.face; font.pixelSize: 12; font.weight: Font.Medium }
                                }
                            }
                        }
                    }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: line.modelData[1]; color: Verre.ink; font.family: Verre.face; font.pixelSize: 14 }
                }
            }
        }
    }
}
