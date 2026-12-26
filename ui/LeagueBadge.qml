import QtQuick

Rectangle {
    id: badge
    required property string league
    // The row decides which game state is public, including spoiler masking.
    required property bool onField
    readonly property alias truncated: label.truncated
    // Reserve enough space for NCAAM and NCAAF at the smallest list width.
    implicitWidth: 62
    implicitHeight: 30
    radius: 7
    color: onField ? app.design.selected : app.highContrast ? app.design.field : "#17dbeaff"
    LabelText {
        id: label
        anchors.fill: parent
        anchors.leftMargin: 2
        anchors.rightMargin: 2
        horizontalAlignment: Text.AlignHCenter
        text: badge.league
        bold: true
        px: app.design.caption
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: app.design.micro
        color: badge.onField ? app.mint : app.design.text
    }
}
