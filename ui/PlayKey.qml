import QtQuick

IconKey {
    fill: app.mint
    round: true
    ink: app.design.ink
    iconSize: width * 0.5
    // A disabled Play icon suggests another tap when a tune is underway.
    // Keep the same footprint and identify the wait without a busy timer.
    readonly property bool waiting: app.liveMode && !!app.session.player.waiting
    glyph: waiting ? "clock" : app.session.playing ? "pause" : "play"
    enabled: app.session.ready && (!app.liveMode || app.session.player.canToggle)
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
