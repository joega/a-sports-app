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
        color: app.design?.muted ?? "#d3e1ed"
        px: app.design?.body ?? 18
    }
    TextField {
        id: input
        width: field.width
        height: 48
        color: app.design?.text ?? "white"
        selectByMouse: true
        leftPadding: 12
        font.family: app.typeface
        font.pixelSize: app.design?.action ?? 20
        placeholderTextColor: app.design?.subtle ?? "#b6c9da"
        Accessible.name: field.caption
        background: Rectangle {
            color: "#5808192d"
            radius: app.design?.controlRadius ?? 12
            border.width: input.activeFocus ? 2 : 1
            border.color: input.activeFocus ? app.mint : app.design?.stroke ?? "#63d9eaff"
        }
    }
}
