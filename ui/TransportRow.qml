import QtQuick

Row {
    id: controls
    required property int playSize
    required property int skipSize
    property int skipWidth: skipSize + 8
    property bool stations: false
    property int stationSize: 36
    enabled: app.session.ready
    opacity: enabled ? 1 : 0.5
    component StationKey: ActionKey {
        visible: controls.stations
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
    ActionKey {
        anchors.verticalCenter: parent.verticalCenter
        objectName: "rewind"
        enabled: !app.liveMode || app.session.player.canSeek
        opacity: !enabled ? 0.5 : 1
        glyph: "back"
        iconSize: controls.skipSize
        width: controls.skipWidth
        height: width
        hint: "Back 30 seconds"
        onClicked: app.session.player.skip(-30)
    }
    ActionKey {
        width: controls.playSize
        height: width
        fill: app.mint
        round: true
        ink: "#0c2433"
        iconSize: controls.playSize * 0.5
        glyph: app.session.playing ? "pause" : "play"
        objectName: "play"
        enabled: !app.liveMode || app.session.player.canToggle
        opacity: !enabled ? 0.5 : 1
        hint: app.session.playing ? "Pause" : "Play"
        onClicked: app.session.player.togglePlayback()
    }
    ActionKey {
        anchors.verticalCenter: parent.verticalCenter
        objectName: "forward"
        enabled: !app.liveMode || app.session.player.canSeek
        opacity: !enabled ? 0.5 : 1
        glyph: "forward"
        iconSize: controls.skipSize
        width: controls.skipWidth
        height: width
        hint: "Forward 30 seconds"
        onClicked: app.session.player.skip(30)
    }
    StationKey {
        objectName: "nextStation"
        glyph: "next"
        hint: qsTr("Next station")
        onClicked: app.session.stepStation(1)
    }
}
