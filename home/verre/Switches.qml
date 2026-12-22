import QtQuick

// Settings that are on or off: {key, icon, name}.
Flow {
    property alias model: all.model
    spacing: 8
    Repeater {
        id: all
        delegate: Pill { required property var modelData; icon: modelData.icon; text: modelData.name; on: Verre.cfg[modelData.key]; onClicked: Verre.cfg[modelData.key] = !Verre.cfg[modelData.key] }
    }
}
