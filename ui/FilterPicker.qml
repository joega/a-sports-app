import QtQuick
import QtQuick.Controls.Basic

// Unlike an action, a selected value stays left aligned with the options
// below it. Reserve the arrow's space even for long team and game names.
ComboBox {
    id: picker
    property color ink: app.mint
    property int px: app.design.body
    leftPadding: app.design.inset + 2
    rightPadding: arrow.width + 2 * app.design.inset
    indicator: Glyph {
        id: arrow
        anchors.right: parent.right
        anchors.rightMargin: app.design.inset
        anchors.verticalCenter: parent.verticalCenter
        width: 18
        height: width
        ink: app.mint
        name: "down"
    }
    palette.buttonText: app.mint
    palette.text: app.design.text
    palette.window: app.dialogSurface
    palette.base: app.dialogSurface
    palette.highlight: "#305269"
    palette.highlightedText: app.mint
    background: ControlSurface { focused: picker.activeFocus || picker.popup.visible }
    contentItem: LabelText {
        text: picker.displayText
        color: picker.ink
        px: picker.px
        horizontalAlignment: Text.AlignLeft
    }
    popup.x: width - popup.width
    onVisibleChanged: if (!visible) popup.close()
}
