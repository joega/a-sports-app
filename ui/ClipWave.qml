import QtQuick

// Both views use milliseconds relative to the same frozen audio. Only redraw
// the peaks when the viewport moves, keeping the preview cursor independent.
Rectangle {
    id: wave
    required property var peaks
    required property int duration
    required property int firstMs
    required property int lastMs
    required property int fromMs
    required property int toMs
    required property int cursorMs
    readonly property int span: Math.max(1, lastMs - firstMs)
    readonly property real gain: 0.85 / Math.max(0.01, Math.max.apply(null, peaks))
    color: "#66102133"
    radius: 10
    border.color: activeFocus ? app.mint : "transparent"
    border.width: 2

    function xFor(ms) {
        return Math.max(0, Math.min(width, width * (ms - firstMs) / span));
    }

    Rectangle {
        x: wave.xFor(wave.fromMs)
        width: Math.max(0, wave.xFor(wave.toMs) - x)
        height: parent.height
        color: app.accentFill(0x20)
    }
    onFirstMsChanged: plot.requestPaint()
    onLastMsChanged: plot.requestPaint()
    onFromMsChanged: plot.requestPaint()
    onToMsChanged: plot.requestPaint()
    onPeaksChanged: plot.requestPaint()
    readonly property color selectionInk: app.mint
    onSelectionInkChanged: plot.requestPaint()
    Canvas {
        id: plot
        anchors.fill: parent
        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            if (!wave.duration || !wave.peaks.length)
                return;
            const binsPerMs = wave.peaks.length / wave.duration;
            const bars = Math.max(1, Math.min(Math.floor(width / 4), Math.ceil(wave.span * binsPerMs)));
            const step = width / bars;
            for (let i = 0; i < bars; i++) {
                const ms = wave.firstMs + wave.span * i / bars;
                const first = Math.floor(ms * binsPerMs);
                const last = Math.min(wave.peaks.length, Math.ceil((ms + wave.span / bars) * binsPerMs));
                let peak = 0;
                for (let j = first; j < last; j++)
                    peak = Math.max(peak, wave.peaks[j]);
                const h = Math.max(2, peak * wave.gain * height);
                ctx.fillStyle = ms >= wave.fromMs && ms < wave.toMs ? wave.selectionInk : "#7793ae";
                ctx.fillRect(i * step + step * .15, (height - h) / 2, step * .7, h);
            }
        }
    }
    Repeater {
        model: [wave.fromMs, wave.toMs, wave.cursorMs]
        Rectangle {
            required property int index
            required property int modelData
            visible: modelData >= wave.firstMs && modelData <= wave.lastMs
            x: Math.max(0, Math.min(parent.width - width, wave.xFor(modelData) - width / 2))
            width: 3
            height: parent.height
            color: index === 2 ? "#ffcc88" : app.mint
        }
    }
}
