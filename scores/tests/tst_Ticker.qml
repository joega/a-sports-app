import QtQuick
import QtTest
import "../../ui" as Ui

TestCase {
    id: app
    name: "Ticker"
    when: windowShown
    property bool quitting: false
    property bool motion: true
    property bool highContrast: false
    property string typeface: Qt.platform.os === "osx" ? "Helvetica Neue" : Qt.application.font.family
    property color mint: "#7df4d2"
    property string chosen: ""
    property bool restored: false
    function openLiveGame(id) {
        restored = true;
        chosen = id;
    }
    property var daily: QtObject {
        property var prefs: ({})
        property bool tickerPaused: false
        property bool ticker: false
        function setOption(key, value) {
            this[key] = value;
        }
    }
    property var radio: QtObject {
        property var liveRows: ({})
        property var rows: ({})
    }
    property var session: ({
            radio,
            catalog: {
                teams: {
                    "nba:1": {
                        code: "BOS"
                    },
                    "nba:2": {
                        code: "NYK"
                    }
                },
                dateKey: "20261220",
                dayLabel: "Tomorrow",
                favoriteTeams: ["nba:1"],
                watches: {},
                followedLeagues: [],
                leagueName(id) {
                    return id;
                }
            }
        })
    QtObject {
        id: tickerPlacement
        property bool supported: false
        property var placements: []
        function place(window, top) {
            placements.push({visible: window.visible, top});
            return supported;
        }
    }
    Loader {
        id: loader
        active: daily.ticker
        sourceComponent: Ui.SportsTicker {}
    }
    function init() {
        daily.ticker = false;
        daily.prefs = {};
        daily.tickerPaused = false;
        tickerPlacement.placements = [];
        tickerPlacement.supported = false;
        radio.liveRows = {};
        failOnWarning(/.*/);
    }
    function test_anchoredWindow() {
        tickerPlacement.supported = true;
        daily.ticker = true;
        const win = loader.item;
        tryCompare(win, "edgeAnchored", true);
        tryCompare(win, "moving", false);
        daily.prefs = {tickerPosition: "top"};
        daily.prefs = {tickerPosition: "bottom"};
        compare(tickerPlacement.placements, [
            {visible: false, top: false},
            {visible: true, top: true},
            {visible: true, top: false}
        ]);
    }
    function test_safeWindow() {
        daily.ticker = true;
        tryCompare(loader, "status", Loader.Ready);
        const win = loader.item;
        tryCompare(win, "visible", true);
        const rows = {};
        for (let i = 0; i < 5; i++)
            rows["nba:" + i] = {
                id: "nba:" + i,
                league: "NBA",
                a: "nba:1",
                b: "nba:2",
                score: "120 - 84",
                detail: "Final",
                state: "Stale",
                stale: true,
                masked: i === 0
            };
        radio.liveRows = rows;
        tryCompare(win, "overflow", true);
        mouseMove(win.contentItem, -15, -15);
        tryVerify(() => win.offset > 0 && win.offset < win.cellWidth);
        compare(win.pixelsPerSecond, 44);
        verify(win.moving);
        verify(win.x + win.width <= win.screen.width, "Ticker should stay on the screen when rows arrive");
        const a = findChild(win.contentItem, "tickerGame-nba:0");
        verify(!!a);
        compare(a.matchup, "BOS   vs   NYK");
        compare(a.detail, "NBA  ·  Score protected");
        const b = findChild(win.contentItem, "tickerGame-nba:1");
        verify(b.detail.includes("Stale"));
        const pause = findChild(win.contentItem, "tickerPause");
        mouseMove(pause);
        tryCompare(win, "moving", false);
        verify(!daily.tickerPaused);
        mouseClick(pause);
        verify(daily.tickerPaused);
        const offset = win.offset;
        const bottomY = win.y;
        daily.prefs = {tickerPosition: "top", tickerSpeed: "fast"};
        compare(win.pixelsPerSecond, 72);
        if (Qt.platform.pluginName === "offscreen")
            tryCompare(win, "y", 12);
        const updated = Object.assign({}, rows["nba:1"], {score: "121 - 84"});
        radio.liveRows = Object.assign({}, rows, {"nba:1": updated});
        compare(win.offset, offset);
        verify(b.matchup.includes("121 - 84"));
        daily.prefs = {tickerPosition: "bottom", tickerSpeed: "slow"};
        compare(win.pixelsPerSecond, 24);
        if (Qt.platform.pluginName === "offscreen")
            tryCompare(win, "y", bottomY);
        mouseClick(pause);
        verify(!daily.tickerPaused);
        mouseMove(win.contentItem, -15, -15);
        tryCompare(win, "moving", true);
        mouseClick(findChild(win.contentItem, "tickerNext"));
        compare(a.game.id, "nba:1");
        mouseClick(a);
        verify(restored);
        compare(chosen, "nba:1");
        win.requestActivate();
        tryVerify(() => win.active);
        keyClick(Qt.Key_P);
        verify(daily.tickerPaused);
        verify(!win.moving);
        keyClick(Qt.Key_P);
        verify(!daily.tickerPaused);
        mouseMove(win.contentItem, -15, -15);
        a.forceActiveFocus(Qt.TabFocusReason);
        tryCompare(win, "keyboardFocus", true);
        verify(!win.moving);
        keyClick(Qt.Key_Left);
        compare(win.leading, 0);
        keyClick(Qt.Key_Left);
        compare(win.leading, 4);
        keyClick(Qt.Key_Return);
        compare(chosen, "nba:4");
        keyClick(Qt.Key_Right);
        compare(win.leading, 0);
        app.motion = false;
        verify(!win.moving);
        verify(!pause.visible);
        win.step(1);
        compare(win.leading, 1);
        radio.liveRows = {"nba:0": rows["nba:0"]};
        compare(win.offset, 0);
        verify(!win.overflow);
        win.activate(rows["nba:1"]);
        compare(chosen, "nba:4");
        app.motion = true;
        verify(!win.moving);
        radio.liveRows = {};
        tryCompare(win, "count", 0);
        win.close();
        tryCompare(loader, "active", false);
    }
}
