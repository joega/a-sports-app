import QtQuick

Item {
    id: wave
    property int step: app.compact ? 4 : width > 700 ? 7 : 5
    // The original hockey capture landed one animation tick earlier.
    property int tick: app.demoCapture ? (app.initialView === "hockey" ? 4 : 5) : 0
    readonly property bool decoded: app.sampleMode || app.liveMode
    readonly property bool presenting: visible && app.visibility !== Window.Hidden && app.visibility !== Window.Minimized
        && (!app.liveMode || app.audioService?.presenting !== false)
    // The live buffer continues to grow while paused. Sample that background
    // movement once per second, but reflect seeks and resume immediately.
    readonly property bool paused: app.liveMode && presenting && !app.dvr.saved
        && app.session.player.state === "paused"
    readonly property int pausedPosition: paused ? app.session.player.positionMs : -1
    property var frozen: null
    function samplePause() {
        frozen = paused ? {levels: Array.from(app.session.player.peaks), cursor: app.session.player.progress} : null;
    }
    onPausedPositionChanged: samplePause()
    Timer {
        interval: 1000
        running: wave.paused
        repeat: true
        onTriggered: wave.samplePause()
    }
    // Materialize the Qt sequence once per update, not once per bar.
    readonly property var peaks: paused && frozen ? frozen.levels
        : presenting && decoded && !app.dvr.saved ? app.session.player.peaks : []
    readonly property var values: Array.from(peaks)
    readonly property real scalePeaks: 0.94 / Math.max(0.01, Math.max.apply(null, values))
    readonly property real head: paused && frozen ? frozen.cursor : presenting ? app.session.player.progress : 0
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
    // Paint the live peaks as one strip instead of
    // resizing and repositioning every bar on each audio update.
    Canvas {
        anchors.fill: parent
        visible: app.liveMode && wave.presenting && !app.dvr.saved
        readonly property var levels: wave.values
        readonly property real cursor: wave.head
        readonly property color played: app.mint
        readonly property color buffered: app.accentFill(0x99, "#9983e3cc")
        readonly property int spacing: wave.step
        onVisibleChanged: if (visible) requestPaint()
        onLevelsChanged: if (visible) requestPaint()
        onCursorChanged: if (visible) requestPaint()
        onPlayedChanged: if (visible) requestPaint()
        onBufferedChanged: if (visible) requestPaint()
        onSpacingChanged: if (visible) requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            // Read QML properties once before drawing the strip. A single
            // complex path is more expensive on Qt's software renderer.
            const stride = spacing, data = levels, scale = height * wave.scalePeaks;
            const count = Math.floor(width / stride);
            const bar = stride / 2, middle = height / 2;
            const boundary = width * cursor;
            for (let i = 0; i < count; ++i) {
                const x = i * stride;
                const peak = data[Math.floor(i * data.length / count)] ?? 0;
                const h = Math.max(2, peak * scale);
                const radius = Math.min(bar, h) / 2;
                if (!i || (x >= boundary && x - stride < boundary))
                    ctx.fillStyle = x < boundary ? played : buffered;
                ctx.beginPath();
                ctx.roundedRect(x, middle - h / 2, bar, h, radius, radius);
                ctx.fill();
            }
        }
    }
    // Keep demo animation and the fixed local sample on their original path.
    Repeater {
        id: bars
        model: app.liveMode || !wave.presenting || app.dvr.saved ? 0 : Math.max(0, Math.floor(wave.width / wave.step))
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
