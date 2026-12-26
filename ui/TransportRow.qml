import QtQuick

Row {
    id: controls
    required property int playSize
    required property int skipSize
    property int skipWidth: skipSize + 8
    property bool stations: false
    property int stationSize: 36
    enabled: app.session.ready
    // Keep the connection indicator legible when its parent is disabled.
    // Each control dims only once, including during helper startup.
    component StationKey: IconKey {
        visible: controls.stations
        opacity: enabled ? 1 : 0.5
        enabled: !app.dvr.previewing && app.dvr.pending !== "freeze"
        anchors.verticalCenter: parent.verticalCenter
        iconSize: controls.stationSize
        width: 48
    }
    StationKey {
        objectName: "previousStation"
        glyph: "prev"
        hint: qsTr("Previous station")
        onClicked: app.session.stepStation(-1)
    }
    IconKey {
        anchors.verticalCenter: parent.verticalCenter
        objectName: "rewind"
        enabled: !app.liveMode || app.session.player.canSeek
        opacity: !enabled ? 0.5 : 1
        glyph: "back"
        iconSize: controls.skipSize
        width: controls.skipWidth
        height: width
        hint: qsTr("Back 30 seconds")
        onClicked: app.session.player.skip(-30)
    }
    PlayKey {
        objectName: "play"
        width: controls.playSize
        height: width
    }
    IconKey {
        anchors.verticalCenter: parent.verticalCenter
        objectName: "forward"
        enabled: !app.liveMode || app.session.player.canSeek
        opacity: !enabled ? 0.5 : 1
        glyph: "forward"
        iconSize: controls.skipSize
        width: controls.skipWidth
        height: width
        hint: qsTr("Forward 30 seconds")
        onClicked: app.session.player.skip(30)
    }
    StationKey {
        objectName: "nextStation"
        glyph: "next"
        hint: qsTr("Next station")
        onClicked: app.session.stepStation(1)
    }
}
