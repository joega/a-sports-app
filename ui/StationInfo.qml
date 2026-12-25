import QtQuick
import "../scores/providers/LeagueCatalog.js" as Leagues
import "StationSearch.js" as Search
import "BroadcastStations.js" as Broadcasts
import "BroadcastDiscovery.js" as Discovery

SportsDialog {
    id: dialog
    title: qsTr("Station details")
    panelWidth: 850
    panelHeight: body.implicitHeight + 128
    readonly property string key: app.stationInfoId
    readonly property var session: app.session
    readonly property var catalog: session.catalog
    readonly property var station: catalog.stations[key]
    readonly property var health: app.stationHealth
    readonly property bool favorite: session.favorites.includes(key)
    readonly property var teams: Search.teamsByStation(catalog.teams)[key] ?? []
    readonly property var restrictions: teams.map(id => Broadcasts.teamRestriction(id, key)).filter(Boolean)
    readonly property var games: Search.todaysGames(session.radio, key)
    readonly property bool tuned: session.player.stationId === key && !app.dvr.saved
        && !["idle", "error"].includes(session.player.state)

    function listen() {
        if (!station)
            return;
        // Selecting a row while idle normally queues a station. Listen is explicit.
        if (!tuned) {
            const queued = session.player.state === "idle" && !session.player.pendingStation;
            session.tune(key);
            if (queued)
                session.player.tune(key);
        }
        app.overlay = "";
    }

    Column {
        id: body
        width: parent.width
        spacing: 14
        Row {
            width: parent.width
            spacing: 14
            Artwork { stationId: dialog.key; width: 90; height: width; anchors.verticalCenter: parent.verticalCenter }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 316
                spacing: 6
                LabelText {
                    objectName: "infoStationName"
                    text: dialog.station?.name ?? qsTr("Station unavailable")
                    bold: true; px: 26; width: parent.width
                    wrapMode: Text.Wrap
                }
                LabelText {
                    width: parent.width; px: 19; color: app.design.muted
                    wrapMode: Text.Wrap
                    text: [dialog.station?.call, dialog.station?.location || dialog.station?.city].filter(Boolean).join("  ·  ")
                }
            }
            ActionKey {
                objectName: "infoFavorite"
                anchors.verticalCenter: parent.verticalCenter
                glyph: dialog.favorite ? "heart" : "outline"
                ink: app.mint
                hint: dialog.favorite ? qsTr("Remove favorite") : qsTr("Add favorite")
                enabled: !!dialog.station
                onClicked: dialog.session.toggleFavorite(dialog.key)
            }
            ActionKey {
                objectName: "infoListen"
                anchors.verticalCenter: parent.verticalCenter
                text: dialog.tuned ? qsTr("Player") : qsTr("Listen")
                width: 132; glyph: dialog.tuned ? "headphones" : "play"
                ink: "#0a2636"; fill: app.mint
                enabled: !!dialog.station
                onClicked: dialog.listen()
            }
        }
        Rectangle {
            width: parent.width; height: 66; radius: 12
            color: app.accentFill(0x12, "#127df4d2")
            LabelText {
                x: 16; height: parent.height; width: parent.width - 236
                objectName: "infoHealth"
                text: [dialog.health.label(dialog.key), dialog.health.age(dialog.key)].filter(Boolean).join("  ·  ")
                color: dialog.health.failed(dialog.key) ? "#ffb698" : "#c4d5e2"
                px: 20
            }
            ActionKey {
                objectName: "infoCheck"
                anchors.right: parent.right; anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                framed: true; px: 19
                text: qsTr("Check stream")
                hint: qsTr("Check for audio without playing it")
                enabled: !!dialog.station && dialog.health.ready && !dialog.health.busy
                onClicked: dialog.health.check(dialog.key)
            }
        }
        Column {
            width: parent.width
            visible: dialog.session.radio.showContext
            spacing: 6
            LabelText { text: qsTr("Today"); bold: true; height: 38 }
            LabelText {
                visible: !dialog.games.length
                text: qsTr("No current game listings for this station.")
                px: 20; color: "#c4d5e2"
            }
            Repeater {
                model: dialog.games
                Item {
                    required property var modelData
                    readonly property var game: modelData.game
                    width: body.width; height: 62
                    LabelText {
                        width: parent.width - 190; px: 21; bold: true
                        text: [game.a, game.b].map(id => dialog.catalog.teams[id]?.name || id).join("  ·  ")
                    }
                    LabelText {
                        y: 30; width: parent.width - 190; px: 18; color: app.mint
                        text: [game.live ? qsTr("Live") : game.detail, Discovery.confidence(modelData.feed)].join("  ·  ")
                    }
                    ActionKey {
                        objectName: "infoGame-" + game.id
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("Game day"); framed: true; px: 19
                        onClicked: app.openLiveGame(game.id, game.gameDay, "gameDay")
                    }
                }
            }
        }
        Column {
            width: parent.width
            visible: dialog.teams.length > 0
            spacing: 4
            LabelText { text: qsTr("Usual teams"); bold: true; height: 38 }
            Repeater {
                model: dialog.teams
                Item {
                    required property string modelData
                    readonly property var team: dialog.catalog.teams[modelData]
                    width: body.width; height: 52
                    TeamMark { teamId: modelData; width: 42; height: width; anchors.verticalCenter: parent.verticalCenter }
                    LabelText {
                        x: 56; height: parent.height; width: parent.width - 220; px: 21
                        text: [team?.name, Leagues.getLeague(team?.league)?.displayName].filter(Boolean).join("  ·  ")
                    }
                    ActionKey {
                        objectName: "infoTeam-" + modelData
                        visible: dialog.catalog.enabledLeagues.includes(modelData.split(":")[0])
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("View team"); ink: app.mint; px: 19
                        onClicked: app.openTeam(modelData)
                    }
                }
            }
        }
        Rectangle { width: parent.width; height: 1; color: app.divider }
        LabelText {
            objectName: "infoRestrictions"
            width: parent.width; wrapMode: Text.Wrap; px: 18; color: "#c4d5e2"
            text: dialog.restrictions.join(" ") || qsTr("Game assignments can change. Online coverage may differ from the local broadcast.")
        }
    }
}
