import QtQuick

Rectangle {
    id: overlayLayer
    readonly property bool pairing: app.liveMode && app.overlay === "Pairing"
    color: app.dialogShade
    MouseArea {
        anchors.fill: parent
        onClicked: app.overlay = ""
    }
    ControlSurface {
        x: overlayLayer.pairing ? (parent.width - width) / 2 : stage.gutter
        y: overlayLayer.pairing ? (parent.height - height) / 2 : 82
        width: overlayLayer.pairing ? 740 : 540
        height: body.height + 56
        scale: Math.min(1, (parent.height - 24) / height)
        radius: app.design.dialogRadius
        color: app.dialogSurface
        border.color: app.design.stroke
        MouseArea {
            anchors.fill: parent
        }
        Column {
            id: body
            x: 28
            y: 28
            width: parent.width - 56
            spacing: 16
            Row {
                ActionKey {
                    id: back
                    visible: overlayLayer.pairing && !!app.gameBack
                    objectName: "pairingBack"
                    width: 48
                    glyph: "left"
                    hint: qsTr("Back")
                    onClicked: app.backFromPanel()
                }
                LabelText {
                    width: body.width - 50 - (back.visible ? back.width : 0)
                    height: 48
                    text: overlayLayer.pairing ? "Game radio settings" : app.overlay
                    px: app.design.title
                    bold: true
                }
                ActionKey {
                    glyph: "close"
                    width: 48
                    iconSize: 22
                    fill: app.design.surface
                    hint: "Dismiss"
                    onClicked: app.overlay = ""
                }
            }
            Rectangle {
                width: body.width
                height: 1
                color: app.divider
            }
            Loader {
                width: body.width
                visible: active
                active: overlayLayer.pairing
                source: "Pairing.qml"
            }
            Column {
                visible: app.overlay === "Upcoming"
                readonly property var fixture: app.liveMode ? app.session.game : app.session.catalog.games[app.previewId]
                spacing: 16
                Repeater {
                    model: app.liveMode ? [] : [parent.fixture.a, parent.fixture.b]
                    Row {
                        required property string modelData
                        spacing: 16
                        Image {
                            width: 56
                            height: width
                            source: "image://badges/" + modelData
                            sourceSize: Qt.size(64, 64)
                        }
                        LabelText {
                            text: app.session.catalog.teams[modelData].name
                            height: 56
                            px: 27
                            bold: true
                        }
                    }
                }
                LabelText {
                    text: parent.fixture.league + "   ·   " + parent.fixture.time
                    color: app.mint
                }
                LabelText {
                    text: parent.fixture.venue
                    px: 22
                }
            }
            Repeater {
                model: overlayLayer.pairing || app.overlay === "Upcoming" ? [] : app.overlay === "Scenes" ? ["Fenway Park", "Hockey arena", "Boston radio"] : ["High contrast", "Motion"]
                ActionKey {
                    required property int index
                    required property string modelData
                    width: body.width
                    height: app.overlay === "Scenes" ? 98 : 66
                    objectName: "option" + index
                    hint: modelData
                    onClicked: {
                        if (app.overlay === "Scenes") {
                            if (index === 2)
                                app.navigate(3);
                            else
                                app.chooseGame(index === 0 ? app.session.catalog.baseball : app.session.catalog.hockey);
                        } else if (index === 0)
                            app.session.toggleContrast();
                        else
                            app.session.toggleMotion();
                    }
                    Image {
                        visible: app.overlay === "Scenes"
                        x: 0
                        width: 134
                        height: 88
                        anchors.verticalCenter: parent.verticalCenter
                        source: visible ? "../assets/scenes/" + ["fenway", "arena", "boston"][index] : ""
                        fillMode: Image.PreserveAspectCrop
                        clip: true
                    }
                    LabelText {
                        x: app.overlay === "Scenes" ? 160 : 4
                        text: modelData
                        height: parent.height
                        px: 25
                    }
                    LabelText {
                        visible: app.overlay === "Settings"
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        height: parent.height
                        text: (index === 0 ? app.highContrast : app.motion) ? "On" : "Off"
                        color: app.mint
                    }
                }
            }
            ActionKey {
                visible: app.overlay === "Settings"
                objectName: "backgroundSettings"
                width: body.width
                height: 60
                framed: true
                hint: "Background · " + app.session.treatmentLabel
                onClicked: app.overlay = "Background"
                LabelText {
                    x: 14
                    height: parent.height
                    text: "Background"
                }
                LabelText {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    height: parent.height
                    color: app.mint
                    text: app.session.treatmentLabel + "  ›"
                }
            }
            LabelText {
                visible: !overlayLayer.pairing
                text: app.liveMode ? "Live scores  ·  Radio" : app.sampleMode ? "Local audio  ·  Scores and stations are examples." : "Offline preview  ·  Scores and audio are simulated."
                px: 20
                color: "#c4d5e2"
            }
        }
    }
}
