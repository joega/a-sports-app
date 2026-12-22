import QtQuick

Row {
    id: show
    required property var library
    signal focused()
    visible: library.hasShowAction
    spacing: 14
    ActionKey {
        objectName: "playShow"
        text: show.library.showAction
        hint: text + "  ·  " + show.library.showHint
        glyph: text === "Pause show" ? "pause" : "play"
        iconSize: 19
        px: show.width < 540 ? 17 : 19
        height: 42
        framed: true
        fill: app.mint
        ink: "#11243a"
        enabled: !show.library.dvr.busy
        opacity: enabled ? 1 : 0.5
        onVisualFocusChanged: if (visualFocus) show.focused()
        onClicked: show.library.playShow()
    }
    LabelText {
        objectName: "showPosition"
        text: show.library.showHint
        color: "#dce5f2"
        width: Math.max(0, show.width - x)
        height: 42
        px: show.width < 540 ? 17 : 19
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 14
    }
}
