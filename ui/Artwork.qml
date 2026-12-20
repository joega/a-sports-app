import QtQuick

Rectangle {
    property bool sample: false
    property string stationId: app.session.stationId
    radius: width * 0.19
    antialiasing: true
    border.pixelAligned: false
    color: app.session.catalog.stations[stationId].dark ? "#102947" : "#19283e"
    border.width: 1.2
    border.color: "#50ffffff"
    Image {
        anchors.centerIn: parent
        width: parent.width * (app.session.catalog.stations[stationId].inset ? 0.88 : 0.90)
        height: width
        fillMode: Image.PreserveAspectFit
        source: parent.sample ? "../share/a-sports-app.svg" : "../assets/stations/" + app.session.catalog.stations[parent.stationId].art
        mipmap: true
        sourceSize.width: Math.max(1, Math.ceil(width * stage.unit))
    }
}
