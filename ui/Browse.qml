import QtQuick

Item {
    id: browse
    LabelText {
        anchors.horizontalCenter: parent.horizontalCenter
        y: stage.pageHeader * 0.105
        px: 42
        bold: true
        shadow: true
        text: app.page === 1 ? "Scores" : app.page === 2 ? "Standings" : "Library"
    }
    LabelText {
        anchors.horizontalCenter: parent.horizontalCenter
        y: stage.pageHeader * 0.55
        px: 22
        shadow: true
        text: {
            if (app.page === 1)
                return app.sampleMode ? "Demo scores   ·   Select a matchup to preview" : "Select a live game or preview an upcoming matchup";
            if (app.page === 2)
                return "Sample season   ·   Teams you follow";
            return app.sampleMode ? "Local audio sample" : "Simulated recordings and clips   ·   This session";
        }
    }
    GameList {
        visible: app.page === 1
        allGames: true
        objectName: "browsePanel"
        width: parent.width
        y: stage.pageHeader
        height: parent.height - y
    }
    GlassCard {
        id: standings
        visible: app.page === 2
        objectName: "browsePanel"
        width: parent.width
        y: stage.pageHeader
        height: parent.height - y
        property bool baseball: !app.session.hockey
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
                model: app.session.catalog.standings[standings.baseball ? "MLB" : "NHL"]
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
                        text: app.session.catalog.teams[modelData].name
                        bold: true
                    }
                    LabelText {
                        x: parent.width * 0.65
                        height: parent.height
                        text: app.session.catalog.teams[modelData].wins
                    }
                    LabelText {
                        x: parent.width * 0.81
                        height: parent.height
                        text: app.session.catalog.teams[modelData].losses
                    }
                }
            }
        }
    }
    GlassCard {
        visible: app.page === 4
        objectName: "browsePanel"
        width: parent.width
        y: stage.pageHeader
        height: parent.height - y
        Column {
            anchors.centerIn: parent
            spacing: 25
            visible: !app.session.player.library.length
            LabelText {
                text: app.sampleMode ? "Recording is unavailable in sample mode" : app.session.player.recordStart >= 0 ? "Recording " + app.session.catalog.stations[app.session.player.recordStation].name : "No saved audio yet"
                px: 32
                bold: true
                anchors.horizontalCenter: parent.horizontalCenter
            }
            ActionKey {
                text: app.session.player.recordStart >= 0 ? "Stop recording" : "Open Radio"
                framed: true
                anchors.horizontalCenter: parent.horizontalCenter
                onClicked: app.session.player.recordStart >= 0 ? app.session.player.record(app.session.stationId) : app.navigate(3)
            }
        }
        ListView {
            anchors.fill: parent
            anchors.margins: 26
            clip: true
            model: app.session.player.library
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
                    text: app.session.catalog.stations[modelData.station].name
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
                    onClicked: app.session.player.removeEntry(index)
                }
            }
        }
    }
}
