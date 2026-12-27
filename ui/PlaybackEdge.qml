import QtQuick

// The same action sits beside the timeline in all three players. Only the
// full player has room to put the listening state on its own line.
TextKey {
    id: edge
    required property string mode
    readonly property bool mini: mode === "mini"
    readonly property bool dock: mode === "strip"
    readonly property string goLiveLabel: qsTr("Go live")
    readonly property string liveLabel: "●  LIVE"
    readonly property var source: app.session.player
    readonly property bool saved: app.dvr.saved
    readonly property bool failed: !!source.error
    readonly property bool reconnect: app.liveMode && !saved && source.canRetryStream
    readonly property bool outputError: app.liveMode && source.state === "recovering" && !!app.audioService.outputError
    readonly property bool needsAction: failed || reconnect || outputError
    readonly property bool paused: app.liveMode ? source.state === "paused" : !app.session.playing
    readonly property bool delayed: !saved && !app.sampleMode && app.session.delay > 0
    readonly property string offset: delayed ? "−" + app.clock(app.session.delay) : ""
    readonly property string targetStation: app.dvr.returnStation?.shortName || app.dvr.returnStation?.name
        || app.session.station?.shortName || app.session.station?.name || ""
    readonly property string elapsed: saved || app.sampleMode ? app.clock(Math.floor(source.positionMs / 1000)) : ""
    readonly property string savedTime: saved ? elapsed + " / " + app.clock(source.buffered) : ""
    readonly property string status: paused ? qsTr("Paused") : app.liveMode && (!source.playing || source.silent)
        ? source.status : delayed ? qsTr("Delayed") : qsTr("Playing")

    objectName: failed || reconnect ? "retryAudio" : app.sampleMode ? (dock ? "stop" : "samplePosition") : "liveButton"
    fill: needsAction ? app.mint : app.sampleMode ? "transparent" : app.design.selected
    ink: needsAction ? app.design.ink : app.mint
    emphatic: !saved && !app.sampleMode
    px: mini ? 14 : dock ? app.design.caption : app.design.body
    // A buffering label must never issue a surprise seek while reconnecting.
    readonly property bool pending: app.liveMode && source.waiting && !needsAction && !saved
    enabled: !pending && (!app.sampleMode || dock || needsAction)
    opacity: 1
    text: {
        if (outputError)
            return qsTr("Output");
        if (failed)
            return qsTr("Retry");
        if (reconnect)
            return !source.canSeek ? qsTr("Retry now") : mini ? source.compactRetry : source.retryStatus;
        if (app.sampleMode)
            return dock ? qsTr("Stop") : elapsed;
        if (saved) {
            if (mini)
                return (paused ? qsTr("Paused") + " · " : "") + savedTime + "  ·  " + qsTr("Go live");
            return dock ? goLiveLabel : qsTr("Go live on %1").arg(targetStation);
        }
        if (app.liveMode && !app.session.playing && !paused)
            return source.status;
        if (paused || delayed) {
            if (!mini)
                return goLiveLabel;
            return [paused ? qsTr("Paused") : "", offset, qsTr("Go live")].filter(Boolean).join(" · ");
        }
        if (app.liveMode && app.outputs.delayMs)
            return qsTr("Output −%1 s").arg((app.outputs.delayMs / 1000).toFixed(1));
        return liveLabel;
    }
    Accessible.description: reconnect && paused ? qsTr("Playback stays paused while the stream reconnects") : ""
    hint: outputError ? qsTr("Choose audio output")
        : reconnect ? source.retryHint
        : failed ? qsTr("Retry · %1").arg(source.error)
        : app.sampleMode ? text
        : saved ? qsTr("Go live on %1").arg(targetStation)
        : dock && delayed ? qsTr("%1 behind live · Go live").arg(app.clock(app.session.delay))
        : paused || delayed ? qsTr("Return to live") : text
    onClicked: {
        if (outputError) {
            app.outputOrigin = this;
            app.overlay = "Outputs";
        } else if (failed || reconnect)
            source.retry();
        else if (app.sampleMode)
            source.stop();
        else
            source.goLive();
    }
}
