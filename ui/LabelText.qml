import QtQuick

Text {
    property int px: 24
    property bool bold: false
    property bool shadow: false
    font.family: app.typeface
    font.pixelSize: px
    font.weight: bold ? Font.DemiBold : Font.Normal
    renderType: Text.QtRendering
    color: "#fcfdff"
    textFormat: Text.PlainText
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight
    style: shadow ? Text.Raised : Text.Normal
    styleColor: "#700d1422"
}
