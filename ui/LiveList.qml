import QtQuick
import QtQuick.Controls.Basic

GlassCard {
    id: panel
    property bool allGames: false
    readonly property var dataSource: app.session.catalog
    property string selectedLeague: ""
    readonly property string league: dataSource.enabledLeagues.includes(selectedLeague) ? selectedLeague : ""
    readonly property var gameIds: !allGames ? dataSource.following : !league ? dataSource.allGames
        : dataSource.allGames.filter(id => id.startsWith(league + ":"))
    readonly property int topInset: allGames ? 132 : 71
    LabelText {
        x: 28
        height: 70
        px: 31
        bold: true
        text: panel.allGames ? "All scores" : "Following"
    }
    ActionKey {
        objectName: "manageTeams"
        x: 218
        y: 11
        glyph: "heart"
        text: "Teams"
        px: 21
        ink: app.mint
        onClicked: app.overlay = "Following"
    }
    LabelText {
        x: 380
        width: Math.max(0, days.x - x - 12)
        height: 70
        color: panel.dataSource.unavailable ? "#ffcf9a" : "#dce5f2"
        px: 19
        text: panel.league ? panel.dataSource.status(panel.league) : panel.dataSource.summary
        objectName: "leagueStatus"
        horizontalAlignment: Text.AlignHCenter
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 16
    }
    Row {
        id: days
        anchors.right: parent.right
        anchors.rightMargin: 22
        y: 11
        spacing: 8
        ActionKey {
            visible: !!app.agendaOrigin
            objectName: "backToAgenda"
            text: "Back to agenda"
            glyph: "left"
            ink: app.mint
            px: 20
            onClicked: app.backToAgenda()
        }
        ActionKey {
            text: "Calendar"
            objectName: "openCalendar"
            px: 20
            onClicked: app.overlay = "Calendar"
        }
        ActionKey {
            glyph: "left"
            objectName: "previousDay"
            hint: "Previous day"
            onClicked: panel.dataSource.moveDay(-1)
        }
        ActionKey {
            text: panel.dataSource.dayLabel
            hint: "Return to today"
            objectName: "today"
            onClicked: panel.dataSource.moveDay(0)
        }
        ActionKey {
            glyph: "right"
            hint: "Next day"
            objectName: "nextDay"
            onClicked: panel.dataSource.moveDay(1)
        }
    }
    Row {
        visible: panel.allGames
        x: 26
        y: 74
        spacing: 10
        Repeater {
            model: panel.allGames ? [""].concat(panel.dataSource.enabledLeagues) : []
            ActionKey {
                required property string modelData
                objectName: "filter-" + modelData
                framed: true
                text: modelData ? panel.dataSource.leagueName(modelData) : "All leagues"
                px: 19
                ink: modelData === panel.league ? app.mint : "white"
                onClicked: panel.selectedLeague = modelData
            }
        }
    }
    Rectangle {
        x: 24
        y: panel.topInset - 1
        width: parent.width - 48
        height: 1
        color: "#4affffff"
    }
    LabelText {
        visible: !games.count
        y: panel.topInset
        width: parent.width
        height: parent.height - y - 12
        horizontalAlignment: Text.AlignHCenter
        text: panel.league ? (panel.dataSource.health(panel.league).state === "fresh"
            ? "No games scheduled" : panel.dataSource.status(panel.league)) : panel.allGames || !panel.dataSource.allGames.length ? panel.dataSource.emptyTitle : "Follow teams, a league or a game to see it here."
        color: "#e2ebf5"
    }
    ListView {
        id: games
        objectName: "scoreRows"
        clip: true
        x: 24
        y: panel.topInset
        width: parent.width - 48
        height: parent.height - y - 14
        model: panel.gameIds
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {
            policy: games.contentHeight > games.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
        }
        delegate: Item {
            id: row
            required property string modelData
            required property int index
            readonly property var game: app.session.radio.rows[modelData] || panel.dataSource.empty
            width: games.width - 12
            height: panel.allGames ? 82 : Math.max(54, Math.min(76, games.height / Math.min(3, Math.max(1, games.count))))
            ActionKey {
                objectName: "game-" + row.modelData
                hint: "Feature " + (panel.dataSource.teams[row.game.a]?.name || "") + " at " + (panel.dataSource.teams[row.game.b]?.name || "")
                width: parent.width - 248
                height: parent.height
                onClicked: app.chooseGame(row.modelData)
                LabelText {
                    x: 12
                    height: parent.height
                    text: panel.dataSource.leagueName(row.game.league)
                    px: 21
                    color: "#d2ddea"
                }
                Repeater {
                    model: [row.game.a, row.game.b]
                    Item {
                        required property int index
                        required property string modelData
                        x: parent.width * (index ? 0.475 : 0.08)
                        width: parent.width * 0.274
                        height: parent.height
                        TeamMark {
                            id: logo
                            width: Math.min(52, parent.height * 0.82)
                            height: width
                            anchors.verticalCenter: parent.verticalCenter
                            teamId: parent.modelData
                        }
                        LabelText {
                            x: logo.width + 12
                            width: parent.width - x
                            height: parent.height
                            text: panel.dataSource.teams[parent.modelData]?.name || ""
                            px: 23
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: 17
                        }
                    }
                }
                LabelText {
                    objectName: "score-" + row.modelData
                    x: parent.width * 0.352
                    width: parent.width * 0.12
                    horizontalAlignment: Text.AlignHCenter
                    height: parent.height
                    bold: !!row.game.score
                    px: 25
                    text: row.game.score || "vs"
                }
                LabelText {
                    x: parent.width * 0.77
                    width: parent.width * 0.225
                    height: parent.height
                    px: 21
                    color: row.game.stale ? "#ffcf9a" : row.game.live ? app.mint : "white"
                    objectName: "status-" + row.modelData
                    text: row.game.state || ""
                }
            }
            ActionKey {
                anchors.right: parent.right
                anchors.rightMargin: 143
                anchors.verticalCenter: parent.verticalCenter
                objectName: "details-" + row.modelData
                text: "Details"
                px: 20
                width: 98
                onClicked: {
                    app.previewId = row.modelData;
                    app.overlay = "Details";
                }
            }
            ActionKey {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 139
                height: 42
                visible: !row.game.masked && panel.dataSource.canWatch(row.modelData)
                objectName: "watch-" + row.modelData
                readonly property bool watched: !!panel.dataSource.watches[row.modelData]
                ink: watched ? app.mint : "#deeaf8"
                text: watched ? "Watching" : "Watch"
                px: 20
                glyph: watched ? "heart" : "plus"
                iconSize: 19
                onClicked: panel.dataSource.watch(row.modelData)
            }
            Rectangle {
                width: parent.width
                height: 1
                visible: row.index > 0
                color: "#43ffffff"
            }
        }
    }
}
