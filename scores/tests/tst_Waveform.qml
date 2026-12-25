import QtQuick
import QtTest
import "../../ui" as Ui

TestCase {
    id: app
    name: "Waveform"
    when: windowShown
    visible: true
    width: 400
    height: 120
    property bool compact: true
    property bool liveMode: true
    property QtObject audioService: QtObject { property bool presenting: true }
    property bool sampleMode: false
    property bool demoCapture: false
    property int visibility: Window.Windowed
    property color mint: "#7df4d2"
    function accentFill(alpha, fallback) { return fallback }
    property QtObject dvr: QtObject { property bool saved: false }
    property QtObject session: QtObject {
        property QtObject player: QtObject {
            property string state: "playing"
            property int positionMs: 500
            property real progress: 0.5
            property var peaks: [0.1, 0.9, 0.3]
        }
    }
    Component { id: component; Ui.Waveform { width: 380; height: 48 } }
    function test_pauseSeekResume() {
        failOnWarning(/.*/)
        const wave = createTemporaryObject(component, app)
        verify(!!wave)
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
        app.dvr.saved = true
        compare(wave.values, [])
        app.dvr.saved = false
    }
}
