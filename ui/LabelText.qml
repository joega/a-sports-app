import QtQuick

Text {
    property int px: app.design?.section ?? 24
    property bool bold: false
    property bool prominent: false
    property bool shadow: false
    font: {
        const attributes = {
            family: app.typeface,
            pixelSize: Math.max(1, px),
            weight: prominent ? Font.Bold : bold ? Font.DemiBold : Font.Normal
        };
        if (app.design?.numberFeatures)
            attributes.features = app.design.numberFeatures;
        return Qt.font(attributes);
    }
    renderType: Text.QtRendering
    color: app.design?.text ?? "#f8fbff"
    textFormat: Text.PlainText
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight
    style: shadow ? Text.Raised : Text.Normal
    styleColor: "#90091425"
}
