import QtQuick

Row {
    id: controls
    required property int playSize
    required property int skipSize
    property int skipWidth: skipSize + 8
    property bool stations: false
    enabled: app.session.ready
    opacity: enabled ? 1 : 0.5
    ActionKey {
        visible: controls.stations
        anchors.verticalCenter: parent.verticalCenter
        glyph: "prev"
        iconSize: 36
        hint: "Previous station"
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
        iconSize: width * 0.5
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
    ActionKey {
        visible: controls.stations
        anchors.verticalCenter: parent.verticalCenter
        glyph: "next"
        iconSize: 36
        hint: "Next station"
        onClicked: app.session.stepStation(1)
    }
}
