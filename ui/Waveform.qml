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
    // Yakker's timeline previews locally. Keep the real playhead in place
    // until release so a long drag never churns the decoder or output.
    readonly property var audioSource: app.session.player
    readonly property bool file: app.sampleMode || app.dvr.saved
    readonly property string sourceId: app.dvr.saved ? "file:" + app.dvr.savedId : app.session.stationId
    readonly property bool seekable: presenting && width > 0 && app.session.ready
        && (!app.liveMode || audioSource.canSeek)
    readonly property bool previewing: seekable && (pointer.pressed ? pointer.validDrag : pointer.containsMouse)
    readonly property real fraction: Math.max(0, Math.min(1, pointer.mouseX / Math.max(1, width)))
    function timeAt(f) {
        const duration = decoded ? audioSource.durationMs : audioSource.buffered * 1000;
        const target = Math.round(f * duration);
        if (file)
            return app.clock(Math.floor(target / 1000)) + " / " + app.clock(Math.floor(duration / 1000));
        const behind = Math.max(0, duration - target - (app.liveMode ? app.outputs.delayMs : 0));
        return behind < 1000 ? qsTr("Live") : qsTr("−%1").arg(app.clock(Math.floor(behind / 1000)));
    }
    onSourceIdChanged: pointer.validDrag = false
    onSeekableChanged: if (!seekable) pointer.validDrag = false
    z: previewing ? 1 : 0
    activeFocusOnTab: true
    Accessible.role: Accessible.Slider
    Accessible.name: file ? qsTr("Playback position") : qsTr("Live replay position")
    Accessible.description: seekable ? timeAt(head) : ""
    Accessible.onIncreaseAction: if (seekable) audioSource.skip(30)
    Accessible.onDecreaseAction: if (seekable) audioSource.skip(-30)
    function handlesKey(event) {
        return seekable && event.modifiers === Qt.NoModifier
            && [Qt.Key_Left, Qt.Key_Right, Qt.Key_PageUp, Qt.Key_PageDown, Qt.Key_Home, Qt.Key_End].includes(event.key);
    }
    Keys.onShortcutOverride: event => { if (handlesKey(event)) event.accepted = true; }
    Keys.onPressed: event => {
        if (!handlesKey(event))
            return;
        event.accepted = true;
        switch (event.key) {
        case Qt.Key_Left: audioSource.skip(-30); break;
        case Qt.Key_Right: audioSource.skip(30); break;
        case Qt.Key_PageUp: audioSource.skip(60); break;
        case Qt.Key_PageDown: audioSource.skip(-60); break;
        case Qt.Key_Home: audioSource.scrub(0); break;
        case Qt.Key_End: audioSource.scrub(1); break;
        }
    }
    Rectangle {
        anchors.fill: parent
        anchors.margins: -4
        color: "transparent"
        radius: 6
        border.width: 2
        border.color: app.mint
        visible: wave.activeFocus
    }
    Loader {
        id: marker
        active: wave.previewing
        x: Math.round(wave.fraction * wave.width)
        sourceComponent: Rectangle {
            width: 2
            height: wave.height
            color: app.mint
            Rectangle {
                x: Math.max(-marker.x, Math.min(wave.width - marker.x - width, -width / 2))
                y: -height - 4
                width: stamp.implicitWidth + 18
                height: stamp.implicitHeight + 8
                color: app.design.dialog
                radius: 8
                border.color: app.mint
                LabelText {
                    id: stamp
                    objectName: "seekPreview"
                    anchors.centerIn: parent
                    text: wave.timeAt(wave.fraction)
                    bold: true
                    px: app.design.caption
                }
            }
        }
    }
    MouseArea {
        id: pointer
        property bool validDrag: false
        anchors.fill: parent
        enabled: wave.seekable
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: validDrag = true
        onCanceled: validDrag = false
        onReleased: mouse => {
            if (validDrag && wave.seekable)
                wave.audioSource.scrub(Math.max(0, Math.min(1, mouse.x / width)));
            validDrag = false;
        }
    }
}
