import QtQuick

Item {
    id: following
    readonly property real h: stage.height
    readonly property real hero: h * 0.382 - 82
    readonly property bool empty: app.liveMode && !app.session.gameId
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
        visible: !following.empty
        width: parent.width
        height: following.hero
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.045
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
                width: Math.min(parent.width * 0.31, 480)
                height: parent.height
                x: parent.width / 2 + (index ? 1 : -1) * Math.min(parent.width * 0.255, 390) - width / 2
                TeamMark {
                    objectName: "heroMark-" + modelData
                    height: Math.min(220, parent.height * 0.455)
                    width: height
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.height * 0.61 - height
                    teamId: modelData
                }
                LabelText {
                    y: parent.height * 0.61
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
            y: parent.height * 0.156
            height: parent.height * 0.42
            px: Math.min(136, parent.height * 0.38)
            shadow: true
            objectName: "heroScore"
            text: app.session.game.score ? (app.session.hiddenScore ? "• – •" : app.session.game.score) : "vs"
        }
        LabelText {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.57
            width: app.liveMode ? parent.width * 0.38 : implicitWidth
            horizontalAlignment: Text.AlignHCenter
            text: app.liveMode ? [app.session.game.venue, app.session.game.tv ? "TV  " + app.session.game.tv : ""].filter(Boolean).join("   ·   ") : app.session.game.venue
            px: 22
            shadow: true
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 18
            y: parent.height * 0.755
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
            ActionKey {
                visible: app.liveMode || !!app.session.game.score
                framed: true
                glyph: app.session.hiddenScore ? "eye" : "hide"
                objectName: "hideScore"
                text: app.session.hiddenScore ? (app.liveMode ? "Reveal score" : "Show score") : "Hide score"
                onClicked: app.session.toggleScore()
            }
            ActionKey {
                visible: app.liveMode
                text: "Details"
                objectName: "heroDetails"
                framed: true
                onClicked: {
                    app.previewId = app.session.gameId;
                    app.overlay = "Details";
                }
            }
            ActionKey {
                visible: app.liveMode && !app.session.hiddenScore && app.session.catalog.canWatch(app.session.gameId)
                text: app.liveMode && app.session.catalog.watches[app.session.gameId] ? "Watching" : "Watch game"
                glyph: app.liveMode && app.session.catalog.watches[app.session.gameId] ? "heart" : "plus"
                framed: true
                objectName: "watchGame"
                onClicked: app.session.catalog.watch(app.session.gameId)
            }
            ActionKey {
                visible: app.liveMode && app.session.catalog.pinned === app.session.gameId
                text: "Auto-select"
                hint: "Return to automatic game selection"
                framed: true
                objectName: "automatic"
                onClicked: app.session.catalog.feature("")
            }
            ActionKey {
                visible: !app.sampleMode && !app.liveMode
                dot: true
                framed: true
                text: app.session.player.recordStart < 0 ? "Record" : "Stop  " + app.clock(app.session.player.elapsed - app.session.player.recordStart)
                onClicked: app.session.player.record(app.session.stationId)
                hint: "Simulate recording " + app.session.station.name
            }
        }
    }
    Loader {
        source: app.liveMode ? "LiveList.qml" : "GameList.qml"
        x: 29
        width: parent.width - 58
        y: following.hero
        height: following.h * 0.239
    }
    GlassCard {
        x: 29
        width: parent.width - 58
        y: following.h * 0.641 - 82
        height: following.h * 0.174
        LabelText {
            x: 28
            height: parent.height * 0.37
            px: 31
            bold: true
            text: app.sampleMode ? "Favorite stations   ·   Preview only" : "Favorite stations"
        }
        Rectangle {
            x: 28
            width: parent.width - 56
            height: 1
            y: parent.height * 0.37
            color: "#4effffff"
        }
        Flickable {
            id: stationStrip
            x: 20
            y: parent.height * 0.407
            width: parent.width - 40
            height: parent.height * 0.56
            clip: true
            contentWidth: favoriteRow.width
            boundsBehavior: Flickable.StopAtBounds
            Row {
                id: favoriteRow
                height: stationStrip.height
                Repeater {
                    model: app.session.featuredStations
                    ActionKey {
                        required property int index
                        required property string modelData
                        property var info: app.session.catalog.stations[modelData]
                        width: stationStrip.width / (app.liveMode ? Math.min(4, Math.max(2, app.session.featuredStations.length)) : 4)
                        height: parent.height
                        hint: (app.sampleMode ? "Select " : "Tune to ") + info.name
                        onClicked: app.session.tune(modelData)
                        Rectangle {
                            visible: index > 0
                            width: 1
                            height: parent.height * 0.62
                            color: "#4effffff"
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Artwork {
                            id: art
                            stationId: modelData
                            x: index ? 22 : 10
                            width: Math.min(78, parent.height * 0.73, parent.width * 0.215)
                            height: width
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Column {
                            x: art.x + art.width + 14
                            width: parent.width - x - (!app.sampleMode && modelData === app.session.stationId ? 38 : 6)
                            spacing: 6
                            anchors.verticalCenter: parent.verticalCenter
                            LabelText {
                                text: info.name
                                px: 22
                                bold: true
                                width: parent.width
                                fontSizeMode: Text.HorizontalFit
                                minimumPixelSize: 17
                            }
                            LabelText {
                                text: info.city.split(",")[0]
                                px: 21
                                color: "#d4e4f4"
                            }
                        }
                        Glyph {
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
