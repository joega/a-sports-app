import QtQuick

Item {
    id: wave
    property int step: app.compact ? 4 : width > 700 ? 7 : 5
    // The original hockey capture landed one animation tick earlier.
    property int tick: app.demoCapture ? (app.initialView === "hockey" ? 4 : 5) : 0
    readonly property bool decoded: app.sampleMode || app.liveMode
    readonly property bool presenting: visible && app.visibility !== Window.Hidden && app.visibility !== Window.Minimized
    readonly property var peaks: presenting && decoded && !app.dvr.saved ? app.session.player.peaks : []
    // Materialize the Qt sequence once per update, not once per bar.
    readonly property var values: Array.from(peaks)
    readonly property real scalePeaks: 0.94 / Math.max(0.01, Math.max.apply(null, values))
    readonly property real head: presenting ? app.session.player.progress : 0
    Timer {
        interval: 115
        running: !app.demoCapture && !wave.decoded && wave.presenting && app.session.playing && app.motion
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
        model: !wave.presenting || app.dvr.saved ? 0 : Math.max(0, Math.floor(wave.width / wave.step))
        Rectangle {
            required property int index
            property real sample: index + wave.tick
            x: index * wave.step
            width: wave.step * 0.50
            height: {
                if (wave.decoded) {
                    const peak = wave.values[Math.floor(index * wave.values.length / bars.count)] ?? 0;
                    return Math.max(2, wave.height * peak * wave.scalePeaks);
                }
                return wave.height * (0.19 + 0.22 * Math.abs(Math.sin(sample * 0.24)) + 0.56 * Math.pow(Math.sin(sample * 9.3 + Math.cos(sample * 2.51) * 8.4), 2));
            }
            anchors.verticalCenter: parent.verticalCenter
            color: x < wave.width * wave.head ? app.mint : wave.decoded ? app.accentFill(0x99, "#9983e3cc") : "#60bdc9d4"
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
