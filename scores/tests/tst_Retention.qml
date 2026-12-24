import QtQuick
import QtTest
import "../../ui" as UI
import "../../ui/Retention.js" as Retention

Item {
    id: app
    width: 1080
    height: 900
    property string typeface: "sans-serif"
    property string overlay: "Retention"
    property string fromSettings: ""
    property var gameBack: null
    property color dialogShade: "black"
    property color dialogSurface: "navy"
    property color mint: "cyan"
    property color divider: "grey"
    property QtObject profile: QtObject {
        property var retention: ({days: 0, keep: []})
        property bool current: true
        function retentionCurrent() { return current; }
        function saveRetention(days, keep) {
            retention = {days, keep};
            return true;
        }
    }
    property QtObject dvr: QtObject {
        property string retentionId: ""
        property var recordings: []
        property var clips: []
        property string savedId: ""
        property bool available: true
        property bool busy: false
        property bool previewing: false
        property string problem: ""
        property var state: ({revision: 1})
        property var calls: []
        function send(action, fields) { calls.push({action, fields}); }
        function title(row) { return row?.label ?? ""; }
    }
    UI.RetentionDialog { id: form; anchors.fill: parent }
    TestCase {
        name: "Retention"
        when: windowShown
        function recording(extra = {}) {
            return Object.assign({id: "one", showId: "show", label: "One", status: "complete",
                playable: true, playbackCompleted: true, bytes: 128, endedAt: "2026-01-01T10:00:00Z",
                lastPlayedAt: "2026-01-02T10:00:00Z"}, extra);
        }
        function test_exclusions() {
            const now = Date.parse("2026-01-09T10:00:00Z");
            function count(rows, clips = [], playing = "", days = 7, keep = []) {
                return Retention.preview(rows, clips, playing, {days, keep}, now).length;
            }
            const r = recording();
            compare(count([r]), 1);
            compare(count([recording({lastPlayedAt: "2026-01-01T10:00:00.123456789Z"})]), 1);
            compare(count([r], [], "", 0), 0);
            compare(count([r], [], "", 30), 0);
            compare(count([r], [], "", 7, ["one"]), 0);
            compare(count([r], [], "one"), 0);
            compare(count([r], [{sourceRecordingId: "one"}]), 0);
            compare(count([r, recording({id: "two"})]), 0);
            for (const change of [{parentId: "other"}, {showPart: 1}, {showId: ""}, {status: "partial"},
                {status: "recording"}, {status: "missing"}, {playable: false}, {playbackCompleted: false},
                {bookmarks: [{}]}, {lastPlayedAt: ""}, {endedAt: "2026-01-07T10:00:00Z"},
                {lastPlayedAt: "2026-01-02T10:00:01Z"}])
                compare(count([recording(change)]), 0, JSON.stringify(change));
        }
        function activate(name) {
            const button = findChild(form, name);
            verify(button.visible && button.enabled, name);
            button.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Space);
        }
        function test_review() {
            dvr.recordings = [recording({lastPlayedAt: "2001-01-01T10:00:00Z", endedAt: "2000-01-01T10:00:00Z"})];
            dvr.retentionId = "one";
            compare(form.rows.length, 0);
            activate("retentionDays7");
            compare(form.rows.length, 1);
            activate("retentionKeep");
            compare(form.rows.length, 0);
            activate("retentionToggle");
            activate("retentionReview");
            verify(findChild(form, "retentionCancel").activeFocus);
            keyClick(Qt.Key_Space);
            verify(!form.pendingRow);
            activate("retentionReview");
            dvr.state = {revision: 2};
            verify(!findChild(form, "retentionConfirm").enabled);
            activate("retentionCancel");
            activate("retentionReview");
            dvr.savedId = "one";
            verify(!findChild(form, "retentionConfirm").enabled);
            dvr.savedId = "";
            verify(!findChild(form, "retentionConfirm").enabled);
            activate("retentionCancel");
            activate("retentionReview");
            profile.current = false;
            activate("retentionConfirm");
            compare(dvr.calls.length, 0);
            profile.current = true;
            activate("retentionReview");
            activate("retentionConfirm");
            compare(dvr.calls, [{action: "delete", fields: {kind: "recording", id: "one"}}]);
        }
    }
}
