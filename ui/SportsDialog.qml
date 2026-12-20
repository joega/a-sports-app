import QtQuick

Rectangle {
    id: dialog
    required property string title
    property int panelWidth: 960
    property int panelHeight: 810
    default property alias contents: body.data
    color: "#92061020"
    // Keep the dialog's own chrome outside the content alias.
    property Item backdrop: MouseArea {
        parent: dialog
        anchors.fill: parent
        onClicked: app.overlay = ""
        Rectangle {
            anchors.centerIn: parent
            width: dialog.panelWidth
            height: Math.min(parent.height - 60, dialog.panelHeight)
            radius: 24
            color: "#fa10263c"
            border.color: "#65ffffff"
            MouseArea { anchors.fill: parent }
            LabelText {
                x: 32
                width: parent.width - 116
                height: 90
                bold: true
                px: 31
                text: dialog.title
            }
            ActionKey {
                objectName: "closeSports"
                anchors.right: parent.right
                anchors.rightMargin: 24
                y: 21
                glyph: "close"
                hint: "Dismiss"
                onClicked: app.overlay = ""
                Component.onCompleted: forceActiveFocus(Qt.TabFocusReason)
            }
            Item {
                id: body
                x: 32
                y: 90
                width: parent.width - 64
                height: parent.height - y - 28
            }
        }
    }
}
