import QtQuick

GlassCard {
    id: list
    property bool allGames: false
    property var games: allGames ? app.session.catalog.allGames : app.session.following
    LabelText {
        x: 28
        height: 70
        px: 31
        bold: true
        text: list.allGames ? "All scores" : "Following"
    }
    Row {
        x: parent.width - width - 24
        y: 10
        spacing: 16
        ActionKey {
            glyph: "left"
            visible: !list.allGames
            hint: "Previous sample slate"
            onClicked: app.chooseGame(app.session.alternateGameId)
        }
        LabelText {
            text: app.sampleMode ? "Sample games" : "Today"
            height: 48
            bold: true
        }
        ActionKey {
            glyph: "right"
            visible: !list.allGames
            hint: "Next sample slate"
            onClicked: app.chooseGame(app.session.alternateGameId)
        }
    }
    Column {
        x: 24
        y: 70
        width: parent.width - 48
        height: parent.height - 86
        Repeater {
            model: list.games
            ActionKey {
                id: gameRow
                required property string modelData
                readonly property var matchup: app.session.catalog.games[modelData]
                readonly property bool masked: app.session.hiddenGames.includes(modelData)
                readonly property bool narrow: width < 1100
                readonly property real leagueWidth: narrow ? 72 : 90
                readonly property real scoreWidth: narrow ? 106 : 140
                readonly property real statusWidth: narrow ? 144 : 190
                readonly property real sideWidth: (width - leagueWidth - scoreWidth - statusWidth - 50) / 2
                width: parent.width
                height: parent.height / list.games.length
                objectName: "game-" + modelData
                hint: (masked ? qsTr("Protected game · %1 and %2") : matchup.score ? qsTr("Feature %1 and %2") : qsTr("Preview %1 and %2"))
                    .arg(app.session.catalog.teams[matchup.a].name).arg(app.session.catalog.teams[matchup.b].name)
                onClicked: app.chooseGame(modelData)
                Rectangle {
                    width: parent.width
                    height: 1
                    color: app.design.divider
                }
                LabelText {
                    x: 12
                    height: parent.height
                    text: gameRow.matchup.league
                    color: app.design.muted
                    px: app.design.body
                }
                Repeater {
                    model: [gameRow.matchup.a, gameRow.matchup.b]
                    Item {
                        id: side
                        required property int index
                        required property string modelData
                        x: gameRow.leagueWidth + index * (gameRow.sideWidth + gameRow.scoreWidth)
                        width: gameRow.sideWidth
                        height: parent.height
                        TeamMark {
                            id: logo
                            width: Math.min(gameRow.narrow ? 38 : 50, parent.height * 0.82)
                            height: width
                            anchors.verticalCenter: parent.verticalCenter
                            teamId: side.modelData
                        }
                        LabelText {
                            x: logo.width + (gameRow.narrow ? 6 : 10)
                            width: parent.width - x
                            height: parent.height
                            text: app.session.catalog.teams[side.modelData].name
                            px: gameRow.narrow ? 18 : 22
                            bold: true
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            fontSizeMode: Text.Fit
                            minimumPixelSize: 16
                        }
                    }
                }
                LabelText {
                    x: gameRow.leagueWidth + gameRow.sideWidth
                    width: gameRow.scoreWidth
                    horizontalAlignment: Text.AlignHCenter
                    height: parent.height
                    bold: gameRow.masked || !!gameRow.matchup.score
                    px: !bold ? app.design.body : gameRow.narrow ? 27 : 30
                    color: bold ? app.design.text : app.design.subtle
                    text: gameRow.masked ? "• – •" : gameRow.matchup.score || "vs"
                }
                LabelText {
                    x: parent.width - width - 36
                    width: gameRow.statusWidth
                    height: parent.height
                    px: 21
                    bold: !gameRow.masked && !!gameRow.matchup.score
                    color: bold ? app.mint : app.design.muted
                    text: gameRow.masked ? qsTr("Protected") : gameRow.matchup.state || gameRow.matchup.time
                }
                Glyph {
                    x: parent.width - 32
                    anchors.verticalCenter: parent.verticalCenter
                    width: 22
                    height: 22
                    name: "right"
                }
            }
        }
    }
}
