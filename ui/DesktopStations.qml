import QtQuick

StationList {
    // After a longer stay only the idle toolbar and empty list survive.
    // Drop filtered views so hidden searches never track game updates.
    readonly property bool canParkEmpty: !searching && !favoritesOnly && filter === "All"
    dense: radioStations.slot?.dense ?? false
    selected: app.session.stationId
    onChosen: id => app.session.tune(id)
}
