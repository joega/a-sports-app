import QtQuick

// Selecting a station on startup is silent. Only a user action requests a tune.
QtObject {
    id: radio
    signal delaying()
    signal stopped()
    required property var service
    required property string selectedId
    readonly property bool hasSession: state !== "idle" || pendingStation !== "" || !!service.savedId || service.previewing
    readonly property bool ready: service.ready
    readonly property bool playing: service.playing
    readonly property string stationId: service.stationId
    readonly property string state: service.state
    readonly property string error: service.error
    readonly property real volume: service.volume
    readonly property int positionMs: service.positionMs
    readonly property int durationMs: service.durationMs
    readonly property int buffered: Math.floor(durationMs / 1000)
    readonly property int delay: service.savedId ? 0 : Math.max(0, Math.floor((durationMs - positionMs - app.outputs.delayMs) / 1000))
    readonly property real progress: durationMs > 0 ? positionMs / durationMs : 0
    readonly property var peaks: service.presenting === false || service.savedId ? [] : service.peaks
    readonly property bool silent: service.nullOutput
    readonly property int recordStart: -1
    readonly property var library: []
    readonly property bool canSeek: ready && durationMs > 0 && state !== "error"
    // Live only acquires a temporary timeline on Pause. Restore the hint
    // only at the live edge, leaving retry and output messages intact.
    readonly property bool liveOnly: ready && playing && state === "playing" && !service.savedId
        && service.rewindMinutes === 0 && durationMs === 0
    readonly property string playerStatus: liveOnly
        ? (silent ? qsTr("Live only · Silent output") : qsTr("Live only · Pause to keep your place"))
        : status
    readonly property bool canToggle: ready && (playing || state === "paused" || state === "idle")
    readonly property bool canStop: ready && state !== "idle"
    readonly property bool retrying: service.retryAttempt > 0
    readonly property bool retryNeeded: service.retryLimit > 0 && service.stationUnavailable
    // A paused station may still be reconnecting behind its rewind buffer.
    readonly property bool canRetryStream: !service.savedId && (retrying || retryNeeded)
    readonly property string retryHint: canSeek ? qsTr("Retry now and keep buffered audio") : qsTr("Retry this station now")
    readonly property string retryStatus: retryNeeded ? qsTr("Offline · Retry")
        : retrying ? qsTr("Retrying %1/%2").arg(service.retryAttempt).arg(service.retryLimit) : ""
    // Pausing and recovering a live stream can happen at the same time.
    // The small player has only one label beside the timeline for both.
    readonly property string compactRetry: state === "paused" && canSeek
        ? qsTr("Paused · %1").arg(retryStatus) : retryStatus
    readonly property bool waiting: !error && !canToggle && (!ready || state === "connecting"
        || state === "buffering" || state === "interrupted" || state === "recovering")
    readonly property string status: {
        if (error)
            return "Unavailable";
        if (!ready)
            return "Starting…";
        switch (state) {
        case "idle": return "Press play to listen";
        case "connecting": return "Connecting…";
        case "buffering": return service.syncing ? "Syncing…" : "Buffering…";
        case "interrupted": return retryStatus || qsTr("Reconnecting…");
        case "recovering": return "Reopening audio…";
        case "paused": return "Paused";
        default: return silent ? "Silent output" : "Playing";
        }
    }

    property string pendingStation: ""
    onReadyChanged: {
        // Let the session restore volume before starting the stream.
        if (ready && pendingStation)
            Qt.callLater(function () {
                if (radio.ready && radio.pendingStation)
                    radio.tune(radio.pendingStation);
            });
    }
    function tune(id) {
        if (!ready) {
            pendingStation = id;
            service.retry();
            return;
        }
        pendingStation = "";
        if (id.startsWith("custom-"))
            service.tuneCustom(id, app.stationStore.url(id));
        else
            service.tune(id);
    }
    function togglePlayback() {
        if (!canToggle)
            return;
        if (state === "idle")
            tune(selectedId);
        else if (playing) {
            delaying();
            service.pause();
        } else
            service.play();
    }
    function setVolume(value) {
        service.setVolume(value);
    }
    function skip(seconds) {
        if (canSeek) {
            if (seconds < 0)
                delaying();
            service.skip(Math.round(seconds * 1000));
        }
    }
    function scrub(fraction) {
        if (canSeek) {
            if (fraction < progress)
                delaying();
            service.seek(Math.round(fraction * durationMs));
        }
    }
    function goLive() {
        if (service.savedId && app.dvr.chasing && app.dvr.returnStation)
            app.session.tune(app.dvr.playingRow.stationId);
        else if (service.savedId)
            tune(selectedId);
        else if (canSeek)
            service.goLive();
    }
    function stop() {
        stopped();
        pendingStation = "";
        if (ready && canStop)
            service.stop();
    }
    function retry() {
        if (canRetryStream)
            service.retryStream();
        else
            tune(selectedId);
    }
}
