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
    property string typeface: "sans"
    property color mint: "#7df4d2"
    property string chosen: ""
    property bool restored: false
    function restoreMain() {
        restored = true;
    }
    function chooseGame(id) {
        chosen = id;
    }
    property QtObject daily: QtObject {
        property bool tickerPaused: false
        property bool ticker: true
        function setOption(key, value) {
            this[key] = value;
        }
    }
    property QtObject radio: QtObject {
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
                dateKey: "",
                favoriteTeams: ["nba:1"],
                watches: {},
                followedLeagues: [],
                leagueName(id) {
                    return id;
                }
            }
        })
    Loader {
        id: loader
        active: daily.ticker
        sourceComponent: Ui.SportsTicker {}
    }
    function test_safeWindow() {
        failOnWarning(/.*/);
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
        radio.rows = rows;
        tryCompare(win, "overflow", true);
        mouseMove(win.contentItem, -15, -15);
        wait(60);
        verify(win.moving, "Auto rotation should run when visible");
        verify(win.x + win.width <= win.screen.width, "Ticker should stay on the screen when rows arrive");
        const a = findChild(win.contentItem, "tickerGame-nba:0");
        verify(!!a);
        compare(a.matchup, "BOS   vs   NYK");
        compare(a.detail, "NBA  ·  Score protected");
        const b = findChild(win.contentItem, "tickerGame-nba:1");
        verify(b.detail.includes("Stale"));
        const pause = findChild(win.contentItem, "tickerPause");
        mouseClick(pause);
        verify(daily.tickerPaused);
        mouseClick(pause);
        verify(!daily.tickerPaused);
        mouseMove(win.contentItem, -15, -15);
        tryCompare(win, "moving", true);
        mouseClick(findChild(win.contentItem, "tickerNext"));
        compare(a.game.id, "nba:1");
        mouseClick(a);
        verify(restored);
        compare(chosen, "nba:1");
        daily.tickerPaused = true;
        verify(!win.moving);
        daily.tickerPaused = false;
        app.motion = false;
        verify(!win.moving);
        radio.rows = {};
        tryCompare(win, "count", 0);
        win.close();
        tryCompare(loader, "active", false);
    }
}
