import QtQuick

Rectangle {
    id: overlayLayer
    readonly property bool pairing: app.liveMode && app.overlay === "Pairing"
    color: app.dialogShade
    MouseArea {
        anchors.fill: parent
        onClicked: app.overlay = ""
    }
    Rectangle {
        x: overlayLayer.pairing ? (parent.width - width) / 2 : stage.gutter
        y: overlayLayer.pairing ? (parent.height - height) / 2 : 82
        width: overlayLayer.pairing ? 740 : 540
        height: body.height + 56
        radius: 24
        color: app.dialogSurface
        border.color: "#65ffffff"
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
                LabelText {
                    width: body.width - 50
                    height: 48
                    text: overlayLayer.pairing ? "Game radio settings" : app.overlay
                    px: 31
                    bold: true
                }
                ActionKey {
                    glyph: "close"
                    framed: true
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
                model: overlayLayer.pairing || app.overlay === "Upcoming" ? [] : app.overlay === "Scenes" ? ["Fenway Park", "Hockey arena", "Boston radio"] : app.liveMode ? ["High contrast", "Motion", "Spoiler mode for all games"] : ["High contrast", "Motion"]
                ActionKey {
                    required property int index
                    required property string modelData
                    width: body.width
                    height: app.overlay === "Scenes" ? 98 : 66
                    objectName: app.overlay === "Settings" && index === 2 ? "spoilerMode" : "option" + index
                    hint: modelData
                    onClicked: {
                        if (app.overlay === "Scenes") {
                            if (index === 2)
                                app.navigate(3);
                            else
                                app.chooseGame(index === 0 ? app.session.catalog.baseball : app.session.catalog.hockey);
                        } else if (index === 0)
                            app.session.toggleContrast();
                        else if (index === 1)
                            app.session.toggleMotion();
                        else
                            app.session.radio.toggleSpoilerMode();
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
                        text: (index === 0 ? app.highContrast : index === 1 || !app.liveMode ? app.motion : app.session.radio.spoilerMode) ? "On" : "Off"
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
            ActionKey {
                visible: app.liveMode && app.overlay === "Settings"
                objectName: "dailySettings"
                width: body.width
                height: 60
                framed: true
                text: "Desktop and alerts  ›"
                onClicked: app.overlay = "Daily"
            }
            ActionKey {
                visible: app.liveMode && !!app.migration && app.overlay === "Settings"
                objectName: "importData"
                width: body.width
                height: 60
                framed: true
                text: "Import from Sportray and Yakker  ›"
                onClicked: app.overlay = "Import"
            }
            ActionKey {
                visible: app.liveMode && app.overlay === "Settings"
                objectName: "openShortcuts"
                width: body.width
                height: 60
                framed: true
                text: "Keyboard shortcuts   ·   F1"
                onClicked: app.overlay = "Shortcuts"
            }
            ActionKey {
                visible: app.liveMode && !!app.desktopService && app.overlay === "Settings"
                objectName: "openDiagnostics"
                width: body.width
                height: 60
                framed: true
                text: "Diagnostics  ›"
                onClicked: app.overlay = "Diagnostics"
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
