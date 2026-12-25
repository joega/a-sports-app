import QtQuick
import QtQuick.Controls

AbstractButton {
    id: key
    focusPolicy: Qt.StrongFocus
    property string glyph: ""
    // Text icons follow the label size. Standalone controls keep their full glyph.
    property int iconSize: text ? Math.min(app.design?.controlIcon ?? 24, Math.max(16, px))
                                : app.design?.controlIcon ?? 24
    property int px: app.design?.lead ?? 22
    property bool framed: false
    property bool round: false
    property bool highlighted: checked
    property bool emphatic: lightFill
    property bool outlined: framed && !lightFill
    property color ink: highlighted ? app.mint : app.design?.text ?? "#f8fbff"
    property color fill: highlighted ? app.design?.selected ?? "#2b7df4d2" : "transparent"
    // A mint outline disappears on a solid primary action. Invert the
    // ring for light fills, including the user's desktop accent.
    readonly property bool lightFill: fill.a > 0.75 && fill.hslLightness > 0.55
    // Focus and contrast changes must be legible on the first frame.
    readonly property bool animateFeedback: visible && enabled && !visualFocus
        && !!app.design?.hoverMs && !app.highContrast && !app.demoCapture
    property bool dot: false
    property string hint: text
    readonly property real leadingWidth: (glyph ? iconSize : 0) + (dot ? statusDot.width : 0)
        + content.spacing * ((glyph && (dot || text) ? 1 : 0) + (dot && text ? 1 : 0))
    implicitWidth: Math.max(42, leadingWidth + caption.implicitWidth + (framed ? 36 : 12))
    implicitHeight: app.design?.controlHeight ?? 48
    opacity: enabled || !parent?.enabled ? 1 : 0.52
    hoverEnabled: true
    Accessible.name: hint
    HoverTip {
        active: key.hovered && key.visible && key.enabled && !key.down && !!key.hint && (key.hint !== key.text || caption.truncated)
        label: key.hint
    }
    background: Rectangle {
        antialiasing: true
        border.pixelAligned: false
        radius: key.round ? height / 2 : Math.min(app.design?.controlRadius ?? 12, height * 0.25)
        color: key.fill.a ? key.fill : key.framed ? app.design?.surface ?? "#9213263d" : "transparent"
        border.width: key.visualFocus ? 2.5 : key.outlined ? 1.25 : 0
        border.color: key.visualFocus ? (key.lightFill ? "#091d30" : app.mint)
            : key.highlighted ? app.design?.selectedStroke ?? app.mint : app.design?.stroke ?? "#63d9eaff"
        Rectangle {
            id: wash
            anchors.fill: parent
            radius: parent.radius
            color: key.lightFill ? "#092134" : "white"
            opacity: 0
            readonly property real strength: !key.enabled ? 0 : key.down ? 0.22 : key.hovered ? 0.10 : 0
            readonly property bool canFade: key.animateFeedback && !key.down
            onCanFadeChanged: if (!canFade) washFade.complete()
            onStrengthChanged: {
                washFade.stop();
                washFade.to = strength;
                if (canFade)
                    washFade.start();
                else
                    opacity = strength;
            }
            NumberAnimation {
                id: washFade
                target: wash
                property: "opacity"
                duration: app.design?.hoverMs ?? 0
                easing.type: Easing.OutQuad
            }
        }
    }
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
                    ? 1 - Math.max(0, wash.opacity - 0.10) : 1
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
    HoverHandler {
        enabled: key.enabled
        cursorShape: Qt.PointingHandCursor
    }
}
