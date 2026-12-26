import QtQuick

Text {
    property int px: app.design?.section ?? 24
    property bool bold: false
    property bool prominent: false
    property bool shadow: false
    font: {
        const size = Math.max(1, px);
        const weight = prominent ? Font.Bold : bold ? Font.DemiBold : Font.Normal;
        const fonts = app.design?.labelFonts;
        // Bound the cache to common label sizes and the three weights.
        const key = size + "/" + weight;
        const styles = size <= 64 ? fonts?.styles : null;
        if (styles && styles[key])
            return styles[key];
        const attributes = {family: fonts?.family ?? app.typeface, pixelSize: size, weight};
        if (app.design?.numberFeatures)
            attributes.features = app.design.numberFeatures;
        const value = Qt.font(attributes);
        if (styles)
            styles[key] = value;
        return value;
    }
    renderType: Text.QtRendering
    color: app.design?.text ?? "#f8fbff"
    textFormat: Text.PlainText
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight
    style: shadow ? Text.Raised : Text.Normal
    styleColor: "#90091425"
}
