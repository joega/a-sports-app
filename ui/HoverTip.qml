pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls

// A quick pass over a list needs only a timer. Keep each eventual popup
// with its owner so leaving the page also cancels pending hints on Qt 6.8.
Loader {
    id: tip
    required property string label
    property int delay: 700
    property bool elapsed: false
    active: false
    onActiveChanged: if (!active) elapsed = false
    onLabelChanged: elapsed = false
    sourceComponent: elapsed ? bubble : pending
    Component {
        id: pending
        Timer {
            interval: tip.delay
            running: true
            onTriggered: tip.elapsed = true
        }
    }
    Component {
        id: bubble
        ToolTip {
            id: popup
            parent: tip.parent
            margins: 8
            padding: 10
            horizontalPadding: 14
            width: Math.min(implicitWidth, 360, Math.max(1, (tip.Window.window?.width ?? 380) - 20))
            x: parent ? (parent.width - width) / 2 : 0
            text: tip.label
            delay: 0
            visible: tip.active && tip.visible && !!parent
            contentItem: Text {
                text: popup.text
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                font.pixelSize: 15
                color: "#f8fbff"
            }
            background: ControlSurface {
                radius: 10
                color: "#0c1e32"
                border.color: "#80d3e1ed"
            }
        }
    }
}
