import QtQuick
import QtTest
import "../../ui" as Ui
import "../../ui/RecordingReliability.js" as Reliability

TestCase {
    id: app
    name: "RecordingReliability"
    when: windowShown
    readonly property bool highContrast: false
    readonly property bool motion: false
    readonly property Ui.Design design: Ui.Design {}
    visible: true
    width: 1200
    height: 710
    property string typeface: Qt.application.font.family
    function accentFill(alpha) { return Qt.rgba(mint.r, mint.g, mint.b, alpha / 255); }
    property color mint: "#7df4d2"
    property string overlay: ""
    property string opened: ""
    property QtObject dvr: QtObject {
        property bool available: true
        property bool busy: false
        property bool masked: true
        property bool managed: false
        property string error: ""
        property string availabilityText: "Recorder unavailable"
        property int activeCount: state.activeCount
        property var nextSchedule: null
        property var recordings: []
        property var schedules: []
        property var settings: ({concurrency: 1, storageCapBytes: 8388608, freeSpaceReserveBytes: 1048576})
        property var state: ({activeCount: 0, usedBytes: 8388608})
        function title(row) { return masked ? row.stationName : row.label; }
        function showLibrary(tab, id = "") { app.opened = tab + id; }
    }
    Component { id: health; Ui.LibraryHealth { width: 866 } }
    Component { id: panel; Ui.RecordingReliability { width: 676; height: 450 } }

    function stamp(minutes) { return new Date(Date.UTC(2090, 2, 7, 10, minutes)).toISOString(); }
    function show(id, status) {
        return {id, status, label: "Hidden result", stationName: "Station",
            plannedStart: stamp(5), plannedEnd: stamp(55), captureStart: stamp(0), captureEnd: stamp(60)};
    }
    function rule(start, end) {
        return {enabled: true, label: "Hidden result", stationName: "Radio",
            nextStart: stamp(start + 1), nextCaptureStart: stamp(start), nextCaptureEnd: stamp(end)};
    }
    function test_history() {
        const a = Object.assign(show("a", "partial"), {showId: "retry", showPart: 1,
            durationSeconds: 600, endedAt: stamp(10), reason: "Stream interrupted", playable: true});
        const b = Object.assign(show("b", "complete"), {showId: "retry", showPart: 2,
            durationSeconds: 2940, startedAt: stamp(11), playable: true});
        const rows = [b, a, show("c", "complete"), show("d", "missed"), show("e", "error"),
            show("f", "missing"), show("g", "recording"),
            Object.assign(show("h", "partial"), {playable: true, reason: "stopped by user"})];
        const report = Reliability.history(rows);
        compare(report.rows.length, 7);
        for (const status of Object.keys(report.counts))
            compare(report.counts[status], 1);
        compare(report.rows[0].planned, 3600);
        compare(report.rows[0].seconds, 3540);
        compare(report.rows[0].row.id, "a");
        compare(report.rows[0].gap, 60);
        delete b.startedAt;
        verify(isNaN(Reliability.history(rows).rows[0].gap));
        b.status = "recording";
        compare(Reliability.history(rows).counts.recording, 2);
    }
    function test_stopHistory() {
        const stopped = Object.assign(show("a", "partial"), {playable: true, durationSeconds: 11,
            scheduleId: "weekly", reason: "stopped by user"});
        const issue = Object.assign(show("b", "missed"), {reason: "free-space reserve reached"});
        compare(Reliability.recent([stopped, issue]).issue.row.id, "b");
        compare(Reliability.recent([stopped]).issue, null);
        compare(Reliability.recent([stopped]).success, null);
        verify(Reliability.guidance(issue).includes("Storage"));
        const ruleRow = Object.assign(rule(80, 140), {id: "weekly", kind: "weekly"});
        verify(Reliability.recurring(stopped, [ruleRow]).includes("Next capture"));
        ruleRow.enabled = false;
        verify(Reliability.recurring(stopped, [ruleRow]).includes("paused"));
        ruleRow.kind = "once";
        compare(Reliability.recurring(stopped, [ruleRow]), "");
        const report = Reliability.history([stopped]);
        compare(report.rows[0].seconds, 11);
        compare(report.rows[0].gap, 0);
        compare(report.counts.stopped, 1);
        verify(report.rows[0].reason.includes("Control unknown"));
        stopped.reason = "stopped by user via Library";
        verify(Reliability.outcome(stopped).includes("from Library"));
        compare(Reliability.history([stopped]).counts.stopped, 1);
        stopped.reason = "stopped by user via compact player";
        verify(Reliability.outcome(stopped).includes("from compact player"));
        compare(Reliability.recent([stopped]).issue, null);
        compare(report.counts.partial, 0);
        const retry = Object.assign({}, stopped, {id: "retry", showId: "a", showPart: 2, endedAt: stamp(60)});
        stopped.reason = "stream or encoder interrupted";
        stopped.showPart = 1;
        const interrupted = Reliability.history([retry, stopped]).rows[0];
        compare(interrupted.status, "partial");
        verify(interrupted.reason.includes("stream") && interrupted.reason.includes("from compact player"));
        compare(Reliability.recent([retry, stopped]).issue.time, Date.parse(stamp(60)));
        stopped.reason = "stopped by user via Library; recording could not finish cleanly";
        verify(Reliability.outcome(stopped).includes("from Library; recording could not finish cleanly"));
        compare(Reliability.history([stopped]).counts.partial, 1);
        stopped.reason = "stopped by user; recording could not finish cleanly";
        compare(Reliability.history([stopped]).counts.partial, 1);
    }
    function test_earlyCaptureEnd() {
        const view = createTemporaryObject(panel, app);
        const first = Object.assign(show("a", "partial"), {playable: true, durationSeconds: 11.25,
            reason: "stopped by user", startedAt: "2090-03-07T10:00:02.125456789Z",
            endedAt: "2090-03-07T10:00:13.375123456Z", captureEnd: stamp(15), plannedEnd: stamp(15)});
        const entry = Reliability.history([first]).rows[0];
        verify(view.timing(entry).includes("Capture ended 14:47 early"));
        compare(entry.status, "stopped");
        const retry = Object.assign(show("b", "partial"), {showId: "a", parentId: "a",
            playable: true, startedAt: stamp(1), endedAt: stamp(58), durationSeconds: 3300});
        // Only the last part matters, including any change to its deadline.
        compare(Reliability.history([retry, first]).rows[0].early, 120);
        retry.endedAt = "2090-03-07T10:59:58Z";
        compare(Reliability.history([retry, first]).rows[0].early, 0);
        for (const end of ["", "invalid", stamp(0)]) {
            retry.endedAt = end;
            compare(Reliability.history([retry, first]).rows[0].early, 0);
        }
        retry.status = "recording";
        retry.endedAt = stamp(50);
        compare(Reliability.history([retry, first]).rows[0].early, 0);
    }
    function test_libraryHealth() {
        dvr.recordings = [];
        dvr.masked = true;
        dvr.state = {activeCount: 0, usedBytes: 1048576, schedulerReadiness: "idle"};
        const view = createTemporaryObject(health, app);
        verify(view);
        const saved = findChild(view, "libraryLastSuccess");
        const next = findChild(view, "libraryNextCapture");
        const issue = findChild(view, "libraryLastIssue");
        const storage = findChild(view, "libraryStorage");
        verify(!saved.enabled && !issue.enabled);
        compare(storage.value, "1 / 8 MiB");
        verify(view.status.includes("Idle"));
        const older = Object.assign(show("older", "complete"), {endedAt: stamp(12)});
        const latest = Object.assign(show("latest", "complete"), {endedAt: stamp(40)});
        const missed = Object.assign(show("missed", "missed"), {reason: "app was unavailable", captureStart: stamp(15)});
        const partial = Object.assign(show("partial", "partial"), {showId: "retry", showPart: 1,
            endedAt: stamp(44), reason: "Stream interrupted", playable: true});
        const retry = Object.assign(show("retry", "complete"), {showId: "retry", showPart: 2,
            endedAt: stamp(60), playable: true});
        dvr.recordings = [older, latest, missed];
        compare(issue.value, "app was unavailable");
        dvr.recordings = [retry, older, latest, partial, missed];
        dvr.nextSchedule = rule(80, 100);
        dvr.state = {activeCount: 0, usedBytes: 1048576, schedulerReadiness: "ready"};
        verify(view.status.includes("Next"));
        compare(saved.value, "Station");
        compare(next.value, "Radio");
        compare(issue.value, "Stream interrupted");
        for (const cell of [saved, next, issue])
            verify(!cell.hint.includes("Hidden result"));
        dvr.masked = false;
        for (const cell of [saved, next, issue])
            verify(cell.hint.includes("Hidden result"));
        saved.clicked();
        compare(opened, "Recordingslatest");
        issue.clicked();
        compare(opened, "Recordingspartial");
        next.clicked();
        compare(opened, "Schedules");
        storage.clicked();
        compare(overlay, "Storage");
        dvr.state = {activeCount: 0, usedBytes: 8388608, schedulerReadiness: "idle"};
        verify(view.warning.includes("cap reached"));
        dvr.state = {activeCount: 0, usedBytes: 0, schedulerReadiness: "folder"};
        verify(view.status.includes("folder"));
        dvr.recordings = [show("live", "recording")];
        verify(view.status.includes("Recording"));
        verify(view.status.includes("folder"));
        dvr.state = {activeCount: 1, usedBytes: 0, schedulerReadiness: "ready"};
        verify(view.status.includes("Station"));
        verify(!saved.enabled && !issue.enabled);
        dvr.masked = true;
        view.unfinished = latest;
        const active = findChild(view, "libraryRecordingNow");
        const resume = findChild(view, "libraryContinue");
        verify(active.visible && resume.visible && !saved.visible);
        compare(active.value, "Station");
        compare(resume.value, "Station");
        active.clicked();
        compare(opened, "Recordingslive");
        resume.clicked();
        compare(opened, "Recordingslatest");
        dvr.available = false;
        compare(view.status, "Recorder unavailable");
        verify(!storage.enabled);
        for (const w of [676, 866, 1206]) {
            view.width = w;
            view.forceLayout();
            verify(storage.x + storage.width <= w + 0.1);
            verify(issue.x >= next.x + next.width);
        }
    }
    function test_slots() {
        const paused = Object.assign(rule(1, 70), {enabled: false});
        const rules = [rule(60, 80), rule(59, 60), rule(50, 60), paused, rule(-9, -3)];
        const active = [show("live", "recording")];
        const plan = Reliability.bookings(rules, active, 2, Date.parse(stamp(0)));
        compare(plan.next.nextCaptureStart, stamp(50));
        compare(plan.conflicts.length, 1);
        compare(plan.conflicts[0].nextCaptureStart, stamp(59));
        compare(Reliability.bookings(rules, [], 2, Date.parse(stamp(0))).conflicts.length, 0);
    }
    function test_panel() {
        dvr.available = true;
        dvr.masked = true;
        dvr.state = {activeCount: 0, usedBytes: 8388608};
        dvr.recordings = [];
        dvr.schedules = [];
        const view = createTemporaryObject(panel, app);
        verify(view);
        compare(view.count, 0);
        verify(findChild(view, "reliabilityCapacity").text.includes("Storage cap reached"));
        dvr.schedules = [rule(15, 20), rule(10, 25)];
        dvr.recordings = [Object.assign(show("x", "error"), {reason: "cannot start recording encoder"})];
        tryCompare(view, "count", 1);
        view.forceActiveFocus();
        keyClick(Qt.Key_Down);
        tryVerify(() => !!view.currentItem);
        verify(view.currentItem.hint.includes("cannot start recording encoder"));
        verify(view.currentItem.hint.includes("60:00"));
        verify(!view.currentItem.hint.includes("Hidden result"));
        const conflict = findChild(view, "reliabilityConflict");
        verify(conflict.visible && conflict.text.includes("Radio"));
        verify(!conflict.text.includes("Hidden result"));
        dvr.masked = false;
        verify(view.currentItem.hint.includes("Hidden result"));
        view.forceActiveFocus();
        keyClick(Qt.Key_Return);
        compare(opened, "Recordingsx");
        view.width = 1100;
        findChild(view, "reliabilitySchedules").clicked();
        compare(opened, "Schedules");
        findChild(view, "reliabilityStorage").clicked();
        compare(overlay, "Storage");
        dvr.recordings = [];
        tryCompare(view, "count", 0);
    }
}
