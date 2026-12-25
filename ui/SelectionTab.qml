import QtQuick

ActionKey {
    id: tab
    // The rim marks selection without changing text metrics or tab positions.
    outlined: highlighted
    Accessible.role: Accessible.PageTab
    Accessible.selected: highlighted

    // Only the surface fades. Selection, label and focus are immediate.
    property color selectedFill: app.design.surface
    property real strength: 0
    Component.onCompleted: {
        selectionFade.stop();
        strength = highlighted ? 1 : 0;
    }
    fill: Qt.alpha(selectedFill, selectedFill.a * strength)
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
