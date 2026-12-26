import QtQuick

Item {
    id: icon
    property string name
    property color ink: "white"
    // Qt already gives Canvas the screen's device pixel ratio. Account for the
    // extra transform on the desktop, rounding once per backing-store size.
    readonly property real viewScale: typeof stage !== "undefined" && stage.unit > 0 ? stage.unit : 1
    readonly property int extent: Math.max(1, Math.round(Math.min(width, height) * viewScale))
    // Keep fine lines visible when the slim toolbar is scaled down.
    readonly property real pen: Math.min(2.5, Math.max(1.9, 36 / extent))
    // Canvas can ask for paint while its page is hidden during a resize.
    // Defer context creation and drawing until the icon is on screen.
    onInkChanged: if (surface.visible) surface.requestPaint()
    onNameChanged: if (surface.visible) surface.requestPaint()
    Canvas {
        id: surface
        // Match the rounded texture size even at fractional display scales.
        // Canvas already antialiases the paths, so avoid a second blur.
        readonly property real pixels: width * Screen.devicePixelRatio
        smooth: false
        width: icon.extent
        height: width
        anchors.centerIn: parent
        anchors.alignWhenCentered: false
        scale: Math.round(pixels) / pixels / icon.viewScale
        visible: !!icon.name
        onVisibleChanged: if (visible) requestPaint()
        onCanvasSizeChanged: if (visible) requestPaint()
        onPaint: if (visible) icon.draw(getContext("2d"))
    }
    function draw(c) {
        c.reset();
        c.scale(extent / 24, extent / 24);
        c.strokeStyle = ink;
        c.fillStyle = ink;
        c.lineWidth = pen;
        c.lineCap = "round";
        c.lineJoin = "round";
        function line(p, fill) {
            c.beginPath();
            c.moveTo(p[0], p[1]);
            for (let i = 2; i < p.length; i += 2)
                c.lineTo(p[i], p[i + 1]);
            if (fill)
                c.fill();
            else
                c.stroke();
        }
        function ring(x, y, r, start = 0, end = 2 * Math.PI, fill = false) {
            c.beginPath();
            c.arc(x, y, r, start, end);
            if (fill)
                c.fill();
            else
                c.stroke();
        }
        switch (name) {
        case "moon":
            c.beginPath();
            c.moveTo(10, 2);
            c.bezierCurveTo(-4, 6, 3, 28, 18, 20);
            c.quadraticCurveTo(21, 18, 22, 15);
            c.bezierCurveTo(11, 18, 7, 9, 10, 2);
            c.closePath();
            c.stroke();
            break;
        case "clock":
            ring(12, 12, 9);
            line([12, 6, 12, 12, 16, 14]);
            break;
        case "alert":
            ring(12, 12, 9);
            line([12, 7, 12, 13]);
            ring(12, 17, 1.2, 0, 2 * Math.PI, true);
            break;
        case "stop":
            c.fillRect(5, 5, 14, 14);
            break;
        case "pulse":
            line([2, 12, 7, 12, 10, 4, 14, 20, 17, 12, 22, 12]);
            break;
        case "speaker":
            c.strokeRect(5, 2, 14, 20);
            ring(12, 7, 1.5, 0, 2 * Math.PI, true);
            ring(12, 14.5, 3.5);
            break;
        case "airplay":
            line([5, 17, 2, 17, 2, 4, 22, 4, 22, 17, 19, 17]);
            line([5, 21, 12, 12, 19, 21], true);
            break;
        case "cast":
            line([2, 8, 2, 4, 22, 4, 22, 20, 15, 20]);
            ring(2, 20, 9, -Math.PI / 2, 0);
            ring(2, 20, 5, -Math.PI / 2, 0);
            ring(3, 19, 1.5, 0, 2 * Math.PI, true);
            break;
        case "external":
            line([13, 4, 20, 4, 20, 11]);
            line([20, 4, 10, 14]);
            line([9, 5, 4, 5, 4, 20, 19, 20, 19, 15]);
            break;
        case "window":
            c.strokeRect(2, 4, 20, 16);
            line([2, 10, 22, 10]);
            break;
        case "pin":
        case "pinned":
            line([8, 3, 16, 3, 15, 10, 19, 14, 19, 15, 5, 15, 5, 14, 9, 10, 8, 3], name === "pinned");
            line([12, 15, 12, 22]);
            break;
        case "watch":
        case "watched":
            line([12, 2, 15.2, 8.5, 22.5, 9.5, 17.2, 14.6, 18.5, 22,
                  12, 18.5, 5.5, 22, 6.8, 14.6, 1.5, 9.5, 8.8, 8.5, 12, 2], name === "watched");
            break;
        case "panel":
            c.strokeRect(2, 4, 20, 16);
            line([9, 4, 9, 20]);
            break;
        case "refresh":
            // Opposing arrows share their tips with the ends of the curves.
            for (let i = 0; i < 2; ++i) {
                c.beginPath();
                c.moveTo(3, 10);
                c.bezierCurveTo(4.6, 3, 13, 0.8, 18, 5.8);
                c.lineTo(21, 9);
                c.stroke();
                line([21, 3.5, 21, 9, 15.5, 9]);
                c.translate(24, 24);
                c.rotate(Math.PI);
            }
            break;
        case "settings":
            for (let i = 0; i < 3; i++) {
                let y = 5 + i * 7, x = [15, 8, 15][i];
                line([2, y, x - 2.3, y]);
                line([x + 2.3, y, 22, y]);
                ring(x, y, 2.5);
            }
            break;
        case "compact":
            c.strokeRect(2, 4, 20, 16);
            c.fillRect(11, 11, 8, 6);
            break;
        case "expand":
            line([4, 9, 4, 4, 9, 4]);
            line([15, 4, 20, 4, 20, 9]);
            line([4, 15, 4, 20, 9, 20]);
            line([15, 20, 20, 20, 20, 15]);
            break;
        case "close":
            line([5, 5, 19, 19]);
            line([5, 19, 19, 5]);
            break;
        case "plus":
            line([4, 12, 20, 12]);
            line([12, 4, 12, 20]);
            break;
        case "left":
            line([15, 5, 8, 12, 15, 19]);
            break;
        case "right":
            line([9, 5, 16, 12, 9, 19]);
            break;
        case "down":
            line([5, 9, 12, 16, 19, 9]);
            break;
        case "play":
            line([6, 3, 21, 12, 6, 21], true);
            break;
        case "pause":
            c.fillRect(5, 3, 5, 18);
            c.fillRect(14, 3, 5, 18);
            break;
        case "prev":
        case "next":
            if (name === "prev") {
                c.translate(24, 0);
                c.scale(-1, 1);
            }
            line([3, 4, 16, 12, 3, 20], true);
            c.fillRect(18, 4, 3, 16);
            break;
        case "back":
        case "forward":
            c.save();
            if (name === "forward") {
                c.translate(24, 0);
                c.scale(-1, 1);
            }
            ring(12, 13, 9, -1.6, 3.68);
            line([13, 0.5, 7, 4, 13, 7.5], true);
            c.restore();
            break;
        case "headphones":
            ring(12, 12, 9, Math.PI, 2 * Math.PI);
            c.strokeRect(3, 12, 5, 8);
            c.strokeRect(16, 12, 5, 8);
            break;
        case "check":
            line([4, 12, 10, 18, 20, 6]);
            break;
        case "volume":
        case "mute":
            line([2, 9, 6, 9, 12, 4, 12, 20, 6, 15, 2, 15], true);
            if (name === "volume") {
                ring(10, 12, 6.5, -0.57, 0.57);
                ring(10, 12, 11, -0.72, 0.72);
            } else {
                line([16, 9, 22, 15]);
                line([16, 15, 22, 9]);
            }
            break;
        case "eye":
        case "hide":
            c.beginPath();
            c.moveTo(1, 12);
            c.bezierCurveTo(7, 2, 17, 2, 23, 12);
            c.bezierCurveTo(17, 22, 7, 22, 1, 12);
            c.stroke();
            ring(12, 12, 3);
            if (name === "hide")
                line([3, 2, 21, 22]);
            break;
        case "heart":
        case "outline":
            c.beginPath();
            c.moveTo(12, 21);
            c.bezierCurveTo(-8, 8, 6, -2, 12, 7);
            c.bezierCurveTo(18, -2, 32, 8, 12, 21);
            if (name === "heart")
                c.fill();
            else
                c.stroke();
            break;
        case "search":
            ring(10, 10, 7);
            line([15, 15, 22, 22]);
            break;
        case "clip":
            ring(5, 6, 3);
            ring(5, 18, 3);
            line([7, 8, 21, 21]);
            line([7, 16, 21, 3]);
            break;
        case "bars":
            for (let i = 0; i < 5; i++) {
                let h = [8, 16, 23, 14, 7][i];
                c.fillRect(1 + i * 4.9, 12 - h / 2, 2.5, h);
            }
            break;
        }
    }
    Loader {
        active: icon.name === "back" || icon.name === "forward"
        anchors.centerIn: parent
        anchors.verticalCenterOffset: icon.height / 16
        sourceComponent: LabelText {
            text: "30"
            bold: true
            px: Math.round(icon.height * 0.39)
            color: icon.ink
        }
    }
}
