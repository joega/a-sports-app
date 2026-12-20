import QtQuick

// Keep the skyline at its real brightness while comparing treatments.
MouseArea {
    onClicked: app.overlay = ""
    Rectangle {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 30
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width - 60, 1260)
        height: 164
        radius: 24
        color: "#fa10263c"
        border.color: "#65ffffff"
        MouseArea { anchors.fill: parent }
        ActionKey {
            x: 20
            y: 12
            text: "‹  Settings"
            objectName: "backToSettings"
            onClicked: app.overlay = "Settings"
        }
        LabelText {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 12
            height: 48
            text: "Background"
            bold: true
            px: 27
        }
        ActionKey {
            anchors.right: parent.right
            anchors.rightMargin: 20
            y: 12
            text: "Done"
            ink: app.mint
            objectName: "closeBackground"
            onClicked: app.overlay = ""
        }
        Row {
            id: choices
            x: 24
            y: 76
            width: parent.width - 48
            spacing: 12
            Repeater {
                id: looks
                model: app.session.treatments
                ActionKey {
                    required property int index
                    required property var modelData
                    readonly property bool selected: modelData.id === app.session.sceneTreatment
                    objectName: "treatment-" + modelData.id
                    width: (choices.width + choices.spacing) / looks.count - choices.spacing
                    height: 62
                    text: modelData.label
                    px: 22
                    framed: !selected
                    fill: selected ? app.mint : "transparent"
                    ink: selected ? "#10263c" : "white"
                    Accessible.role: Accessible.RadioButton
                    Accessible.checked: selected
                    onClicked: app.session.chooseTreatment(modelData.id)
                    Component.onCompleted: if (selected) forceActiveFocus()
                    function step(offset) {
                        const choice = looks.itemAt((index + offset + looks.count) % looks.count);
                        app.session.chooseTreatment(choice.modelData.id);
                        choice.forceActiveFocus(Qt.TabFocusReason);
                    }
                    Keys.onLeftPressed: step(-1)
                    Keys.onRightPressed: step(1)
                }
            }
        }
    }
}
