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
        SelectionTab {
            required property var modelData
            required property int index
            objectName: bar.prefix + modelData.key
            width: (bar.width + bar.spacing) / Math.max(1, tabs.count) - bar.spacing
            highlighted: bar.section === modelData.key
            text: modelData.label
            px: app.design.action
            emphatic: highlighted
            ink: highlighted ? app.mint : app.design.muted
            selectedFill: app.design.selected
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
