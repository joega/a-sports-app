import QtQuick
import "Fixtures.js" as Data

GlassCard {
    id: list
    property bool allGames: false
    property var games: allGames ? [0, 3, 1, 2, 4, 5] : (app.hockey ? [3, 4, 5] : [0, 1, 2])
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
            onClicked: app.chooseGame(app.hockey ? 0 : 3)
        }
        LabelText {
            text: "Today"
            height: 48
            bold: true
        }
        ActionKey {
            glyph: "right"
            visible: !list.allGames
            hint: "Next sample slate"
            onClicked: app.chooseGame(app.hockey ? 0 : 3)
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
                required property int modelData
                property var matchup: Data.games[modelData]
                property bool masked: app.hiddenGames.includes(modelData)
                width: parent.width
                height: parent.height / list.games.length
                objectName: "game" + modelData
                hint: (matchup.score ? "Feature " : "Preview ") + Data.teams[matchup.a][0] + " and " + Data.teams[matchup.b][0]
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
                            text: Data.teams[modelData][0]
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
