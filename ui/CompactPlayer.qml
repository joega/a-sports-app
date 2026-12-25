import QtQuick

GlassCard {
    id: deck
    readonly property bool tall: app.tallRadio
    readonly property var source: app.session.player
    readonly property bool saved: app.dvr.saved
    readonly property bool editable: saved && !app.dvr.chasing && !!app.dvr.playingRow?.playable
    readonly property bool isClip: saved && app.dvr.service.savedType === "clip"
    readonly property bool failed: !!source.error
    readonly property bool reconnect: app.liveMode && !saved && source.canRetryStream
    readonly property string targetStation: app.dvr.returnStation?.shortName || app.dvr.returnStation?.name || app.session.station.name
    readonly property bool seekable: app.session.ready && (!app.liveMode || source.canSeek)
    readonly property bool alternatives: app.liveMode && !saved && (!!app.session.radio.reportedAlternative
        || ((failed || source.retryNeeded) && source.service.stationUnavailable
            && !!app.session.radio.alternativeGame(app.session.stationId)))
    readonly property var job: app.dvr.recordings.find(r => r.status === "recording" && r.stationId === app.session.stationId)
    readonly property bool demo: !app.liveMode && !app.sampleMode
    readonly property bool recording: !!job || (demo && source.recordStart >= 0)
    tint: app.highContrast ? app.design.dialog : "#ca11273d"
    radius: app.design.panelRadius - 4

    Item {
        id: track
        x: 18
        width: parent.width - 36
        y: deck.tall ? 14 : 8
        height: deck.tall ? 40 : 26
        Waveform {
            objectName: "waveform"
            visible: deck.seekable
            x: deck.alternatives ? feeds.width + 8 : 0
            width: Math.max(1, edge.x - x - 12)
            height: parent.height
        }
        LabelText {
            id: status
            objectName: "audioError"
            visible: !deck.seekable && !deck.alternatives
            width: edge.visible ? edge.x - 12 : parent.width
            height: parent.height
            horizontalAlignment: edge.visible ? Text.AlignLeft : Text.AlignHCenter
            text: deck.failed ? deck.source.error
                : !app.liveMode ? qsTr("Connecting…")
                : deck.source.ready && deck.source.state === "idle" ? qsTr("Press Play or Space to listen")
                : deck.source.status
            color: deck.failed ? "#ffd0c9" : app.design.muted
            px: deck.tall ? app.design.caption : 15
            maximumLineCount: deck.tall ? 2 : 1
            wrapMode: Text.Wrap
        }
        ActionKey {
            id: feeds
            objectName: "playerAlternatives"
            visible: deck.alternatives
            width: Math.min(implicitWidth + 8, edge.visible ? edge.x - 8 : track.width)
            fill: app.design.selected
            text: deck.seekable || app.session.radio.reportedAlternative ? qsTr("Other feeds") : qsTr("Station unavailable · Other feeds")
            height: parent.height
            ink: app.mint
            px: 15
            onClicked: {
                app.switchSize();
                app.session.radio.openAlternatives(app.session.stationId);
            }
        }
        ActionKey {
            id: edge
            readonly property bool outputError: app.liveMode && deck.source.state === "recovering" && !!app.audioService.outputError
            visible: needsAction || deck.seekable
            objectName: deck.failed || deck.reconnect ? "retryAudio" : app.sampleMode ? "samplePosition" : "liveButton"
            anchors.right: parent.right
            height: parent.height
            readonly property bool needsAction: deck.failed || deck.reconnect || outputError
            width: Math.min(implicitWidth + 10, track.width * 0.67)
            fill: needsAction ? app.mint : app.sampleMode ? "transparent" : app.design.selected
            ink: needsAction ? app.design.ink : app.mint
            emphatic: needsAction
            px: 14
            enabled: !app.sampleMode || deck.failed
            opacity: 1
            text: {
                if (outputError)
                    return qsTr("Output");
                if (deck.failed)
                    return qsTr("Retry");
                if (deck.reconnect)
                    return deck.seekable ? deck.source.retryStatus : qsTr("Retry now");
                if (app.sampleMode)
                    return app.clock(Math.floor(deck.source.positionMs / 1000));
                if (deck.saved)
                    return app.clock(Math.floor(deck.source.positionMs / 1000)) + " / " + app.clock(deck.source.buffered) + "  ·  " + qsTr("Go live");
                if (app.liveMode && !app.session.playing && deck.source.state !== "paused")
                    return deck.source.status;
                if (!app.session.playing || app.session.delay)
                    return (!app.session.playing ? qsTr("Paused") + "  " : "") + "−" + app.clock(app.session.delay) + "  ·  " + qsTr("Go live");
                if (app.liveMode && app.outputs.delayMs)
                    return "−" + (app.outputs.delayMs / 1000).toFixed(1) + " s";
                return "●  LIVE";
            }
            hint: outputError ? qsTr("Choose audio output")
                : deck.reconnect ? deck.source.retryHint
                : deck.failed ? qsTr("Retry · %1").arg(status.text)
                : deck.saved ? qsTr("Go live on %1").arg(deck.targetStation) : text
            onClicked: {
                if (outputError) {
                    app.outputOrigin = this;
                    app.overlay = "Outputs";
                } else if (deck.failed || deck.reconnect)
                    deck.source.retry();
                else
                    deck.source.goLive();
            }
        }
    }
    TransportRow {
        anchors.horizontalCenter: parent.horizontalCenter
        stations: !deck.saved && !app.sampleMode
        stationSize: deck.tall ? 28 : 25
        playSize: deck.tall ? 74 : 58
        skipSize: deck.tall ? 33 : 28
        skipWidth: playSize
        spacing: stations ? 24 : deck.tall ? 30 : 25
        y: deck.tall ? 68 : 39
    }
    component Control: ActionKey {
        px: deck.tall ? app.design.caption : 14
        height: deck.tall ? 39 : 27
        iconSize: 17
        opacity: enabled ? 1 : 0.5
    }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: deck.tall ? 148 : 98
        // Saved clips can show speed, bookmark, trim, stop and an active
        // sleep timer together, even at the minimum logical width of 480.
        spacing: deck.saved ? 5 : deck.tall ? 30 : 22
        Control {
            objectName: "compactSpeed"
            visible: deck.saved
            enabled: !app.dvr.busy
            readonly property var rates: [0.75, 1, 1.25, 1.5, 1.75, 2]
            readonly property real nextRate: rates[(rates.indexOf(app.dvr.speed) + 1) % rates.length]
            text: app.dvr.speed + "×"
            width: 52
            ink: app.mint
            hint: qsTr("Playback speed %1× · Switch to %2×").arg(app.dvr.speed).arg(nextRate)
            onClicked: app.dvr.send("speed", {speed: nextRate})
        }
        Control {
            objectName: "compactBookmark"
            visible: app.dvr.bookmarkable
            enabled: app.dvr.canBookmark
            width: 92
            text: app.dvr.bookmarkSaved ? qsTr("Saved") : qsTr("Bookmark")
            ink: app.dvr.bookmarkSaved ? app.mint : "white"
            hint: qsTr("Bookmark the current position (B)")
            onClicked: app.dvr.bookmarkNow()
        }
        Control {
            objectName: "compactClip"
            visible: deck.editable
            enabled: !app.dvr.busy
            width: deck.isClip ? 116 : 70
            glyph: "clip"
            text: deck.isClip ? qsTr("Trim a copy") : qsTr("Clip")
            hint: qsTr("Open the full clip editor at this position")
            onClicked: app.dvr.openClip(app.dvr.service.savedType, app.dvr.savedId)
        }
        Control {
            visible: !app.sampleMode && !deck.saved
            objectName: deck.recording ? "recordingStatus" : "recordRadio"
            enabled: deck.demo || (app.dvr.available && !app.dvr.busy)
            dot: true
            fill: deck.recording ? "#38ff7477" : "transparent"
            emphatic: deck.recording
            text: deck.recording ? qsTr("Recording") : qsTr("Record")
            hint: deck.recording ? qsTr("Review active recording") : qsTr("Record %1").arg(app.session.station.name)
            onClicked: {
                if (deck.demo)
                    deck.source.record(app.session.stationId);
                else
                    app.overlay = deck.recording ? "CompactStop" : "CompactRecord";
            }
        }
        Control {
            objectName: "stop"
            width: deck.saved ? 68 : implicitWidth
            text: qsTr("Stop")
            hint: qsTr("Stop playback")
            glyph: "stop"
            enabled: app.liveMode ? deck.source.canStop : app.session.ready
            onClicked: deck.source.stop()
        }
        Control {
            objectName: "compactSleep"
            width: deck.saved ? 98 : implicitWidth
            text: app.session.sleepUntil ? Qt.formatTime(new Date(app.session.sleepUntil), "h:mm AP") : qsTr("Sleep")
            hint: qsTr("Sleep timer")
            glyph: "moon"
            ink: app.session.sleepUntil ? app.mint : "white"
            onClicked: app.overlay = "CompactSleep"
        }
    }
    Rectangle {
        visible: deck.tall
        x: 18
        width: parent.width - 36
        height: 1
        color: app.divider
        y: 194
    }
    Row {
        x: 12
        anchors.bottom: parent.bottom
        anchors.bottomMargin: deck.tall ? 9 : 4
        spacing: 10
        enabled: app.session.ready
        opacity: enabled ? 1 : 0.5
        ActionKey {
            objectName: "mute"
            glyph: app.session.volume > 0 ? "volume" : "mute"
            hint: app.session.volume > 0 ? qsTr("Mute") : qsTr("Unmute")
            width: 34
            height: deck.tall ? 36 : 29
            iconSize: 19
            onClicked: app.session.toggleMute()
        }
        VolumeSlider {
            objectName: "volume"
            width: deck.width - 128
            height: deck.tall ? 36 : 29
            small: !deck.tall
        }
        LabelText {
            objectName: "compactVolume"
            text: Math.round(app.session.volume * 100) + "%"
            px: 14
            width: 44
            horizontalAlignment: Text.AlignRight
            color: app.design.muted
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
