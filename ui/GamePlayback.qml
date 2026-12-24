import QtQuick
import "CatchUp.js" as CatchUp

// Shared by Details and Game day. Live listening stays a separate action.
Row {
    id: bar
    required property string gameId
    readonly property var dvr: app.dvr
    readonly property var player: app.session.player
    readonly property bool atEnd: player.durationMs > 0 && player.positionMs >= player.durationMs
    readonly property var choices: CatchUp.options(CatchUp.aliases(gameId, app.session.catalog.games),
        dvr.recordings, dvr.savedId, atEnd)
    property string choice: ""
    readonly property var entry: choices.find(v => v.key === choice) ?? choices[0]
    readonly property var row: entry?.row
    readonly property bool capturing: choices.some(option => option.state === "active")
    readonly property bool current: !!row && row.id === dvr.savedId && !atEnd
    readonly property bool growing: row?.status === "recording"
    readonly property bool resume: entry?.state === "resume" || (growing && !!row?.resumePosition)
    readonly property bool playable: !!CatchUp.target(entry, false)
    visible: !!row
    height: visible ? 48 : 0
    spacing: 10

    function play(restart) {
        if (current && !restart) {
            player.togglePlayback();
            return;
        }
        const request = CatchUp.target(entry, restart);
        if (request && dvr.send(request.action, request.args))
            app.overlay = "";
    }

    ActionKey {
        objectName: "gamePlayback"
        glyph: bar.current && bar.player.playing ? "pause" : "play"
        text: bar.current && bar.player.playing ? qsTr("Pause recording")
            : !bar.playable ? qsTr("Preparing audio…")
            : bar.resume || bar.current ? qsTr("Resume recording")
            : bar.entry?.state === "played" ? qsTr("Replay recording") : qsTr("Listen from beginning")
        enabled: bar.dvr.available && !bar.dvr.busy && bar.playable && (!bar.current || bar.player.canToggle)
        opacity: enabled ? 1 : 0.55
        px: 19
        framed: true
        fill: app.mint
        ink: "#10263c"
        onClicked: bar.play(false)
    }
    ActionKey {
        visible: bar.resume || bar.current
        objectName: "restartGameRecording"
        text: qsTr("Start over")
        enabled: bar.dvr.available && !bar.dvr.busy && !!CatchUp.target(bar.entry, true)
        px: 18
        onClicked: bar.play(true)
    }
    ActionKey {
        objectName: "chooseGameRecording"
        visible: bar.choices.length > 1
        text: qsTr("Next recording")
        px: 18
        onClicked: bar.choice = bar.choices[(bar.choices.indexOf(bar.entry) + 1) % bar.choices.length].key
    }
    LabelText {
        width: Math.max(0, bar.width - x - libraryLink.width - bar.spacing)
        height: bar.height
        text: bar.row?.stationName || ""
        horizontalAlignment: Text.AlignRight
        color: "#d2e2ee"
        px: 18
    }
    ActionKey {
        id: libraryLink
        objectName: "openGameRecording"
        hint: [bar.row?.stationName, qsTr("Open recording in Library")].filter(Boolean).join(" · ")
        text: qsTr("Library ›")
        px: 18
        ink: app.mint
        onClicked: bar.dvr.showLibrary("Recordings", bar.row.id)
    }
}
