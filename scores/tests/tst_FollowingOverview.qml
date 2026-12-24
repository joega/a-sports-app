import QtQuick
import QtTest
import "../../ui" as Ui

TestCase {
    id: app
    name: "FollowingOverview"
    visible: true
    when: windowShown
    width: 900
    height: 150
    property font defaultFont
    readonly property string typeface: defaultFont.family
    property color mint: "#7df4d2"
    property string overlay: ""
    readonly property double now: new Date(2030, 3, 20, 12).getTime()
    readonly property var game: ({id:"g", a:"a", b:"b", status:"scheduled", start:now + 3600000, tv:"Sports TV"})
    readonly property var session: ({catalog, radio})
    property var catalog: QtObject {
        property var source: ({nowMs:app.now, liveGames:[app.game]})
        property var favoriteTeams: ["a"]
        property var watches: ({})
        property var teams: ({a:{code:"ABC"}, b:{code:"DEF"}})
        property var stations: ({s:{shortName:"Sports FM"}})
    }
    property var radio: QtObject {
        property var liveRows: ({})
        property bool spoilerMode: false
        property var feeds: []
        function reminderFeeds(id) { return feeds; }
    }
    property var dvr: QtObject {
        property bool masked: false
        property var week: ({scheduled:[], conflicts:[]})
        property var capacity: ({shortfall:0})
        property var reviews: []
        function showLibrary(tab) { app.overlay = tab; }
    }
    Component {
        id: strip
        Ui.FollowingOverview {
            width: 660
            onOpenAgenda: app.overlay = "DailyAgenda"
        }
    }
    function init() {
        overlay = "";
        radio.liveRows = {g: game};
        radio.spoilerMode = false;
        radio.feeds = [{station:"s", reason:"Team radio"}];
        dvr.masked = false;
        dvr.week = {scheduled:[], conflicts:[]};
        dvr.reviews = [];
        dvr.capacity = {shortfall:0};
    }
    function test_game() {
        radio.liveRows = {stale:Object.assign({}, game, {id:"stale", stale:true, start:now + 1}),
            unrelated:Object.assign({}, game, {id:"other", a:"z", start:now + 2}),
            late:Object.assign({}, game, {id:"late", start:now + 7200000}), g:game};
        const view = createTemporaryObject(strip, app);
        compare(view.count, 1);
        compare(view.game.id, "g");
        verify(view.summary.includes("ABC at DEF"));
        verify(view.summary.includes("Sports FM (unconfirmed)"));
        radio.feeds = [{station:"s", note:"Regional restriction"}];
        verify(view.summary.includes("Sports TV"));
        verify(!view.summary.includes("Sports FM"));
        findChild(view, "followingNextGame").clicked();
        compare(overlay, "DailyAgenda");
        radio.liveRows = {g:Object.assign({}, game, {masked:true})};
        compare(view.summary, "");
        radio.spoilerMode = true;
        radio.liveRows = {g:game};
        compare(view.summary, "");
    }
    function test_review() {
        const slot = (name, minutes) => ({enabled:true, label:"Sensitive", stationName:name,
            nextCaptureStart:new Date(now + minutes * 60000).toISOString()});
        dvr.week = {scheduled:[slot("Late", 90), slot("Past", -10), slot("First", 45)], conflicts:[{}]};
        dvr.capacity = {shortfall:125};
        dvr.reviews = [{}];
        const view = createTemporaryObject(strip, app);
        compare(view.count, 3);
        verify(view.summary.includes("First"));
        verify(!view.summary.includes("Sensitive"));
        verify(view.summary.includes("Recording conflict"));
        verify(view.summary.includes("Low storage"));
        const action = findChild(view, "followingAttention");
        tryCompare(view, "height", 58);
        const recording = findChild(view, "followingNextBooking");
        tryVerify(() => recording.x > 0 && recording.x + recording.width < action.x
            && action.x + action.width <= view.width + 1);
        action.forceActiveFocus();
        keyClick(Qt.Key_Return);
        compare(overlay, "Schedules");
        dvr.masked = true;
        verify(!view.summary.includes("Game changed"));
        action.clicked();
        compare(overlay, "RecordingWeek");
        overlay = "";
        findChild(view, "followingNextBooking").clicked();
        compare(overlay, "RecordingWeek");
    }
}
