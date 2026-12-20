import QtQuick
import "Fixtures.js" as Data

Item {
    id: browse
    LabelText {
        anchors.horizontalCenter: parent.horizontalCenter
        y: stage.height * 0.097
        px: 50
        bold: true
        shadow: true
        text: app.page === 1 ? "Scores" : app.page === 2 ? "Standings" : "Library"
    }
    LabelText {
        anchors.horizontalCenter: parent.horizontalCenter
        y: stage.height * 0.097 + 72
        px: 24
        shadow: true
        text: app.page === 1 ? "Select a live game or preview an upcoming matchup" : app.page === 2 ? "Sample season   ·   Teams you follow" : "Simulated recordings and clips   ·   This session"
    }
    GameList {
        visible: app.page === 1
        allGames: true
        x: 48
        width: parent.width - 96
        y: stage.height * 0.25
        height: stage.height * 0.47
    }
    GlassCard {
        id: standings
        visible: app.page === 2
        x: 48
        width: parent.width - 96
        y: stage.height * 0.25
        height: stage.height * 0.47
        property bool baseball: !app.hockey
        Row {
            x: 28
            y: 14
            spacing: 15
            ActionKey {
                text: "MLB"
                framed: true
                ink: standings.baseball ? app.mint : "white"
                onClicked: standings.baseball = true
            }
            ActionKey {
                text: "NHL"
                framed: true
                ink: !standings.baseball ? app.mint : "white"
                onClicked: standings.baseball = false
            }
        }
        LabelText {
            x: parent.width * 0.65
            y: 25
            text: "Wins"
            bold: true
        }
        LabelText {
            x: parent.width * 0.81
            y: 25
            text: "Losses"
            bold: true
        }
        Column {
            x: 0
            width: parent.width
            y: 76
            height: parent.height - 96
            Repeater {
                model: standings.baseball ? ["lad", "bos", "nyy", "sd", "chc", "stl"] : ["bru", "tor"]
                Item {
                    required property string modelData
                    required property int index
                    width: parent.width
                    height: parent.height / 6
                    Rectangle {
                        x: 30
                        width: parent.width - 60
                        height: 1
                        color: "#50ffffff"
                    }
                    LabelText {
                        x: 46
                        height: parent.height
                        text: index + 1
                    }
                    Image {
                        x: 100
                        width: 54
                        height: 54
                        anchors.verticalCenter: parent.verticalCenter
                        source: "image://badges/" + modelData
                        mipmap: true
                        sourceSize: Qt.size(Math.ceil(width * stage.unit), Math.ceil(width * stage.unit))
                    }
                    LabelText {
                        x: 186
                        height: parent.height
                        text: Data.teams[modelData][0]
                        bold: true
                    }
                    LabelText {
                        x: parent.width * 0.65
                        height: parent.height
                        text: Data.teams[modelData][2]
                    }
                    LabelText {
                        x: parent.width * 0.81
                        height: parent.height
                        text: Data.teams[modelData][3]
                    }
                }
            }
        }
    }
    GlassCard {
        visible: app.page === 4
        x: 48
        width: parent.width - 96
        y: stage.height * 0.25
        height: stage.height * 0.47
        Column {
            anchors.centerIn: parent
            spacing: 25
            visible: !app.library.length
            LabelText {
                text: app.recordStart >= 0 ? "Recording " + Data.stations[app.recordStation].name : "No saved audio yet"
                px: 32
                bold: true
                anchors.horizontalCenter: parent.horizontalCenter
            }
            ActionKey {
                text: app.recordStart >= 0 ? "Stop recording" : "Open Radio"
                framed: true
                anchors.horizontalCenter: parent.horizontalCenter
                onClicked: app.recordStart >= 0 ? app.record() : app.navigate(3)
            }
        }
        ListView {
            anchors.fill: parent
            anchors.margins: 26
            clip: true
            model: app.library
            delegate: Item {
                required property var modelData
                required property int index
                width: ListView.view.width
                height: 86
                Artwork {
                    stationId: modelData.station
                    width: 68
                    height: 68
                    anchors.verticalCenter: parent.verticalCenter
                }
                LabelText {
                    x: 100
                    height: parent.height
                    text: Data.stations[modelData.station].name
                    bold: true
                }
                LabelText {
                    x: parent.width * 0.5
                    height: parent.height
                    text: modelData.kind + "   ·   " + app.clock(modelData.length)
                }
                ActionKey {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Remove"
                    onClicked: app.library = app.library.filter((_, n) => n !== index)
                }
            }
        }
    }
}
