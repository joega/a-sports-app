import QtQuick

Rectangle {
    id: dialog
    required property string title
    property int panelWidth: 960
    property int panelHeight: 810
    default property alias contents: body.data
    color: app.dialogShade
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
            color: app.dialogSurface
            border.color: "#65ffffff"
            MouseArea { anchors.fill: parent }
            LabelText {
                x: 32
                width: parent.width - 116
                height: 76
                bold: true
                px: 31
                text: dialog.title
            }
            ActionKey {
                objectName: "closeSports"
                anchors.right: parent.right
                anchors.rightMargin: 24
                y: 14
                framed: true
                glyph: "close"
                hint: "Dismiss"
                onClicked: app.overlay = ""
                Component.onCompleted: forceActiveFocus(Qt.TabFocusReason)
            }
            Rectangle {
                x: 32
                y: 75
                width: parent.width - x * 2
                height: 1
                color: app.divider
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
