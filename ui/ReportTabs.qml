import QtQuick

Row {
    id: bar
    required property string section
    required property string prefix
    required property var sections
    signal chosen(string key)
    width: parent.width
    height: visible ? 56 : 0
    spacing: 6
    Accessible.role: Accessible.PageTabList
    Accessible.name: qsTr("Game report")

    Repeater {
        id: tabs
        model: bar.sections
        ActionKey {
            required property var modelData
            required property int index
            objectName: bar.prefix + modelData.key
            width: (bar.width + bar.spacing) / Math.max(1, tabs.count) - bar.spacing
            readonly property bool selected: bar.section === modelData.key
            text: modelData.label
            px: 21
            emphatic: selected
            ink: selected ? app.mint : "#ccdeee"
            fill: selected ? app.design.selected : "transparent"
            Accessible.role: Accessible.PageTab
            Accessible.selected: selected
            onClicked: bar.chosen(modelData.key)
            Keys.onPressed: event => {
                if (event.modifiers !== Qt.NoModifier)
                    return;
                let next;
                switch (event.key) {
                case Qt.Key_Left: next = (index + tabs.count - 1) % tabs.count; break;
                case Qt.Key_Right: next = (index + 1) % tabs.count; break;
                case Qt.Key_Home: next = 0; break;
                case Qt.Key_End: next = tabs.count - 1; break;
                default: return;
                }
                event.accepted = true;
                tabs.itemAt(next).forceActiveFocus(Qt.TabFocusReason);
                bar.chosen(bar.sections[next].key);
            }
        }
    }
}
