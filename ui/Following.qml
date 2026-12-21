import QtQuick

Item {
    id: following
    // A short slate gives the skyline more space. Keep the player and
    // station shortcuts fixed when a game arrives or leaves the list.
    readonly property real standardHero: Math.max(316, height * 0.445)
    readonly property int slateRows: app.liveMode ? app.session.following.length : 3
    readonly property real hero: {
        const extra = slateRows === 1 ? 98 : slateRows === 2 ? 48 : 0;
        const minList = slateRows === 1 ? 186 : 248;
        return Math.min(520, standardHero + extra, height - stationHeight - 2 * stage.panelGap - minList);
    }
    readonly property int stationHeight: 112
    readonly property bool empty: app.liveMode && !app.session.gameId
    component GameAction: ActionKey {
        framed: true
        fill: "#80102134"
        px: 21
    }
    Column {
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
            text: app.liveMode ? app.session.catalog.summary : ""
            px: 22
            shadow: true
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 18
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
        readonly property real markSize: Math.min(178, height * 0.405)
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
            width: 2 * parent.teamOffset - parent.markSize - 48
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
            spacing: 18
            y: parent.height - height - 26
            ActionKey {
                visible: app.liveMode
                objectName: "listenGame"
                readonly property string recommended: app.liveMode ? app.session.radio.recommendedStation(app.session.gameId) : ""
                readonly property bool paired: !!app.session.gameId && app.session.gameId === app.session.radio.linkedId
                readonly property string station: paired ? app.session.stationId : recommended
                readonly property string stationName: app.session.catalog.stations[station]?.shortName || ""
                readonly property string shortLabel: stationName.length > 17 ? stationName.slice(0, 16) + "…" : stationName
                glyph: paired ? "bars" : "play"
                fill: app.mint
                ink: "#10263c"
                framed: true
                text: paired ? "Paired  ·  " + shortLabel : shortLabel ? "Listen to " + shortLabel : "Choose station"
                hint: paired ? "Change station preferences for this game" : text
                onClicked: {
                    app.session.radio.pairingId = app.session.gameId;
                    app.overlay = "Pairing";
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
    Loader {
        source: app.liveMode ? "LiveList.qml" : "GameList.qml"
        objectName: "followingScores"
        width: parent.width
        y: following.hero
        height: stations.y - stage.panelGap - y
    }
    GlassCard {
        id: stations
        objectName: "favoriteStations"
        anchors.bottom: parent.bottom
        width: parent.width
        height: following.stationHeight
        Column {
            x: 28
            anchors.verticalCenter: parent.verticalCenter
            LabelText {
                text: app.sampleMode ? "Sample stations" : "Favorite stations"
                px: 23
                bold: true
            }
            ActionKey {
                x: -6
                objectName: "openRadio"
                text: "Open Radio  ›"
                px: 20
                height: 40
                ink: app.mint
                onClicked: app.navigate(3)
            }
        }
        Flickable {
            id: stationStrip
            x: 244
            y: 12
            width: parent.width - x - 16
            height: parent.height - 2 * y
            clip: true
            contentWidth: favoriteRow.width
            boundsBehavior: Flickable.StopAtBounds
            Row {
                id: favoriteRow
                height: stationStrip.height
                Repeater {
                    model: app.session.featuredStations
                    ActionKey {
                        required property string modelData
                        property var info: app.session.catalog.stations[modelData]
                        width: stationStrip.width / (app.liveMode ? Math.min(4, Math.max(2, app.session.featuredStations.length)) : 4)
                        height: parent.height
                        hint: (app.sampleMode ? "Select " : "Tune to ") + info.name
                        onClicked: app.session.tune(modelData)
                        Rectangle {
                            width: 1
                            height: parent.height * 0.62
                            color: "#4effffff"
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Artwork {
                            id: art
                            stationId: modelData
                            x: 18
                            width: Math.min(60, parent.width * 0.21)
                            height: width
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Column {
                            x: art.x + art.width + 14
                            width: parent.width - x - (playingIcon.visible ? 32 : 10)
                            spacing: 3
                            anchors.verticalCenter: parent.verticalCenter
                            LabelText {
                                text: info.name
                                px: 21
                                bold: true
                                width: parent.width
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                fontSizeMode: Text.HorizontalFit
                                minimumPixelSize: 17
                            }
                            LabelText {
                                text: info.city.split(",")[0]
                                width: parent.width
                                px: 19
                                color: "#d4e4f4"
                            }
                        }
                        Glyph {
                            id: playingIcon
                            visible: !app.sampleMode && modelData === app.session.stationId && app.session.playing
                            name: "bars"
                            ink: app.mint
                            width: 24
                            height: 24
                            x: parent.width - 34
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }
                ActionKey {
                    visible: !app.session.featuredStations.length
                    text: "Choose stations"
                    glyph: "heart"
                    onClicked: app.navigate(3)
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }
}
