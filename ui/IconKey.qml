import QtQuick

// Transport buttons share press and focus feedback with labelled actions.
// A single icon needs no label, font, dot or row layout.
PressKey {
    id: key
    required property string glyph
    property int iconSize: app.design.controlIcon
    contentItem: Item {
        Glyph {
            anchors.centerIn: parent
            // Press the symbol without changing its hit area or row position.
            scale: key.animateFeedback ? 1 - Math.max(0, key.pressWashOpacity - 0.10) : 1
            name: key.glyph
            ink: key.ink
            width: key.iconSize
            height: width
        }
    }
}
