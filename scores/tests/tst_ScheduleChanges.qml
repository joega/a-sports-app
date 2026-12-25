import QtQuick
import QtTest
import "../../ui" as Ui
import "../../ui/ScheduleChanges.js" as Changes

TestCase {
    id: app
    name: "ScheduleChanges"
    when: windowShown
    width: 1310
    height: 990
    visible: true
    property string typeface: "sans-serif"
    property color mint: "#7df4d2"
    readonly property bool highContrast: false
    readonly property bool motion: false
    readonly property Ui.Design design: Ui.Design {}
    function accentFill(alpha, original) { return original ?? Qt.rgba(mint.r, mint.g, mint.b, alpha / 255); }
    property color dialogShade: "#ad061020"
    property color dialogSurface: "#fc10263c"
    property color divider: "#39ffffff"
    property string overlay: ""
    Item { id: stage; property real unit: 1 }
    readonly property double now: Date.parse("2028-02-29T13:00:00Z")
    readonly property var row: ({id: "saved", gameId: "nhl:12", kind: "once", enabled: true,
        stationId: "a", stationName: "Radio A", label: "Secret score 3–2", date: "2028-02-29",
        startTime: "23:00", endTime: "01:45", timezone: "UTC", preRollSeconds: 123, postRollSeconds: 450,
        nextStart: "2028-02-29T23:00:00Z", nextCaptureStart: "2028-02-29T22:57:57Z",
        nextCaptureEnd: "2028-03-01T01:52:30Z"})
    property var game
    property var health
    property var slate
    property var session: ({
        stationId: "a", favorites: [], presets: [], recentStations: [], player: {playing: true},
        radio: {liveRows: {"nhl:12": {masked: dvr.masked}}},
        catalog: {teams: {}, stationIds: ["a", "b"], stations: {a: {name: "Radio A"}, b: {name: "Radio B"}},
            source: {nowMs: now, liveStatusByLeague: {nhl: health}, cache: {"nhl:20280229": slate}}}
    })
    property var dvr: QtObject {
        property var draft
        property var schedules: [app.row]
        property var state: ({activeCount: 0})
        property var settings: ({concurrency: 2})
        property var teams: ({problem: ""})
        property var recordings: []
        property bool available: true
        property bool masked: false
        property bool busy: false
        property string error: ""
        property string action: ""
        property var fields
        property var listings
        property var service: ({
            gameWindow: (start, length, zone) => {
                if (start === Date.parse("2028-03-01T00:30:00Z") && length === 180 && zone === "America/New_York")
                    return {date: "2028-02-29", startTime: "19:30", endTime: "22:30"};
                return {};
            }
        })
        property var preview: ({revision: 42, schedule: app.row, preflight: {estimatedBytes: 48000}})
        signal completed(string action, bool success)
        function title(r) { return r.label; }
        function listedStations(id, today) { return id === "nhl:12" && today ? listings : []; }
        function editSchedule(r) { draft = Object.assign({}, r, {mode: r.kind}); }
        function send(a, f) { action = a; fields = f; return true; }
    }
    Component { id: schedules; Ui.Schedules { width: 1200; height: 560 } }
    Component { id: recording; Ui.RecordDialog { anchors.fill: parent } }

    function init() {
        failOnWarning(/.*/);
        game = {id: "nhl:12", startTime: "2028-03-01T00:30:00Z", status: "scheduled"};
        health = {state: "fresh", date: "20280229", updatedAt: now - 5000};
        slate = Qt.binding(() => ({hasData: true, games: [game]}));
        dvr.listings = ["b"];
        dvr.masked = false;
        dvr.action = "";
        dvr.draft = null;
    }

    function test_reviewAndSave() {
        const page = createTemporaryObject(schedules, app);
        const edit = findChild(page, "editSchedule-saved");
        compare(edit.text, "Review");
        verify(findChild(page, "scheduleChange-saved").text.includes("Booked for"));
        verify(findChild(page, "scheduleBroadcast-saved").text.includes("Radio B"));
        edit.clicked();
        const form = createTemporaryObject(recording, app);
        compare(form.row.startTime, "23:00");
        compare(form.row.stationId, "a");
        form.submit();
        compare(dvr.action, "");
        findChild(form, "useNewGameTime").clicked();
        compare(form.row.date, "2028-03-01");
        compare(form.row.startTime, "00:30");
        compare(form.row.endTime, "03:15");
        compare(form.row.timezone, "UTC");
        compare(form.row.stationId, "a");
        findChild(form, "useListedStation").clicked();
        compare(dvr.action, "");
        compare(session.stationId, "a");
        compare(row.stationId, "a");
        compare(row.startTime, "23:00");
        form.submit();
        compare(dvr.action, "preflight");
        dvr.completed("preflight", true);
        form.submit();
        compare(dvr.action, "schedule");
        compare(dvr.fields.revision, 42);
        compare(dvr.fields.protectGame, false);
        compare(dvr.fields.schedule.stationId, "b");
        compare(dvr.fields.schedule.preRollSeconds, 123);
        compare(dvr.fields.schedule.postRollSeconds, 450);
        compare(dvr.fields.schedule.gameId, row.gameId);
        compare(dvr.fields.schedule.autoExtend, false);
        compare(dvr.fields.schedule.label, row.label);
    }

    function test_protectedEdit() {
        dvr.masked = true;
        const page = createTemporaryObject(schedules, app);
        compare(Changes.reviews(app).length, 0);
        verify(!findChild(page, "scheduleTitle-saved").text.includes("Secret"));
        verify(!findChild(page, "scheduleChange-saved").visible);
        verify(!findChild(page, "scheduleBroadcast-saved").visible);
        findChild(page, "editSchedule-saved").clicked();
        const form = createTemporaryObject(recording, app);
        compare(findChild(form, "recordTitle").text, "");
        verify(!form.changed);
        verify(!form.alternative);
        findChild(form, "scheduleLate").text = "1200";
        form.submit();
        compare(dvr.action, "preflight");
        compare(dvr.fields.schedule.label, row.label);
        compare(dvr.fields.schedule.postRollSeconds, 1200);
    }

    function test_savedZoneAndEditedDuration() {
        dvr.editSchedule(Object.assign({}, row, {timezone: "America/New_York", startTime: "18:00", endTime: "20:45"}));
        const form = createTemporaryObject(recording, app);
        findChild(form, "scheduleEnd").text = "21:00";
        form.useNewTime();
        compare(form.row.timezone, "America/New_York");
        compare(form.row.date, "2028-02-29");
        compare(form.row.startTime, "19:30");
        compare(form.row.endTime, "22:30");
        compare(dvr.action, "");
    }

    function test_keepAndRefresh() {
        dvr.editSchedule(row);
        const form = createTemporaryObject(recording, app);
        findChild(form, "keepGameTimes").clicked();
        form.submit();
        compare(dvr.fields.schedule.startTime, row.startTime);
        compare(dvr.fields.schedule.stationId, row.stationId);
        dvr.completed("preflight", true);
        verify(form.reviewed);
        health = Object.assign({}, health, {state: "stale"});
        verify(!form.reviewed);
        verify(!form.changed);
        verify(!form.alternative);
        compare(dvr.action, "preflight");
    }

    function test_statusOnly() {
        const page = createTemporaryObject(schedules, app);
        for (const status of ["postponed", "canceled"]) {
            game = {id: row.gameId, status, statusDetail: "Secret score"};
            const info = Changes.reviews(app)[0];
            compare(info.status, status);
            compare(info.stationId, "");
            compare(info.start, 0);
            const text = findChild(page, "scheduleChange-saved").text;
            verify(text.includes(status));
            verify(!text.includes("Secret"));
            findChild(page, "editSchedule-saved").clicked();
            const form = createTemporaryObject(recording, app);
            verify(findChild(form, "scheduleStatusChange").text.includes(status));
            verify(form.armed);
            verify(!form.changed);
            compare(dvr.action, "");
        }
    }

    function test_unchangedAndUnreliable() {
        compare(Changes.reviews(app).length, 1);
        for (const patch of [{enabled: false}, {kind: "weekly"}, {teamGame: row.gameId},
                             {gameId: ""}, {nextCaptureStart: "2028-02-29T12:59:00Z"}])
            compare(Changes.inspect(app, Object.assign({}, row, patch)), null);
        game = Object.assign({}, game, {startTime: row.nextStart});
        compare(Changes.reviews(app)[0].stationId, "b");
        dvr.listings = ["a", "b"];
        compare(Changes.reviews(app).length, 0);
        dvr.listings = ["b"];
        for (const patch of [{games: []}, {games: [game, game]}, {incomplete: true}, {stale: true},
                             {games: [Object.assign({}, game, {timeKnown: false})]},
                             {games: [Object.assign({}, game, {status: "postponed", statusDetail: "Rain Delay"})]},
                             {games: [Object.assign({}, game, {status: "final"})]}]) {
            slate = Object.assign({hasData: true, games: [game]}, patch);
            compare(Changes.reviews(app).length, 0);
        }
    }
}
