import QtQuick
import QtQuick.Controls.Basic

GlassCard {
    id: player
    required property string mode
    readonly property var source: app.session.player
    readonly property bool sample: app.sampleMode
    readonly property bool saved: app.dvr.saved
    readonly property string savedTime: saved ? app.clock(Math.floor(source.positionMs / 1000)) + " / " + app.clock(source.buffered) : ""
    readonly property bool radio: app.liveMode
    readonly property bool failed: (sample || radio) && source.error !== ""
    readonly property bool showWave: app.session.ready && (!radio || source.canSeek)
    readonly property string elapsedLabel: sample ? app.clock(Math.floor(source.positionMs / 1000)) : ""
    readonly property bool small: mode === "compact"
    readonly property bool strip: mode === "strip"
    readonly property bool full: mode === "full"
    readonly property bool idle: full && radio && !source.hasSession && !failed && source.ready
    readonly property bool narrow: width < 1170
    readonly property bool tight: full && (narrow || height < 205)
    // Recording jobs run independently of the station queued for Play.
    readonly property bool recordingOnly: strip && !source.hasSession && app.dvr.activeCount > 0
    readonly property var job: app.dvr.activeCount ? app.dvr.recordings.find(row => row.status === "recording") : null
    readonly property string recordingStation: app.session.catalog.stations[job?.stationId]?.shortName || job?.stationName || ""
    readonly property string targetStation: app.session.station?.shortName || app.session.station?.name || ""
    readonly property bool savedClip: saved && app.dvr.service.savedType === "clip"
    readonly property string savedKind: savedClip ? "Saved clip" : "Saved recording"
    function abbreviated(name, limit) {
        return name.length > limit ? name.slice(0, limit - 1) + "…" : name;
    }
    readonly property int center: idle ? height / 2 : full ? height * 0.74 : small ? height * 0.785 : height / 2
    readonly property int playSize: small ? 46 : tight ? 62 : full ? 80 : narrow ? 56 : 68
    readonly property int labelSize: small ? 17 : 22
    // Reserve space for both ends of the dock. Only the waveform stretches
    // between the transport and the live/volume controls.
    readonly property real titleWidth: small
        ? Math.max(0, (live.visible ? live.x : sample ? width - 90 : width) - 102)
        : Math.max(0, Math.min(310, transport.x - identity.x - cover.width - identity.spacing - 12))
    tint: app.highContrast ? "#f5102030" : backdrop.playerTint
    Row {
        id: identity
        visible: !player.full
        x: player.small || player.narrow ? 16 : 26
        y: player.small ? 4 : (parent.height - height - (recording.visible && !player.recordingOnly ? recording.height : 0)) / 2
        spacing: player.small || player.narrow ? 12 : 18
        Artwork {
            id: cover
            sample: player.sample
            width: player.small ? 41 : player.narrow ? 48 : 68
            anchors.verticalCenter: parent.verticalCenter
            height: width
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: player.small ? 0 : 3
            LabelText {
                text: player.saved ? app.dvr.title(app.dvr.playingRow) : player.sample ? (player.source.silent ? "Silent sample" : "Ballpark") : app.session.station.name
                bold: true
                px: player.small ? 21 : 24
                width: player.titleWidth
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 17
                Glyph {
                    visible: player.small && player.radio
                    x: Math.min(parent.paintedWidth + 6, parent.width + 2)
                    anchors.verticalCenter: parent.verticalCenter
                    name: "down"
                    ink: app.mint
                    width: 18
                    height: width
                }
            }
            LabelText {
                visible: player.strip || (player.small && player.radio)
                objectName: player.sample && player.strip ? "samplePosition" : "playerContext"
                text: {
                    if (player.saved) {
                        if (player.strip && player.titleWidth < 254)
                            return (player.savedClip ? "Clip" : "Saved") + "  ·  " + app.clock(Math.floor(player.source.positionMs / 1000));
                        return player.savedKind + "  ·  " + player.savedTime;
                    }
                    if (player.small)
                        return player.source.state === "idle" ? "Radio" : "Radio  ·  " + player.source.status;
                    if (player.recordingOnly)
                        return "Ready to play";
                    if (player.radio && player.showWave)
                        return [player.source.status, app.session.radio.matchup].filter(Boolean).join("  ·  ");
                    if (player.sample)
                        return "Local audio   ·   " + player.elapsedLabel;
                    return app.session.station.call + "  ·  " + app.session.station.city.split(",")[0];
                }
                px: player.small ? 15 : 20
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: player.small ? 14 : 16
                width: player.titleWidth
                color: "#ccdeee"
            }
        }
        MouseArea {
            objectName: player.small && player.radio ? "compactStations" : ""
            parent: identity.parent
            x: identity.x
            y: identity.y
            width: identity.width + (player.small && player.radio ? 20 : 0)
            height: identity.height
            visible: identity.visible
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (player.small && player.radio) {
                    app.overlay = "Stations";
                    return;
                }
                app.navigate(3);
                if (app.compact)
                    app.switchSize();
            }
        }
    }
    Waveform {
        id: wave
        objectName: "waveform"
        visible: player.showWave
        x: player.small ? 16 : player.strip ? transport.x + transport.width + (player.narrow ? 12 : 36) : 34
        y: player.small ? parent.height * 0.365 : player.strip ? (parent.height - height) / 2 : 28
        width: player.strip ? Math.max(1, (live.visible ? live.x : volumeRow.x) - (player.narrow ? 10 : 22) - x) : parent.width - 2 * x
        height: player.small ? 26 : player.strip ? 54 : Math.max(26, parent.height * 0.41 - y)
    }
    ActionKey {
        id: recording
        objectName: "recordingStatus"
        // Use the existing window header in compact and the artwork margin on Radio.
        parent: player.strip ? player : player.parent
        visible: player.visible && app.dvr.activeCount > 0
        readonly property int limit: player.strip && player.narrow ? 9 : player.small ? 15 : 20
        text: "Recording " + player.abbreviated(player.recordingStation, limit)
              + (app.dvr.activeCount > 1 ? " +" + (app.dvr.activeCount - 1) : "")
        hint: "Open recording in Library · " + player.recordingStation
        x: player.recordingOnly ? wave.x + (wave.width - width) / 2 : player.strip ? identity.x : player.small ? 36 : 0
        y: player.recordingOnly ? (parent.height - height) / 2 : player.strip ? identity.y + identity.height : player.small ? 0 : 16
        height: player.full || player.recordingOnly ? 46 : 30
        framed: player.full || player.recordingOnly
        dot: true
        px: player.small ? 15 : player.strip ? 17 : 20
        onClicked: app.dvr.showLibrary("Recordings", player.job?.id)
    }
    ActionKey {
        id: alternatives
        objectName: "playerAlternatives"
        visible: player.radio && player.failed && !player.saved && !player.showWave && player.source.service.stationUnavailable
            && !!app.session.radio.alternativeGame(app.session.stationId)
        text: player.full ? qsTr("Station unavailable · Other feeds") : qsTr("Other feeds")
        hint: qsTr("Choose another broadcast of this game")
        x: wave.x + (wave.width - width) / 2
        y: wave.y + (wave.height - height) / 2 + (player.small ? 2 : 0)
        height: player.small ? 28 : 40
        framed: true
        ink: app.mint
        px: player.small ? 15 : player.strip ? 17 : 20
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
        px: player.small ? 15 : 20
        maximumLineCount: 2
        wrapMode: Text.Wrap
        horizontalAlignment: Text.AlignHCenter
        color: player.failed ? "#ffd0c9" : "white"
    }
    LabelText {
        objectName: player.sample && !player.strip ? "samplePosition" : ""
        visible: !player.strip && player.sample && app.session.ready
        text: player.sample && player.full ? player.elapsedLabel + "  /  " + app.clock(Math.floor(player.source.durationMs / 1000)) : player.elapsedLabel
        x: player.small ? parent.width - width - 20 : 34
        y: player.small ? 14 : wave.y + wave.height + 4
        px: player.small ? 17 : 20
    }
    LabelText {
        visible: player.full && !player.sample && player.showWave
        text: player.saved ? player.savedTime + "   ·   " + app.dvr.speed + "×" : player.sample ? "" : app.clock(player.source.buffered) + " buffered" + (player.radio ? "   ·   " + player.source.status : "")
        x: 34
        y: wave.y + wave.height + 4
        px: 20
    }
    ActionKey {
        id: live
        visible: player.failed || (player.radio ? player.showWave : !player.sample || (player.strip && app.session.ready))
        hint: player.saved ? "Go live on " + player.targetStation : player.failed ? (player.radio ? "Retry station" : "Retry audio helper") : player.sample ? "Stop sample" : "Return to live"
        objectName: player.failed ? "retryAudio" : player.sample ? (player.strip ? "stop" : "") : "liveButton"
        text: {
            if (player.saved)
                return "Go live on " + player.abbreviated(player.targetStation, player.small || player.strip ? 8 : 28);
            if (player.failed)
                return "Retry";
            if (player.sample)
                return "Stop";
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
        ink: app.mint
        px: player.radio && (player.strip || player.tight) ? 17 : player.labelSize
        height: player.small ? 36 : 44
        x: player.strip ? volumeRow.x - width - (player.narrow ? 10 : 24) : parent.width - width - (player.small ? 13 : 27)
        y: player.small ? 9 : player.full ? wave.y + wave.height - 8 : (parent.height - height) / 2
        onClicked: {
            if (player.saved)
                player.source.goLive();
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
    Row {
        id: transport
        enabled: app.session.ready
        opacity: enabled ? 1 : 0.50
        x: player.strip ? Math.max(276, Math.min(480, parent.width * 0.28)) : (parent.width - width) / 2
        y: player.center - height / 2
        spacing: player.small ? 14 : player.tight ? 10 : player.full ? 31 : player.narrow ? 9 : 18
        ActionKey {
            visible: player.full && !player.sample
            anchors.verticalCenter: parent.verticalCenter
            glyph: "prev"
            iconSize: 36
            hint: "Previous station"
            onClicked: app.session.stepStation(-1)
        }
        ActionKey {
            anchors.verticalCenter: parent.verticalCenter
            objectName: "rewind"
            enabled: !player.radio || player.source.canSeek
            opacity: player.radio && !enabled ? 0.5 : 1
            glyph: "back"
            iconSize: player.small ? 26 : player.tight ? 32 : player.full ? 44 : player.narrow ? 32 : 36
            width: iconSize + 8
            height: width
            hint: "Back 30 seconds"
            onClicked: app.session.player.skip(-30)
        }
        ActionKey {
            width: player.playSize
            height: width
            fill: app.mint
            round: true
            ink: "#0c2433"
            iconSize: width * 0.5
            glyph: app.session.playing ? "pause" : "play"
            objectName: "play"
            enabled: !player.radio || player.source.canToggle
            opacity: player.radio && !enabled ? 0.5 : 1
            hint: app.session.playing ? "Pause" : "Play"
            onClicked: app.session.player.togglePlayback()
        }
        ActionKey {
            anchors.verticalCenter: parent.verticalCenter
            objectName: "forward"
            enabled: !player.radio || player.source.canSeek
            opacity: player.radio && !enabled ? 0.5 : 1
            glyph: "forward"
            iconSize: player.small ? 26 : player.tight ? 32 : player.full ? 44 : player.narrow ? 32 : 36
            width: iconSize + 8
            height: width
            hint: "Forward 30 seconds"
            onClicked: app.session.player.skip(30)
        }
        ActionKey {
            visible: player.full && !player.sample
            anchors.verticalCenter: parent.verticalCenter
            glyph: "next"
            iconSize: 36
            hint: "Next station"
            onClicked: app.session.stepStation(1)
        }
    }
    Row {
        id: volumeRow
        enabled: app.session.ready
        opacity: enabled ? 1 : 0.50
        x: player.strip ? parent.width - width - (player.radio && player.source.canStop ? 154 : 86) : player.small ? 10 : player.narrow ? 14 : 28
        y: player.center - height / 2
        spacing: player.small ? 0 : player.narrow ? 4 : 12
        ActionKey {
            objectName: "mute"
            glyph: app.session.volume > 0 ? "volume" : "mute"
            iconSize: player.small ? 22 : 30
            width: player.small ? 38 : 46
            height: width
            hint: app.session.volume > 0 ? "Mute" : "Unmute"
            onClicked: app.session.toggleMute()
        }
        Slider {
            id: volume
            visible: !(player.radio && player.strip && player.width < 1030)
            objectName: "volume"
            Accessible.name: "Volume"
            anchors.verticalCenter: parent.verticalCenter
            width: player.small ? (app.audioService ? Math.min(80, transport.x - volumeRow.x - 84) : 80)
                                : player.strip ? (player.narrow ? 66 : Math.min(160, player.width * 0.09)) : player.narrow ? 108 : 220
            height: player.small ? 32 : 44
            padding: 0
            value: app.session.volume
            onMoved: app.session.setVolume(value)
            background: Rectangle {
                y: (parent.height - height) / 2
                height: player.small ? 3 : 5
                radius: 3
                width: parent.width
                color: "#55ffffff"
                Rectangle {
                    height: parent.height
                    radius: 3
                    width: volume.visualPosition * parent.width
                    color: "white"
                }
            }
            handle: Rectangle {
                x: volume.visualPosition * (volume.width - width)
                y: (parent.height - height) / 2
                width: player.small ? 12 : 19
                height: width
                radius: width / 2
                color: volume.activeFocus ? app.mint : "white"
            }
        }
        ActionKey {
            visible: !!app.audioService
            objectName: visible ? "outputButton" : ""
            glyph: app.audioService?.outputId.startsWith("cast-") ? "cast"
                   : app.audioService?.outputId.startsWith("sonos-") ? "speaker"
                   : app.audioService?.outputId.startsWith("airplay-") ? "airplay" : "headphones"
            ink: app.audioService?.outputId ? app.mint : "white"
            iconSize: player.small ? 21 : 28
            width: player.small ? 38 : 46
            height: width
            hint: {
                const service = app.audioService;
                const selected = service?.outputDevices.find(d => d.id === service.outputId);
                return selected ? "Audio output · " + selected.name.replace(/</g, "‹") : "Choose audio output";
            }
            onClicked: {
                app.outputOrigin = this;
                app.overlay = "Outputs";
            }
            Keys.onReturnPressed: clicked()
            Keys.onEnterPressed: clicked()
        }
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
        anchors.rightMargin: player.small ? 14 : player.strip || player.narrow ? 10 : 31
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
            px: player.small ? 16 : 23
            height: player.small ? 36 : 49
            text: app.session.player.recordStart >= 0 ? "Stop" : player.small ? "Rec" : "Record"
            onClicked: app.session.player.record(app.session.stationId)
        }
        ActionKey {
            visible: player.radio ? player.source.canStop : player.sample && app.session.ready
            objectName: player.radio || (player.sample && !player.strip) ? "stop" : ""
            text: player.radio ? "Stop playback" : "Stop"
            hint: "Stop playback"
            framed: !player.strip && !player.small
            px: player.small ? 15 : player.strip || player.narrow ? 17 : 20
            height: player.small ? 36 : 49
            onClicked: player.source.stop()
        }
    }
}
