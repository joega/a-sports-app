import QtQuick
import QtQuick.Controls.Basic

Slider {
    id: volume
    property bool small: false
    Accessible.name: qsTr("Volume")
    hoverEnabled: true
    padding: 0
    value: app.session.volume
    onMoved: app.session.setVolume(value)
    background: Rectangle {
        y: (parent.height - height) / 2
        height: volume.small ? 3 : 5
        radius: 3
        width: parent.width
        color: app.highContrast ? "#90ffffff" : "#55ffffff"
        Rectangle {
            height: parent.height
            radius: 3
            width: volume.visualPosition * parent.width
            color: volume.pressed ? app.mint : app.design.text
        }
    }
    handle: Rectangle {
        x: volume.visualPosition * (volume.width - width)
        y: (parent.height - height) / 2
        width: volume.small ? 12 : 19
        height: width
        radius: width / 2
        color: volume.visualFocus || volume.pressed || volume.hovered ? app.mint : app.design.text
        // Draw feedback outside the knob so grabbing or focusing it never
        // changes the range used to map pointer positions to volume.
        Rectangle {
            anchors.fill: parent
            anchors.margins: -4
            radius: width / 2
            color: app.mint
            opacity: volume.pressed ? 0.26 : volume.hovered ? 0.14 : 0
            Behavior on opacity {
                enabled: app.motion && !volume.pressed
                NumberAnimation { duration: app.design.hoverMs; easing.type: Easing.OutQuad }
            }
        }
        Rectangle {
            visible: volume.visualFocus
            anchors.fill: parent
            anchors.margins: -5
            radius: width / 2
            color: "transparent"
            border.width: 2
            border.color: app.design.focus
        }
    }
}
