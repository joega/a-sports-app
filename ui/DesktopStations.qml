import QtQuick

StationList {
    // After a longer stay only the idle toolbar and empty list survive.
    // Drop filtered views so hidden searches never track game updates.
    readonly property bool canParkEmpty: !searching && !favoritesOnly && filter === "All"
    // Keep row height and image requests stable during a quick reversal.
    dense: radioStations.slot?.dense ?? radioStations.parkedDense
    artworkScale: radioStations.slot ? stage.unit : radioStations.parkedScale
    selected: app.session.stationId
    onChosen: id => app.session.tune(id)
}
