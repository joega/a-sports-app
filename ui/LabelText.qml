import QtQuick

Text {
    property int px: app.design?.section ?? 24
    property bool bold: false
    property bool shadow: false
    font.family: app.typeface
    font.pixelSize: px
    font.weight: bold ? Font.DemiBold : Font.Normal
    renderType: Text.QtRendering
    color: app.design?.text ?? "#f8fbff"
    textFormat: Text.PlainText
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight
    style: shadow ? Text.Raised : Text.Normal
    styleColor: "#90091425"
}
