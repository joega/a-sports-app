import QtQuick

Item {
    id: wave
    property int step: app.compact ? 4 : width > 700 ? 7 : 5
    // The original hockey capture landed one animation tick earlier.
    property int tick: app.demoCapture ? (app.initialView === "hockey" ? 4 : 5) : 0
    readonly property bool decoded: app.sampleMode || app.liveMode
    readonly property var peaks: decoded ? app.session.player.peaks : []
    readonly property real scalePeaks: 0.94 / Math.max(0.01, Math.max.apply(null, Array.from(peaks)))
    readonly property real head: app.session.player.progress
    Timer {
        interval: 115
        running: !app.demoCapture && !wave.decoded && wave.visible && app.session.playing && app.motion && app.visibility !== Window.Hidden && app.visibility !== Window.Minimized
        repeat: true
        onTriggered: wave.tick++
    }
    Rectangle {
        visible: app.dvr.saved
        width: parent.width
        height: 5
        radius: 3
        anchors.verticalCenter: parent.verticalCenter
        color: "#55ffffff"
        Rectangle {
            width: parent.width * wave.head
            height: parent.height
            color: app.mint
            radius: 3
        }
    }
    // Demo bars scroll. Sample and radio bars follow decoded audio.
    Repeater {
        id: bars
        model: app.dvr.saved ? 0 : Math.max(0, Math.floor(wave.width / wave.step))
        Rectangle {
            required property int index
            property real sample: index + wave.tick
            x: index * wave.step
            width: wave.step * 0.50
            height: {
                if (wave.decoded) {
                    const peak = wave.peaks[Math.floor(index * wave.peaks.length / bars.count)] ?? 0;
                    return Math.max(2, wave.height * peak * wave.scalePeaks);
                }
                return wave.height * (0.19 + 0.22 * Math.abs(Math.sin(sample * 0.24)) + 0.56 * Math.pow(Math.sin(sample * 9.3 + Math.cos(sample * 2.51) * 8.4), 2));
            }
            anchors.verticalCenter: parent.verticalCenter
            color: x < wave.width * wave.head ? app.mint : wave.decoded ? "#9983e3cc" : "#60bdc9d4"
            radius: width / 2
            antialiasing: true
        }
    }
    Rectangle {
        x: parent.width * wave.head - 1.5
        width: app.compact ? 1.5 : 3
        height: parent.height
        radius: 1
        color: "white"
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        function scrub(x) {
            app.session.player.scrub(x / width);
        }
        onPressed: mouse => scrub(mouse.x)
        onPositionChanged: mouse => {
            if (pressed)
                scrub(mouse.x);
        }
    }
}
