import QtQuick

TextKey {
    id: tab
    property bool dot: false
    // Reserve the recording marker only on Library, keeping the label
    // and marker centered as a single unit without an icon canvas.
    leftPadding: dot ? marker.width + Math.round(px * 0.42) : 0
    Rectangle {
        id: marker
        visible: tab.dot
        width: Math.round(tab.px * 0.5)
        height: width
        radius: width
        color: "#ff7477"
        x: Math.max(0, (tab.width - tab.implicitContentWidth - tab.leftPadding) / 2)
        anchors.verticalCenter: parent.verticalCenter
    }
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
