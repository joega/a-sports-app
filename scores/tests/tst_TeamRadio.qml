import QtQuick
import QtTest
import "../../ui" as Ui

TestCase {
    id: app
    name: "TeamRadio"
    when: windowShown
    visible: true
    width: 996
    height: 480
    property string typeface: Qt.application.font.family
    property color mint: "#7df4d2"
    readonly property bool highContrast: false
    readonly property bool motion: false
    readonly property Ui.Design design: Ui.Design {}
    property string overlay: "Team"
    property var gameAlerts: null
    function accentFill(alpha, original = "") { return original || mint; }
    Item { id: stage; property real unit: 1 }
    property var stationHealth: QtObject {
        function failed(id) { return id === "weei-fm"; }
        function label(id) { return failed(id) ? "Access denied" : "Not checked"; }
    }
    property var session: QtObject {
        id: host
        property bool liveMode: true
        property string stationId: "wfan"
        property var favorites: []
        property var presets: []
        property var recentStations: []
        property bool writable: true
        property var writes: []
        function save(changes) {
            writes.push(changes);
            return writable;
        }
        property var radio: Ui.GameRadio { owner: host }
        property var player: QtObject {
            property bool ready: true
            property var service: ({savedId: "", previewing: false})
            property string state: "idle"
            property string status: "Playing"
            property string stationId: ""
            property var calls: []
            function tune(id) { calls.push(id); stationId = id; state = "playing"; }
            function togglePlayback() { state = "playing"; }
        }
        property var catalog: QtObject {
            property string dateKey: "20261201"
            property var stationIds: ["weei-fm", "wbz-fm", "wfan"]
            property var stations: ({"weei-fm": {name: "WEEI"}, "wbz-fm": {name: "WBZ"}, wfan: {name: "WFAN"}})
            property var teams: ({"mlb:2": {name: "Boston"}, "mlb:99": {name: "Other"}})
            property var games: ({})
            property var liveGames: ({})
            property var source: ({clubs: {matches() { return []; }, pages: {}}, radioCache: {}})
        }
    }
    Component { id: panel; Ui.TeamRadio { anchors.fill: parent; team: "mlb:2" } }

    function init() {
        failOnWarning(/.*/);
        host.writes = [];
        host.writable = true;
        host.player.calls = [];
        host.player.state = "idle";
        host.radio.teamStations = {};
        host.radio.overrides = {"mlb:1": "wfan"};
        host.radio.spoilerMode = true;
        host.catalog.liveGames = {};
    }
    function test_preference() {
        const page = createTemporaryObject(panel, app);
        verify(page);
        compare(page.choices, ["weei-fm"]);
        tryVerify(() => !!findChild(page, "teamRadioListen-weei-fm"));
        const health = findChild(page, "teamRadioHealth-weei-fm").text;
        verify(health.includes("Access denied") && health.includes("New England"));
        verify(findChild(page, "teamRadioSource-weei-fm").text.includes("unconfirmed"));
        mouseClick(findChild(page, "teamRadioChoose"));
        const picker = findChild(page, "teamRadioPicker");
        host.writable = false;
        picker.chosen("wfan");
        compare(page.saved, "");
        verify(page.choosing);
        host.writable = true;
        picker.chosen("wfan");
        compare(page.choices, ["wfan", "weei-fm"]);
        compare(host.writes[1], {teamStations: {"mlb:2": "wfan"}});
        waitForRendering(page);
        mouseClick(findChild(page, "teamRadioClear"));
        compare(page.saved, "");
        compare(host.radio.overrides, {"mlb:1": "wfan"});
        compare(host.player.calls, []);
        page.team = "mlb:99";
        compare(page.choices, []);
    }
    function test_listingsAndPlayback() {
        const game = {id: "mlb:1", a: "mlb:2", b: "mlb:10", league: "MLB", gameDay: "20261222",
            status: "scheduled", radio: {away: ["WBZ-FM", "SECRET 7-2"], home: ["WFAN"]}};
        host.catalog.liveGames = {"mlb:1": game};
        const page = createTemporaryObject(panel, app);
        verify(page);
        verify(host.radio.liveRows["mlb:1"].masked);
        compare(page.choices, ["wbz-fm", "weei-fm"]);
        host.catalog.liveGames = {"mlb:1": Object.assign({}, game, {status: "final", finished: true, score: "7-2"})};
        compare(page.choices, ["wbz-fm", "weei-fm"]);
        compare(host.writes, []);
        tryVerify(() => !!findChild(page, "teamRadioListen-wbz-fm"));
        compare(findChild(page, "teamRadioSource-wbz-fm").text, "Listed today");
        const listen = findChild(page, "teamRadioListen-wbz-fm");
        waitForRendering(page);
        mouseClick(listen);
        compare(host.player.calls, ["wbz-fm"]);
        compare(listen.text, "Playing");
        host.player.state = "paused";
        mouseClick(listen);
        compare(host.player.state, "playing");
        compare(host.player.calls, ["wbz-fm"]);
        compare(host.catalog.dateKey, "20261201");
        compare(host.radio.linkedKey, "");
        compare(host.radio.overrides, {"mlb:1": "wfan"});
    }
}
