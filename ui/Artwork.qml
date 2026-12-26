import QtQuick

Rectangle {
    id: artwork
    property bool sample: false
    // A continuously resizable badge can request one image at its largest
    // logical size rather than decoding again for every pixel of a drag.
    property int decodeWidth: 0
    property real decodeScale: 0
    readonly property var info: app.session.catalog.stations[stationId] || ({})
    property string stationId: app.dvr.saved ? app.dvr.playingRow?.stationId ?? "" : app.session.stationId
    radius: width * 0.19
    antialiasing: true
    border.pixelAligned: false
    color: info.dark ? "#102947" : info.backdrop || "#19283e"
    border.width: 1.2
    border.color: "#50ffffff"
    Image {
        anchors.centerIn: parent
        width: parent.width * (artwork.info.inset ? 0.88 : 0.90)
        height: width
        fillMode: Image.PreserveAspectFit
        source: {
            const art = artwork.info.art;
            if (artwork.sample || !art)
                return "../share/a-sports-app.svg";
            if (art.endsWith(".webp") && sourceSize.width * Screen.devicePixelRatio <= 256)
                return "qrc:/previews/" + art.slice(0, -5) + ".png";
            return "../assets/stations/" + art;
        }
        mipmap: true
        sourceSize.width: artwork.decodeWidth || Math.max(1, Math.ceil(width * (artwork.decodeScale || stage.unit)))
    }
}
