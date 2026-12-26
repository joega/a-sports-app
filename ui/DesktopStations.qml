import QtQuick

StationList {
    dense: radioStations.slot?.dense ?? false
    selected: app.session.stationId
    onChosen: id => app.session.tune(id)
}
