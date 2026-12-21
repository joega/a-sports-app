import QtQuick

Item {
    id: following
    // Size the matchup against the window so starting or stopping audio
    // only changes how many scores fit below it.
    readonly property real standardHero: Math.max(316, stage.height * 0.34)
    readonly property int slateRows: app.liveMode ? app.session.following.length : 3
    readonly property real hero: {
        const extra = slateRows === 1 ? 98 : slateRows === 2 ? 48 : 0;
        const minList = slateRows <= 1 ? 132 : 166;
        const available = app.liveMode ? Math.min(height, stage.height - 210) : height;
        return Math.max(260, Math.min(520, standardHero + extra, available - minList));
    }
    readonly property bool empty: app.liveMode && !app.session.gameId
    component GameAction: ActionKey {
        framed: true
        fill: "#80102134"
        px: following.width < 1100 ? 18 : 21
    }
    Column {
        width: parent.width
        visible: following.empty
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(8, (following.hero - height) / 2)
        spacing: 20
        LabelText {
            objectName: "emptyTitle"
            text: app.liveMode ? app.session.catalog.emptyTitle : ""
            px: 48
            shadow: true
            bold: true
            anchors.horizontalCenter: parent.horizontalCenter
        }
        LabelText {
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width - 48
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            maximumLineCount: 2
            text: app.liveMode ? app.session.catalog.summary : ""
            px: 22
            shadow: true
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 18
            ActionKey {
                visible: app.liveMode && app.session.catalog.unavailable
                glyph: "refresh"
                text: "Retry"
                framed: true
                onClicked: app.session.catalog.source.refresh()
            }
            ActionKey {
                visible: app.liveMode && !!app.session.catalog.enabledLeagues.length && !app.session.catalog.waiting && !app.session.catalog.unavailable
                text: "Next day"
                framed: true
                onClicked: {
                    app.agendaOrigin = null;
                    app.session.catalog.moveDay(1);
                }
            }
            ActionKey {
                framed: true
                text: "Browse scores"
                onClicked: app.navigate(1)
            }
            ActionKey {
                framed: true
                glyph: "play"
                text: "Open Radio"
                onClicked: app.navigate(3)
            }
        }
    }
    Item {
        id: matchup
        visible: !following.empty
        width: parent.width
        height: following.hero
        readonly property real teamOffset: Math.min(width * 0.284, 448)
        readonly property real markSize: Math.min(width < 1000 ? 128 : 178, height * 0.405)
        readonly property real markBottom: height * 0.575
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.058
            spacing: 14
            Rectangle {
                width: 16
                height: 16
                radius: 8
                color: app.mint
                visible: app.liveMode ? !!app.session.game.live && !app.session.game.stale : !!app.session.game.score
                anchors.verticalCenter: parent.verticalCenter
            }
            LabelText {
                text: app.liveMode ? (app.session.game.live && !app.session.game.stale ? "LIVE" : app.session.catalog.leagueName(app.session.game.league)) : app.sampleMode ? "DEMO" : app.session.game.score ? "LIVE" : "UPCOMING"
                bold: true
                color: app.liveMode && app.session.game.stale ? "#ffcf9a" : app.mint
                shadow: true
                px: 24
            }
            Glyph {
                visible: app.session.hiddenScore
                name: "hide"
                width: 23
                height: width
                anchors.verticalCenter: parent.verticalCenter
            }
            LabelText {
                objectName: "heroDetail"
                text: "·   " + (app.liveMode && app.session.game.stale ? app.session.catalog.status(app.session.game.league.toLowerCase(), false) : app.session.game.detail || app.session.game.time)
                width: Math.min(implicitWidth, 650)
                px: 24
                shadow: true
            }
        }
        Repeater {
            model: following.empty ? [] : [app.session.game.a, app.session.game.b]
            Item {
                required property int index
                required property string modelData
                width: Math.min(parent.width * 0.294, 460)
                height: parent.height
                x: parent.width / 2 + (index ? 1 : -1) * parent.teamOffset - width / 2
                TeamMark {
                    objectName: "heroMark-" + modelData
                    height: matchup.markSize
                    width: height
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: matchup.markBottom - height
                    teamId: modelData
                }
                LabelText {
                    objectName: "heroName-" + modelData
                    y: matchup.markBottom + 6
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    px: 31
                    bold: true
                    shadow: true
                    text: app.session.catalog.teams[modelData]?.name || ""
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 20
                }
            }
        }
        LabelText {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.152
            height: venueRow.y - y - 6
            width: Math.min(parent.width * 0.39, 560)
            horizontalAlignment: Text.AlignHCenter
            fontSizeMode: Text.Fit
            minimumPixelSize: 58
            px: Math.min(126, parent.height * 0.34)
            shadow: true
            objectName: "heroScore"
            text: app.session.game.score ? (app.session.hiddenScore ? "• – •" : app.session.game.score) : "vs"
        }
        LabelText {
            anchors.horizontalCenter: parent.horizontalCenter
            id: venueRow
            objectName: "heroVenue"
            // Use the space between badges, above even the longest team names.
            y: parent.markBottom - height - 12
            width: 2 * parent.teamOffset - parent.markSize - (parent.width < 1000 ? 12 : 48)
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 17
            horizontalAlignment: Text.AlignHCenter
            text: app.liveMode ? [app.session.game.venue, app.session.game.tv ? "TV  " + app.session.game.tv : ""].filter(Boolean).join("   ·   ") : app.session.game.venue
            px: 22
            shadow: true
        }
        Row {
            objectName: "matchupActions"
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: following.width < 1100 ? 8 : 18
            y: parent.height - height - (parent.height < 310 ? 10 : 26)
            ActionKey {
                id: listen
                objectName: "listenGame"
                readonly property var radio: app.session.radio
                readonly property string gameId: app.session.gameId
                readonly property var game: app.liveMode ? radio.games[gameId] : null
                readonly property var choices: game ? radio.available(gameId) : []
                readonly property bool paired: !!gameId && gameId === radio.linkedId
                function updateListings() {
                    if (game?.league === "MLB" && (game.live || game.status === "scheduled"))
                        app.session.catalog.source.requestRadio(game.gameDay);
                }
                onGameChanged: updateListings()
                visible: choices.length > 0 || paired
                px: following.width < 1100 ? 18 : 23
                glyph: paired ? "bars" : "play"
                fill: app.mint
                ink: "#10263c"
                framed: true
                text: paired ? "Listening on " + (app.session.station.shortName || "").slice(0, following.width < 1100 ? 9 : 17) : "Listen"
                hint: paired ? "Change station preferences for this game"
                    : choices.length === 1 ? choices[0].reason + "  ·  " + app.session.catalog.stations[choices[0].station]?.name
                    : choices.map(row => app.session.catalog.stations[row.station]?.name).join("  /  ")
                onClicked: {
                    if (paired)
                        radio.preferences(gameId);
                    else if (choices.length === 1)
                        radio.playBroadcast(gameId, choices[0].station);
                    else {
                        radio.pairingId = gameId;
                        app.overlay = "Broadcasts";
                    }
                }
            }
            GameAction {
                visible: app.liveMode || !!app.session.game.score
                glyph: app.session.hiddenScore ? "eye" : "hide"
                objectName: "hideScore"
                text: app.session.hiddenScore ? (app.liveMode ? "Reveal score" : "Show score") : "Hide score"
                onClicked: app.session.toggleScore()
            }
            GameAction {
                visible: app.liveMode
                text: "Details"
                objectName: "heroDetails"
                onClicked: {
                    app.previewId = app.session.gameId;
                    app.overlay = "Details";
                }
            }
            GameAction {
                visible: app.liveMode && !app.session.hiddenScore && app.session.catalog.canWatch(app.session.gameId)
                text: app.liveMode && app.session.catalog.watches[app.session.gameId] ? "Watching" : "Watch game"
                glyph: app.liveMode && app.session.catalog.watches[app.session.gameId] ? "heart" : "plus"
                objectName: "watchGame"
                onClicked: app.session.catalog.watch(app.session.gameId)
            }
            GameAction {
                visible: app.liveMode && app.session.catalog.pinned === app.session.gameId
                framed: false
                fill: "transparent"
                px: 18
                text: "Auto-select"
                hint: "Return to automatic game selection"
                objectName: "automatic"
                onClicked: app.session.catalog.feature("")
            }
            GameAction {
                visible: !app.sampleMode && !app.liveMode
                dot: true
                text: app.session.player.recordStart < 0 ? "Record" : "Stop  " + app.clock(app.session.player.elapsed - app.session.player.recordStart)
                onClicked: app.session.player.record(app.session.stationId)
                hint: "Simulate recording " + app.session.station.name
            }
        }
    }
    Component {
        id: liveScores
        Item {
            LiveList {
                width: parent.width
                height: Math.min(parent.height, preferredHeight)
            }
        }
    }
    Component { id: sampleScores; GameList {} }
    Loader {
        sourceComponent: app.liveMode ? liveScores : sampleScores
        objectName: "followingScores"
        width: parent.width
        y: following.hero
        height: parent.height - y
    }
}
