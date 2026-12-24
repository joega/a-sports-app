import QtQuick
import QtTest
import "../../ui" as Ui

TestCase {
    id: app
    name: "Notifications"
    when: windowShown
    visible: true
    width: 860
    height: 660
    property bool liveMode: true
    property bool compact: false
    property string notice: ""
    property string overlay: ""
    property string typeface: Qt.application.font.family
    property color mint: "#7df4d2"
    property string target: ""
    property var gameAlerts: ({})
    property QtObject profile: QtObject {
        property var data: ({})
        property bool writable: true
        property int writes: 0
        function noticeHistory() { return data; }
        function saveNoticeHistory(history) {
            ++writes;
            if (writable)
                data = JSON.parse(JSON.stringify(history));
            return writable;
        }
    }
    property QtObject radio: QtObject {
        property bool spoilerMode: false
        property bool protectionUnsaved: false
        property var liveRows: ({"nhl:1": {a:"nhl:2", b:"nhl:3"}})
        function standingsHidden(league) { return spoilerMode; }
    }
    readonly property var session: ({radio, catalog: {teams: {"nhl:2":{name:"Bears"}, "nhl:3":{name:"Hawks"}},
        stations: {s:{custom:true, name:"private station"}}, leagueName: id => id.toUpperCase()}})
    property QtObject dvr: QtObject {
        property var recordings: []
        property bool recordingNotifications: false
        property bool reachable: true
        property bool managed: false
        property double snapshotTime: 0
        property var state: ({})
        function showReliability() { app.target = "Reliability"; }
        readonly property bool masked: app.radio.spoilerMode
        function showLibrary(tab, id) { app.target = tab + id; }
    }
    function openLiveGame(id, day, details) { target = id + day; }
    function recording(id, status, ms) {
        return {id:id.repeat(32), status, stationId:"s", endedAt:new Date(ms).toISOString(), label:"private title",
            streamUrl:"https://example.org/private", reason:"private folder"};
    }
    Component { id: history; Ui.NoticeHistory { owner: app } }
    Component { id: banner; Ui.RecordingBanner {} }
    Component { id: panel; Ui.NotificationList { width:796; height:540 } }

    function init() {
        failOnWarning(/.*/);
        target = "";
        profile.data = {};
        profile.writes = 0;
        profile.writable = true;
        radio.spoilerMode = false;
        dvr.recordings = [];
        dvr.recordingNotifications = false;
        dvr.reachable = true;
        dvr.managed = false;
        dvr.state = {revision:1, recordings:[]};
        app.notice = "";
        app.overlay = "";
        app.compact = false;
    }
    function publish(rows, options = {}) {
        dvr.snapshotTime = Date.now();
        dvr.recordings = rows;
        dvr.state = Object.assign({revision:dvr.state.revision + 1, recordings:rows,
            activeCount:rows.filter(r => r.status === "recording").length}, options);
        wait(0);
    }
    function test_banner() {
        const view = createTemporaryObject(banner, app);
        verify(view);
        const open = findChild(view, "openRecordingNotice");
        const row = recording("a", "recording", Date.now());
        row.startedAt = row.endedAt;
        publish([recording("b", "complete", Date.now())]);
        compare(view.event, null);
        dvr.recordingNotifications = true;
        wait(0);
        compare(view.event, null);
        publish([row], {activeCount:0});
        compare(view.event, null);
        publish([row]);
        tryCompare(view, "visible", true);
        verify(open.text.includes("started"));
        verify(!open.hint.includes("private"));
        app.notice = "reminder";
        verify(!view.visible);
        app.notice = "";
        radio.spoilerMode = true;
        compare(open.text, "Recording update  ·  Library ›");
        open.clicked();
        compare(target, "Recordings" + row.id);
        radio.spoilerMode = false;
        publish([row]);
        compare(view.event, null);
        publish([recording("a", "partial", Date.now())]);
        tryVerify(() => open.text.includes("Partial"));
        findChild(view, "dismissRecordingNotice").clicked();
        publish([], {error:"private folder"});
        tryVerify(() => open.text.includes("attention"));
        open.clicked();
        compare(target, "Reliability");
        publish([], {error:"other error"});
        compare(view.event, null);
        publish([recording("a", "missed", Date.now())]);
        tryVerify(() => open.text.includes("missed"));
        dvr.recordingNotifications = false;
        compare(view.event, null);
    }
    function test_reconnectAndNativeDelivery() {
        dvr.recordingNotifications = true;
        dvr.managed = true;
        dvr.snapshotTime = Date.now();
        const view = createTemporaryObject(banner, app);
        const nativeOptions = {notifications:"ready", options:{notifyOutcomes:true}};
        publish([recording("b", "missed", Date.now())], nativeOptions);
        compare(view.event, null);
        const active = recording("a", "recording", Date.now());
        active.startedAt = active.endedAt;
        publish([active], {notifications:"ready", options:{notifyStarts:true}});
        compare(view.event, null);
        publish([recording("c", "complete", Date.now() - 60000)]);
        compare(view.event, null);
        dvr.reachable = false;
        publish([recording("d", "complete", Date.now())]);
        dvr.reachable = true;
        wait(0);
        compare(view.event, null);
        view.previous.received -= 11000;
        publish([recording("e", "error", Date.now())]);
        compare(view.event, null);
        app.compact = true;
        publish([recording("f", "error", Date.now())], {notifications:"unavailable", options:nativeOptions.options});
        tryVerify(() => view.event?.type === "error");
        compare(view.event.id, "f".repeat(32));
        publish([recording("a", "complete", Date.now())], {revision:1});
        compare(view.event, null);
    }
    function test_restartAndClear() {
        const stamp = Date.now() - 50000;
        dvr.recordings = [recording("a", "missed", stamp), recording("b", "recording", stamp)];
        const first = createTemporaryObject(history, app);
        compare(first.rows.length, 1);
        first.addGame("nhl:1", "game-start", "20260401");
        verify(!JSON.stringify(profile.data).includes("private"));
        compare(profile.writes, 2);
        first.syncRecordings();
        compare(profile.writes, 2);
        const copy = createTemporaryObject(history, app);
        compare(copy.rows.length, 2);
        copy.clear();
        const clean = createTemporaryObject(history, app);
        compare(clean.rows.length, 0);
        profile.writable = false;
        clean.addGame("nhl:1", "game-final", "20260401");
        verify(clean.saveFailed);
        compare(profile.data.rows.length, 0);
        compare(clean.rows.length, 1);
    }
    function test_limit() {
        const model = createTemporaryObject(history, app);
        model.addGame("nhl:1", "game-start", "20260401");
        for (let i = 0; i < 100; ++i)
            model.addGame("nhl:1", "score-change", "20260401");
        compare(profile.data.rows.length, 100);
        verify(!model.rows.some(r => r.type === "game-start"));
        radio.spoilerMode = true;
        model.addGame("nhl:1", "game-final", "20260401");
        compare(profile.writes, 101);
    }
    function test_view() {
        const model = createTemporaryObject(history, app);
        gameAlerts = {notices:model};
        model.addGame("nhl:1", "pregame-reminder", "20260401");
        dvr.recordings = [recording("a", "partial", Date.now() - 5000)];
        tryVerify(() => model.rows.length === 2);
        const view = createTemporaryObject(panel, app);
        verify(view);
        const search = findChild(view, "notificationSearch");
        const list = findChild(view, "notifications");
        tryCompare(list, "count", 2);
        search.text = "bears";
        compare(list.count, 1);
        verify(list.currentItem.hint.includes("Pregame reminder"));
        list.forceActiveFocus();
        keyClick(Qt.Key_Return);
        compare(target, "nhl:120260401");
        radio.spoilerMode = true;
        compare(list.count, 0);
        search.text = "reminder";
        compare(list.count, 0);
        search.clear();
        compare(list.count, 2);
        verify(!list.currentItem.hint.includes("Hawks"));
        radio.spoilerMode = false;
        search.text = "partial";
        compare(list.count, 1);
        verify(!list.currentItem.hint.includes("private"));
        list.currentItem.clicked();
        compare(target, "Recordings" + "a".repeat(32));
        dvr.recordings = [];
        tryVerify(() => list.currentItem.hint.includes("Reliability"));
        list.currentItem.clicked();
        compare(target, "Reliability");
        const clear = findChild(view, "clearNotifications");
        clear.clicked();
        compare(model.rows.length, 2);
        clear.clicked();
        compare(model.rows.length, 0);
        compare(search.text, "");
        view.destroy();
        wait(0);
    }
}
