import QtQuick

GlassCard {
    tint: "#f5102438"
    StationList {
        anchors.fill: parent
        anchors.margins: 10
        compact: true
        selected: app.session.stationId
        onChosen: id => {
            app.session.tune(id);
            app.overlay = "";
        }
    }
    ActionKey {
        objectName: "closeStations"
        anchors.right: parent.right
        anchors.rightMargin: 10
        y: 10
        height: 40
        glyph: "close"
        hint: "Close stations"
        iconSize: 20
        onClicked: app.overlay = ""
    }
}
