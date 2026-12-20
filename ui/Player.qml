import QtQuick
import QtQuick.Controls.Basic
import "Fixtures.js" as Data

GlassCard {
    id: player
    required property string mode
    readonly property bool small: mode === "compact"
    readonly property bool strip: mode === "strip"
    readonly property bool full: mode === "full"
    readonly property int center: full ? height * 0.74 : small ? height * 0.785 : height / 2
    readonly property int playSize: small ? 46 : full ? 80 : 68
    readonly property int labelSize: small ? 17 : 22
    tint: app.highContrast ? "#f5102030" : app.scene === "arena" ? "#be103859" : "#bf132d40"
    Row {
        id: identity
        visible: !player.full
        x: player.small ? 16 : 26
        y: player.small ? 6 : (parent.height - height) / 2
        spacing: player.small ? 12 : 18
        Artwork {
            width: player.small ? 41 : 73
            height: width
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            LabelText {
                text: app.station.name
                bold: true
                px: player.small ? 21 : 24
                width: player.small ? 250 : Math.min(222, player.width * 0.344 - 234)
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 17
            }
            LabelText {
                visible: player.strip
                text: app.station.call + "  ·  " + app.station.city.split(",")[0]
                px: 20
                width: player.small ? 250 : Math.min(222, player.width * 0.344 - 234)
                color: "#ccdeee"
            }
        }
        MouseArea {
            parent: identity.parent
            x: identity.x
            y: identity.y
            width: identity.width
            height: identity.height
            visible: identity.visible
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                app.navigate(3);
                if (app.compact)
                    app.switchSize();
            }
        }
    }
    Waveform {
        id: wave
        x: player.small ? 16 : player.strip ? parent.width * 0.465 : 34
        y: player.small ? parent.height * 0.365 : player.strip ? (parent.height - height) / 2 : 22
        width: player.strip ? parent.width * 0.245 : parent.width - 2 * x
        height: player.small ? 26 : player.strip ? 64 : parent.height * 0.29
    }
    LabelText {
        visible: player.full
        text: app.clock(Math.min(app.elapsed, 1800)) + " buffered"
        x: 34
        y: wave.y + wave.height + 4
        px: 20
    }
    ActionKey {
        id: live
        hint: "Return to live"
        objectName: "liveButton"
        text: app.delay > 0 ? "−" + app.clock(app.delay) : app.playing ? "●  LIVE" : "Paused"
        ink: app.mint
        px: player.labelSize
        height: player.small ? 36 : 44
        x: player.strip ? parent.width * 0.754 - width / 2 : parent.width - width - (player.small ? 13 : 27)
        y: player.small ? 9 : player.full ? wave.y + wave.height - 6 : (parent.height - height) / 2
        onClicked: {
            app.playing = true;
            app.seek(0);
        }
    }
    Row {
        id: transport
        x: player.strip ? parent.width * 0.344 - width / 2 : (parent.width - width) / 2
        y: player.center - height / 2
        spacing: player.small ? 14 : player.full ? 31 : 18
        ActionKey {
            visible: player.full
            anchors.verticalCenter: parent.verticalCenter
            glyph: "prev"
            iconSize: 36
            hint: "Previous station"
            onClicked: app.tune(app.stationId - 1)
        }
        ActionKey {
            anchors.verticalCenter: parent.verticalCenter
            objectName: "rewind"
            glyph: "back"
            iconSize: player.small ? 26 : player.full ? 44 : 36
            width: iconSize + 8
            height: width
            hint: "Back 30 seconds"
            onClicked: app.seek(app.delay + 30)
        }
        ActionKey {
            width: player.playSize
            height: width
            fill: app.mint
            round: true
            ink: "#0c2433"
            iconSize: width * 0.5
            glyph: app.playing ? "pause" : "play"
            objectName: "play"
            hint: app.playing ? "Pause" : "Play"
            onClicked: app.playing = !app.playing
        }
        ActionKey {
            anchors.verticalCenter: parent.verticalCenter
            glyph: "forward"
            iconSize: player.small ? 26 : player.full ? 44 : 36
            width: iconSize + 8
            height: width
            hint: "Forward 30 seconds"
            onClicked: app.seek(app.delay - 30)
        }
        ActionKey {
            visible: player.full
            anchors.verticalCenter: parent.verticalCenter
            glyph: "next"
            iconSize: 36
            hint: "Next station"
            onClicked: app.tune(app.stationId + 1)
        }
    }
    Row {
        x: player.strip ? parent.width * 0.812 : player.small ? 10 : 28
        y: player.center - height / 2
        spacing: player.small ? 0 : 12
        ActionKey {
            glyph: app.volume > 0 ? "volume" : "mute"
            iconSize: player.small ? 22 : 30
            width: player.small ? 38 : 46
            height: width
            hint: app.volume > 0 ? "Mute" : "Unmute"
            onClicked: {
                if (app.volume > 0) {
                    app.lastVolume = app.volume;
                    app.volume = 0;
                } else
                    app.volume = app.lastVolume;
            }
        }
        Slider {
            id: volume
            Accessible.name: "Volume"
            anchors.verticalCenter: parent.verticalCenter
            width: player.small ? 80 : player.strip ? player.width * 0.087 : 220
            height: player.small ? 32 : 44
            padding: 0
            value: app.volume
            onMoved: app.volume = value
            background: Rectangle {
                y: (parent.height - height) / 2
                height: player.small ? 3 : 5
                radius: 3
                width: parent.width
                color: "#55ffffff"
                Rectangle {
                    height: parent.height
                    radius: 3
                    width: volume.visualPosition * parent.width
                    color: "white"
                }
            }
            handle: Rectangle {
                x: volume.visualPosition * (volume.width - width)
                y: (parent.height - height) / 2
                width: player.small ? 12 : 19
                height: width
                radius: width / 2
                color: volume.activeFocus ? app.mint : "white"
            }
        }
    }
    ActionKey {
        visible: player.strip
        glyph: "expand"
        iconSize: 28
        anchors.right: parent.right
        anchors.rightMargin: 21
        anchors.verticalCenter: parent.verticalCenter
        hint: "Open radio"
        onClicked: app.navigate(3)
    }
    Row {
        visible: !player.strip
        anchors.right: parent.right
        anchors.rightMargin: player.small ? 14 : 31
        y: player.center - height / 2
        spacing: 19
        ActionKey {
            visible: player.full
            framed: true
            glyph: "clip"
            text: "Clip"
            onClicked: app.saveEntry(app.stationId, "Clip", 30)
        }
        ActionKey {
            framed: true
            dot: true
            objectName: "record"
            px: player.small ? 16 : 23
            height: player.small ? 36 : 49
            text: app.recordStart >= 0 ? "Stop" : player.small ? "Rec" : "Record"
            onClicked: app.record()
        }
    }
}
