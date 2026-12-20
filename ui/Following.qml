import QtQuick

Item {
    id: following
    readonly property real h: stage.height
    readonly property real hero: h * 0.382 - 82
    Item {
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
                visible: !!app.session.game.score
                anchors.verticalCenter: parent.verticalCenter
            }
            LabelText {
                text: app.sampleMode ? "DEMO" : app.session.game.score ? "LIVE" : "UPCOMING"
                bold: true
                color: app.mint
                shadow: true
                px: 24
            }
            LabelText {
                text: "·   " + (app.session.game.detail || app.session.game.time)
                px: 24
                shadow: true
            }
        }
        Repeater {
            model: [app.session.game.a, app.session.game.b]
            Item {
                required property int index
                required property string modelData
                width: Math.min(parent.width * 0.31, 480)
                height: parent.height
                x: parent.width / 2 + (index ? 1 : -1) * Math.min(parent.width * 0.255, 390) - width / 2
                Image {
                    height: Math.min(220, parent.height * 0.455)
                    width: height
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.height * 0.61 - height
                    source: "image://badges/" + modelData
                    mipmap: true
                    sourceSize: Qt.size(Math.ceil(width * stage.unit), Math.ceil(width * stage.unit))
                }
                LabelText {
                    y: parent.height * 0.61
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    px: 31
                    bold: true
                    shadow: true
                    text: app.session.catalog.teams[modelData].name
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
            text: app.session.game.venue
            px: 22
            shadow: true
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 18
            y: parent.height * 0.755
            ActionKey {
                visible: !!app.session.game.score
                framed: true
                glyph: app.session.hiddenScore ? "eye" : "hide"
                objectName: "hideScore"
                text: app.session.hiddenScore ? "Show score" : "Hide score"
                onClicked: app.session.toggleScore()
            }
            ActionKey {
                visible: !app.sampleMode
                dot: true
                framed: true
                text: app.session.player.recordStart < 0 ? "Record" : "Stop  " + app.clock(app.session.player.elapsed - app.session.player.recordStart)
                onClicked: app.session.player.record(app.session.stationId)
                hint: "Simulate recording " + app.session.station.name
            }
        }
    }
    GameList {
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
        Row {
            x: 20
            y: parent.height * 0.407
            width: parent.width - 40
            height: parent.height * 0.56
            Repeater {
                model: app.session.featuredStations
                ActionKey {
                    required property int index
                    required property string modelData
                    property var info: app.session.catalog.stations[modelData]
                    width: parent.width / 4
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
                visible: !app.session.favorites.length
                text: "Choose stations"
                glyph: "heart"
                onClicked: app.navigate(3)
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }
}
