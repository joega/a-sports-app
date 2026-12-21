import QtQuick

// The Go process is the only playback clock. A disconnected helper remains
// in this mode until it is retried, with no synthetic playback or history.
QtObject {
    id: sample
    required property QtObject service
    readonly property bool hasSession: playing || (positionMs > 0 && positionMs < durationMs)
    readonly property bool ready: service.ready
    readonly property bool playing: service.playing
    readonly property string error: service.error
    readonly property real volume: service.volume
    readonly property int positionMs: service.positionMs
    readonly property int durationMs: service.durationMs
    readonly property real progress: durationMs > 0 ? positionMs / durationMs : 0
    readonly property var peaks: service.peaks
    readonly property bool silent: service.nullOutput
    readonly property int recordStart: -1
    readonly property var library: []

    function togglePlayback() {
        if (ready) {
            if (playing)
                service.pause();
            else
                service.play();
        }
    }
    function setVolume(value) {
        if (ready)
            service.setVolume(value);
    }
    function skip(seconds) {
        if (ready)
            service.seek(Math.max(0, Math.min(durationMs - 1, positionMs + seconds * 1000)));
    }
    function scrub(fraction) {
        if (ready)
            service.seek(Math.max(0, Math.min(durationMs - 1, Math.round(fraction * durationMs))));
    }
    function stop() {
        service.stop();
    }
    function retry() {
        service.retry();
    }
}
