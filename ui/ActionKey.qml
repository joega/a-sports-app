import QtQuick

PressKey {
    id: key
    property string glyph: ""
    // Text icons follow the label size. Standalone controls keep their full glyph.
    property int iconSize: text ? Math.min(app.design?.controlIcon ?? 24, Math.max(16, px))
                                : app.design?.controlIcon ?? 24
    property int px: app.design?.lead ?? 22
    property bool dot: false
    truncated: caption.truncated
    readonly property real leadingWidth: (glyph ? iconSize : 0) + (dot ? statusDot.width : 0)
        + content.spacing * ((glyph && (dot || text) ? 1 : 0) + (dot && text ? 1 : 0))
    implicitWidth: Math.max(42, leadingWidth + caption.implicitWidth + (framed ? 36 : 12))
    contentItem: Item {
        Row {
            id: content
            anchors.centerIn: parent
            spacing: Math.round(key.px * 0.42)
            Glyph {
                visible: key.glyph !== ""
                name: key.glyph
                // Reuse the press wash for a small heart tap, without moving
                // the hit target or starting a new animation on row reuse.
                scale: (name === "heart" || name === "outline") && key.animateFeedback
                    ? 1 - Math.max(0, key.pressWashOpacity - 0.10) : 1
                ink: key.ink
                width: key.iconSize
                height: width
                anchors.verticalCenter: parent.verticalCenter
            }
            Rectangle {
                id: statusDot
                visible: key.dot
                width: Math.round(key.px * 0.5)
                height: width
                radius: width
                color: "#ff7477"
                anchors.verticalCenter: parent.verticalCenter
            }
            LabelText {
                id: caption
                visible: key.text !== ""
                width: Math.max(0, Math.min(implicitWidth, key.availableWidth - key.leadingWidth))
                bold: key.emphatic
                text: key.text
                color: key.ink
                px: key.px
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }
}
