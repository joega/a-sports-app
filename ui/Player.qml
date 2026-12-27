import QtQuick

GlassCard {
    id: player
    required property string mode
    readonly property alias transportSlot: transport
    function playerControl(name) {
        return [wave.item, mute, volume, ...(sharedTransport.item?.children ?? [])].find(key => key?.objectName === name);
    }
    readonly property var source: app.session.player
    readonly property bool sample: app.sampleMode
    readonly property bool saved: app.dvr.saved
    readonly property bool radio: app.liveMode
    readonly property bool failed: (sample || radio) && source.error !== ""
    readonly property bool showWave: app.session.ready && (!radio || source.canSeek)
    readonly property bool strip: mode === "strip"
    readonly property bool full: mode === "full"
    readonly property bool idle: full && radio && !source.hasSession && !failed && source.ready
    readonly property bool statusOnly: full && radio && !idle && !failed && !showWave
        && !alternatives.visible && !live.needsAction
    readonly property bool narrow: width < 1170
    readonly property bool tight: full && (narrow || height < 205)
    // Recording jobs run independently of the station queued for Play.
    readonly property bool recordingOnly: strip && !source.hasSession && app.dvr.activeCount > 0
    readonly property bool recordingAlongside: strip && !recordingOnly && app.dvr.activeCount > 0
    readonly property var job: app.dvr.activeCount ? app.dvr.recordings.find(row => row.status === "recording") : null
    readonly property string recordingStation: app.session.catalog.stations[job?.stationId]?.shortName || job?.stationName || ""
    readonly property bool savedClip: saved && app.dvr.service.savedType === "clip"
    readonly property string savedKind: app.dvr.chasing ? qsTr("Listening behind live") : savedClip ? "Saved clip" : "Saved recording"
    function abbreviated(name, limit) {
        return name.length > limit ? name.slice(0, limit - 1) + "…" : name;
    }
    readonly property int center: !full || idle ? height / 2 : statusOnly ? height / 2 + 21 : height * 0.74
    // Reserve space for both ends of the dock. Only the waveform stretches
    // between the transport and the live/volume controls.
    readonly property int gutter: narrow ? 16 : 26
    // Keep volume and recording close to Play even on an ultrawide display.
    readonly property real controlInset: Math.max(gutter, (width - 1240) / 2)
    readonly property int statusTop: tight ? 8 : 14
    tint: app.highContrast ? "#f5102030" : backdrop.playerTint
    Loader {
        id: dock
        active: player.strip
        x: player.gutter
        y: (parent.height - height) / 2
        sourceComponent: Row {
            id: identity
            readonly property real titleWidth: Math.max(0, Math.min(310, transport.x - dock.x - cover.width - spacing - 12))
            readonly property real recordingX: captions.x - 6
            readonly property real recordingY: captions.y + captions.height
            spacing: player.narrow ? 12 : 18
            Artwork {
                id: cover
                sample: player.sample
                objectName: "dockArtwork"
                width: player.narrow ? 66 : 80
                anchors.verticalCenter: parent.verticalCenter
                height: width
            }
            Column {
                id: captions
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: player.recordingAlongside ? -recording.height / 2 : 0
                spacing: 3
                LabelText {
                    id: title
                    objectName: "dockTitle"
                    text: player.saved ? app.dvr.title(app.dvr.playingRow) : player.sample ? (player.source.silent ? "Silent sample" : "Ballpark") : app.session.station.name
                    prominent: true
                    px: player.narrow ? app.design.lead : 26
                    width: identity.titleWidth
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 17
                }
                LabelText {
                    objectName: player.sample ? "samplePosition" : "playerContext"
                    text: {
                        if (player.saved) {
                            if (live.paused)
                                return qsTr("Paused") + "  ·  " + live.savedTime;
                            if (identity.titleWidth < 254)
                                return (app.dvr.chasing ? qsTr("Behind live") : player.savedClip ? "Clip" : "Saved") + "  ·  " + app.clock(Math.floor(player.source.positionMs / 1000));
                            return player.savedKind + "  ·  " + live.savedTime;
                        }
                        if (player.recordingOnly)
                            return qsTr("Ready to play");
                        if (player.showWave && !player.sample)
                            return [live.status, player.radio ? app.session.radio.matchup : app.session.station.call].filter(Boolean).join("  ·  ");
                        if (player.sample)
                            return "Local audio   ·   " + live.elapsed;
                        return app.session.station.call + "  ·  " + app.session.station.city.split(",")[0];
                    }
                    px: app.design.action
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 16
                    width: identity.titleWidth
                    color: (live.paused || live.delayed) && player.showWave ? app.mint : app.design.muted
                }
            }
            PressKey {
                parent: identity.parent
                objectName: "dockOpenRadio"
                x: identity.x - 6
                y: identity.y - 3
                width: identity.width + 12
                height: player.recordingAlongside ? identity.recordingY - y : identity.height + 6
                visible: identity.visible
                hint: qsTr("Open Radio")
                Accessible.description: title.text
                Keys.onReturnPressed: clicked()
                onClicked: app.navigate(3)
            }
        }
    }
    // Status and recording use these bounds even without a seek track.
    // Avoid constructing the canvas, timers and input handlers until needed.
    Loader {
        id: wave
        active: player.showWave && !(player.strip && alternatives.visible)
        sourceComponent: Waveform {
            objectName: "waveform"
            step: player.strip ? (width < 190 ? 3 : width < 320 ? 4 : 5) : width > 700 ? 7 : 5
        }
        z: 1 // Keep the seek preview above the status row.
        x: player.strip ? transport.x + transport.width + (player.narrow ? 12 : 24) : player.gutter
        y: player.strip ? (parent.height - height) / 2
            : player.showWave ? live.y + live.height + 6 : player.statusTop
        width: player.strip ? Math.max(1, (live.visible ? live.x : volumeRow.x) - (player.narrow ? 10 : 22) - x)
            : parent.width - 2 * x - (!player.showWave && live.visible ? live.width + 12 : 0)
        height: player.strip ? 50 : Math.max(26, player.center - transport.playSize / 2 - 10 - y)
    }
    Loader {
        id: recording
        // Keep the recording indicator in the artwork margin on Radio.
        parent: player.strip ? player : player.parent
        active: app.dvr.activeCount > 0
        visible: active && player.visible
        x: player.recordingOnly ? wave.x + (wave.width - width) / 2 : player.strip ? dock.x + (dock.item?.recordingX ?? 0) : 0
        y: player.recordingOnly ? (parent.height - height) / 2 : player.strip ? dock.y + (dock.item?.recordingY ?? 0) : 16
        height: player.recordingOnly ? 62 : player.full ? 46 : 32
        sourceComponent: ActionKey {
            objectName: "recordingStatus"
            fill: player.strip && !player.recordingOnly ? "transparent" : "#b2482434"
            outlined: framed
            Accessible.description: qsTr("Recording continues independently of playback")
            readonly property int limit: player.narrow ? 9 : 20
            // The selected station can differ from the one the recorder is capturing.
            leftPadding: player.recordingOnly ? 56 : 0
            width: Math.min(implicitWidth + leftPadding, player.full ? player.width * 0.32
                : player.recordingOnly ? wave.width : (dock.item?.titleWidth ?? 0))
            Artwork {
                visible: player.recordingOnly
                stationId: player.recordingOnly ? player.job?.stationId ?? "" : ""
                width: 46
                height: width
                x: 8
                anchors.verticalCenter: parent.verticalCenter
            }
            text: qsTr("Recording %1").arg(player.abbreviated(player.recordingStation, limit))
                  + (app.dvr.activeCount > 1 ? " +" + (app.dvr.activeCount - 1) : "")
            hint: "Open recording in Library · " + player.recordingStation
            emphatic: player.strip
            framed: player.full || player.recordingOnly
            dot: true
            px: player.strip ? 17 : 20
            onClicked: app.dvr.showLibrary("Recordings", player.job?.id)
        }
    }
    Loader {
        id: bookmark
        active: player.full && player.showWave && app.dvr.bookmarkable
        visible: active
        x: live.x - width - 10
        y: live.y
        height: live.height
        width: 134
        sourceComponent: TextKey {
            objectName: "playerBookmark"
            enabled: app.dvr.canBookmark
            opacity: enabled ? 1 : 0.5
            text: app.dvr.bookmarkSaved ? qsTr("Saved") : qsTr("Bookmark")
            hint: qsTr("Bookmark the current position (B)")
            ink: app.dvr.bookmarkSaved ? app.mint : "white"
            framed: true
            px: 17
            onClicked: app.dvr.bookmarkNow()
        }
    }
    Loader {
        id: alternatives
        visible: active
        active: player.radio && !player.saved && (!!app.session.radio.reportedAlternative
            || ((player.failed || player.source.retryNeeded) && player.source.service.stationUnavailable
                && !!app.session.radio.alternativeGame(app.session.stationId)))
        width: Math.min(item?.implicitWidth ?? 0, wave.width)
        x: player.full && player.showWave ? live.x - width - 10 : wave.x + (wave.width - width) / 2
        y: player.full && player.showWave ? live.y : wave.y + (wave.height - height) / 2
        height: live.height
        sourceComponent: TextKey {
            objectName: "playerAlternatives"
            text: player.full && !player.showWave && !app.session.radio.reportedAlternative ? qsTr("Station unavailable · Other feeds") : qsTr("Other feeds")
            hint: qsTr("Choose another broadcast of this game")
            framed: true
            ink: app.mint
            px: player.strip ? 17 : 20
            onClicked: {
                if (app.compact)
                    app.switchSize();
                app.session.radio.openAlternatives(app.session.stationId);
            }
        }
    }
    LabelText {
        objectName: "audioError"
        visible: !alternatives.visible && (player.sample || player.radio) && !player.showWave && !player.recordingOnly && !player.idle
        text: player.failed ? player.source.error : player.radio && !player.strip ? player.source.playerStatus
            : player.radio ? player.source.status : "Connecting to audio helper…"
        x: wave.x
        width: wave.width
        y: wave.y + (wave.height - height) / 2
        px: 20
        maximumLineCount: 2
        wrapMode: Text.Wrap
        horizontalAlignment: Text.AlignHCenter
        color: player.failed ? "#ffd0c9" : player.radio && (player.source.waiting || player.source.liveOnly) ? app.mint : app.design.text
    }
    LabelText {
        objectName: player.sample && player.full ? "samplePosition" : "playbackStatus"
        visible: player.full && player.showWave
        text: {
            if (player.sample)
                return live.elapsed + "  /  " + app.clock(Math.floor(player.source.durationMs / 1000));
            if (player.saved)
                return live.status + "   ·   " + live.savedTime + "   ·   " + app.dvr.speed + "×";
            const lag = live.delayed ? qsTr("%1 behind live").arg(app.clock(app.session.delay)) : "";
            const state = live.delayed && app.session.playing && !player.source.silent ? "" : live.status;
            return [state, lag, qsTr("%1 buffered").arg(app.clock(player.source.buffered))].filter(Boolean).join("   ·   ");
        }
        x: wave.x
        y: live.y
        height: live.height
        width: Math.max(0, (bookmark.visible ? bookmark.x : alternatives.visible ? alternatives.x : live.x) - x - 10)
        color: live.paused ? app.mint : app.design.muted
        px: player.tight ? app.design.caption : app.design.body
    }
    PlaybackEdge {
        id: live
        mode: player.mode
        visible: needsAction || (player.showWave && (player.strip || !player.sample))
        // Keep the seek target stationary even when a fallback font makes
        // one of the dock labels wider than the default button.
        readonly property real dockWidth: text === goLiveLabel || text === liveLabel
            ? 6 * px : implicitWidth + 16
        width: player.strip ? Math.max(92, Math.min(dockWidth, 175))
            : Math.min(implicitWidth + 16, player.width * 0.42)
        height: player.full ? (player.tight ? 32 : 38) : 40
        x: player.strip ? volumeRow.x - width - (player.narrow ? 10 : 18) : parent.width - width - player.gutter
        y: player.full ? player.statusTop : (parent.height - height) / 2 + (lag.visible ? 14 : 0)
    }
    // Give the time its own line so a growing delay never shrinks the seek target.
    LabelText {
        id: lag
        objectName: "dockDelay"
        visible: player.strip && live.visible && live.delayed && !live.needsAction
        x: live.x
        width: live.width
        y: live.y - height - 5
        horizontalAlignment: Text.AlignHCenter
        text: live.offset
        px: app.design.body
        bold: true
    }
    TransportSlot {
        id: transport
        stations: player.full && !player.sample && !player.saved
        playSize: player.tight ? 62 : player.full ? 80 : player.narrow ? 56 : 68
        skipSize: player.tight ? 32 : player.full ? 44 : player.narrow ? 32 : 36
        x: player.strip ? Math.max(296, Math.min(480, parent.width * 0.30)) : (parent.width - width) / 2
        y: player.center - height / 2
        spacing: player.tight ? 10 : player.full ? 31 : player.narrow ? 9 : 18
    }
    Row {
        id: volumeRow
        enabled: app.session.ready
        opacity: enabled ? 1 : 0.50
        x: player.strip ? parent.width - width - (player.radio && player.source.canStop ? 70 : 86) : player.controlInset
        y: player.center - height / 2
        spacing: player.narrow ? 4 : 12
        IconKey {
            id: mute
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
            id: volume
            objectName: "volume"
            anchors.verticalCenter: parent.verticalCenter
            width: player.strip ? (player.narrow ? 66 : Math.min(160, player.width * 0.09)) : player.narrow ? 108 : 220
            height: 44
        }
        OutputButton {}
    }
    Loader {
        active: player.strip && (!player.radio || !player.source.canStop)
        anchors.right: parent.right
        anchors.rightMargin: 21
        anchors.verticalCenter: parent.verticalCenter
        sourceComponent: IconKey {
            glyph: "expand"
            iconSize: 28
            hint: qsTr("Open Radio")
            onClicked: app.navigate(3)
        }
    }
    Row {
        visible: !player.strip || (player.radio && player.source.canStop)
        anchors.right: parent.right
        anchors.rightMargin: player.strip ? 10 : player.controlInset
        y: player.center - height / 2
        spacing: player.narrow ? 6 : 14
        Loader {
            active: !player.sample && !player.saved && (!player.radio || (player.full && app.dvr.available))
            visible: active && width > 0
            sourceComponent: player.radio ? captureActions : previewActions
        }
        Component {
            id: captureActions
            Row {
                spacing: player.narrow ? 6 : 14
                Loader {
                    active: player.showWave
                    visible: active
                    sourceComponent: IconKey {
                        enabled: !app.dvr.busy && player.source.positionMs >= 250
                        framed: true
                        objectName: "clipRadio"
                        glyph: "clip"
                        iconSize: 24
                        width: 60
                        hint: "Clip the last two minutes at the playhead"
                        onClicked: app.dvr.openClip("live", "")
                    }
                }
                ActionKey {
                    visible: !app.dvr.recordings.some(row => row.status === "recording" && row.stationId === app.session.stationId)
                    framed: true
                    dot: true
                    objectName: "recordRadio"
                    text: player.narrow && player.showWave ? "" : "Record"
                    hint: "Record " + live.targetStation
                    px: 20
                    onClicked: app.dvr.openRecord("now", app.session.stationId, "")
                }
            }
        }
        Component {
            id: previewActions
            Row {
                spacing: player.narrow ? 6 : 14
                ActionKey {
                    visible: player.full
                    framed: true
                    glyph: "clip"
                    text: "Clip"
                    onClicked: app.session.player.saveEntry(app.session.stationId, "Clip", 30)
                }
                ActionKey {
                    framed: true
                    dot: true
                    objectName: "record"
                    px: 23
                    height: 49
                    text: app.session.player.recordStart >= 0 ? "Stop" : "Record"
                    onClicked: app.session.player.record(app.session.stationId)
                }
            }
        }
        ActionKey {
            visible: player.radio ? player.source.canStop : player.sample && app.session.ready
            objectName: "stop"
            text: player.strip || (player.radio && player.narrow) ? "" : qsTr("Stop")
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
