import QtQuick
import QtTest
import "../../ui/StationSearch.js" as Search
import "../../ui" as Ui

TestCase {
    id: app
    name: "StationSearch"
    when: windowShown
    signal leavingPage()
    property var pageState: ({})
    function saveView(view, search, choices) { return Object.assign(choices, {query: search.text}); }
    property real restoredOffset: -1
    function restoreView(view, search, state) { restoredOffset = state.offset; }
    width: 930
    height: 430
    visible: true
    property font defaultFont
    readonly property string typeface: defaultFont.family
    property color mint: "aquamarine"
    property bool highContrast: false
    readonly property bool motion: false
    readonly property Ui.Design design: Ui.Design {}
    property string opened: ""
    property string chosenId: ""
    signal focusStationSearch()
    function accentFill(alpha, original) { return original ?? Qt.rgba(mint.r, mint.g, mint.b, alpha / 255); }
    function openStationInfo(id) { opened = id; }
    Item { id: stage; property real unit: 1 }
    property var session: QtObject {
        property var favorites: ["wfan"]
        property var presets: favorites
        property var recentStations: ["knbr-am", "wfan"]
        property var player: ({state:"idle"})
        property var radio: QtObject {
            property bool showContext: true
            property var onAir: []
        }
        property var catalog: QtObject {
            property var teams: ({
                "mlb:26": {name:"San Francisco Giants", code:"SF", league:"MLB"},
                "nfl:19": {name:"New York Giants", code:"NYG", league:"NFL"},
                "mlb:10": {name:"New York Yankees", code:"NYY", league:"MLB"},
                "mlb:2": {name:"Boston Red Sox", code:"BOS", league:"MLB"},
                "nfl:17": {name:"New England Patriots", code:"NE", league:"NFL"},
                "nhl:8": {name:"Montréal Canadiens", code:"MTL", league:"NHL"}
            })
            property var stations: ({
                "knbr-am": {name:"KNBR", city:"San Francisco", category:"sports"},
                "wfan": {name:"WFAN", city:"New York", category:"sports"},
                "weei-fm": {name:"WEEI", city:"Boston", category:"sports"},
                "wbz-fm": {name:"Sports Hub", city:"Boston", category:"sports"},
                "custom-x": {name:"Extra", country:"GB", category:"custom", custom:true,
                    website:"https://extra.invalid/guide?token=private", url:"https://hidden.invalid/"}
            })
            property var stationIds: Object.keys(stations)
        }
    }
    Component {
        id: directory
        Ui.StationList { anchors.fill: parent; selected: ""; onChosen: id => app.chosenId = id }
    }
    function init() {
        highContrast = false;
        pageState = {};
        restoredOffset = -1;
        failOnWarning(/.*/);
        opened = chosenId = "";
        session.radio.onAir = [];
        session.radio.showContext = true;
    }
    function test_clearAndRefocus() {
        const directoryView = createTemporaryObject(directory, app);
        const field = findChild(directoryView, "searchStations");
        const list = findChild(directoryView, "stationsList");
        verify(!findChild(directoryView, "clearStationSearch"));
        list.forceActiveFocus(Qt.TabFocusReason);
        verify(list.activeFocus);
        field.text = "no such station";
        tryCompare(field, "activeFocus", true);
        tryCompare(list, "count", 0);
        verify(!list.activeFocusOnTab);
        const clear = findChild(directoryView, "clearStationSearch");
        verify(clear);
        clear.forceActiveFocus(Qt.TabFocusReason);
        app.highContrast = true;
        compare(field.parent.border.color, design.stroke);
        keyClick(Qt.Key_Space);
        tryCompare(field, "activeFocus", true);
        compare(field.text, "");
        tryVerify(() => !findChild(directoryView, "clearStationSearch"));
        compare(field.parent.border.color, design.focus);
        compare(field.parent.border.width, 2.5);
        tryVerify(() => list.activeFocusOnTab);
        keyClick(Qt.Key_B);
        compare(field.text.toLowerCase(), "b");
        compare(chosenId, "");
    }
    function test_emptyActionLifetime() {
        const view = createTemporaryObject(directory, app);
        const field = findChild(view, "searchStations");
        const list = findChild(view, "stationsList");
        compare(list.count, 5);
        verify(!findChild(view, "resetStationFilters"));
        field.text = "no such station";
        tryCompare(list, "count", 0);
        const reset = findChild(view, "resetStationFilters");
        verify(reset && reset.visible);
        mouseClick(reset);
        tryCompare(list, "count", 5);
        tryCompare(field, "activeFocus", true);
        compare(field.text, "");
        tryVerify(() => !Qt.isQtObject(reset));
    }

    function test_topRowRestore_data() {
        return [{tag: "untouched", focus: ""}, {tag: "keyboard", focus: "search"}];
    }
    function test_topRowRestore(data) {
        app.pageState.radio = {filter: "All", favorites: false, query: "", id: "wfan",
            firstId: "wfan", fraction: 0, offset: 0, focus: data.focus};
        const view = createTemporaryObject(directory, app);
        const list = findChild(view, "stationsList");
        verify(waitForRendering(view));
        compare(list.currentIndex, 0);
        compare(list.contentY, list.originY);
        compare(restoredOffset, data.focus ? 0 : -1);
    }
    function test_preserveTopStationAcrossSizes() {
        const before = createTemporaryObject(directory, app);
        before.anchors.fill = undefined;
        before.width = 920;
        before.height = 235;
        const list = findChild(before, "stationsList");
        tryCompare(list, "count", 5);
        list.forceLayout();
        list.contentY = list.originY + 1.25 * list.rowHeight;
        app.leavingPage();
        compare(pageState.radio.firstId, "knbr-am");
        const after = createTemporaryObject(directory, app);
        const restored = findChild(after, "stationsList");
        after.anchors.fill = undefined;
        after.height = 255;
        after.width = 920;
        tryVerify(() => restored.rowHeight !== list.rowHeight);
        tryCompare(app, "restoredOffset", 1.25 * restored.rowHeight);
    }
    function test_search() {
        const list = createTemporaryObject(directory, app);
        const field = findChild(list, "searchStations");
        function check(query, ids) {
            field.text = query;
            compare(list.matches, ids, query);
        }
        compare(list.searchIndex, null);
        check("  Red   soX ", ["weei-fm"]);
        compare(list.usualTeams.wfan, ["nfl:19", "mlb:10"]);
        const index = list.searchIndex;
        check("Boston Red Sox", ["weei-fm"]);
        verify(list.searchIndex === index);
        check("NYY", ["wfan"]);
        check("Giants", ["wfan", "knbr-am"]);
        check("Giants San Francisco", ["knbr-am"]);
        check("NFL Giants", ["wfan"]);
        check("New York Giants", ["wfan"]);
        check("Giants Yankees", []);
        check("England", ["custom-x"]);
        check("Boston", ["weei-fm", "wbz-fm"]);
        compare(Object.keys(list.teamHits), []);
        check("guide UK", ["custom-x"]);
        check("private", []);
        check("hidden", []);
        check("Montreal Canadiens", []);
        verify(list.teamHits["tsn-690"].includes("Montréal"));
        check("Giants", ["wfan", "knbr-am"]);
        list.favoritesOnly = true;
        compare(list.matches, ["wfan"]);
        list.favoritesOnly = false;
        list.filter = "News";
        compare(list.matches, []);
        list.filter = "Recent";
        compare(list.matches, ["knbr-am", "wfan"]);
        compare(chosenId, "");
    }
    function test_accentsAndPublicFields() {
        const stations = {x: {name: "Radio Montréal", website: "https://example.com/public?secret=1#note"}};
        const index = Search.indexStations(stations);
        for (const cache of [null, index]) {
            for (const term of ["montreal", "Montréal", "public radio"])
                compare(Search.matches(stations, ["x"], "All", term, [], false, {}, cache), ["x"]);
            for (const term of ["secret", "note"])
                compare(Search.matches(stations, ["x"], "All", term, [], false, {}, cache), []);
        }
    }
    function test_listings() {
        const list = createTemporaryObject(directory, app);
        findChild(list, "searchStations").text = "Red Sox";
        const game = {a:"mlb:2", b:"mlb:10", live:true};
        const feed = {station:"wbz-fm", side:"away", reason:"MLB listing"};
        for (const change of [{issue:"region"}, {failed:true}, {review:true}, {side:"national"},
                              {side:"home"}, {reason:"Saved for team"}]) {
            session.radio.onAir = [{game, feeds:[Object.assign({}, feed, change)]}];
            compare(list.matches, ["weei-fm"]);
        }
        for (const change of [{masked:true}, {stale:true}, {state:"Partial"}]) {
            session.radio.onAir = [{game:Object.assign({}, game, change), feeds:[feed]}];
            compare(list.matches, ["weei-fm"]);
        }
        session.radio.onAir = [{game, feeds:[feed]}];
        compare(list.matches, ["weei-fm", "wbz-fm"]);
        verify(list.teamHits["wbz-fm"].includes("Listed"));
        session.radio.showContext = false;
        compare(list.matches, ["weei-fm"]);
    }
    function test_stationSchedule() {
        const today = {id:"now", live:true}
        const later = {id:"later", status:"scheduled", start:1000}
        const feed = {station:"weei-fm", reason:"Team radio"}
        const radio = {showContext:true, liveRows:{later, today}, reportToday: () => ({feeds:[feed]})}
        const visible = () => Search.todaysGames(radio, "weei-fm").map(row => row.game.id)
        compare(visible(), ["now", "later"])
        for (const change of [{masked:true}, {stale:true}, {state:"Partial"}, {status:"final"}]) {
            radio.liveRows.later = Object.assign({}, later, change)
            compare(visible(), ["now"])
        }
        for (const change of [{failed:true}, {review:true}, {issue:"local"}, {station:"wfan"}, {reason:"Saved for team"}]) {
            radio.reportToday = () => ({feeds:[Object.assign({}, feed, change)]})
            compare(visible(), [])
        }
        radio.showContext = false
        radio.reportToday = () => { fail("Disabled game context must not query a feed") }
        compare(visible(), [])
    }

    function test_details() {
        const list = createTemporaryObject(directory, app);
        findChild(list, "searchStations").text = "Red Sox";
        tryVerify(() => !!findChild(list, "stationInfo-weei-fm"));
        verify(findChild(list, "stationContext-weei-fm").text.includes("Boston Red Sox"));
        const button = findChild(list, "stationInfo-weei-fm");
        verify(button.visible && button.activeFocusOnTab);
        findChild(list, "station-weei-fm").forceActiveFocus();
        keyClick(Qt.Key_Tab);
        verify(button.activeFocus);
        session.radio.onAir = [];
        verify(button.activeFocus);
        keyClick(Qt.Key_Return);
        compare(opened, "weei-fm");
        opened = "";
        keyClick(Qt.Key_Space);
        compare(opened, "weei-fm");
        compare(chosenId, "");
    }
    function test_pairing() {
        const list = createTemporaryObject(directory, app, {pairing:true});
        const search = findChild(list, "pairingSearch");
        search.text = "Yankees";
        tryVerify(() => !!findChild(list, "stationInfo-wfan"));
        verify(!findChild(list, "stationInfo-wfan").visible);
        search.forceActiveFocus();
        keyClick(Qt.Key_Return);
        compare(chosenId, "wfan");
        compare(opened, "");
    }
}
