import QtQuick
import QtQuick.Controls.Basic

Rectangle {
    id: dialog
    required property string title
    property int panelWidth: 960
    property int panelHeight: 810
    // A filtered dialog can shrink below its heading without moving the field.
    property int reservedHeight: panelHeight
    property bool compactHeader: false
    property Component customHeading: null
    readonly property bool agendaBack: app.overlay === "AgendaDetails"
    function dismiss() {
        if (agendaBack)
            app.backFromPanel();
        else
            app.overlay = "";
    }
    default property alias contents: body.data
    color: app.dialogShade
    // Keep the dialog's own chrome outside the content alias.
    property Item backdrop: MouseArea {
        parent: dialog
        anchors.fill: parent
        onClicked: dialog.dismiss()
        Rectangle {
            id: surface
            anchors.centerIn: parent
            anchors.verticalCenterOffset: (height - Math.min(Math.max(dialog.reservedHeight, dialog.panelHeight), availableHeight)) * scale / 2
            width: dialog.panelWidth
            // Fit wide two-column forms horizontally. On short screens let
            // the body scroll, keeping the heading and dismiss action fixed.
            scale: Math.min(1, Math.max(1, parent.width - 24) / width)
            readonly property real availableHeight: Math.max(1, parent.height - 16) / scale
            height: Math.min(availableHeight, dialog.panelHeight)
            readonly property int header: dialog.compactHeader ? 48 : 76
            radius: app.design?.dialogRadius ?? 24
            color: app.dialogSurface
            border.width: 1.25
            border.pixelAligned: false
            antialiasing: true
            border.color: app.design?.stroke ?? "#63d9eaff"
            MouseArea { anchors.fill: parent }
            ActionKey {
                id: back
                visible: !!app.fromSettings || dialog.agendaBack || !!app.gameBack
                objectName: "panelBack"
                hint: app.gameBack ? (app.gameBack.panel === "GameDay" ? qsTr("Back to game day")
                    : app.gameBack.panel === "Broadcasts" ? qsTr("Back to broadcasts") : qsTr("Back to details"))
                    : dialog.agendaBack ? qsTr("Back to agenda") : "Back to Settings"
                x: 14
                y: (surface.header - height) / 2
                width: 48
                height: dialog.compactHeader ? 36 : 48
                glyph: "left"
                iconSize: dialog.compactHeader ? 20 : 24
                onClicked: app.backFromPanel()
            }
            Loader {
                active: !!dialog.customHeading
                sourceComponent: dialog.customHeading
                x: back.visible ? 70 : 32
                width: parent.width - x - 90
                height: surface.header
            }
            LabelText {
                visible: !dialog.customHeading
                x: back.visible ? 70 : dialog.compactHeader ? 18 : 32
                width: parent.width - x - 84
                height: surface.header
                bold: true
                px: dialog.compactHeader ? 20 : app.design?.title ?? 30
                text: dialog.title
            }
            ActionKey {
                objectName: "closeSports"
                anchors.right: parent.right
                anchors.rightMargin: dialog.compactHeader ? 12 : 24
                height: dialog.compactHeader ? 36 : 48
                y: (surface.header - height) / 2
                width: height
                framed: !dialog.compactHeader
                fill: app.design?.surface ?? "#9213263d"
                iconSize: dialog.compactHeader ? 18 : 22
                glyph: "close"
                hint: "Dismiss"
                onClicked: dialog.dismiss()
                Component.onCompleted: forceActiveFocus(Qt.TabFocusReason)
            }
            Rectangle {
                x: viewport.x
                y: surface.header - 1
                width: viewport.width
                height: 1.25
                color: app.divider
            }
            Flickable {
                id: viewport
                x: dialog.compactHeader ? 16 : 32
                y: surface.header + (dialog.compactHeader ? 6 : 14)
                width: parent.width - 2 * x
                height: Math.max(0, parent.height - y - (dialog.compactHeader ? 10 : 28))
                contentWidth: width
                contentHeight: body.height
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                interactive: contentHeight > height
                ScrollBar.vertical: ScrollBar {
                    parent: surface
                    x: viewport.x + viewport.width + 4
                    y: viewport.y
                    height: viewport.height
                    policy: viewport.interactive ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
                }
                Item {
                    id: body
                    width: viewport.width
                    height: dialog.panelHeight - viewport.y - (dialog.compactHeader ? 10 : 28)
                }
                Connections {
                    target: dialog.Window.window
                    function onActiveFocusItemChanged() {
                        const focus = dialog.Window.window.activeFocusItem;
                        let ancestor = focus;
                        while (ancestor && ancestor !== body)
                            ancestor = ancestor.parent;
                        if (!viewport.interactive || !ancestor)
                            return;
                        const y = focus.mapToItem(body, 0, 0).y;
                        if (y < viewport.contentY)
                            viewport.contentY = Math.max(0, y);
                        else if (y + focus.height > viewport.contentY + viewport.height)
                            viewport.contentY = Math.min(body.height, y + focus.height) - viewport.height;
                    }
                }
            }
        }
    }
}
