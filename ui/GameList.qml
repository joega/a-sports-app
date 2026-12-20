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
                required property string modelData
                property var matchup: app.session.catalog.games[modelData]
                property bool masked: app.session.hiddenGames.includes(modelData)
                width: parent.width
                height: parent.height / list.games.length
                objectName: "game-" + modelData
                hint: (matchup.score ? "Feature " : "Preview ") + app.session.catalog.teams[matchup.a].name + " and " + app.session.catalog.teams[matchup.b].name
                onClicked: app.chooseGame(modelData)
                Rectangle {
                    width: parent.width
                    height: 1
                    color: "#4affffff"
                }
                LabelText {
                    x: 12
                    height: parent.height
                    text: matchup.league
                    color: "#d2ddea"
                    px: 23
                }
                Repeater {
                    model: [matchup.a, matchup.b]
                    Row {
                        required property int index
                        required property string modelData
                        x: parent.width * (index === 0 ? 0.084 : 0.494)
                        height: parent.height
                        spacing: 18
                        Image {
                            width: Math.min(52, parent.height * 0.86)
                            height: width
                            anchors.verticalCenter: parent.verticalCenter
                            mipmap: true
                            sourceSize: Qt.size(Math.ceil(width * stage.unit), Math.ceil(width * stage.unit))
                            source: "image://badges/" + modelData
                        }
                        LabelText {
                            height: parent.height
                            text: app.session.catalog.teams[modelData].name
                            px: 24
                        }
                    }
                }
                LabelText {
                    x: parent.width * 0.418 - width / 2
                    height: parent.height
                    bold: !!matchup.score
                    px: 26
                    text: matchup.score ? (masked ? "• – •" : matchup.score) : "vs"
                }
                LabelText {
                    x: parent.width * 0.82
                    height: parent.height
                    px: 23
                    color: matchup.score ? app.mint : "white"
                    text: matchup.score ? "●  " + matchup.state : matchup.time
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
