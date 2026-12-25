import QtQuick
import QtQuick.Controls.Basic

// Unlike an action, a selected value stays left aligned with the options
// below it. Reserve the arrow's space even for long team and game names.
ComboBox {
    id: picker
    required property var optionText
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
    delegate: ItemDelegate {
        id: option
        required property var modelData
        required property int index
        width: picker.popup.availableWidth
        height: Math.max(40, picker.height - 4)
        leftPadding: picker.leftPadding - picker.popup.padding
        rightPadding: picker.leftPadding
        text: picker.optionText(modelData)
        highlighted: picker.highlightedIndex === index
        contentItem: LabelText {
            text: option.text
            px: picker.px
            color: option.highlighted ? app.mint : app.design.text
            bold: option.index === picker.currentIndex
        }
        background: ControlSurface {
            outlined: option.highlighted
            border.color: app.design.selectedStroke
            color: option.highlighted ? app.design.selected : "transparent"
        }
    }
    // Keep the rim outside the clipped list, including during flicks.
    popup.x: width - popup.width
    popup.leftMargin: 6
    popup.rightMargin: 6
    popup.padding: 6
    popup.height: Math.min(popup.contentItem.implicitHeight + 2 * popup.padding,
        Math.max(1, picker.Window.height - popup.topMargin - popup.bottomMargin), 420)
    popup.background: ControlSurface { color: app.dialogSurface }
    popup.contentItem: ListView {
        clip: true
        implicitHeight: contentHeight
        model: picker.popup.visible ? picker.delegateModel : null
        currentIndex: picker.highlightedIndex
        highlightMoveDuration: 0
        boundsBehavior: Flickable.StopAtBounds
        ScrollIndicator.vertical: ScrollIndicator {}
    }
    onVisibleChanged: if (!visible) popup.close()
}
