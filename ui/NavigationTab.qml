import QtQuick

ActionKey {
    id: tab
    property int pageIndex: 0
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
    // The rim marks selection without changing text metrics or tab positions.
    outlined: highlighted
    Accessible.role: Accessible.PageTab
    Accessible.selected: highlighted

    // Only the surface fades. Selection, label and focus are immediate.
    property real strength: 0
    Component.onCompleted: {
        selectionFade.stop();
        strength = highlighted ? 1 : 0;
    }
    fill: Qt.alpha(app.design.surface, app.design.surface.a * strength)
    onAnimateFeedbackChanged: if (!animateFeedback) selectionFade.complete()
    onHighlightedChanged: {
        selectionFade.stop();
        selectionFade.to = highlighted ? 1 : 0;
        if (animateFeedback)
            selectionFade.start();
        else
            strength = selectionFade.to;
    }
    NumberAnimation {
        id: selectionFade
        target: tab
        property: "strength"
        duration: app.design.hoverMs
        easing.type: Easing.OutQuad
    }
}
