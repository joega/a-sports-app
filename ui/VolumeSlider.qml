import QtQuick
import QtQuick.Controls.Basic

Slider {
    id: volume
    property bool small: false
    Accessible.name: qsTr("Volume")
    padding: 0
    value: app.session.volume
    onMoved: app.session.setVolume(value)
    background: Rectangle {
        y: (parent.height - height) / 2
        height: volume.small ? 3 : 5
        radius: 3
        width: parent.width
        color: "#55ffffff"
        Rectangle {
            height: parent.height
            radius: 3
            width: volume.visualPosition * parent.width
            color: "white"
        }
    }
    handle: Rectangle {
        x: volume.visualPosition * (volume.width - width)
        y: (parent.height - height) / 2
        width: volume.small ? 12 : 19
        height: width
        radius: width / 2
        color: volume.activeFocus ? app.mint : "white"
    }
}
