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
    property string target: ""
    function openGameDay(id) { target = id; }
    function showAgendaDetails(row, context, freshness) { target = row.id + "-" + context.date; }
    property var schedule: QtObject {
        property string today: "2030-04-20"
        property int favoriteLimit: 5
        property var games: []
        property bool stale: false
        function table(scope) { return {games, stale}; }
    }
    property var catalog: QtObject {
        property var source: ({nowMs:app.now, liveGames:[app.game], teamCatalog:[{id:"a"}], schedule:app.schedule})
        property var enabledLeagues: ["a"]
        property string dateKey: ""
        function row(g, today, status) { return Object.assign({}, g, {gameDay:status.date, stale:status.state === "stale"}); }
        property var favoriteTeams: ["a"]
        property var watches: ({})
        property var teams: ({a:{code:"ABC"}, b:{code:"DEF"}})
        property var stations: ({s:{shortName:"Sports FM"}})
    }
    property var radio: QtObject {
        property var liveRows: ({})
        property bool spoilerMode: false
        property bool hidden: false
        function standingsHidden(id) { return hidden; }
        property var feeds: []
        function reminderFeeds(id) { return feeds; }
    }
    property var dvr: QtObject {
        property bool masked: false
        property var week: ({scheduled:[], conflicts:[]})
        property var capacity: ({shortfall:0})
        property var reviews: []
        property var recordings: []
        property string savedId: ""
        function title(row) { return masked ? row.stationName : row.label; }
        function showLibrary(tab, id = "") { app.overlay = tab; app.target = id; }
    }
    Component {
        id: strip
        Ui.FollowingOverview {
            width: 660
        }
    }
    function init() {
        overlay = "";
        target = "";
        schedule.games = [];
        schedule.stale = false;
        radio.hidden = false;
        dvr.recordings = [];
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
        compare(target, "g");
        radio.liveRows = {g:Object.assign({}, game, {masked:true})};
        compare(view.summary, "");
        radio.spoilerMode = true;
        radio.liveRows = {g:game};
        compare(view.summary, "");
    }
    function test_week() {
        const upcoming = Object.assign({}, game, {id:"later", start:now + 86400000, timeKnown:true, dateKey:"2030-04-21"});
        schedule.games = [Object.assign({}, upcoming, {id:"unknown", start:now + 7200000, timeKnown:false}), upcoming];
        const view = createTemporaryObject(strip, app);
        compare(view.game.id, "g");
        radio.liveRows = {};
        compare(view.game.id, "later");
        verify(view.summary.includes("Sports TV"));
        findChild(view, "followingNextGame").clicked();
        compare(target, "later-20300421");
        radio.hidden = true;
        compare(view.summary, "");
        radio.hidden = false;
        schedule.stale = true;
        compare(view.summary, "");
        schedule.stale = false;
        schedule.games = [Object.assign({}, upcoming, {dateKey:"2030-04-27"})];
        compare(view.summary, "");
    }
    function test_responsiveAction() {
        const view = createTemporaryObject(strip, app, {width:940});
        const action = findChild(view, "followingNextGame");
        const summary = view.summary;
        for (const width of [940, 400, 619, 620, 1120]) {
            view.width = width;
            compare(action.wide, width >= 620);
            compare(view.summary, summary);
            tryCompare(view, "height", 58);
            compare(action.width, width);
        }
        radio.spoilerMode = true;
        verify(!action.visible);
        compare(view.summary, "");
    }
    function test_recordings() {
        const part = {showId:"show", label:"Sensitive", stationName:"FM", playable:true,
            showResumeId:"p2", showResumeState:"resume"};
        dvr.recordings = [Object.assign({}, part, {id:"p2", showPart:2}), Object.assign({}, part, {id:"p1", showPart:1}),
            {id:"active", status:"recording", label:"Sensitive live", stationName:"AM"},
            {id:"done", playable:true, playbackCompleted:true}, {id:"unplayed", playable:true}];
        dvr.week = {scheduled:[{enabled:true, nextStart:new Date(now + 60000).toISOString()}], conflicts:[{}]};
        const view = createTemporaryObject(strip, app, {width:870});
        compare(view.count, 5);
        verify(view.summary.includes("Sensitive live"));
        const summary = view.summary;
        const next = findChild(view, "followingNextGame");
        const resume = findChild(view, "followingContinue");
        view.width = 700;
        tryCompare(next, "displayDetail", "ABC at DEF");
        compare(resume.displayHeading, "Continue");
        verify(next.hint.includes("Sports FM (unconfirmed)"));
        verify(resume.hint.includes("Continue listening"));
        compare(view.summary, summary);
        view.width = 1700;
        tryVerify(() => next.displayDetail.includes("Sports FM (unconfirmed)"));
        compare(view.summary, summary);
        view.width = 870;
        dvr.masked = true;
        verify(!view.summary.includes("Sensitive"));
        verify(view.summary.includes("FM"));
        tryVerify(() => findChild(view, "followingAttention").x > 0 && view.children.every(c => c.x + c.width <= view.width + 1));
        findChild(view, "followingRecording").clicked();
        compare(overlay, "Recordings");
        compare(target, "active");
        findChild(view, "followingContinue").clicked();
        compare(target, "p2");
        dvr.recordings = dvr.recordings.slice(3);
        compare(view.count, 3);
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
