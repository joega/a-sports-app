import QtQuick
import "Fixtures.js" as Data

Rectangle {
    property int stationId: app.stationId
    radius: width * 0.19
    antialiasing: true
    border.pixelAligned: false
    color: stationId === 0 ? "#102947" : "#19283e"
    border.width: 1.2
    border.color: "#50ffffff"
    Image {
        anchors.centerIn: parent
        width: parent.width * (stationId === 1 ? 0.88 : 0.90)
        height: width
        fillMode: Image.PreserveAspectFit
        source: "../assets/stations/" + Data.stations[parent.stationId].art
        mipmap: true
        sourceSize.width: Math.max(1, Math.ceil(width * stage.unit))
    }
}
