import QtQuick
import QtQuick.Controls

AbstractButton {
    id: key
    focusPolicy: Qt.StrongFocus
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
    property string hint: text
    property bool truncated: false
    readonly property real pressWashOpacity: wash.opacity
    implicitWidth: 42
    implicitHeight: app.design?.controlHeight ?? 48
    opacity: enabled || !parent?.enabled ? 1 : 0.52
    hoverEnabled: true
    Accessible.name: hint
    background: ControlSurface {
        focused: key.visualFocus
        outlined: key.outlined
        radius: key.round ? height / 2 : Math.min(app.design?.controlRadius ?? 12, height * 0.25)
        color: key.fill.a ? key.fill : key.framed ? app.design?.surface ?? "#9213263d" : "transparent"
        border.color: key.visualFocus ? (key.lightFill ? "#091d30" : app.mint)
            : key.highlighted ? app.design?.selectedStroke ?? app.mint : app.design?.stroke ?? "#63d9eaff"
        // Keep the focus rim ready for the first frame. Only an interacting
        // control needs a wash, animation and delayed tooltip. Retain these
        // through the fade-out, including when the pointer has already left.
        Loader {
            id: wash
            anchors.fill: parent
            opacity: 0
            active: key.hovered || key.down || opacity > 0
            sourceComponent: Rectangle {
                radius: wash.parent.radius
                color: key.lightFill ? "#092134" : "white"
                readonly property real strength: !key.enabled ? 0 : key.down ? 0.22 : key.hovered ? 0.10 : 0
                readonly property bool canFade: key.animateFeedback && !key.down
                onCanFadeChanged: if (!canFade) washFade.complete()
                onStrengthChanged: {
                    washFade.stop();
                    washFade.to = strength;
                    if (canFade)
                        washFade.start();
                    else
                        wash.opacity = strength;
                }
                NumberAnimation {
                    id: washFade
                    target: wash
                    property: "opacity"
                    duration: app.design?.hoverMs ?? 0
                    easing.type: Easing.OutQuad
                }
                HoverTip {
                    objectName: "controlTip"
                    active: key.hovered && key.visible && key.enabled && !key.down && !!key.hint
                        && (key.hint !== key.text || key.truncated)
                    label: key.hint
                }
            }
        }
    }
    HoverHandler {
        enabled: key.enabled
        cursorShape: Qt.PointingHandCursor
    }
}
