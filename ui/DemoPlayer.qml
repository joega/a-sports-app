import QtQuick

// Entirely in memory. Its clock and synthetic history only exist in demo mode.
QtObject {
    id: simulator
    readonly property bool hasSession: true
    readonly property bool ready: true
    property bool playing: true
    property real volume: 0.68
    property int delay: 0
    property int elapsed: 768
    readonly property int buffered: Math.min(elapsed, 1800)
    readonly property real progress: 1 - delay / buffered
    property int recordStart: -1
    property string recordStation: ""
    property var library: []
    signal message(string text)
    readonly property Timer clock: Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            simulator.elapsed++;
            if (!simulator.playing)
                simulator.seekDelay(simulator.delay + 1);
        }
    }

    function stop() {
        playing = false;
        delay = 0;
    }
    function togglePlayback() {
        playing = !playing;
    }
    function setVolume(value) {
        volume = value;
    }
    function goLive() {
        playing = true;
        delay = 0;
    }
    function seekDelay(seconds) {
        delay = Math.max(0, Math.min(buffered, seconds));
    }
    function skip(seconds) {
        seekDelay(delay - seconds);
    }
    function scrub(fraction) {
        seekDelay(Math.round((1 - fraction) * buffered));
    }
    function saveEntry(stationId, kind, seconds) {
        library = [
            {
                station: stationId,
                kind: kind,
                length: seconds
            }
        ].concat(library);
        message(kind + " saved to preview library");
    }
    function removeEntry(index) {
        library = library.filter((_, n) => n !== index);
    }
    function record(stationId) {
        if (recordStart < 0) {
            recordStart = elapsed;
            recordStation = stationId;
            message("Simulated recording started");
        } else {
            saveEntry(recordStation, "Recording", Math.max(1, elapsed - recordStart));
            recordStart = -1;
        }
    }
}
