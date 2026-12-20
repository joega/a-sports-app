import QtQuick
import QtQuick.Controls.Basic

GlassCard {
    id: player
    required property string mode
    readonly property var source: app.session.player
    readonly property bool sample: app.sampleMode
    readonly property bool failed: sample && source.error !== ""
    readonly property string elapsedLabel: sample ? app.clock(Math.floor(source.positionMs / 1000)) : ""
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
            sample: player.sample
            width: player.small ? 41 : 73
            height: width
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            LabelText {
                text: player.sample ? (player.source.silent ? "Silent sample" : "Ballpark") : app.session.station.name
                bold: true
                px: player.small ? 21 : 24
                width: player.small ? 250 : Math.min(222, player.width * 0.344 - 234)
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 17
            }
            LabelText {
                visible: player.strip
                objectName: player.sample && player.strip ? "samplePosition" : ""
                text: player.sample ? "Local audio   ·   " + player.elapsedLabel : app.session.station.call + "  ·  " + app.session.station.city.split(",")[0]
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
        objectName: "waveform"
        visible: app.session.ready
        x: player.small ? 16 : player.strip ? parent.width * 0.465 : 34
        y: player.small ? parent.height * 0.365 : player.strip ? (parent.height - height) / 2 : 22
        width: player.strip ? parent.width * 0.245 : parent.width - 2 * x
        height: player.small ? 26 : player.strip ? 64 : parent.height * 0.29
    }
    LabelText {
        objectName: "audioError"
        visible: player.sample && !app.session.ready
        text: player.failed ? player.source.error : "Connecting to audio helper…"
        x: wave.x
        width: wave.width
        y: wave.y + (wave.height - height) / 2
        px: player.small ? 15 : 20
        maximumLineCount: 2
        wrapMode: Text.Wrap
        horizontalAlignment: Text.AlignHCenter
        color: player.failed ? "#ffd0c9" : "white"
    }
    LabelText {
        objectName: player.sample && !player.strip ? "samplePosition" : ""
        visible: !player.strip && player.sample && app.session.ready
        text: player.sample && player.full ? player.elapsedLabel + "  /  " + app.clock(Math.floor(player.source.durationMs / 1000)) : player.elapsedLabel
        x: player.small ? parent.width - width - 20 : 34
        y: player.small ? 14 : wave.y + wave.height + 4
        px: player.small ? 17 : 20
    }
    LabelText {
        visible: player.full && !player.sample
        text: player.sample ? "" : app.clock(player.source.buffered) + " buffered"
        x: 34
        y: wave.y + wave.height + 4
        px: 20
    }
    ActionKey {
        id: live
        visible: !player.sample || player.failed || (player.strip && app.session.ready)
        hint: player.sample ? (player.failed ? "Retry audio helper" : "Stop sample") : "Return to live"
        objectName: player.sample ? (player.failed ? "retryAudio" : player.strip ? "stop" : "") : "liveButton"
        text: player.sample ? (player.failed ? "Retry" : "Stop") : app.session.delay > 0 ? "−" + app.clock(app.session.delay) : app.session.playing ? "●  LIVE" : "Paused"
        ink: app.mint
        px: player.labelSize
        height: player.small ? 36 : 44
        x: player.strip ? parent.width * 0.754 - width / 2 : parent.width - width - (player.small ? 13 : 27)
        y: player.small ? 9 : player.full ? wave.y + wave.height - 6 : (parent.height - height) / 2
        onClicked: {
            if (!player.sample)
                player.source.goLive();
            else if (player.failed)
                player.source.retry();
            else
                player.source.stop();
        }
    }
    Row {
        id: transport
        enabled: app.session.ready
        opacity: enabled ? 1 : 0.50
        x: player.strip ? parent.width * 0.344 - width / 2 : (parent.width - width) / 2
        y: player.center - height / 2
        spacing: player.small ? 14 : player.full ? 31 : 18
        ActionKey {
            visible: player.full && !player.sample
            anchors.verticalCenter: parent.verticalCenter
            glyph: "prev"
            iconSize: 36
            hint: "Previous station"
            onClicked: app.session.stepStation(-1)
        }
        ActionKey {
            anchors.verticalCenter: parent.verticalCenter
            objectName: "rewind"
            glyph: "back"
            iconSize: player.small ? 26 : player.full ? 44 : 36
            width: iconSize + 8
            height: width
            hint: "Back 30 seconds"
            onClicked: app.session.player.skip(-30)
        }
        ActionKey {
            width: player.playSize
            height: width
            fill: app.mint
            round: true
            ink: "#0c2433"
            iconSize: width * 0.5
            glyph: app.session.playing ? "pause" : "play"
            objectName: "play"
            hint: app.session.playing ? "Pause" : "Play"
            onClicked: app.session.player.togglePlayback()
        }
        ActionKey {
            anchors.verticalCenter: parent.verticalCenter
            objectName: "forward"
            glyph: "forward"
            iconSize: player.small ? 26 : player.full ? 44 : 36
            width: iconSize + 8
            height: width
            hint: "Forward 30 seconds"
            onClicked: app.session.player.skip(30)
        }
        ActionKey {
            visible: player.full && !player.sample
            anchors.verticalCenter: parent.verticalCenter
            glyph: "next"
            iconSize: 36
            hint: "Next station"
            onClicked: app.session.stepStation(1)
        }
    }
    Row {
        enabled: app.session.ready
        opacity: enabled ? 1 : 0.50
        x: player.strip ? parent.width * 0.812 : player.small ? 10 : 28
        y: player.center - height / 2
        spacing: player.small ? 0 : 12
        ActionKey {
            objectName: "mute"
            glyph: app.session.volume > 0 ? "volume" : "mute"
            iconSize: player.small ? 22 : 30
            width: player.small ? 38 : 46
            height: width
            hint: app.session.volume > 0 ? "Mute" : "Unmute"
            onClicked: app.session.toggleMute()
        }
        Slider {
            id: volume
            objectName: "volume"
            Accessible.name: "Volume"
            anchors.verticalCenter: parent.verticalCenter
            width: player.small ? 80 : player.strip ? player.width * 0.087 : 220
            height: player.small ? 32 : 44
            padding: 0
            value: app.session.volume
            onMoved: app.session.setVolume(value)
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
            visible: player.full && !player.sample
            framed: true
            glyph: "clip"
            text: "Clip"
            onClicked: app.session.player.saveEntry(app.session.stationId, "Clip", 30)
        }
        ActionKey {
            visible: !player.sample
            framed: true
            dot: true
            objectName: "record"
            px: player.small ? 16 : 23
            height: player.small ? 36 : 49
            text: app.session.player.recordStart >= 0 ? "Stop" : player.small ? "Rec" : "Record"
            onClicked: app.session.player.record(app.session.stationId)
        }
        ActionKey {
            visible: player.sample && app.session.ready
            objectName: player.sample && !player.strip ? "stop" : ""
            text: "Stop"
            framed: true
            px: player.small ? 16 : 23
            height: player.small ? 36 : 49
            onClicked: player.source.stop()
        }
    }
}
