import QtQuick

Rectangle {
    id: artwork
    property bool sample: false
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
        source: parent.sample || !artwork.info.art ? "../share/a-sports-app.svg" : "../assets/stations/" + artwork.info.art
        mipmap: true
        sourceSize.width: Math.max(1, Math.ceil(width * stage.unit))
    }
}
