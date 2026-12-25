import QtQuick

// Replace the navigation while previewing. Leave the actual scene, player
// and station list in place at their normal brightness.
MouseArea {
    onClicked: app.overlay = ""
    ControlSurface {
        id: strip
        readonly property bool inHeader: app.liveMode
        readonly property bool narrow: width < 1100
        anchors.top: inHeader ? parent.top : undefined
        anchors.topMargin: 5
        anchors.bottom: inHeader ? undefined : parent.bottom
        anchors.bottomMargin: 30
        anchors.horizontalCenter: parent.horizontalCenter
        width: inHeader ? parent.width - 24 : Math.min(parent.width - 60, 1260)
        height: inHeader ? 60 : 164
        radius: inHeader ? 16 : 24
        color: "#fa10263c"
        border.color: app.design.stroke
        MouseArea { anchors.fill: parent }
        ActionKey {
            id: back
            x: strip.narrow ? 5 : 16
            y: strip.inHeader ? 6 : 12
            text: strip.inHeader && strip.narrow ? "‹" : "‹  Settings"
            hint: "Back to Settings"
            objectName: "backToSettings"
            onClicked: app.overlay = "Settings"
        }
        LabelText {
            visible: !strip.inHeader
            anchors.horizontalCenter: parent.horizontalCenter
            y: 12
            height: 48
            text: "Background"
            bold: true
            px: 27
        }
        ActionKey {
            id: done
            anchors.right: parent.right
            anchors.rightMargin: strip.narrow ? 6 : 16
            y: strip.inHeader ? 6 : 12
            px: strip.narrow ? 19 : 23
            text: "Done"
            ink: app.mint
            objectName: "closeBackground"
            onClicked: app.overlay = ""
        }
        Row {
            id: choices
            x: strip.inHeader ? back.x + back.width + 8 : 24
            y: strip.inHeader ? 6 : 76
            width: strip.inHeader ? done.x - x - 8 : parent.width - 48
            spacing: strip.inHeader ? 6 : 12
            Repeater {
                id: looks
                model: app.session.treatments
                ActionKey {
                    required property int index
                    required property var modelData
                    readonly property bool selected: modelData.id === app.session.sceneTreatment
                    objectName: "treatment-" + modelData.id
                    width: (choices.width + choices.spacing) / looks.count - choices.spacing
                    height: strip.inHeader ? 48 : 62
                    text: modelData.label
                    px: choices.width < 980 ? 17 : 21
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
