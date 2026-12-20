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
    visible: true
    color: app.highContrast ? "#060e16" : "#102334"
    readonly property var catalog: app.session.catalog
    readonly property var rows: {
        const safe = app.session.radio.rows;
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
    readonly property bool moving: visible && visibility !== Window.Minimized && overflow
        && app.motion && !app.daily.tickerPaused && !hover.hovered && !keyboardFocus
    readonly property bool keyboardFocus: activeFocusItem?.visualFocus ?? false
    property bool moved: false
    property int leading: 0
    width: Math.min(screen.width - 12, 35 + Math.max(1, count) * 232 + controls.width)
    height: 74
    onRowsChanged: if (leading >= rows.length || !overflow) leading = 0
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
            leading = (leading + direction + rows.length) % rows.length;
    }
    function activate(game) {
        if (!game || !app.session.radio.rows[game.id])
            return;
        app.restoreMain();
        app.chooseGame(game.id);
    }
    function code(id) {
        return catalog.teams[id]?.code || catalog.teams[id]?.name || "—";
    }

    // Let the Wayland compositor choose placement, as for the main window.
    Binding on x {
        when: !ticker.moved && !Qt.platform.pluginName.startsWith("wayland")
        value: ticker.screen.virtualX + Math.max(0, Math.round((ticker.screen.width - ticker.width) / 2))
        restoreMode: Binding.RestoreNone
    }
    Component.onCompleted: {
        if (!Qt.platform.pluginName.startsWith("wayland"))
            y = screen.virtualY + 24;
    }
    Timer {
        interval: 8000
        repeat: true
        running: ticker.moving
        onTriggered: ticker.step(1)
    }
    HoverHandler { id: hover }
    Shortcut { sequence: "Left"; onActivated: ticker.step(-1) }
    Shortcut { sequence: "Right"; onActivated: ticker.step(1) }
    Shortcut { sequence: "Ctrl+W"; onActivated: ticker.dismiss() }

    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.color: app.highContrast ? "white" : "#43586b"
    }
    LabelText {
        id: grip
        width: 34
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
            model: ticker.count
            delegate: AbstractButton {
                id: cell
                required property int index
                readonly property var game: ticker.rows[(ticker.leading + index) % ticker.rows.length]
                readonly property bool masked: !game || !!game.masked
                readonly property string matchup: game ? [ticker.code(game.a),
                    masked ? "vs" : game.score || "vs", ticker.code(game.b)].join("   ") : ""
                readonly property string detail: !game ? "" : [ticker.catalog.leagueName(game.league),
                    ticker.catalog.dateKey ? ticker.catalog.dayLabel : "",
                    !masked && game.stale ? game.state : "",
                    masked ? qsTr("Score protected") : game.detail].filter(Boolean).join("  ·  ")
                objectName: "tickerGame-" + (game?.id ?? "")
                x: index * width
                width: strip.width / Math.max(1, ticker.count)
                height: strip.height
                hoverEnabled: true
                focusPolicy: Qt.TabFocus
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
            visible: ticker.overflow && app.motion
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
