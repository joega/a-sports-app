import QtQuick

GlassCard {
    id: deck
    required property real expansion
    function scaled(minimum, maximum) {
        return Math.round(minimum + (maximum - minimum) * expansion);
    }
    implicitHeight: scaled(162, 247)
    readonly property alias transportSlot: transport
    function playerControl(name) {
        return [wave.item, mute, volume, ...(sharedTransport.item?.children ?? [])].find(key => key?.objectName === name);
    }
    readonly property var source: app.session.player
    readonly property bool saved: app.dvr.saved
    readonly property bool editable: saved && !app.dvr.chasing && !!app.dvr.playingRow?.playable
    readonly property bool isClip: saved && app.dvr.service.savedType === "clip"
    readonly property bool failed: !!source.error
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
        y: deck.scaled(8, 14)
        height: deck.scaled(26, 40)
        Loader {
            id: wave
            active: deck.seekable
            sourceComponent: Waveform { objectName: "waveform" }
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
                : deck.source.playerStatus
            color: deck.failed ? "#ffd0c9" : app.liveMode && (deck.source.waiting || deck.source.liveOnly) ? app.mint : app.design.muted
            px: deck.scaled(15, app.design.caption)
            maximumLineCount: height >= 38 ? 2 : 1
            wrapMode: Text.Wrap
        }
        Loader {
            id: feeds
            active: deck.alternatives
            visible: active
            sourceComponent: ActionKey {
                objectName: "playerAlternatives"
                width: Math.min(implicitWidth + 8, edge.visible ? edge.x - 8 : track.width)
                fill: app.design.selected
                text: deck.seekable || app.session.radio.reportedAlternative ? qsTr("Other feeds") : qsTr("Station unavailable · Other feeds")
                height: track.height
                ink: app.mint
                px: 15
                onClicked: {
                    app.switchSize();
                    app.session.radio.openAlternatives(app.session.stationId);
                }
            }
        }
        PlaybackEdge {
            id: edge
            mode: "mini"
            visible: needsAction || deck.seekable
            anchors.right: parent.right
            height: parent.height
            width: Math.min(implicitWidth + 8, track.width * 0.72)
        }
    }
    TransportSlot {
        id: transport
        anchors.horizontalCenter: parent.horizontalCenter
        stations: !deck.saved && !app.sampleMode
        stationSize: deck.scaled(25, 28)
        playSize: deck.scaled(58, 74)
        skipSize: deck.scaled(28, 33)
        skipWidth: deck.scaled(50, 60)
        spacing: stations ? deck.scaled(18, 22) : deck.scaled(25, 30)
        y: deck.scaled(39, 68)
    }
    component Control: ActionKey {
        px: deck.scaled(app.design.micro, app.design.caption)
        height: deck.scaled(27, 39)
        iconSize: 17
        fill: deck.saved || app.highContrast ? app.design.surface : "transparent"
    }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: deck.scaled(98, 148)
        // Saved clips can show speed, bookmark, trim, stop and an active
        // sleep timer together, even at the minimum logical width of 480.
        spacing: deck.saved ? 5 : deck.scaled(22, 30)
        Loader {
            active: deck.saved
            visible: active
            sourceComponent: Row {
                spacing: 5
                Control {
                    objectName: "compactSpeed"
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
            }
        }
        Control {
            visible: !app.sampleMode && !deck.saved
            objectName: deck.recording ? "recordingStatus" : "recordRadio"
            enabled: deck.demo || (app.dvr.available && !app.dvr.busy)
            dot: true
            width: implicitWidth + 12
            fill: deck.recording ? "#38ff7477" : app.highContrast ? app.design.surface : "transparent"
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
            width: deck.saved ? 68 : implicitWidth + 12
            text: qsTr("Stop")
            hint: qsTr("Stop playback")
            glyph: "stop"
            enabled: app.liveMode ? deck.source.canStop : app.session.ready
            onClicked: deck.source.stop()
        }
        Control {
            objectName: "compactSleep"
            width: deck.saved ? 98 : implicitWidth + 12
            text: app.session.sleepUntil ? Qt.formatTime(new Date(app.session.sleepUntil), "h:mm AP") : qsTr("Sleep")
            hint: qsTr("Sleep timer")
            glyph: "moon"
            ink: app.session.sleepUntil ? app.mint : "white"
            onClicked: app.overlay = "CompactSleep"
        }
    }
    Rectangle {
        opacity: deck.expansion
        x: 18
        width: parent.width - 36
        height: stage.ruleWidth
        color: app.divider
        y: deck.scaled(127, 194)
    }
    Row {
        x: 12
        width: parent.width - 2 * x
        anchors.bottom: parent.bottom
        anchors.bottomMargin: deck.scaled(4, 9)
        spacing: 10
        enabled: app.session.ready
        opacity: enabled ? 1 : 0.5
        IconKey {
            id: mute
            objectName: "mute"
            glyph: app.session.volume > 0 ? "volume" : "mute"
            hint: app.session.volume > 0 ? qsTr("Mute") : qsTr("Unmute")
            width: 34
            height: deck.scaled(29, 36)
            iconSize: 19
            onClicked: app.session.toggleMute()
        }
        VolumeSlider {
            id: volume
            objectName: "volume"
            width: parent.width - mute.width - volumeLabel.width - 2 * parent.spacing
            height: deck.scaled(29, 36)
            expansion: deck.expansion
        }
        LabelText {
            id: volumeLabel
            objectName: "compactVolume"
            text: volume.value ? Math.round(volume.value * 100) + "%" : qsTr("Muted")
            px: app.design.micro
            width: Math.max(48, implicitWidth)
            horizontalAlignment: Text.AlignRight
            color: app.design.muted
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
