import QtQuick
import QtQuick.Controls.Basic
import "Fixtures.js" as Data

ApplicationWindow {
    id: app
    // The design grid is 1400 x 1120 for full view and 480 x 320 for compact.
    required property string initialView
    property bool compact: initialView === "compact"
    property int page: Math.max(0, ["following", "scores", "standings", "radio", "library"].indexOf(initialView))
    property int gameId: initialView === "hockey" ? 3 : 0
    property int previewId: 1
    property int stationId: initialView === "hockey" ? 1 : 0
    readonly property var game: Data.games[gameId]
    readonly property var station: Data.stations[stationId]
    readonly property bool hockey: gameId === 3
    readonly property string scene: !compact && (page === 3 || page === 4) ? "boston" : hockey ? "arena" : "fenway"
    readonly property string typeface: Qt.platform.os === "windows" ? "Segoe UI" : Qt.platform.os === "osx" ? Qt.application.font.family : "Adwaita Sans"
    readonly property color mint: "#7df4d2"
    property bool highContrast: false
    property bool motion: true
    property var hiddenGames: []
    readonly property bool hiddenScore: hiddenGames.includes(gameId)
    property var favorites: [0, 1, 2, 3]
    property bool playing: true
    property real volume: 0.68
    property real lastVolume: 0.68
    property int delay: 0
    property int elapsed: 768
    property int recordStart: -1
    property int recordStation: -1
    property var library: []
    property string notice: ""
    property string overlay: ""
    // Anchor the horizon when cropping wide windows. Compact mode zooms into
    // the upper part of the photograph to leave the field above the controls.
    readonly property real photoWidth: Math.max(stage.width, stage.height * (compact ? 1.58 : 1.25))
    readonly property real photoHeight: photoWidth * 1122 / 1402
    readonly property real photoX: (stage.width - photoWidth) / 2
    readonly property real photoY: (stage.height - photoHeight) * (compact ? 0 : 0.22)
    property size fullSize: Qt.size(Math.min(1120, Screen.width * 0.92, Screen.height * 1.125), Math.min(896, Screen.height * 0.90, Screen.width * 0.736))
    property size smallSize: Qt.size(480, 320)
    width: compact ? 480 : fullSize.width
    height: compact ? 320 : fullSize.height
    minimumWidth: compact ? 360 : 760
    minimumHeight: compact ? 240 : 560
    color: "#132639"
    title: "A Sports App  ·  Visual preview"
    visible: true
    flags: compact ? (Qt.Window | Qt.FramelessWindowHint) : Qt.Window
    function notify(message) {
        notice = message;
        dismiss.restart();
    }
    function navigate(to) {
        page = to;
        overlay = "";
        stage.forceActiveFocus();
    }
    function chooseGame(id) {
        // The study has scenery for two live fixtures. Other rows have
        // pregame details without implying a different venue is Fenway.
        if (!Data.games[id].score) {
            previewId = id;
            overlay = "Upcoming";
            return;
        }
        gameId = id;
        navigate(0);
    }
    function switchSize() {
        if (compact)
            smallSize = Qt.size(width, height);
        else if (visibility !== Window.Maximized && visibility !== Window.FullScreen)
            fullSize = Qt.size(width, height);
        if (visibility === Window.Maximized || visibility === Window.FullScreen)
            showNormal();
        overlay = "";
        compact = !compact;
        const s = compact ? smallSize : fullSize;
        width = s.width;
        height = s.height;
        show();
    }
    function toggleScore() {
        hiddenGames = hiddenScore ? hiddenGames.filter(i => i !== gameId) : hiddenGames.concat([gameId]);
    }
    function tune(i) {
        stationId = (i + Data.stations.length) % Data.stations.length;
        playing = true;
        delay = 0;
    }
    function toggleFavorite(i) {
        favorites = favorites.includes(i) ? favorites.filter(v => v !== i) : favorites.concat([i]);
    }
    function saveEntry(i, kind, seconds) {
        library = [
            {
                station: i,
                kind: kind,
                length: seconds
            }
        ].concat(library);
        notify(kind + " saved to preview library");
    }
    function record() {
        if (recordStart < 0) {
            recordStart = elapsed;
            recordStation = stationId;
            notify("Simulated recording started");
        } else {
            saveEntry(recordStation, "Recording", Math.max(1, elapsed - recordStart));
            recordStart = -1;
        }
    }
    function clock(seconds) {
        return Math.floor(seconds / 60) + ":" + String(seconds % 60).padStart(2, "0");
    }
    function seek(seconds) {
        delay = Math.max(0, Math.min(1800, elapsed, seconds));
    }
    Timer {
        id: dismiss
        interval: 2400
        onTriggered: app.notice = ""
    }
    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            app.elapsed++;
            if (!app.playing)
                app.seek(app.delay + 1);
        }
    }
    Shortcut {
        sequence: "Ctrl+E"
        onActivated: app.switchSize()
    }
    Shortcut {
        sequence: "Ctrl+1"
        onActivated: app.chooseGame(0)
    }
    Shortcut {
        sequence: "Ctrl+2"
        onActivated: app.chooseGame(3)
    }
    Shortcut {
        sequence: "Ctrl+3"
        onActivated: app.navigate(3)
    }
    Shortcut {
        sequence: "Ctrl+Q"
        onActivated: app.close()
    }
    Shortcut {
        sequence: "Escape"
        onActivated: {
            if (app.overlay)
                app.overlay = "";
            else if (app.compact)
                app.switchSize();
            else
                app.navigate(0);
        }
    }
    Shortcut {
        sequence: "Space"
        enabled: !app.overlay && !app.activeFocusItem?.objectName.startsWith("search")
        onActivated: app.playing = !app.playing
    }

    Item {
        id: stage
        clip: true
        readonly property real unit: app.compact ? Math.min(app.width / 480, app.height / 320) : Math.min(app.width / 1310, app.height / 990, Math.sqrt(app.width * app.height / 1568000))
        transformOrigin: Item.TopLeft
        scale: unit
        width: app.width / unit
        height: app.height / unit
        focus: true
        Repeater {
            model: ["fenway", "arena", "boston"]
            Image {
                required property string modelData
                x: app.photoX
                y: app.photoY
                width: app.photoWidth
                height: app.photoHeight
                source: "../assets/scenes/" + modelData + ".png"
                opacity: app.scene === modelData ? 1 : 0
                visible: opacity > 0
                Behavior on opacity {
                    NumberAnimation {
                        duration: app.motion ? 420 : 0
                        easing.type: Easing.InOutSine
                    }
                }
            }
        }
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop {
                    position: 0
                    color: "#55091122"
                }
                GradientStop {
                    position: 0.15
                    color: "#18081120"
                }
                GradientStop {
                    position: 0.30
                    color: app.scene === "boston" ? "#11031725" : "#29001523"
                }
                GradientStop {
                    position: 0.70
                    color: "#370a1824"
                }
                GradientStop {
                    position: 1
                    color: "#60051525"
                }
            }
        }
        Loader {
            anchors.fill: parent
            source: app.compact ? "Compact.qml" : "Desktop.qml"
        }
        Loader {
            anchors.fill: parent
            active: app.overlay !== ""
            source: "Overlay.qml"
        }
        Rectangle {
            visible: app.notice !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            y: app.compact ? parent.height * 0.4 : parent.height * 0.32
            width: message.implicitWidth + 44
            height: message.implicitHeight + 22
            radius: height / 2
            color: "#f2112639"
            LabelText {
                id: message
                anchors.centerIn: parent
                text: app.notice
                px: app.compact ? 15 : 22
            }
        }
    }
}
