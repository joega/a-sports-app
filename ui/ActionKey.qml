import QtQuick
// Attached ToolTip loads through the Controls plugin, even with Basic selected.
import QtQuick.Controls

AbstractButton {
    id: key
    focusPolicy: Qt.StrongFocus
    property string glyph: ""
    property int iconSize: 25
    property int px: 23
    property bool framed: false
    property bool round: false
    property color ink: "white"
    property color fill: "transparent"
    property bool dot: false
    property string hint: text
    implicitWidth: Math.max(42, content.implicitWidth + (framed ? 36 : 12))
    implicitHeight: 48
    hoverEnabled: true
    Accessible.name: hint
    ToolTip.visible: hovered && hint && hint !== text
    ToolTip.text: hint
    ToolTip.delay: 700
    background: Rectangle {
        antialiasing: true
        border.pixelAligned: false
        radius: key.round ? height / 2 : Math.min(14, height * 0.29)
        color: key.fill.a ? key.fill : key.framed ? "#29192e45" : "transparent"
        border.width: key.visualFocus ? 2 : (key.framed ? 1.4 : 0)
        border.color: key.visualFocus ? app.mint : "#88ffffff"
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: key.down ? "#44ffffff" : key.hovered ? "#22ffffff" : "transparent"
        }
    }
    contentItem: Item {
        Row {
            id: content
            anchors.centerIn: parent
            spacing: key.px * 0.5
            Glyph {
                visible: key.glyph !== ""
                name: key.glyph
                ink: key.ink
                width: key.iconSize
                height: width
                anchors.verticalCenter: parent.verticalCenter
            }
            Rectangle {
                visible: key.dot
                width: key.px * 0.74
                height: width
                radius: width
                color: "#ff7477"
                anchors.verticalCenter: parent.verticalCenter
            }
            LabelText {
                visible: key.text !== ""
                text: key.text
                color: key.ink
                px: key.px
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }
    HoverHandler {
        cursorShape: Qt.PointingHandCursor
    }
}
