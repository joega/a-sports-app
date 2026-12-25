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
    component StationKey: ActionKey {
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
    ActionKey {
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
    ActionKey {
        width: controls.playSize
        height: width
        fill: app.mint
        round: true
        ink: app.design.ink
        iconSize: controls.playSize * 0.5
        // A disabled Play icon suggests another tap when a tune is underway.
        // Keep the same footprint and identify the wait without a busy timer.
        readonly property bool waiting: app.liveMode && !!app.session.player.waiting
        glyph: waiting ? "clock" : app.session.playing ? "pause" : "play"
        objectName: "play"
        enabled: !app.liveMode || app.session.player.canToggle
        opacity: enabled ? 1 : waiting ? 0.82 : 0.5
        hint: waiting ? app.session.player.status : app.session.playing ? qsTr("Pause") : app.session.player.hasSession ? qsTr("Resume") : qsTr("Play")
        Accessible.description: {
            if (!enabled)
                return "";
            if (!app.session.player.hasSession)
                return qsTr("Start playback");
            if (!app.session.playing)
                return qsTr("Resume from the paused position");
            return app.liveMode && !app.dvr.saved ? qsTr("Pause while the station continues buffering")
                : qsTr("Pause and keep your position");
        }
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
