import QtQuick
import QtTest
import "../../ui" as Ui

TestCase {
    id: app
    name: "Waveform"
    when: windowShown
    visible: true
    width: 500
    height: 200
    property bool compact: true
    property bool demoCapture: false
    property bool sampleMode: false
    property bool liveMode: true
    property bool motion: false
    property int visibility: Window.Windowed
    property QtObject audioService: QtObject { property bool presenting: true }
    property bool highContrast: false
    property string typeface: Qt.application.font.family
    property color mint: "#7df4d2"
    property Ui.Design design: Ui.Design {}
    property var dvr: QtObject {
        property string savedId: ""
        readonly property bool saved: !!savedId
    }
    property var outputs: QtObject { property int delayMs: 0 }
    property var session: QtObject {
        property string stationId: "weei-fm"
        property bool ready: true
        property var player: QtObject {
            property int positionMs: 60000
            property int durationMs: 120000
            property string state: "paused"
            property bool canSeek: true
            property real progress: positionMs / durationMs
            property var peaks: [0.1, 0.5, 0.9]
            property var requests: []
            function skip(seconds) { requests.push(seconds); }
            function scrub(fraction) { requests.push(fraction); }
        }
    }
    function clock(s) { return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0"); }
    function accentFill(alpha) { return Qt.rgba(mint.r, mint.g, mint.b, alpha / 255); }
    Ui.Waveform { id: wave; x: 50; y: 70; width: 400; height: 42 }
    function init() {
        failOnWarning(/.*/);
        mouseMove(app, 5, 5);
        app.session.player.requests = [];
        app.session.player.state = "playing";
        app.session.player.progress = 0.5;
        app.session.player.peaks = [0.1, 0.9, 0.3];
        app.session.stationId = "weei-fm";
        app.dvr.savedId = "";
        app.outputs.delayMs = 0;
    }
    function test_compactPeaks() {
        const data = [0.1, 0.8, 0.3, 0.2, 0.9];
        compare(wave.barPeak(data, 0, 2), 0.8);
        compare(wave.barPeak(data, 1, 2), 0.9);
        compare(wave.barPeak(data, 9, 10), 0.9);
        compare(wave.barPeak([], 2, 5), 0);
    }
    function test_pauseSeekResume() {
        const player = session.player
        compare(wave.head, 0.5)
        player.state = "paused"
        player.peaks = [0.3, 0.6, 0.2]
        player.progress = 0.4
        compare(wave.head, 0.5)
        compare(wave.values[1], 0.9)
        tryCompare(wave, "head", 0.4, 2500)
        compare(wave.values[1], 0.6)
        player.progress = 0.21
        player.positionMs = 250
        compare(wave.head, 0.21)
        app.visibility = Window.Hidden
        compare(wave.values, [])
        compare(wave.head, 0)
        player.progress = 0.15
        app.visibility = Window.Windowed
        compare(wave.head, 0.15)
        player.state = "playing"
        player.progress = 0.45
        compare(wave.head, 0.45)
        // A suspended workspace can leave visibility set to Windowed.
        audioService.presenting = false
        compare(wave.values, [])
        compare(wave.head, 0)
        player.progress = 0.52
        audioService.presenting = true
        compare(wave.head, 0.52)
        compare(wave.values[1], 0.6)
        app.dvr.savedId = "part-1"
        compare(wave.values, [])
        app.dvr.savedId = ""
    }
    function test_cursorAndBarBoundary() {
        const player = app.session.player;
        player.progress = 0.501;
        compare(wave.playedBars, 51);
        player.progress = 0.509;
        compare(wave.playedBars, 51);
        compare(wave.head, 0.509);
        player.progress = 0.511;
        compare(wave.playedBars, 52);
        player.progress = 1;
        compare(wave.playedBars, 100);
        app.audioService.presenting = false;
        compare(wave.playedBars, 0);
        app.audioService.presenting = true;
    }
    function test_compactPreviewStaysOnTimeline() {
        for (const x of [1, 195, 399]) {
            mouseMove(wave, x, 20);
            tryVerify(() => !!findChild(wave, "seekPreviewBox"));
            const box = findChild(wave, "seekPreviewBox");
            const pos = box.mapToItem(wave, 0, 0);
            verify(pos.x >= 0 && pos.x + box.width <= wave.width);
            verify(pos.y >= 0 && pos.y + box.height <= wave.height);
            verify(x < pos.x || x > pos.x + box.width);
        }
    }
    function test_drag() {
        mouseMove(wave, 100, 20);
        tryVerify(() => !!findChild(wave, "seekPreview"));
        compare(findChild(wave, "seekPreview").text, "−1:30");
        mousePress(wave, 100, 20);
        for (let i = 110; i <= 300; i += 10)
            mouseMove(wave, i, 20);
        compare(wave.head, 0.5);
        compare(findChild(wave, "seekPreview").text, "−0:30");
        compare(app.session.player.requests.length, 0);
        mouseRelease(wave, 300, 20);
        compare(app.session.player.requests, [0.75]);
        mouseMove(app, 5, 5);
        tryVerify(() => !wave.previewing);
    }
    function test_changeSource() {
        mousePress(wave, 100, 20);
        app.session.stationId = "wbz-fm";
        mouseRelease(wave, 130, 20);
        compare(app.session.player.requests, []);
        mousePress(wave, 180, 20);
        app.dvr.savedId = "part-2";
        mouseRelease(wave, 100, 20);
        compare(app.session.player.requests, []);
    }
    function test_edges() {
        app.outputs.delayMs = 5000;
        compare(wave.timeAt(0.5), "−0:55");
        compare(wave.timeAt(0.97), "Live");
        app.dvr.savedId = "part-1";
        compare(wave.timeAt(0.75), "1:30 / 2:00");
        mousePress(wave, 100, 20);
        mouseRelease(wave, -20, 20);
        mousePress(wave, 100, 20);
        mouseRelease(wave, 430, 20);
        compare(app.session.player.requests, [0, 1]);
    }
    function test_keyboard() {
        wave.forceActiveFocus();
        for (const key of [Qt.Key_Left, Qt.Key_Right, Qt.Key_PageUp, Qt.Key_PageDown, Qt.Key_Home, Qt.Key_End])
            keyClick(key);
        compare(app.session.player.requests, [-30, 30, 60, -60, 0, 1]);
    }
}
