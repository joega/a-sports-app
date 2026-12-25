import QtQuick
import "../scores" as Scores

SportsDialog {
    id: page
    objectName: "gameDayPanel"
    readonly property var catalog: app.session.catalog
    readonly property var radio: app.session.radio
    readonly property var player: app.session.player
    // Keep the chosen matchup even when Following selects a different game.
    property string gameId: ""
    Component.onCompleted: gameId = app.previewId
    function showRecording(id) {
        if (protectedScore || !catchUp.selectPart(id) || !catchUp.hasAudio || !report.eligible)
            return false;
        section = "moments";
        return true;
    }
    readonly property var game: radio.rows[gameId] ?? catalog.empty
    readonly property bool present: !!game.id
    readonly property bool protectedScore: !!game.masked
    readonly property bool broadcastWindow: present && (protectedScore || game.live || game.status === "scheduled")
    readonly property var stations: radio.report(gameId)
    readonly property bool linked: !!gameId && radio.linkedId === gameId
    property string choice: ""
    readonly property var feed: stations.feeds.find(f => f.station === choice) ?? stations.feeds[0]
    readonly property string station: linked ? player.stationId : feed?.station ?? ""
    readonly property bool failed: !!station && !linked && radio.pairedId === gameId
        && player.stationId === station && player.state === "error"
    property string section: "plays"
    readonly property Scores.GameReport report: Scores.GameReport {
        scores: page.catalog.source
        game: !page.present || page.protectedScore ? null : page.catalog.source.games.find(g => g.id === page.gameId)
        day: page.game.gameDay ?? ""
        section: !app.visible ? "overview" : page.section === "moments" ? "plays" : page.section
    }
    title: present ? [qsTr("Game day"), game.league, game.stale ? qsTr("Stale") : game.detail, game.venue]
        .filter(Boolean).join("   ·   ") : qsTr("Game no longer on this slate")
    panelWidth: 1020
    panelHeight: Math.max(640, Math.min(914, stage.height - 36))

    Row {
        id: tools
        visible: page.present
        width: parent.width
        spacing: 12
        ActionKey {
            objectName: "dayProtection"
            glyph: page.protectedScore ? "eye" : "hide"
            text: page.protectedScore ? qsTr("Reveal score") : qsTr("Hide score")
            px: 20
            framed: true
            onClicked: page.radio.toggleScore(page.gameId)
        }
        ActionKey {
            objectName: "dayRecord"
            visible: app.dvr.available && page.broadcastWindow && !catchUp.capturing
            dot: true
            text: qsTr("Record game")
            hint: qsTr("Review station and recording times")
            px: 20
            framed: true
            onClicked: app.dvr.openRecord("once", page.station, page.gameId)
        }
        ActionKey {
            objectName: "dayBroadcasts"
            visible: page.linked && page.stations.feeds.length > 0
            text: qsTr("Broadcasts")
            px: 20
            onClicked: app.openRelatedPanel("Broadcasts", page.gameId)
        }
        ActionKey {
            objectName: "dayRadioSettings"
            visible: page.broadcastWindow && !!page.station
            text: qsTr("Game radio settings")
            px: 20
            onClicked: page.radio.preferences(page.gameId)
        }
        ActionKey {
            objectName: "dayDetails"
            text: qsTr("Details")
            px: 20
            ink: app.mint
            onClicked: app.openRelatedPanel("Details", page.gameId)
        }
    }

    readonly property alias playback: catchUp
    GamePlayback {
        id: catchUp
        width: parent.width
        y: tools.height + (visible ? 8 : 0)
        gameId: page.present ? page.gameId : ""
        onHasAudioChanged: if (!hasAudio && page.section === "moments") page.section = "plays"
    }
    Row {
        id: tabs
        y: catchUp.y + catchUp.height + 16
        visible: page.report.eligible
        width: parent.width
        spacing: 8
        Repeater {
            id: sections
            model: [{key:"plays", label:qsTr("Play-by-play")}, {key:"scoring", label:qsTr("Scoring")},
                    {key:"stats", label:qsTr("Team stats")}, {key:"players", label:qsTr("Box score")}]
                    .concat(catchUp.hasAudio ? [{key:"moments", label:qsTr("Moments")}] : [])
            ActionKey {
                required property var modelData
                objectName: "dayTab-" + modelData.key
                width: (tabs.width - tabs.spacing * (sections.count - 1)) / Math.max(1, sections.count)
                readonly property bool selected: page.section === modelData.key
                text: modelData.label
                px: 21
                ink: selected ? app.mint : "#ccdeee"
                fill: selected ? app.accentFill(0x30, "#303ab49e") : "transparent"
                Accessible.checked: selected
                onClicked: page.section = modelData.key
            }
        }
    }
    Loader {
        anchors.fill: parent
        anchors.topMargin: tabs.y + tabs.height + 10
        anchors.bottomMargin: dock.visible ? dock.height + 10 : 0
        active: page.report.eligible
        sourceComponent: GameReportView {
            report: page.report
            playback: catchUp
            showMoments: page.section === "moments"
            game: page.game
            teams: [page.game.a, page.game.b]
        }
    }
    Item {
        visible: !page.report.eligible
        width: parent.width
        y: catchUp.y + catchUp.height
        height: parent.height - y - (dock.visible ? dock.height : 0)
        Repeater {
            model: page.present ? [page.game.a, page.game.b] : []
            Column {
                required property int index
                required property string modelData
                width: parent.width * 0.39
                x: index ? parent.width - width : 0
                anchors.verticalCenter: parent.verticalCenter
                spacing: 14
                TeamMark {
                    height: Math.min(150, parent.parent.height * 0.38)
                    width: height
                    teamId: parent.modelData
                    anchors.horizontalCenter: parent.horizontalCenter
                }
                LabelText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: page.catalog.teams[parent.modelData]?.name ?? parent.modelData
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 17
                    bold: true
                }
            }
        }
        LabelText {
            objectName: "dayScore"
            anchors.centerIn: parent
            width: parent.width * 0.24
            horizontalAlignment: Text.AlignHCenter
            text: page.present ? page.game.score || qsTr("vs") : ""
            px: 58
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 24
        }
        LabelText {
            width: parent.width
            anchors.bottom: parent.bottom
            height: 64
            horizontalAlignment: Text.AlignHCenter
            color: "#bdd1e2"
            px: 20
            text: !page.present ? qsTr("Close this view to choose another game.")
                : page.protectedScore ? qsTr("Scores and plays stay hidden until you reveal them.")
                : page.game.status === "scheduled" ? qsTr("Play-by-play will appear here when available.")
                : qsTr("No detailed report is available for this game.")
        }
    }

    Rectangle {
        id: dock
        visible: page.present && (page.linked || page.broadcastWindow)
        width: parent.width
        anchors.bottom: parent.bottom
        height: Math.max(106, stationInfo.implicitHeight + 24)
        radius: 16
        color: "#16ffffff"
        Artwork {
            visible: !!page.station
            stationId: page.station
            x: 16
            width: 66
            height: width
            anchors.verticalCenter: parent.verticalCenter
        }
        Column {
            id: stationInfo
            x: page.station ? 98 : 18
            width: controls.x - x - 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            LabelText {
                objectName: "dayStation"
                width: parent.width
                bold: true
                text: page.catalog.stations[page.station]?.name ?? qsTr("No matching broadcast")
                px: 22
            }
            LabelText {
                width: parent.width
                text: page.linked ? [page.player.status, page.player.delay > 0
                    ? qsTr("%1 behind").arg(app.clock(page.player.delay)) : ""].filter(Boolean).join(" · ")
                    : page.feed?.description || page.stations.missing || qsTr("Set a preferred station in Game radio settings.")
                objectName: "dayBroadcastEvidence"
                wrapMode: Text.Wrap
                maximumLineCount: page.station ? 1 : 3
                color: page.linked ? app.mint : "#c1d3e4"
                px: 18
            }
            LabelText {
                width: parent.width
                visible: !!text
                text: page.linked ? "" : page.failed ? qsTr("Stream unavailable. Try again or choose another station.") : page.feed?.note ?? ""
                color: "#ffcf9a"
                wrapMode: Text.Wrap
                maximumLineCount: 3
                px: 17
            }
        }
        Row {
            id: controls
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            ActionKey {
                objectName: "dayFindStation"
                visible: !page.station && !page.linked
                framed: true
                glyph: "search"
                text: qsTr("Browse stations")
                hint: qsTr("Choose a station manually for this game or team")
                px: 19
                onClicked: page.radio.preferences(page.gameId)
            }
            ActionKey {
                visible: !page.linked && page.stations.feeds.length > 1
                objectName: "dayNextFeed"
                text: qsTr("Next station")
                hint: page.stations.summary
                px: 19
                onClicked: {
                    const feeds = page.stations.feeds;
                    page.choice = feeds[(feeds.indexOf(page.feed) + 1) % feeds.length].station;
                }
            }
            ActionKey {
                visible: !page.linked && !!page.feed
                objectName: "dayListen"
                glyph: "play"
                text: page.failed || page.feed?.failed ? qsTr("Retry") : catchUp.visible ? qsTr("Live radio") : qsTr("Listen")
                hint: page.stations.summary
                px: 20
                framed: true
                fill: app.mint
                ink: "#10263c"
                onClicked: if (page.feed) page.radio.listen(page.gameId, page.feed.station, "once", false)
            }
            ActionKey {
                visible: page.linked
                objectName: "dayRewind"
                glyph: "back"
                hint: qsTr("Rewind 30 seconds")
                enabled: page.player.canSeek
                opacity: enabled ? 1 : 0.4
                onClicked: page.player.skip(-30)
            }
            ActionKey {
                visible: page.linked
                objectName: "dayPause"
                glyph: page.player.playing ? "pause" : "play"
                hint: page.player.playing ? qsTr("Pause") : qsTr("Resume")
                enabled: page.player.canToggle
                opacity: enabled ? 1 : 0.4
                width: 48
                round: true
                fill: app.mint
                ink: "#10263c"
                onClicked: page.player.togglePlayback()
            }
            ActionKey {
                visible: page.linked
                objectName: "dayStop"
                glyph: "stop"
                hint: qsTr("Stop listening")
                onClicked: page.player.stop()
            }
            ActionKey {
                visible: page.linked
                objectName: "dayLive"
                text: qsTr("Go live")
                enabled: page.player.canSeek && page.player.delay > 0
                opacity: enabled ? 1 : 0.4
                px: 19
                onClicked: page.player.goLive()
            }
            ActionKey {
                visible: page.linked
                objectName: "dayMute"
                glyph: app.session.volume > 0 ? "volume" : "mute"
                hint: app.session.volume > 0 ? qsTr("Mute") : qsTr("Unmute")
                onClicked: app.session.toggleMute()
            }
            VolumeSlider {
                visible: page.linked
                objectName: "dayVolume"
                width: 118
                height: 48
            }
        }
    }
}
