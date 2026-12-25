import QtQuick
import QtQuick.Controls.Basic

// Transport keys follow Yakker's desktop player. Keep bare keys out of
// text entry, dialogs and windows with their own navigation (e.g. Scores).
Item {
    id: keys
    readonly property var session: app.session
    readonly property var player: session.player
    readonly property var dvr: app.dvr
    readonly property bool typing: app.activeFocusItem instanceof TextInput || app.activeFocusItem instanceof TextEdit
    readonly property bool available: app.liveMode && !app.overlay && !typing
    readonly property bool listening: available && (app.compact || app.page === 3 || app.page === 4)
    readonly property bool canStep: listening && session.ready && !dvr.saved && !dvr.previewing && dvr.pending !== "freeze"
    readonly property bool canClip: listening && dvr.available && !dvr.busy && !dvr.chasing
        && (dvr.saved || (player.canSeek && player.positionMs >= 250))

    component Key: Shortcut {
        autoRepeat: false
        enabled: keys.listening
    }
    Key {
        sequence: "F1"
        enabled: app.liveMode && !app.overlay
        onActivated: app.overlay = "Shortcuts"
    }
    Key {
        sequence: "?"
        enabled: keys.available
        onActivated: app.overlay = "Shortcuts"
    }
    Key {
        sequence: "Ctrl+4"
        enabled: app.liveMode && !app.compact && !app.overlay
        onActivated: keys.dvr.showLibrary("Recordings")
    }
    Instantiator {
        model: Math.min(10, keys.session.presets.length)
        delegate: Key {
            required property int index
            enabled: keys.listening && !keys.dvr.saved
            sequence: String((index + 1) % 10)
            onActivated: keys.session.choosePreset(index)
        }
    }
    Key { sequences: ["P", "Ctrl+P"]; onActivated: keys.player.togglePlayback() }
    Key { sequences: ["M", "Ctrl+M"]; onActivated: keys.session.toggleMute() }
    Key { sequence: "G"; onActivated: keys.player.goLive() }
    Key { sequence: "L"; onActivated: keys.session.returnToStation() }
    Key {
        sequence: "R"
        enabled: keys.listening && !keys.dvr.saved && (keys.player.canRetryStream || ["error", "idle"].includes(keys.player.state))
        onActivated: keys.player.retry()
    }
    Key { sequence: "Ctrl+Left"; enabled: keys.canStep; onActivated: keys.session.stepStation(-1) }
    Key { sequence: "Ctrl+Right"; enabled: keys.canStep; onActivated: keys.session.stepStation(1) }
    Key { sequence: "["; autoRepeat: true; onActivated: keys.player.skip(-30) }
    Key { sequence: "]"; autoRepeat: true; onActivated: keys.player.skip(30) }
    Key {
        sequence: "Left"
        enabled: keys.listening && !(app.activeFocusItem instanceof Slider)
        autoRepeat: true
        onActivated: keys.session.setVolume(Math.max(0, keys.session.volume - 0.05))
    }
    Key {
        sequence: "Right"
        enabled: keys.listening && !(app.activeFocusItem instanceof Slider)
        autoRepeat: true
        onActivated: keys.session.setVolume(Math.min(1, keys.session.volume + 0.05))
    }
    Key {
        sequences: ["C", "Ctrl+Shift+C"]
        enabled: keys.canClip
        onActivated: keys.dvr.openClip(keys.dvr.saved ? keys.dvr.service.savedType : "live", keys.dvr.savedId)
    }
    Key {
        sequence: "Ctrl+R"
        enabled: keys.listening && keys.dvr.available && !keys.dvr.busy
        onActivated: {
            if (app.compact)
                app.switchSize();
            keys.dvr.openRecord("now", keys.session.stationId, "");
        }
    }
    Key {
        sequence: "B"
        enabled: keys.listening && keys.dvr.canBookmark
        onActivated: keys.dvr.bookmarkNow()
    }
    Key {
        sequence: "Ctrl+B"
        enabled: keys.listening && !app.compact && !keys.dvr.busy && !!keys.dvr.playingRow
            && !keys.dvr.chasing && keys.dvr.service.savedType === "recording"
        onActivated: keys.dvr.edit("bookmark", "recording", keys.dvr.playingRow)
    }
}
