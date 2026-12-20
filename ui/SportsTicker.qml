import QtQuick
import QtQuick.Controls.Basic
import "../scores/model/FollowingGames.js" as Following

// Adapted from Sportray's DesktopTicker. The session owns all data. A masked
// game's status must not change its position, styling or accessibility label.
Window {
    id: ticker
    objectName: "sportsTicker"
    title: qsTr("A Sports App · Following")
    transientParent: null
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    color: app.highContrast ? "#060e16" : "#102334"
    readonly property var catalog: app.session.catalog
    readonly property var rows: {
        const safe = app.session.radio.liveRows;
        // Provider event order can change with game state. Break ties by ID.
        const games = Object.keys(safe).sort().map(id => ({
            id, league: safe[id].league.toLowerCase(),
            awayTeam: {id: safe[id].a}, homeTeam: {id: safe[id].b}
        }));
        return Following.select(games, catalog.favoriteTeams,
            Object.keys(catalog.watches).map(gameId => ({gameId})),
            catalog.followedLeagues).map(game => safe[game.id]);
    }
    readonly property int capacity: Math.max(1, Math.min(3, Math.floor((screen.width - 225) / 232)))
    readonly property int count: Math.min(capacity, rows.length)
    readonly property bool overflow: rows.length > count
    readonly property bool animate: app.motion && overflow
    readonly property bool moving: visible && visibility !== Window.Minimized && animate
        && !app.daily.tickerPaused && !hover.hovered && !keyboardFocus
    readonly property bool keyboardFocus: (activeFocusItem as AbstractButton)?.visualFocus ?? false
    property bool moved: false
    readonly property bool topEdge: app.daily.prefs.tickerPosition === "top"
    readonly property int pixelsPerSecond: app.daily.prefs.tickerSpeed === "slow" ? 24
        : app.daily.prefs.tickerSpeed === "fast" ? 72 : 44
    readonly property real cellWidth: Math.max(1, strip.width / Math.max(1, count))
    readonly property int leading: Math.floor(offset / cellWidth)
    property real offset: 0
    property bool edgeAnchored: false
    width: Math.min(screen.width - 12, grip.width + Math.max(1, count) * 232 + controls.width)
    height: 74
    onRowsChanged: if (leading >= rows.length || !overflow) offset = 0
    onOverflowChanged: if (!overflow) offset = 0
    onAnimateChanged: if (!animate) step(0)
    onKeyboardFocusChanged: if (keyboardFocus) step(0)
    onClosing: event => {
        if (app.quitting)
            return;
        event.accepted = false;
        dismiss();
    }

    function dismiss() {
        app.daily.setOption("ticker", false);
    }
    function step(direction) {
        if (overflow)
            offset = ((leading + direction + rows.length) % rows.length) * cellWidth;
    }
    function activate(game) {
        if (!game || !app.session.radio.liveRows[game.id])
            return;
        app.openLiveGame(game.id);
    }
    function code(id) {
        return catalog.teams[id]?.code || catalog.teams[id]?.name || "—";
    }

    // The Wayland role must be selected before the first show. Without layer
    // shell the compositor positions the window and the grip remains available.
    function place() {
        moved = false;
        if (typeof tickerPlacement !== "undefined")
            edgeAnchored = tickerPlacement.place(ticker, topEdge);
        if (edgeAnchored && visible)
            update(); // Commit the new edge even when no animation is running.
    }
    Component.onCompleted: {
        place();
        show();
    }
    onTopEdgeChanged: if (visible) place()
    Binding on x {
        when: !ticker.moved && !Qt.platform.pluginName.startsWith("wayland")
        value: ticker.screen.virtualX + Math.max(0, Math.round((ticker.screen.width - ticker.width) / 2))
        restoreMode: Binding.RestoreNone
    }
    Binding on y {
        when: !ticker.moved && !Qt.platform.pluginName.startsWith("wayland")
        value: ticker.screen.virtualY + (ticker.topEdge ? 12
            : Math.min(ticker.screen.height, ticker.screen.desktopAvailableHeight || ticker.screen.height) - ticker.height - 12)
        restoreMode: Binding.RestoreNone
    }
    FrameAnimation {
        running: ticker.moving
        onTriggered: {
            if (ticker.overflow)
                ticker.offset = (ticker.offset + Math.min(frameTime, 0.1) * ticker.pixelsPerSecond)
                    % (ticker.rows.length * ticker.cellWidth);
        }
    }
    HoverHandler { id: hover }
    Shortcut { sequence: "Left"; onActivated: ticker.step(-1) }
    Shortcut { sequence: "Right"; onActivated: ticker.step(1) }
    Shortcut {
        sequence: "P"
        enabled: ticker.animate
        onActivated: app.daily.setOption("tickerPaused", !app.daily.tickerPaused)
    }
    Shortcut { sequence: "Ctrl+W"; onActivated: ticker.dismiss() }

    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.color: app.highContrast ? "white" : "#43586b"
    }
    LabelText {
        id: grip
        visible: !ticker.edgeAnchored
        width: visible ? 34 : 0
        height: parent.height
        text: "⠿"
        px: 20
        color: app.mint
        horizontalAlignment: Text.AlignHCenter
        Accessible.name: qsTr("Move ticker")
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.SizeAllCursor
            onPressed: {
                ticker.moved = true;
                ticker.startSystemMove();
            }
        }
    }
    Item {
        id: strip
        anchors.left: grip.right
        anchors.right: controls.left
        height: parent.height
        clip: true
        LabelText {
            anchors.centerIn: parent
            visible: !ticker.count
            text: qsTr("No games in Following")
            px: 15
        }
        Repeater {
            // One extra cell enters at the right as the leading game leaves.
            model: ticker.count + (ticker.overflow ? 1 : 0)
            delegate: AbstractButton {
                id: cell
                required property int index
                readonly property var game: ticker.rows[(ticker.leading + index) % ticker.rows.length]
                readonly property bool masked: !game || !!game.masked
                readonly property string matchup: game ? [ticker.code(game.a),
                    masked ? "vs" : game.score || "vs", ticker.code(game.b)].join("   ") : ""
                readonly property string detail: !game ? "" : [ticker.catalog.leagueName(game.league),
                    !masked && game.stale ? game.state : "",
                    masked ? qsTr("Score protected") : game.detail].filter(Boolean).join("  ·  ")
                objectName: "tickerGame-" + (game?.id ?? "")
                x: index * width - Math.floor(ticker.offset % width)
                width: ticker.cellWidth
                visible: x < strip.width
                clip: true
                height: strip.height
                hoverEnabled: true
                focusPolicy: index < ticker.count ? Qt.TabFocus : Qt.NoFocus
                Keys.onReturnPressed: ticker.activate(game)
                Keys.onEnterPressed: ticker.activate(game)
                Accessible.name: matchup + "  " + detail
                onClicked: ticker.activate(game)
                background: Rectangle {
                    color: cell.hovered ? "#214158" : "transparent"
                    border.width: cell.visualFocus ? 2 : 0
                    border.color: app.mint
                    Rectangle {
                        width: 1
                        height: parent.height - 24
                        anchors.verticalCenter: parent.verticalCenter
                        color: "#446072"
                    }
                }
                contentItem: Column {
                    topPadding: 10
                    LabelText {
                        width: parent.width
                        height: 30
                        text: cell.matchup
                        horizontalAlignment: Text.AlignHCenter
                        px: 19
                        bold: true
                    }
                    LabelText {
                        width: parent.width
                        height: 22
                        text: cell.detail
                        horizontalAlignment: Text.AlignHCenter
                        color: cell.masked ? "#d0deec" : cell.game?.stale ? "#ffd49f" : app.mint
                        px: 13
                    }
                }
            }
        }
    }
    Row {
        id: controls
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        rightPadding: 7
        leftPadding: 5
        component ControlKey: ActionKey {
            width: 35
            height: 40
            iconSize: 18
            round: true
        }
        ControlKey {
            objectName: "tickerPrevious"
            visible: ticker.overflow
            glyph: "left"
            hint: qsTr("Previous game")
            onClicked: ticker.step(-1)
        }
        ControlKey {
            objectName: "tickerPause"
            visible: ticker.animate
            glyph: app.daily.tickerPaused ? "play" : "pause"
            ink: app.mint
            hint: app.daily.tickerPaused ? qsTr("Resume ticker") : qsTr("Pause ticker")
            onClicked: app.daily.setOption("tickerPaused", !app.daily.tickerPaused)
        }
        ControlKey {
            objectName: "tickerNext"
            visible: ticker.overflow
            glyph: "right"
            hint: qsTr("Next game")
            onClicked: ticker.step(1)
        }
        ControlKey {
            objectName: "tickerClose"
            glyph: "close"
            hint: qsTr("Close ticker")
            onClicked: ticker.dismiss()
        }
    }
}
