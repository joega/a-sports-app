import QtQuick

// Text-only actions keep the same target, focus and elision rules as
// ActionKey without constructing a glyph, status dot and row per button.
PressKey {
    id: key
    property int px: app.design?.lead ?? 22
    truncated: caption.truncated
    implicitWidth: Math.max(42, caption.implicitWidth + leftPadding + rightPadding + (framed ? 36 : 12))
    contentItem: LabelText {
        id: caption
        horizontalAlignment: Text.AlignHCenter
        bold: key.emphatic
        text: key.text
        color: key.ink
        px: key.px
    }
}
