pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls

// Keep the popup with its owner. Qt 6.8's shared Basic tooltip can still
// read its old parent's width after navigation destroys a hovered button.
Loader {
    id: tip
    required property string label
    property int delay: 700
    active: false
    sourceComponent: ToolTip {
        parent: tip.parent
        x: parent ? (parent.width - implicitWidth) / 2 : 0
        text: tip.label
        delay: tip.delay
        visible: tip.active && !!parent
    }
}
