import QtQuick

Rectangle {
    id: overlayLayer
    color: "#88061020"
    MouseArea {
        anchors.fill: parent
        onClicked: app.overlay = ""
    }
    Rectangle {
        x: 30
        y: 82
        width: 540
        height: body.height + 56
        radius: 24
        color: "#f613293e"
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
                    text: app.overlay
                    px: 32
                    bold: true
                }
                ActionKey {
                    glyph: "close"
                    hint: "Dismiss"
                    onClicked: app.overlay = ""
                }
            }
            Repeater {
                model: app.overlay === "Scenes" ? ["Fenway Park", "Hockey arena", "Boston radio"] : ["High contrast", "Motion"]
                ActionKey {
                    required property int index
                    required property string modelData
                    width: body.width
                    height: app.overlay === "Scenes" ? 98 : 66
                    hint: modelData
                    onClicked: {
                        if (app.overlay === "Scenes") {
                            if (index === 2)
                                app.navigate(3);
                            else
                                app.chooseGame(index === 0 ? 0 : 3);
                        } else if (index === 0)
                            app.highContrast = !app.highContrast;
                        else
                            app.motion = !app.motion;
                    }
                    Image {
                        visible: app.overlay === "Scenes"
                        x: 0
                        width: 134
                        height: 88
                        anchors.verticalCenter: parent.verticalCenter
                        source: "../assets/scenes/" + ["fenway", "arena", "boston"][index] + ".png"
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
            LabelText {
                text: "Offline preview  ·  Scores and audio are simulated."
                px: 20
                color: "#c4d5e2"
            }
        }
    }
}
