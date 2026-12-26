import QtQuick

SelectionTab {
    property int pageIndex: 0
    selectedFill: app.design.selected
    outlined: highlighted && (!app.compact || app.highContrast)
    focusPolicy: highlighted || activeFocus ? Qt.StrongFocus : Qt.ClickFocus
    // Keep navigation arrows local. Modified arrows remain available to
    // station switching and application back navigation.
    Keys.onShortcutOverride: event => {
        if (event.modifiers === Qt.NoModifier && [Qt.Key_Left, Qt.Key_Right].includes(event.key))
            event.accepted = true;
    }
    Keys.onPressed: event => {
        if (event.modifiers !== Qt.NoModifier)
            return;
        switch (event.key) {
        case Qt.Key_Left: app.moveTab(pageIndex - 1); break;
        case Qt.Key_Right: app.moveTab(pageIndex + 1); break;
        case Qt.Key_Home: app.moveTab(0); break;
        case Qt.Key_End: app.moveTab(-1); break;
        case Qt.Key_Enter:
        case Qt.Key_Return: app.moveTab(pageIndex); break;
        default: return;
        }
        event.accepted = true;
    }
}
