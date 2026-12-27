import QtQuick
import QtQuick.Controls.Basic

Slider {
    id: volume
    property real expansion: 1
    Accessible.name: qsTr("Volume")
    hoverEnabled: true
    padding: 0
    // Keep the knob with the pointer during a burst of helper replies.
    value: app.session.preferredVolume
    stepSize: 0.05
    Accessible.description: qsTr("%1%. Arrows adjust by 5, Page Up and Page Down by 10. Right-click to mute or unmute.")
        .arg(Math.round(value * 100))
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton
        onClicked: app.session.toggleMute()
    }
    Keys.onPressed: event => {
        if (event.modifiers !== Qt.NoModifier)
            return;
        switch (event.key) {
        case Qt.Key_PageUp: app.session.stepVolume(10); break;
        case Qt.Key_PageDown: app.session.stepVolume(-10); break;
        case Qt.Key_Home: app.session.setVolume(0); break;
        case Qt.Key_End: app.session.setVolume(1); break;
        default: return;
        }
        event.accepted = true;
    }
    onMoved: app.session.setVolume(value)
    background: Rectangle {
        y: (parent.height - height) / 2
        height: 3 + 2 * volume.expansion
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
        width: 12 + 7 * volume.expansion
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
        ControlSurface {
            visible: volume.visualFocus
            anchors.fill: parent
            anchors.margins: -5
            radius: width / 2
            color: "transparent"
            focused: true
        }
    }
}
