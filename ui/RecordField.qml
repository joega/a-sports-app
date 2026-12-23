import QtQuick
import QtQuick.Controls.Basic

Column {
    id: field
    required property string caption
    property alias text: input.text
    property alias placeholder: input.placeholderText
    property alias fieldName: input.objectName
    property alias maximumLength: input.maximumLength
    function focusInput() {
        input.forceActiveFocus(Qt.TabFocusReason);
        input.selectAll();
    }
    spacing: 5
    LabelText {
        text: field.caption
        width: field.width
        color: "#c4d5e2"
        px: 18
    }
    TextField {
        id: input
        width: field.width
        height: 48
        color: "white"
        selectByMouse: true
        leftPadding: 12
        font.family: app.typeface
        font.pixelSize: 21
        placeholderTextColor: "#a7bdd5"
        Accessible.name: field.caption
        background: Rectangle {
            color: "#32172232"
            radius: 12
            border.color: input.activeFocus ? app.mint : "#6cffffff"
        }
    }
}
