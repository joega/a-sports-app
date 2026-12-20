import QtQuick

Item {
    id: wave
    property int step: app.compact ? 4 : width > 700 ? 7 : 5
    property int tick: 0
    readonly property real head: 1 - app.delay / Math.min(app.elapsed, 1800)
    Timer {
        interval: 115
        running: wave.visible && app.playing && app.motion && app.visibility !== Window.Hidden && app.visibility !== Window.Minimized
        repeat: true
        onTriggered: wave.tick++
    }
    // A moving, deterministic sample history, with no audio input.
    Repeater {
        model: Math.max(0, Math.floor(wave.width / wave.step))
        Rectangle {
            required property int index
            property real sample: index + wave.tick
            x: index * wave.step
            width: wave.step * 0.50
            height: wave.height * (0.19 + 0.22 * Math.abs(Math.sin(sample * 0.24)) + 0.56 * Math.pow(Math.sin(sample * 9.3 + Math.cos(sample * 2.51) * 8.4), 2))
            anchors.verticalCenter: parent.verticalCenter
            color: x < wave.width * wave.head ? app.mint : "#60bdc9d4"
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
            app.seek(Math.round((1 - x / width) * Math.min(app.elapsed, 1800)));
        }
        onPressed: mouse => scrub(mouse.x)
        onPositionChanged: mouse => {
            if (pressed)
                scrub(mouse.x);
        }
    }
}
