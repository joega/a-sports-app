import QtQuick

GlassCard {
    id: player
    required property string mode
    readonly property var source: app.session.player
    readonly property bool sample: app.sampleMode
    readonly property bool saved: app.dvr.saved
    readonly property string savedTime: saved ? app.clock(Math.floor(source.positionMs / 1000)) + " / " + app.clock(source.buffered) : ""
    readonly property bool radio: app.liveMode
    readonly property bool failed: (sample || radio) && source.error !== ""
    readonly property bool reconnect: radio && !saved && source.canRetryStream
    readonly property bool showWave: app.session.ready && (!radio || source.canSeek)
    readonly property string elapsedLabel: sample ? app.clock(Math.floor(source.positionMs / 1000)) : ""
    readonly property bool strip: mode === "strip"
    readonly property bool full: mode === "full"
    readonly property bool idle: full && radio && !source.hasSession && !failed && source.ready
    readonly property bool narrow: width < 1170
    readonly property bool tight: full && (narrow || height < 205)
    // Recording jobs run independently of the station queued for Play.
    readonly property bool recordingOnly: strip && !source.hasSession && app.dvr.activeCount > 0
    readonly property var job: app.dvr.activeCount ? app.dvr.recordings.find(row => row.status === "recording") : null
    readonly property string recordingStation: app.session.catalog.stations[job?.stationId]?.shortName || job?.stationName || ""
    readonly property string targetStation: app.dvr.returnStation?.shortName || app.dvr.returnStation?.name || app.session.station?.shortName || app.session.station?.name || ""
    readonly property bool savedClip: saved && app.dvr.service.savedType === "clip"
    readonly property string savedKind: app.dvr.chasing ? qsTr("Listening behind live") : savedClip ? "Saved clip" : "Saved recording"
    function abbreviated(name, limit) {
        return name.length > limit ? name.slice(0, limit - 1) + "…" : name;
    }
    readonly property int center: idle ? height / 2 : full ? height * 0.74 : height / 2
    readonly property int labelSize: 22
    // Reserve space for both ends of the dock. Only the waveform stretches
    // between the transport and the live/volume controls.
    readonly property real titleWidth: Math.max(0, Math.min(310, transport.x - identity.x - cover.width - identity.spacing - 12))
    tint: app.highContrast ? "#f5102030" : backdrop.playerTint
    Row {
        id: identity
        visible: !player.full
        x: player.narrow ? 16 : 26
        y: (parent.height - height - (recording.visible && !player.recordingOnly ? recording.height : 0)) / 2
        spacing: player.narrow ? 12 : 18
        Artwork {
            id: cover
            sample: player.sample
            width: player.narrow ? 48 : 68
            anchors.verticalCenter: parent.verticalCenter
            height: width
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            LabelText {
                text: player.saved ? app.dvr.title(app.dvr.playingRow) : player.sample ? (player.source.silent ? "Silent sample" : "Ballpark") : app.session.station.name
                bold: true
                px: 24
                width: player.titleWidth
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 17
            }
            LabelText {
                visible: player.strip
                objectName: player.sample && player.strip ? "samplePosition" : "playerContext"
                text: {
                    if (player.saved) {
                        if (player.strip && player.titleWidth < 254)
                            return (app.dvr.chasing ? qsTr("Behind live") : player.savedClip ? "Clip" : "Saved") + "  ·  " + app.clock(Math.floor(player.source.positionMs / 1000));
                        return player.savedKind + "  ·  " + player.savedTime;
                    }
                    if (player.recordingOnly)
                        return "Ready to play";
                    if (player.radio && player.showWave)
                        return [player.source.status, app.session.radio.matchup].filter(Boolean).join("  ·  ");
                    if (player.sample)
                        return "Local audio   ·   " + player.elapsedLabel;
                    return app.session.station.call + "  ·  " + app.session.station.city.split(",")[0];
                }
                px: 20
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 16
                width: player.titleWidth
                color: "#ccdeee"
            }
        }
        ActionKey {
            parent: identity.parent
            objectName: "dockOpenRadio"
            x: identity.x - 6
            y: identity.y - 3
            width: identity.width + 12
            height: identity.height + 6
            visible: identity.visible
            hint: qsTr("Open Radio")
            Keys.onReturnPressed: clicked()
            onClicked: app.navigate(3)
        }
    }
    Waveform {
        id: wave
        objectName: "waveform"
        visible: player.showWave && !(player.strip && alternatives.visible)
        x: player.strip ? transport.x + transport.width + (player.narrow ? 12 : 36) : 34
        y: player.strip ? (parent.height - height) / 2 : player.tight ? 16 : 22
        width: player.strip ? Math.max(1, (live.visible ? live.x : volumeRow.x) - (player.narrow ? 10 : 22) - x) : parent.width - 2 * x - (alternatives.visible && player.showWave ? alternatives.width + 14 : bookmark.visible ? bookmark.width + 14 : 0)
        // Keep the timeline, live status and bottom transport in separate bands.
        height: player.strip ? 54 : Math.max(26, Math.min(parent.height * 0.39,
            player.center - 32 - live.height - 6) - y)
    }
    ActionKey {
        id: recording
        objectName: "recordingStatus"
        // Keep the recording indicator in the artwork margin on Radio.
        parent: player.strip ? player : player.parent
        visible: player.visible && app.dvr.activeCount > 0
        readonly property int limit: player.narrow ? 9 : 20
        width: Math.min(implicitWidth, player.full ? player.width * 0.32 : player.recordingOnly ? wave.width : identity.width)
        text: "Recording " + player.abbreviated(player.recordingStation, limit)
              + (app.dvr.activeCount > 1 ? " +" + (app.dvr.activeCount - 1) : "")
        hint: "Open recording in Library · " + player.recordingStation
        x: player.recordingOnly ? wave.x + (wave.width - width) / 2 : player.strip ? identity.x : 0
        y: player.recordingOnly ? (parent.height - height) / 2 : player.strip ? identity.y + identity.height : 16
        height: player.full || player.recordingOnly ? 46 : 30
        framed: player.full || player.recordingOnly
        dot: true
        px: player.strip ? 17 : 20
        onClicked: app.dvr.showLibrary("Recordings", player.job?.id)
    }
    ActionKey {
        id: bookmark
        objectName: "playerBookmark"
        visible: player.full && player.showWave && app.dvr.bookmarkable
        enabled: app.dvr.canBookmark
        opacity: enabled ? 1 : 0.5
        text: app.dvr.bookmarkSaved ? qsTr("Saved") : qsTr("Bookmark")
        hint: qsTr("Bookmark the current position (B)")
        ink: app.dvr.bookmarkSaved ? app.mint : "white"
        framed: true
        px: 17
        width: 134
        height: 40
        x: wave.x + wave.width + 14
        y: Math.min(wave.y + (wave.height - height) / 2, live.y - height - 4)
        onClicked: app.dvr.bookmarkNow()
    }
    ActionKey {
        id: alternatives
        objectName: "playerAlternatives"
        visible: player.radio && !player.saved && (!!app.session.radio.reportedAlternative
            || ((player.failed || player.source.retryNeeded) && player.source.service.stationUnavailable
                && !!app.session.radio.alternativeGame(app.session.stationId)))
        text: player.full && !player.showWave && !app.session.radio.reportedAlternative ? qsTr("Station unavailable · Other feeds") : qsTr("Other feeds")
        hint: qsTr("Choose another broadcast of this game")
        x: player.full && player.showWave ? wave.x + wave.width + 14 : wave.x + (wave.width - width) / 2
        y: wave.y + (wave.height - height) / 2
        height: 40
        framed: true
        ink: app.mint
        px: player.strip ? 17 : 20
        onClicked: {
            if (app.compact)
                app.switchSize();
            app.session.radio.openAlternatives(app.session.stationId);
        }
    }
    LabelText {
        objectName: "audioError"
        visible: !alternatives.visible && (player.sample || player.radio) && !player.showWave && !player.recordingOnly && !player.idle
        text: player.failed ? player.source.error : player.radio ? player.source.status : "Connecting to audio helper…"
        x: wave.x
        width: wave.width
        y: wave.y + (wave.height - height) / 2
        px: 20
        maximumLineCount: 2
        wrapMode: Text.Wrap
        horizontalAlignment: Text.AlignHCenter
        color: player.failed ? "#ffd0c9" : "white"
    }
    LabelText {
        objectName: player.sample && !player.strip ? "samplePosition" : ""
        visible: !player.strip && player.sample && app.session.ready
        text: player.sample && player.full ? player.elapsedLabel + "  /  " + app.clock(Math.floor(player.source.durationMs / 1000)) : player.elapsedLabel
        x: 34
        y: wave.y + wave.height + 4
        px: 20
    }
    LabelText {
        visible: player.full && !player.sample && player.showWave
        text: player.saved ? player.savedTime + "   ·   " + app.dvr.speed + "×" : app.clock(player.source.buffered) + " buffered" + (player.radio ? "   ·   " + player.source.status : "")
        x: wave.x
        y: live.y
        height: live.height
        width: Math.max(0, transport.x - x - 8)
        color: app.design.muted
        px: player.tight ? 17 : app.design.action
    }
    ActionKey {
        id: live
        visible: player.failed || player.reconnect || (player.radio ? player.showWave : !player.sample || (player.strip && app.session.ready))
        hint: player.saved ? "Go live on " + player.targetStation : player.reconnect ? player.source.retryHint : player.failed ? (player.radio ? "Retry station" : "Retry audio helper") : player.sample ? "Stop sample" : "Return to live"
        objectName: player.failed || player.reconnect ? "retryAudio" : player.sample ? (player.strip ? "stop" : "") : "liveButton"
        text: {
            if (player.saved)
                return "Go live on " + player.abbreviated(player.targetStation, player.strip ? 8 : 28);
            if (player.failed)
                return "Retry";
            if (player.sample)
                return "Stop";
            if (player.reconnect)
                return player.showWave ? player.source.retryStatus : qsTr("Retry now");
            if (player.radio && player.source.state === "recovering" && app.audioService?.outputError)
                return "Output";
            if (player.radio && player.source.state === "recovering")
                return player.strip ? "Audio…" : "Reopening…";
            if (player.radio && player.source.state === "interrupted")
                return player.strip ? "Offline" : "Interrupted";
            if (player.radio && !app.session.playing && player.source.state !== "paused")
                return player.source.status;
            if (app.session.delay > 0)
                return "−" + app.clock(app.session.delay) + (player.radio ? (player.full ? "   ·   Go live" : "  ·  Live") : "");
            if (player.radio && app.session.playing && app.outputs.delayMs)
                return "−" + (app.outputs.delayMs / 1000).toFixed(1) + " s";
            return app.session.playing ? "●  LIVE" : "Paused";
        }
        ink: player.failed || player.reconnect ? "#ffd0b8" : app.mint
        fill: player.failed || player.reconnect ? "#593c2527"
            : player.showWave && player.full ? app.design.selected : "transparent"
        emphatic: player.full && !player.saved
        px: player.radio && (player.strip || player.tight) ? 17 : player.labelSize
        height: player.full ? (player.tight ? 32 : 38) : 44
        x: player.strip ? volumeRow.x - width - (player.narrow ? 10 : 24) : parent.width - width - 27
        y: player.full ? wave.y + wave.height + 6 : (parent.height - height) / 2
        onClicked: {
            if (player.saved)
                player.source.goLive();
            else if (player.reconnect)
                player.source.retry();
            else if (player.radio && player.source.state === "recovering" && app.audioService?.outputError) {
                app.outputOrigin = this;
                app.overlay = "Outputs";
            } else if (player.failed)
                player.source.retry();
            else if (!player.sample)
                player.source.goLive();
            else
                player.source.stop();
        }
    }
    TransportRow {
        id: transport
        stations: player.full && !player.sample
        playSize: player.tight ? 62 : player.full ? 80 : player.narrow ? 56 : 68
        skipSize: player.tight ? 32 : player.full ? 44 : player.narrow ? 32 : 36
        x: player.strip ? Math.max(276, Math.min(480, parent.width * 0.28)) : (parent.width - width) / 2
        y: player.center - height / 2
        spacing: player.tight ? 10 : player.full ? 31 : player.narrow ? 9 : 18
    }
    Row {
        id: volumeRow
        enabled: app.session.ready
        opacity: enabled ? 1 : 0.50
        x: player.strip ? parent.width - width - (player.radio && player.source.canStop ? 154 : 86) : player.narrow ? 14 : 28
        y: player.center - height / 2
        spacing: player.narrow ? 4 : 12
        ActionKey {
            objectName: "mute"
            glyph: app.session.volume > 0 ? "volume" : "mute"
            iconSize: 30
            width: 46
            height: width
            hint: app.session.volume > 0 ? "Mute" : "Unmute"
            onClicked: app.session.toggleMute()
        }
        VolumeSlider {
            visible: !(player.radio && player.strip && player.width < 1030)
            objectName: "volume"
            anchors.verticalCenter: parent.verticalCenter
            width: player.strip ? (player.narrow ? 66 : Math.min(160, player.width * 0.09)) : player.narrow ? 108 : 220
            height: 44
        }
        OutputButton {}
    }
    ActionKey {
        visible: player.strip && (!player.radio || !player.source.canStop)
        glyph: "expand"
        iconSize: 28
        anchors.right: parent.right
        anchors.rightMargin: 21
        anchors.verticalCenter: parent.verticalCenter
        hint: "Open radio"
        onClicked: app.navigate(3)
    }
    Row {
        visible: !player.strip || (player.radio && player.source.canStop)
        anchors.right: parent.right
        anchors.rightMargin: player.strip || player.narrow ? 10 : 31
        y: player.center - height / 2
        spacing: player.narrow ? 6 : 14
        ActionKey {
            visible: player.full && app.dvr.available && player.showWave && !player.saved
            enabled: !app.dvr.busy && player.source.positionMs >= 250
            framed: true
            objectName: "clipRadio"
            glyph: "clip"
            hint: "Clip the last two minutes at the playhead"
            onClicked: app.dvr.openClip("live", "")
        }
        ActionKey {
            visible: player.full && app.dvr.available && !player.saved && !app.dvr.recordings.some(row => row.status === "recording" && row.stationId === app.session.stationId)
            framed: true
            dot: true
            objectName: "recordRadio"
            text: player.narrow && player.showWave ? "" : "Record"
            hint: "Record " + player.targetStation
            px: 20
            onClicked: app.dvr.openRecord("now", app.session.stationId, "")
        }
        ActionKey {
            visible: player.full && !player.sample && !player.radio
            framed: true
            glyph: "clip"
            text: "Clip"
            onClicked: app.session.player.saveEntry(app.session.stationId, "Clip", 30)
        }
        ActionKey {
            visible: !player.sample && !player.radio
            framed: true
            dot: true
            objectName: "record"
            px: 23
            height: 49
            text: app.session.player.recordStart >= 0 ? "Stop" : "Record"
            onClicked: app.session.player.record(app.session.stationId)
        }
        ActionKey {
            visible: player.radio ? player.source.canStop : player.sample && app.session.ready
            objectName: player.radio || (player.sample && !player.strip) ? "stop" : ""
            text: player.radio && (player.narrow || player.strip) ? "" : qsTr("Stop")
            glyph: "stop"
            iconSize: 19
            hint: qsTr("Stop playback")
            framed: !player.strip
            px: player.strip || player.narrow ? 17 : 20
            height: 49
            onClicked: player.source.stop()
        }
    }
}
