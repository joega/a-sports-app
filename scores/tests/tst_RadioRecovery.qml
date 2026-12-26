import QtQuick
import QtTest
import "../../ui" as UI

TestCase {
    name: "RadioRecovery"
    when: windowShown

    Component {
        id: harness
        Item {
            id: app
            property bool liveMode: true
            property bool compact: false
            property int page: 3
            property string overlay: ""
            property var activeFocusItem: null
            property var outputs: ({delayMs: 0})
            property alias input: editor
            property alias audio: station
            property int bookmarks: 0
            property var dvr: ({saved: !!station.savedId, available: false, busy: false,
                canBookmark: !!station.savedId, bookmarkNow: () => ++app.bookmarks})
            property var session: QtObject {
                property var presets: []
                property bool ready: true
                property var player: UI.LivePlayer { service: station; selectedId: "weei-fm" }
            }
            TextInput { id: editor }
            QtObject {
                id: station
                property bool ready: true
                property bool previewing: false
                property bool playing: false
                property string stationId: "weei-fm"
                property string savedId: ""
                property string state: "interrupted"
                property string error: ""
                property bool nullOutput: true
                property real volume: 1
                property int positionMs: 1000
                property int durationMs: 3000
                property int rewindMinutes: 30
                property bool presenting: true
                property var peaks: []
                property int retryAttempt: 2
                property int retryLimit: 5
                property bool stationUnavailable: false
                property int retries: 0
                property string tuned: ""
                function retryStream() { ++retries }
                function tune(id) { tuned = id }
            }
            UI.PlaybackShortcuts {}
        }
    }

    function test_hiddenPeaksResumeWithNewestFrame() {
        failOnWarning(/.*/)
        const host = createTemporaryObject(harness, this)
        const audio = host.audio
        const player = host.session.player
        audio.peaks = [0.25, 0.5]
        compare(player.peaks, audio.peaks)
        audio.presenting = false
        compare(player.peaks, [])
        audio.peaks = [0.75, 1]
        compare(player.peaks, [])
        audio.presenting = true
        compare(player.peaks, [0.75, 1])
        audio.savedId = "file"
        compare(player.peaks, [])
        audio.savedId = ""
        compare(player.peaks, audio.peaks)
    }
    function test_liveOnlyHint() {
        failOnWarning(/.*/)
        const host = createTemporaryObject(harness, this)
        const audio = host.audio
        const player = host.session.player
        audio.playing = true
        audio.state = "playing"
        audio.nullOutput = false
        audio.durationMs = 0
        compare(player.playerStatus, "Playing")
        audio.rewindMinutes = 0
        compare(player.playerStatus, "Live only · Pause to keep your place")
        audio.durationMs = 1000
        verify(!player.liveOnly)
        audio.durationMs = 0
        audio.state = "interrupted"
        verify(!player.liveOnly)
        compare(player.playerStatus, player.status)
    }
    function test_waitingForAudio() {
        failOnWarning(/.*/)
        const host = createTemporaryObject(harness, this)
        const audio = host.audio
        const player = host.session.player
        for (const state of ["connecting", "buffering", "interrupted", "recovering"]) {
            audio.state = state
            verify(player.waiting)
        }
        audio.state = "paused"
        verify(!player.waiting)
        audio.state = "connecting"
        audio.error = "Disconnected"
        verify(!player.waiting)
    }

    function test_retry_data() {
        return [{tag: "radio", compact: false}, {tag: "compact", compact: true}]
    }

    function test_bookmark_data() { return test_retry_data() }

    function test_bookmark(data) {
        failOnWarning(/.*/)
        const host = createTemporaryObject(harness, this)
        host.compact = data.compact
        if (host.compact)
            host.page = 0
        keyClick(Qt.Key_B)
        compare(host.bookmarks, 0)
        host.audio.savedId = "recording"
        host.overlay = "Settings"
        keyClick(Qt.Key_B)
        host.overlay = ""
        host.activeFocusItem = host.input
        keyClick(Qt.Key_B)
        compare(host.bookmarks, 0)
        host.activeFocusItem = null
        keyClick(Qt.Key_B)
        compare(host.bookmarks, 1)
    }

    function test_retry(data) {
        failOnWarning(/.*/)
        const host = createTemporaryObject(harness, this)
        verify(!!host)
        host.compact = data.compact
        if (host.compact)
            host.page = 0
        const player = host.session.player
        const audio = host.audio
        compare(player.status, "Retrying 2/5")
        verify(player.retryHint.includes("keep buffered audio"))
        keyClick(Qt.Key_R)
        compare(audio.retries, 1)

        // Pausing the buffered audio does not cancel the station's retry cycle.
        audio.state = "paused"
        audio.retryAttempt = 0
        audio.stationUnavailable = true
        compare(player.retryStatus, "Offline · Retry")
        compare(player.compactRetry, "Paused · Offline · Retry")
        audio.durationMs = 0
        compare(player.compactRetry, "Offline · Retry")
        audio.durationMs = 3000
        keyClick(Qt.Key_R)
        compare(audio.retries, 2)
        compare(audio.tuned, "")
        host.overlay = "Settings"
        keyClick(Qt.Key_R)
        host.overlay = ""
        host.activeFocusItem = host.input
        keyClick(Qt.Key_R)
        host.activeFocusItem = null
        audio.savedId = "recording"
        keyClick(Qt.Key_R)
        compare(audio.retries, 2)
        audio.savedId = ""
        audio.stationUnavailable = false
        audio.retryLimit = 0
        compare(player.retryStatus, "")
        keyClick(Qt.Key_R)
        audio.state = "playing"
        keyClick(Qt.Key_R)
        compare(audio.tuned, "")
        compare(audio.retries, 2)

        // A failed initial connection has no live receiver to resume.
        audio.state = "error"
        audio.stationUnavailable = true
        keyClick(Qt.Key_R)
        compare(audio.tuned, "weei-fm")
        compare(audio.retries, 2)
        audio.tuned = ""
        audio.stationUnavailable = false
        audio.state = "idle"
        keyClick(Qt.Key_R)
        compare(audio.tuned, "weei-fm")
    }
}
