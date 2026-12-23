import QtQuick
import QtTest
import "../../ui" as Ui
import "../../ui/DailyAgenda.js" as Agenda

TestCase {
    id: app
    name: "DailyAgenda"
    when: windowShown
    visible: true
    width: 1200
    height: 720
    property string typeface: Qt.application.font.family
    property color mint: "#7df4d2"
    property string overlay: ""
    property string target: ""
    readonly property double now: new Date(2030, 3, 20, 12).getTime()
    function stamp(minutes) { return new Date(now + minutes * 60000).toISOString(); }
    function openGameDay(id) { target = id; }
    function openLiveGame(id, day, details) { target = "today-" + id; }
    readonly property var game: ({id: "mlb:9", league: "mlb", a: "a", b: "b", status: "scheduled", start: now + 3600000})
    property var daily: ({alerts: true, reminders: true, reminderMinutes: 15, prefs: {}, quietAt: () => false})
    property QtObject radio: QtObject {
        property var liveRows: ({x: app.game})
        property bool spoilerMode: false
        function failed(station) { return false; }
        function resolveToday(id) { return {feeds: [{station: "s"}], shared: [], conflicts: []}; }
    }
    property QtObject catalog: QtObject {
        function leagueName(id) { return id.toUpperCase(); }
        property string dateKey: ""
        property var teams: ({a: {name: "A"}, b: {name: "B"}})
        property var stations: ({s: {name: "Game Radio"}})
        property var favoriteTeams: ["a", "b"]
        property var watches: ({"mlb:9": app.now + 7200000})
        property var source: ({nowMs: app.now, liveGames: [{id: "mlb:9", league: "mlb", awayTeam: {id:"a"}, homeTeam: {id:"b"}}],
            liveStatusByLeague: {mlb: {state: "fresh"}}})
    }
    readonly property var session: ({radio, catalog})
    property QtObject dvr: QtObject {
        property var schedules: []
        property var recordings: []
        function title(row) { return row?.stationName || ""; }
        function showLibrary(tab, id = "") { app.target = tab + id; }
    }
    Component { id: panel; Ui.DailyAgenda { width: 680; height: 460 } }

    function test_order() {
        const rows = {g: game, live: {id:"live", a:"c", b:"d", live:true},
            expired: {id:"expired", a:"x", b:"y"}, other: {id:"other", a:"j", b:"k"}};
        const schedules = [{id:"booked", enabled:true, teamGame:game.id, nextCaptureStart:stamp(55)},
            {id:"radio", enabled:true, nextCaptureStart:stamp(20)}, {id:"tomorrow", enabled:true, nextStart:stamp(800)},
            {id:"paused", enabled:false, nextStart:stamp(4)}];
        const recordings = [{id:"a", status:"recording", startedAt:stamp(-10)},
            {id:"b", showId:"split", status:"complete", endedAt:stamp(-30)},
            {id:"c", showId:"split", status:"partial", endedAt:stamp(-60)},
            {id:"old", status:"complete", endedAt:stamp(-1500)}];
        const result = Agenda.timeline(rows, ["a", "b"], {live:now + 1, expired:now, "mlb:9":now + 1}, schedules, recordings, now);
        compare(result.map(row => row.id), ["game-live", "recording-a", "schedule-radio", "game-mlb:9", "recording-b"]);
        compare(result[3].schedule.id, "booked");
    }
    function test_week() {
        const today = "2030-04-20";
        const slot = (id, day, minute) => Object.assign({}, game, {id, day, league:"MLB",
            start: minute ? now + minute * 60000 : 0});
        const live = {"mlb:9": game};
        const rows = Agenda.weekGames(live, [slot("mlb:100", today, 60),
            slot("mlb:2", "2030-04-21", 0), slot("mlb:3", "2030-04-21", 1500),
            slot("mlb:4", "2030-04-26", 8650), slot("mlb:5", "2030-04-27", 10100)], today);
        const bookings = [{id:"a", enabled:true, teamGame:"mlb:100", nextCaptureStart:stamp(40)},
            {id:"b", enabled:true, teamGame:"mlb:3", nextStart:stamp(1500)},
            {id:"c", enabled:true, nextStart:stamp(1400)},
            {id:"d", enabled:true, nextStart:new Date(2030, 3, 27).toISOString()}];
        const result = Agenda.timeline(rows, ["a","b"], {}, bookings, [], now, true);
        compare(result.map(r => r.id), ["game-mlb:9","schedule-c","game-mlb:3","game-mlb:2","game-mlb:4"]);
        compare(result[0].schedule.id, "a");
        compare(result[2].schedule.id, "b");
        compare(result[1].day, "2030-04-21");
        verify(!game.scheduleId);
        const split = Agenda.weekGames(live, [slot("mlb:7", today, 60), slot("mlb:8", today, 60)], today);
        verify(!split[game.id].scheduleId);
    }
    function test_reminder() {
        compare(Agenda.reminder(game, catalog, daily, now), now + 45 * 60000);
        const early = Object.assign({}, daily, {prefs: {teamAlerts: {a: {reminders:true, reminderMinutes:30}}}});
        compare(Agenda.reminder(game, catalog, early, now), now + 30 * 60000);
        const muted = Object.assign({}, daily, {quietAt: ms => ms > now});
        compare(Agenda.reminder(game, catalog, muted, now), 0);
        compare(Agenda.reminder(Object.assign({}, game, {stale:true}), catalog, daily, now), 0);
        compare(Agenda.reminder(game, catalog, daily, now + 46 * 60000), 0);
    }
    function test_panel() {
        const view = createTemporaryObject(panel, app);
        verify(view);
        const list = findChild(view, "dailyAgendaList");
        tryCompare(list, "count", 1);
        tryVerify(() => !!list.currentItem);
        verify(list.currentItem.hint.includes("MLB"));
        verify(list.currentItem.hint.includes("Game Radio"));
        verify(list.currentItem.hint.includes("Reminder"));
        list.forceActiveFocus();
        keyClick(Qt.Key_Return);
        compare(target, game.id);
        radio.liveRows = {x: {id: game.id, a:"a", b:"b", masked:true}};
        verify(list.currentItem.hint.includes("Score protected"));
        verify(!list.currentItem.hint.includes("Game Radio"));
        verify(!list.currentItem.hint.includes("Reminder"));
        catalog.dateKey = "20300418";
        list.currentItem.clicked();
        compare(target, "today-" + game.id);
        view.width = 1100;
        radio.liveRows = {};
        dvr.recordings = [{id:"last", status:"partial", endedAt:stamp(-30), stationName:"Radio A"}];
        tryVerify(() => !!list.currentItem?.hint.includes("Radio A"));
        list.currentItem.clicked();
        compare(target, "Recordingslast");
        findChild(view, "dailyAgendaSchedules").clicked();
        compare(target, "Schedules");
        findChild(view, "dailyAgendaAlerts").clicked();
        compare(overlay, "Daily");
    }
}
