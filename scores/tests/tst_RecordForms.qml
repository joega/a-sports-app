import QtQuick
import QtTest
import "../../ui" as Ui
import "../../ui/RecordForms.js" as Forms

TestCase {
    id: app
    name: "RecordForms"
    when: windowShown
    readonly property bool highContrast: false
    readonly property bool motion: false
    readonly property Ui.Design design: Ui.Design {}
    signal leavingPage()
    property var pageState: ({})
    function saveView(view, search, choices) { return Object.assign(choices, {query: search.text}); }
    function restoreView(view, search, state) {}
    width: 1310
    height: 990
    visible: true
    property string typeface: Qt.application.font.family
    property color mint: "#7df4d2"
    function accentFill(alpha, original = "") { return original || Qt.rgba(mint.r, mint.g, mint.b, alpha / 255); }
    readonly property color dialogShade: "#ad061020"
    readonly property color dialogSurface: "#fc10263c"
    readonly property color divider: "#39ffffff"
    property string overlay: ""
    property bool compact: false
    property var session: ({
        stationId: "a", favorites: [], presets: [], recentStations: [], player: {positionMs: 1000, playing: true},
        catalog: {teams: {a:{name:"Boston Bears", code:"BOS"}, b:{name:"Toronto Owls", code:"TOR"},
            c:{name:"New York Cats", code:"NYC"}}, leagueName: id => id.toUpperCase(),
            stationIds: ["a", "b"], stations: {a: {name: "Radio A"}, b: {name: "Radio B"}}}
    })
    Item { id: stage; property real unit: 1 }
    property QtObject dvr: QtObject {
        property var draft
        property int recordMinutes: 60
        property var state: ({activeCount: 1, usedBytes: 500000})
        property var settings: ({folder: "/shows", concurrency: 2, storageCapBytes: 5242880, freeSpaceReserveBytes: 1048576})
        property var recordings: []
        property var matchups: ({})
        property var clips: []
        property bool masked: false
        property bool previewing: false
        property var editState
        property var cut: ({kind: "recording", id: "b", sourceTitle: "Show", durationMs: 120000, playheadMs: 90000,
            sourceStart: 47.25, peaks: Array.from({length: 192}, (v, i) => Math.abs(Math.sin(i * 1.3)))})
        property string savedId: ""
        property real speed: 1
        function title(row) { return masked ? row.stationName || "" : row.title || row.label || row.stationName || ""; }
        function edit(a, kind, row) { editState = {action: a, kind, row}; }
        function canPlayOriginal(row) { return false; }
        function openClip(kind, id) { action = "clip"; fields = {kind, id}; }
        property var teams: ({problem:""})
        property var schedules: []
        property bool available: true
        property string error: ""
        property bool busy: false
        property string action: ""
        property var fields
        property var preview
        property double moved: 0
        property string tab: ""
        signal libraryOpened(string id)
        signal completed(string action, bool success)
        signal pathChosen(string purpose, string path)
        function send(a, f) { action = a; fields = f; return true; }
        function showLibrary(t) { tab = t; }
        function listedStations(id) { return id === "g" ? ["b"] : []; }
        function changedStart(d) { return moved === d.originalStartMs ? 0 : moved; }
        function editSchedule(row) { draft = row; }
    }
    Component { id: recording; Ui.RecordDialog { anchors.fill: parent } }
    Component { id: compactAction; Ui.CompactAction { anchors.fill: parent } }
    Component { id: editDialog; Ui.LibraryEdit { anchors.fill: parent } }
    Component { id: clipDialog; Ui.ClipDialog { anchors.fill: parent } }
    Component { id: items; Ui.LibraryItems { width: 1206; height: 575 } }
    Component { id: storage; Ui.StorageDialog { anchors.fill: parent } }
    Component { id: schedules; Ui.Schedules { width: 1200; height: 560 } }

    function init() {
        pageState = {};
        dvr.action = "";
        dvr.tab = "Recordings";
        dvr.savedId = "";
        dvr.masked = false;
        dvr.recordings = [];
        dvr.matchups = {};
        dvr.moved = 0;
        dvr.draft = {mode: "once", stationId: "b", date: "2028-02-29", label: "The game", startTime: "23:00",
            endTime: "01:00", timezone: "UTC", preRollSeconds: 30, postRollSeconds: 3600, gameId: "g", originalStartMs: Date.parse("2028-02-29T23:00:00Z")};
        dvr.preview = {revision: 27, schedule: {nextCaptureStart: "2028-02-29T22:59:30Z", nextCaptureEnd: "2028-03-01T02:00:00Z"},
            preflight: {concurrency: 1, estimatedBytes: 12345, libraryBytes: 400, conflict: {at: "2028-02-29T23:10Z"}}};
    }
    function test_manual() {
        dvr.draft = {mode: "now", stationId: "a", label: "Radio A"};
        const form = createTemporaryObject(recording, app);
        verify(form);
        findChild(form, "recordStationList").chosen("b");
        const minutes = findChild(form, "recordMinutes");
        for (const value of ["0", "1.2", "721", "1e2", ""]) {
            minutes.text = value;
            verify(form.problem);
        }
        minutes.text = "720";
        form.submit();
        compare(dvr.action, "record");
        compare(dvr.fields.schedule, {stationId: "b", label: "Radio B"});
        compare(dvr.fields.durationMinutes, 720);
        compare(session.stationId, "a");
        dvr.completed("record", false);
        compare(dvr.tab, "Recordings");
        form.submit();
        dvr.completed("record", true);
        compare(dvr.tab, "Recordings");
    }
    function test_shorterOvernightWindow() {
        const row = {startTime:"23:30", endTime:"01:30", preRollSeconds:300, postRollSeconds:600};
        const check = {estimatedBytes:135 * 60 * 3000, diskChecked:true,
            libraryBytes:80 * 60 * 3000, diskBytes:75 * 60 * 3000};
        compare(Forms.shorterWindow(row, check), {minutes:60, end:"00:30"});
        check.diskChecked = false;
        compare(Forms.shorterWindow(row, check), null);
        check.diskChecked = true;
        check.diskBytes = 15 * 60 * 3000;
        compare(Forms.shorterWindow(row, check), null);
        check.libraryBytes = check.diskBytes = check.estimatedBytes;
        compare(Forms.shorterWindow(row, check), null);
        compare(row.endTime, "01:30");
    }

    function test_scheduleReview() {
        const form = createTemporaryObject(recording, app);
        verify(form);
        compare(form.row.stationId, "b");
        compare(form.row.label, "The game");
        verify(!form.overtime);
        findChild(form, "gameOvertime").clicked();
        compare(form.problem, "");
        form.submit();
        compare(dvr.action, "preflight");
        compare(dvr.fields.schedule.postRollSeconds, 3600);
        verify(dvr.fields.schedule.autoExtend);
        compare(dvr.fields.schedule.gameId, "g");
        dvr.completed("preflight", true);
        verify(form.reviewed);
        verify(form.warning.includes("Overlap") && form.warning.includes("Library cap short by 1 MiB"));
        verify(form.warning.includes("Free space unknown"));
        findChild(form, "scheduleEnd").text = "02:00";
        verify(!form.reviewed);
        form.submit();
        dvr.moved = Date.now();
        dvr.completed("preflight", true);
        verify(!form.reviewed);
        verify(findChild(form, "gameTimeChange").visible);
        verify(!findChild(form, "submitRecording").enabled);
        findChild(form, "keepGameTimes").clicked();
        compare(form.row.startTime, "23:00");
        compare(form.row.endTime, "02:00");
        form.submit();
        dvr.completed("preflight", true);
        form.submit();
        compare(dvr.action, "schedule");
        compare(dvr.fields.revision, 27);
        compare(dvr.fields.protectGame, true);
        dvr.completed("schedule", true);
        compare(dvr.tab, "Schedules");
    }
    function test_useNewGameTime() {
        const form = createTemporaryObject(recording, app);
        findChild(form, "recordTitle").text = "My game";
        dvr.moved = Date.parse("2028-03-01T00:30:00Z");
        findChild(form, "useNewGameTime").clicked();
        compare(form.row.date, "2028-03-01");
        compare(form.row.startTime, "00:30");
        compare(form.row.endTime, "02:30");
        compare(form.row.label, "My game");
        compare(form.row.preRollSeconds, "30");
        compare(form.row.postRollSeconds, "3600");
        form.submit();
        dvr.completed("preflight", true);
        verify(form.reviewed);
        verify(findChild(form, "recordWindow").text.includes("MiB"));
        dvr.moved = dvr.draft.originalStartMs;
        verify(!form.reviewed);
        verify(!findChild(form, "submitRecording").enabled);
    }
    function test_pausedSchedule() {
        dvr.draft = Object.assign({}, dvr.draft, {id: "existing", enabled: false});
        dvr.preview = {revision: 50, schedule: {}, preflight: null};
        const form = createTemporaryObject(recording, app);
        verify(form);
        form.submit();
        dvr.completed("preflight", true);
        verify(form.reviewed);
        compare(form.warning, "");
        form.submit();
        compare(dvr.fields.schedule.id, "existing");
        compare(dvr.fields.schedule.enabled, false);
        compare(dvr.fields.revision, 50);
    }
    function test_validation() {
        const form = createTemporaryObject(recording, app);
        verify(form);
        for (const [field, bad] of [["Date", "2027-02-29"], ["Date", "2028-2-1"], ["Start", "24:00"],
                                  ["End", "23:00"], ["End", "12:00"], ["Zone", "Local"], ["Early", "-1"],
                                  ["Late", "7201"], ["Late", "1.5"]]) {
            const box = findChild(form, "schedule" + field);
            const valid = box.text;
            box.text = bad;
            verify(form.problem, field);
            box.text = valid;
        }
        form.weekly = true;
        verify(form.problem.includes("weekday"));
        findChild(form, "scheduleDay0").clicked();
        compare(form.problem, "");
        compare(form.row.weekdays, [0]);
        compare(form.row.date, "");
        findChild(form, "scheduleDay0").clicked();
        verify(form.problem);
    }
    function test_storage() {
        const form = createTemporaryObject(storage, app);
        verify(form);
        dvr.pathChosen("folder", "/new");
        compare(form.slotCount, 2);
        verify(!findChild(form, "storageSlots-4"));
        findChild(form, "storageSlots-3").clicked();
        findChild(form, "storageReserve").text = "0";
        compare(form.problem, "");
        findChild(form, "saveStorage").clicked();
        compare(dvr.action, "settings");
        compare(dvr.fields.settings, {folder: "/new", concurrency: 3, storageCapBytes: 5242880, freeSpaceReserveBytes: 0});
    }
    function test_clip() {
        const dialog = createTemporaryObject(clipDialog, app);
        verify(dialog);
        const range = findChild(dialog, "clipRange");
        compare(dialog.fromMs, 60000);
        compare(dialog.toMs, 90000);
        compare(dialog.cursorMs, 90000);
        compare(dialog.offset, 47250);
        range.setValues(10000, 10000);
        verify(!findChild(dialog, "exportClip").enabled);
        range.setValues(10500, 12500);
        range.first.handle.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Right);
        compare(dialog.fromMs, 10550);
        keyClick(Qt.Key_Right, Qt.ShiftModifier);
        compare(dialog.fromMs, 11550);
        keyClick(Qt.Key_Left, Qt.ShiftModifier);
        keyClick(Qt.Key_Tab);
        verify(range.second.handle.activeFocus);
        keyClick(Qt.Key_Left);
        compare(dialog.toMs, 12450);
        findChild(dialog, "previewClip").clicked();
        compare(dvr.action, "preview");
        compare(dvr.fields, {fromMs: 10550, toMs: 12450});
        dvr.previewing = true;
        verify(!range.enabled);
        findChild(dialog, "previewClip").clicked();
        compare(dvr.action, "endPreview");
        dvr.previewing = false;
        const path = findChild(dialog, "clipPath");
        verify(path.text.startsWith("/shows/Clip-") && path.text.endsWith(".opus"));
        path.text = "/bad.mp3";
        verify(dialog.problem);
        dvr.pathChosen("export", "/new.opus");
        findChild(dialog, "clipTitle").text = "Goal";
        dialog.save();
        compare(dvr.action, "export");
        compare(dvr.fields, {fromMs: 10550, toMs: 12450, title: "Goal", path: "/new.opus"});
        dvr.completed("export", false);
        verify(!dialog.exporting);
        dialog.save();
        dvr.completed("export", true);
        compare(dvr.tab, "Clips");
    }
    function test_clipPrecision() {
        const dialog = createTemporaryObject(clipDialog, app);
        verify(dialog);
        const zoom = findChild(dialog, "clipZoom");
        zoom.clicked();
        compare(dialog.spanMs, 10000);
        zoom.clicked();
        compare(dialog.spanMs, 2000);
        dialog.locate(52345, true);
        keyClick(Qt.Key_I);
        compare(dialog.fromMs, 52345);
        keyClick(Qt.Key_Right, Qt.ShiftModifier);
        keyClick(Qt.Key_O);
        compare(dialog.toMs, 53345);
        findChild(dialog, "previewStart").clicked();
        compare(dvr.fields, {fromMs: 50345, toMs: 54345});
        findChild(dialog, "previewEnd").clicked();
        compare(dvr.fields, {fromMs: 51345, toMs: 55345});
        findChild(dialog, "loopClip").clicked();
        compare(dvr.fields, {fromMs: 52345, toMs: 53345, loop: true});
        findChild(dialog, "clipTitle").forceActiveFocus();
        keyClick(Qt.Key_I);
        keyClick(Qt.Key_O);
        compare(dialog.fromMs, 52345);
        compare(dialog.toMs, 53345);
        zoom.clicked();
        compare(dialog.spanMs, 120000);
        findChild(dialog, "selectAllClip").clicked();
        compare(dialog.fromMs, 0);
        compare(dialog.toMs, 120000);
    }
    function test_edit_data() {
        return ["rename", "bookmark", "locate", "remove", "delete"].map(action => ({tag: action, action}))
            .concat([{tag: "timestamp", action: "bookmark", timestamp: true}]);
    }
    function test_edit(data) {
        dvr.editState = {action: data.action, kind: "recording", row: {id: "a", label: "Game"}};
        overlay = "LibraryEdit";
        const dialog = createTemporaryObject(editDialog, app);
        verify(dialog);
        const expected = {kind: "recording", id: "a"};
        if (dialog.naming) {
            const title = findChild(dialog, "libraryEditTitle");
            title.text = " ";
            compare(dialog.valid, data.action === "bookmark");
            expected.title = data.timestamp ? "" : "New name";
            if (!data.timestamp)
                title.text = expected.title;
        }
        if (dialog.locating) {
            verify(!dialog.valid);
            expected.path = "/restored/recording.opus";
            dvr.pathChosen("locate", expected.path);
        }
        findChild(dialog, "confirmLibraryEdit").clicked();
        compare(dvr.action, data.action);
        compare(dvr.fields, expected);
        dvr.completed(data.action, false);
        compare(overlay, "LibraryEdit");
        dialog.submit();
        dvr.completed(data.action, true);
        compare(overlay, "");
    }
    Component {
        id: gameFilters
        Ui.RecordingGames {
            width: 520
            groups: new Map(app.dvr.recordings.map(row => [row.id, [row]]))
        }
    }
    Component {
        id: longFilter
        Ui.FilterPicker {
            width: 168
            height: 48
            popup.width: 320
            x: 200
            y: 20
            optionText: value => value
            model: Array.from({length: 32}, (_, i) => "Team " + i + " with an unusually long name")
        }
    }
    function test_filterMenu() {
        const picker = createTemporaryObject(longFilter, app);
        picker.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        tryCompare(picker.popup, "visible", true);
        const list = picker.popup.contentItem;
        tryCompare(list, "count", 32);
        verify(picker.popup.background.antialiasing);
        verify(!picker.popup.background.border.pixelAligned);
        verify(picker.popup.padding > picker.popup.background.border.width);
        verify(list.height < list.contentHeight);
        tryVerify(() => !!list.currentItem);
        compare(list.currentItem.width, list.width);
        verify(list.currentItem.contentItem.truncated);
        for (let i = 0; i < 18; ++i)
            keyClick(Qt.Key_Down);
        tryVerify(() => list.contentY > 0);
        compare(picker.highlightedIndex, 18);
        keyClick(Qt.Key_Return);
        tryCompare(picker.popup, "visible", false);
        compare(picker.currentIndex, 18);
        tryCompare(list, "count", 0);
    }
    function test_gameFilters() {
        dvr.recordings = [{id:"a", gameId:"nhl:1"}, {id:"b", gameId:"nhl:2"},
            {id:"c", gameId:"mlb:3"}, {id:"d", gameId:"unknown"}, {id:"e", gameId:"nhl:1"}];
        dvr.matchups = {"nhl:1":{league:"nhl", a:"a", b:"b"}, "nhl:2":{league:"nhl", a:"a", b:"c"},
            "mlb:3":{league:"mlb", a:"c", b:"b"}};
        const bar = createTemporaryObject(gameFilters, app);
        const league = findChild(bar, "recordingLeague");
        const team = findChild(bar, "recordingTeam");
        const game = findChild(bar, "recordingMatchup");
        const ids = () => dvr.recordings.map(row => row.id).filter(id => bar.accepts(id));
        compare(league.count, 3);
        compare(game.count, 4);
        compare(ids().length, 5);
        verify(!bar.byShow.has("d"));
        league.activated(2);
        compare(ids(), ["a", "b", "e"]);
        team.activated(team.model.findIndex(item => item[0] === "b"));
        compare(ids(), ["a", "e"]);
        compare(game.count, 2);
        game.activated(1);
        compare(bar.game, "nhl:1");
        dvr.masked = true;
        verify(!bar.visible);
        verify(!bar.filtered);
        compare(bar.byShow.size, 0);
        compare(ids().length, 5);
        dvr.masked = false;
        game.activated(1);
        dvr.recordings = dvr.recordings.filter(r => r.gameId !== "nhl:1");
        verify(!bar.filtered);
        compare(ids(), ["b", "c", "d"]);
    }
    function test_gameLibrary() {
        // The standalone QML runner has no badge image provider. Keep the
        // source size fixed so each team requests its badge just once.
        stage.unit = 0;
        ignoreWarning(/.*Invalid image provider.*badges.*/);
        ignoreWarning(/.*Invalid image provider.*badges.*/);
        dvr.matchups = {"nhl:1":{league:"nhl", a:"a", b:"b"}};
        dvr.recordings = [{id:"a", gameId:"nhl:1", resumePosition:60, durationSeconds:600,
            status:"complete", playable:true, stationName:"Radio A"},
            {id:"b", status:"recording", stationName:"Radio B"}];
        const page = createTemporaryObject(items, app, {width:866, height:340});
        const bar = findChild(page, "recordingGames");
        const active = findChild(page, "shows-active");
        tryVerify(() => bar.x > active.mapToItem(page, active.width, 0).x);
        const entry = findChild(page, "libraryRow-a");
        verify(entry.hint.includes("BOS at TOR"));
        compare(entry.resumeAt, 60);
        // Filtering replaces the list model and instantiates the row again.
        ignoreWarning(/.*Invalid image provider.*badges.*/);
        ignoreWarning(/.*Invalid image provider.*badges.*/);
        findChild(page, "searchLibrary").text = "Boston Bears";
        compare(page.ids, ["a"]);
        findChild(page, "recordingMatchup").activated(1);
        findChild(page, "shows-resume").clicked();
        compare(page.ids, ["a"]);
        dvr.masked = true;
        verify(!bar.visible);
        compare(page.ids.length, 0);
        dvr.libraryOpened("b");
        compare(page.selectedId, "b");
        compare(page.ids.length, 2);
        stage.unit = 1;
    }
    function test_emptyLibrary() {
        const page = createTemporaryObject(items, app, {width: 850});
        verify(page);
        verify(page.emptyCollection);
        verify(page.implicitHeight < page.height);
        page.height = page.implicitHeight;
        const search = findChild(page, "searchLibrary");
        const start = search.mapToItem(page, 0, 0);
        const action = findChild(page, "libraryEmptyAction");
        const schedule = findChild(page, "libraryEmptySchedule");
        tryVerify(() => schedule.visible && schedule.x > action.x + action.width);
        verify(schedule.mapToItem(page, schedule.width, schedule.height).y <= page.height);
        compare(action.text, "Record now");
        dvr.recordings = [{id: "a", label: "Pregame", status: "complete", playable: true, stationName: "Radio A"}];
        search.text = "unknown";
        tryCompare(findChild(page, "libraryList"), "count", 0);
        verify(!page.emptyCollection);
        compare(action.text, "Clear search");
        action.clicked();
        tryCompare(findChild(page, "libraryList"), "count", 1);
        compare(search.mapToItem(page, 0, 0), start);
        dvr.schedules = [];
        dvr.tab = "Schedules";
        verify(page.emptyCollection);
        dvr.recordings = [{id: "m", status: "missed", stationName: "Radio A"}];
        verify(!page.emptyCollection);
    }
    function test_listeningFilters() {
        const show = {playable: true, durationSeconds: 5000, status: "completed", stationName: "Radio A"};
        dvr.recordings = [
            Object.assign({}, show, {id: "a", label: "New"}),
            Object.assign({}, show, {id: "b", label: "First", resumePosition: 10, lastPlayedAt: "2028-02-01T09:01:00Z"}),
            Object.assign({}, show, {id: "c", label: "Finished", playbackCompleted: true}),
            Object.assign({}, show, {id: "d", label: "Later", resumePosition: 5, lastPlayedAt: "2028-02-01T10:00:00Z"}),
            Object.assign({}, show, {id: "e", label: "Live", status: "recording", playable: false})
        ];
        const page = createTemporaryObject(items, app);
        verify(page);
        const list = findChild(page, "libraryList");
        tryCompare(list, "count", 5);
        compare(page.unfinished.id, "d");
        for (const [filter, id, count] of [["resume", "d", 2], ["played", "c", 1],
                ["active", "e", 1], ["unplayed", "a", 1]]) {
            findChild(page, "shows-" + filter).clicked();
            tryCompare(list, "count", count);
            compare(page.selectedId, id);
        }
        dvr.libraryOpened("b");
        tryCompare(list, "count", 5);
        compare(page.selectedId, "b");
        findChild(page, "shows-active").clicked();
        dvr.recordings = dvr.recordings.slice(0, 4);
        tryCompare(list, "count", 0);
        compare(findChild(page, "libraryEmptyTitle").text, "Nothing recording now");
        verify(findChild(page, "libraryEmptySchedule").visible);
        findChild(page, "shows-all").clicked();
        tryCompare(list, "count", 4);
        dvr.clips = [];
        dvr.tab = "Clips";
        tryCompare(list, "count", 0);
        dvr.tab = "Recordings";
        tryCompare(list, "count", 4);
        compare(page.selectedId, "a");
        verify(!findChild(page, "removeSaved").visible);
        findChild(page, "fileActions").clicked();
        verify(findChild(page, "removeSaved").visible);
    }
    function test_stopTarget() {
        const a = {id: "first", stationId: "a", stationName: "Radio A", status: "recording",
            label: "Private game", scheduleId: "weekly", plannedEnd: "2090-05-06T13:00:00Z"};
        const b = Object.assign({}, a, {id: "second"});
        dvr.masked = true;
        dvr.recordings = [a, b];
        dvr.edit("stopRecord", "recording", a);
        const editor = createTemporaryObject(editDialog, app);
        verify(editor.valid);
        dvr.recordings = [b];
        verify(!editor.valid);
        editor.submit();
        compare(dvr.action, "");
        overlay = "CompactStop";
        dvr.recordings = [a, b];
        const chooser = createTemporaryObject(compactAction, app);
        verify(chooser.ambiguous);
        dvr.tab = "";
        findChild(chooser, "compactConfirm").clicked();
        compare(dvr.tab, "Recordings");
        compare(dvr.action, "");
        overlay = "CompactStop";
        dvr.recordings = [a];
        const form = createTemporaryObject(compactAction, app);
        compare(form.recording, a.id);
        dvr.recordings = [b];
        verify(form.ended);
        verify(!findChild(form, "compactConfirm").enabled);
        compare(dvr.action, "");
        const current = createTemporaryObject(compactAction, app);
        findChild(current, "compactConfirm").clicked();
        compare(dvr.action, "stopRecord");
        compare(dvr.fields.id, b.id);
        compare(dvr.fields.stopSource, "compact");
        overlay = "";
    }
    function test_library() {
        const saved = {id: "b", label: "Some show", stationName: "Radio B", status: "partial", playable: true,
            durationSeconds: 5000, showId: "show", showPart: 1, reason: "Interrupted", resumePosition: 30,
            bookmarks: [{id: "mark", position: 31.5, name: "Goal"}]};
        const active = {id: "a", label: "New show", stationName: "Radio A", status: "recording",
            captureEnd: "2028-03-01T02:00:00Z", showId: "show", showPart: 2};
        for (const row of [active, saved])
            Object.assign(row, {showResumeId: "b", showResumePosition: 30, showResumeState: "resume"});
        dvr.recordings = [active, saved];
        dvr.clips = [{id: "c", title: "Goal", canLocate: true, playable: false}];
        const page = createTemporaryObject(items, app);
        verify(page);
        dvr.libraryOpened("a");
        compare(page.selectedId, "a");
        const interruption = findChild(page, "interruptionDetail");
        verify(interruption.text.includes("gap length unknown"));
        active.startedAt = "2028-03-01T01:02:30.250Z";
        saved.endedAt = "2028-03-01T01:00:00.250Z";
        dvr.recordings = [Object.assign({}, active), Object.assign({}, saved)];
        verify(interruption.text.includes("about 2:30"));
        verify(interruption.text.includes("Part 1 partial"));
        findChild(page, "stopRecord").clicked();
        compare(dvr.action, "");
        compare(dvr.editState.action, "stopRecord");
        const form = createTemporaryObject(editDialog, app);
        verify(form);
        form.submit();
        compare(dvr.action, "stopRecord");
        compare(dvr.fields.id, "a");
        compare(dvr.fields.stopSource, "library");
        const list = findChild(page, "libraryList");
        tryCompare(list, "count", 1);
        tryVerify(() => !!list.itemAtIndex(0));
        const previous = findChild(page, "prevPart");
        const next = findChild(page, "nextPart");
        verify(previous.visible && !next.visible);
        previous.clicked();
        compare(page.selectedId, "b");
        verify(!previous.visible && next.visible);
        verify(interruption.text.includes("Part 2 recording"));
        next.clicked();
        compare(page.selectedId, "a");
        previous.clicked();
        compare(page.selectedId, "b");
        const original = list.itemAtIndex(0);
        dvr.recordings = [active, Object.assign({}, saved, {resumePosition: 32})];
        compare(page.selected.resumePosition, 32);
        compare(list.itemAtIndex(0), original);
        compare(findChild(page, "playSaved").text, "Resume part");
        findChild(page, "playSaved").clicked();
        compare(dvr.fields, {kind: "recording", id: "b"});
        findChild(page, "fileActions").clicked();
        verify(findChild(page, "deleteSaved").visible);
        dvr.savedId = "b";
        verify(!findChild(page, "playSaved").visible);
        verify(!findChild(page, "removeSaved").visible);
        verify(!findChild(page, "deleteSaved").visible);
        findChild(page, "savedSpeed-1.25").clicked();
        compare(dvr.fields.speed, 1.25);
        const marks = findChild(page, "savedBookmarks");
        tryVerify(() => !!marks.itemAtIndex(0));
        const jump = findChild(marks.itemAtIndex(0), "jumpBookmark-mark");
        verify(jump.hint.includes("0:31") && jump.hint.includes("Goal"));
        jump.clicked();
        compare(dvr.fields.positionMs, 31500);
        const remove = findChild(marks.itemAtIndex(0), "removeBookmark-mark");
        remove.clicked();
        compare(remove.text, "Confirm");
        compare(dvr.action, "playSaved");
        remove.clicked();
        compare(dvr.action, "removeBookmark");
        compare(dvr.fields.bookmarkId, "mark");
        dvr.recordings = [saved];
        compare(page.selectedId, "b");
        tryVerify(() => !!findChild(page, "libraryState-b"));
        compare(findChild(page, "libraryState-b").text, "Playing");
        findChild(page, "libraryClips").clicked();
        compare(page.unfinished.id, "b");
        compare(page.selectedId, "c");
        verify(findChild(page, "locateSaved").visible);
        findChild(page, "locateSaved").clicked();
        compare(dvr.editState.kind, "clip");
        compare(dvr.editState.row.id, "c");
        verify(!findChild(page, "renameSaved").visible);
        findChild(page, "fileActions").clicked();
        verify(findChild(page, "renameSaved").visible);
        verify(!findChild(page, "deleteSaved").visible);
        findChild(page, "searchLibrary").text = "unknown";
        compare(page.selectedId, "");
        dvr.tab = "Recordings";
        dvr.recordings = [saved, active];
        dvr.libraryOpened("a");
        compare(page.selectedId, "a");
    }
    function test_recordingMomentsVisibility() {
        failOnWarning(/.*/);
        const file = {id: "part", gameId: "nhl:1", stationName: "FM", status: "partial", playable: true};
        dvr.recordings = [file];
        const page = createTemporaryObject(items, app);
        const moments = findChild(page, "recordingMoments");
        verify(moments.visible);
        dvr.masked = true;
        verify(!moments.visible);
        dvr.masked = false;
        dvr.recordings = [Object.assign({}, file, {status: "recording", playable: false})];
        verify(!moments.visible);
    }
    function test_growingBookmark() {
        failOnWarning(/.*/);
        const file = {id: "growing", stationName: "FM", status: "recording", growingFrames: 48000,
            bookmarks: [{id: "mark", name: "00:01", position: 1.125}]};
        dvr.recordings = [file];
        const page = createTemporaryObject(items, app);
        const marks = findChild(page, "savedBookmarks");
        tryVerify(() => !!marks.itemAtIndex(0));
        verify(!findChild(marks.itemAtIndex(0), "jumpBookmark-mark").enabled);
        findChild(page, "libraryBookmarks").clicked();
        verify(!findChild(page, "playBookmark").enabled);
        page.playSelection();
        compare(dvr.action, "");
        dvr.recordings = [Object.assign({}, file, {growingFrames: 96000})];
        verify(findChild(page, "playBookmark").enabled);
        page.playSelection();
        compare(dvr.action, "playGrowing");
        compare(dvr.fields, {kind: "recording", id: "growing", positionMs: 1125, speed: 1});
        dvr.recordings = [Object.assign({}, file, {status: "partial", playable: true, durationSeconds: 1.125})];
        verify(!findChild(page, "playBookmark").enabled);
        page.playSelection();
        compare(dvr.action, "playGrowing");
        dvr.recordings = [Object.assign({}, file, {status: "partial", playable: true, durationSeconds: 2})];
        page.playSelection();
        compare(dvr.action, "playSaved");
        compare(dvr.fields.positionMs, 1125);
    }
    function test_bookmarkBrowser() {
        dvr.recordings = [
            {id: "b", showId: "match", showPart: 2, label: "Final", stationName: "FM", playable: true, durationSeconds: 20,
                bookmarks: [{id: "m", name: "Winner", position: 4.125}]},
            {id: "a", showId: "match", showPart: 1, label: "Opening", stationName: "FM", playable: true},
            {id: "c", label: "Saturday", stationName: "AM", status: "missing",
                bookmarks: [{id: "m", name: "Interview", position: 10}]}];
        const page = createTemporaryObject(items, app, {width: 750, height: 350});
        verify(page);
        findChild(page, "libraryBookmarks").clicked();
        const search = findChild(page, "searchLibrary");
        const list = findChild(page, "libraryList");
        tryCompare(list, "count", 2);
        search.text = "saturday";
        compare(list.count, 1);
        verify(!findChild(page, "playBookmark").enabled);
        const remove = findChild(page, "deleteBookmark");
        // A short tile may wrap the actions to three rows. Tab focus must
        // bring the last action inside the scrolling detail pane.
        const detail = findChild(page, "bookmarkDetail");
        page.height = 230;
        tryVerify(() => detail.contentHeight > detail.height);
        remove.forceActiveFocus(Qt.TabFocusReason);
        tryVerify(() => remove.mapToItem(detail, 0, remove.height).y <= detail.height + 1);
        const offset = detail.contentY;
        verify(offset > 0);
        dvr.recordings = dvr.recordings.slice();
        compare(detail.contentY, offset);
        page.height = 350;
        remove.clicked();
        compare(remove.text, "Confirm removal");
        compare(dvr.action, "");
        search.text = "winner";
        compare(remove.text, "Remove bookmark");
        search.text = "saturday";
        remove.clicked();
        compare(dvr.action, "");
        remove.clicked();
        compare(remove.text, "Remove bookmark");
        compare(dvr.action, "removeBookmark");
        compare(dvr.fields, {kind: "recording", id: "c", bookmarkId: "m"});
        search.text = "winner";
        compare(list.count, 1);
        dvr.masked = true;
        compare(list.count, 0);
        search.text = "final";
        compare(list.count, 0);
        search.text = "fm";
        compare(list.count, 1);
        compare(findChild(page, "bookmarkTitle").text, "Bookmark");
        dvr.savedId = "b";
        dvr.speed = 1.5;
        search.accepted();
        compare(dvr.action, "playSaved");
        compare(dvr.fields, {kind: "recording", id: "b", positionMs: 4125, speed: 1.5});
        dvr.speed = 1;
        dvr.savedId = "a";
        findChild(page, "showBookmarkRecording").clicked();
        compare(dvr.tab, "Recordings");
        compare(page.selectedId, "b");
        compare(search.text, "");
    }
    function test_trimCopy() {
        dvr.clips = [{id: "highlight", title: "Call", playable: true, sourceTitle: "Final",
            sourceRecordingId: "b", sourceStart: 3400.153, stationName: "FM"}];
        dvr.tab = "Clips";
        const page = createTemporaryObject(items, app);
        verify(page);
        const search = findChild(page, "searchLibrary");
        search.text = "final";
        compare(page.selectedId, "highlight");
        const source = findChild(page, "clipSource");
        verify(source.visible && source.text.includes("Final") && source.text.includes("56:40.153"));
        dvr.masked = true;
        compare(page.selectedId, "");
        search.text = "FM";
        verify(source.visible && source.text.includes("FM") && !source.text.includes("Final"));
        dvr.masked = false;
        findChild(page, "makeClip").clicked();
        compare(dvr.fields, {kind: "clip", id: "highlight"});
        const old = dvr.cut;
        dvr.cut = Object.assign({}, old, {kind: "clip", id: "highlight", sourceStart: 3400, playheadMs: 10500});
        const dialog = createTemporaryObject(clipDialog, app);
        verify(dialog);
        compare(dialog.fromMs, 0);
        compare(dialog.toMs, 120000);
        compare(dialog.offset, 0);
        compare(dialog.cursorMs, 10500);
        compare(dialog.sourceName, "Call");
        dvr.cut = old;
    }
    function test_libraryKeys() {
        dvr.recordings = [{id: "a", status: "recording"}, {id: "b", status: "missing"}];
        const page = createTemporaryObject(items, app);
        verify(page);
        const list = findChild(page, "libraryList");
        tryVerify(() => !!list.itemAtIndex(1));
        list.itemAtIndex(1).clicked();
        compare(page.selectedId, "b");
        keyClick(Qt.Key_Up);
        compare(page.selectedId, "a");
        keyClick(Qt.Key_Down);
        compare(page.selectedId, "b");
    }
    function test_captureWindows() {
        const plannedStart = "2028-02-28T23:00:00Z";
        const plannedEnd = "2028-03-01T01:00:00Z";
        const active = {id: "r", status: "recording", stationName: "Radio", plannedStart, plannedEnd,
            captureStart: "2028-02-28T22:50:00Z", captureEnd: "2028-03-01T01:15:00Z",
            startedAt: "2028-02-28T18:00:07.123456789-05:00", filename: "Private result.opus"};
        dvr.recordings = [active];
        const page = createTemporaryObject(items, app, {width: 750, height: 350});
        verify(page);
        const planned = findChild(page, "plannedShow");
        const padded = findChild(page, "paddedCapture");
        const actual = findChild(page, "actualCapture");
        const file = findChild(page, "recordingFilename");
        const details = findChild(page, "recordingDetails");
        verify(!planned.visible && !file.visible);
        compare(details.Accessible.name, "Show recording details");
        details.clicked();
        verify(planned.visible && file.visible);
        compare(details.Accessible.name, "Hide recording details");
        const stamp = raw => Qt.formatDateTime(new Date(raw), "MMM d, yyyy HH:mm:ss t");
        compare(planned.text, stamp(plannedStart) + " – " + stamp(plannedEnd));
        compare(padded.text, stamp(active.captureStart) + " – " + stamp(active.captureEnd));
        compare(actual.text, stamp("2028-02-28T23:00:07Z") + " – in progress");
        tryVerify(() => planned.lineCount > 1 && !planned.truncated && !padded.truncated && !actual.truncated);
        compare(file.text, active.filename);
        dvr.masked = true;
        compare(file.text, "");
        verify(!file.visible);
        const endedAt = "2028-03-01T00:00:26Z";
        dvr.recordings = [Object.assign({}, active, {status: "missing", endedAt})];
        compare(actual.text, stamp(active.startedAt) + " – " + stamp(endedAt));
        verify(findChild(page, "locateSaved").visible);
        verify(!findChild(page, "playSaved").visible);
        dvr.recordings = [{id: "r", status: "missed", plannedStart, plannedEnd, durationSeconds: 300}];
        compare(padded.text, planned.text);
        compare(actual.text, "—");
        dvr.recordings = [{id: "r", status: "partial", startedAt: "invalid", endedAt}];
        compare(actual.text, "—");
        compare(planned.text, "—");
        compare(padded.text, "—");
        dvr.clips = [{id: "c", title: "Clip", playable: true}];
        dvr.tab = "Clips";
        verify(!planned.visible && !padded.visible && !actual.visible);
    }
    function test_lateConnectionWithPadding() {
        const partial = {id: "r", status: "partial", playable: true, durationSeconds: 73,
            reason: "started after capture window began", captureStart: "2026-12-22T00:48:50Z",
            plannedStart: "2026-12-22T00:49:00Z", startedAt: "2026-12-22T00:48:52.627Z"};
        dvr.recordings = [partial];
        const page = createTemporaryObject(items, app);
        const status = findChild(page, "captureStatus");
        verify(status.text.includes("Partial") && status.text.includes("7s before the show"));
        dvr.recordings = [Object.assign({}, partial, {startedAt: "2026-12-22T00:49:03Z"})];
        verify(status.text.includes("3s after the scheduled start"));
        dvr.recordings = [Object.assign({}, partial, {startedAt: ""})];
        verify(status.text.includes(partial.reason));
        dvr.recordings = [Object.assign({}, partial, {reason: "stream or encoder interrupted"})];
        verify(status.text.includes("stream or encoder interrupted"));
    }

    function test_missingPart() {
        const first = {id: "1", showId: "s", showPart: 1, status: "partial", playable: true, endedAt: "2028-01-01T00:01:00Z"};
        const middle = {id: "2", showId: "s", showPart: 2, status: "missing", startedAt: "2028-01-01T00:01:00.250Z",
            endedAt: "2028-01-01T00:04:00Z"};
        const last = {id: "3", showId: "s", showPart: 3, status: "complete", playable: true, startedAt: "2028-01-01T00:03:00Z"};
        for (const row of [last, middle, first])
            Object.assign(row, {showResumeId: "3", showResumePosition: 61.125, showResumeState: "resume"});
        dvr.recordings = [last, middle, first];
        const page = createTemporaryObject(items, app);
        verify(page);
        dvr.libraryOpened("1");
        const interruption = findChild(page, "interruptionDetail");
        const previous = findChild(page, "prevPart");
        const next = findChild(page, "nextPart");
        next.clicked();
        compare(page.selectedId, "2");
        verify(previous.visible && next.visible);
        verify(interruption.text.includes("under 1s"));
        verify(findChild(page, "locateSaved").visible);
        verify(!findChild(page, "playSaved").visible);
        previous.clicked();
        const search = findChild(page, "searchLibrary");
        search.text = "Missing";
        compare(page.selectedId, "2");
        next.clicked();
        dvr.recordings = [Object.assign({}, last), middle, first];
        compare(page.selectedId, "3");
        search.clear();
        verify(interruption.text.includes("gap length unknown"));
        previous.clicked();
        compare(page.selectedId, "2");
        compare(dvr.action, "");
        const play = findChild(page, "playShow");
        verify(play.visible);
        compare(play.text, "Resume show");
        compare(findChild(page, "showPosition").text, "Part 3 at 1:01");
        play.clicked();
        compare(page.selectedId, "3");
        compare(dvr.action, "playSaved");
        compare(dvr.fields, {kind: "recording", id: "3", positionMs: 61125});
        dvr.recordings = [last, middle, first].map(row => Object.assign({}, row,
            {showResumeId: "1", showResumePosition: 0, showResumeState: "replay", playbackCompleted: true}));
        compare(play.text, "Replay show");
        compare(findChild(page, "showPosition").text, "Part 1 from start");
        page.playSelection();
        compare(page.selectedId, "1");
        compare(dvr.fields, {kind: "recording", id: "1", positionMs: 0});
    }
    function test_scheduleList() {
        dvr.schedules = [Object.assign({}, dvr.draft, {kind: "once", id: "r", stationName: "Radio B"})];
        dvr.recordings = [{id: "miss", status: "missed", plannedStart: "2028-01-02T00:00:00Z",
            label: "Missed", stationName: "Radio B", reason: "Out of space"}];
        const page = createTemporaryObject(schedules, app);
        verify(page);
        compare(page.margins({preRollSeconds: 0, postRollSeconds: 0}), "");
        verify(page.margins({postRollSeconds: 15}).includes("15 sec extra"));
        const from = new Date(2028, 0, 1, 23, 30);
        verify(page.captureRange(from, new Date(2028, 0, 1, 23, 45)).includes("23:30–23:45"));
        verify(page.captureRange(from, new Date(2028, 0, 2, 0, 45, 15)).includes("00:45:15"));
        const notice = findChild(page, "schedulesNotice");
        dvr.teams = {problem:"Not enough recording space for this game."};
        verify(notice.text.includes("Not enough recording space"));
        dvr.teams = {problem:""};
        verify(!notice.text.includes("Not enough recording space"));
        const list = findChild(page, "scheduleList");
        compare(list.count, 2);
        tryVerify(() => !!list.itemAtIndex(0));
        tryVerify(() => !!list.itemAtIndex(1));
        compare(findChild(list.itemAtIndex(1), "scheduleStatus-miss").text, "Out of space");
        const help = findChild(list.itemAtIndex(1), "missedAction-miss");
        compare(help.text, "Details");
        verify(help.enabled);
        dvr.available = false;
        verify(!help.enabled);
        dvr.available = true;
        const title = findChild(list.itemAtIndex(0), "scheduleTitle-r");
        dvr.masked = true;
        compare(title.text, "Protected game   ·   Radio B");
        dvr.masked = false;
        compare(title.text, "The game   ·   Radio B");
        findChild(list.itemAtIndex(0), "editSchedule-r").clicked();
        compare(dvr.draft.id, "r");
        const remove = findChild(list.itemAtIndex(0), "removeSchedule-r");
        page.width = 580;
        remove.clicked();
        const row = list.itemAtIndex(0);
        const status = findChild(row, "scheduleStatus-r");
        tryVerify(() => remove.mapToItem(row, 0, 0).y >= status.mapToItem(row, 0, status.height).y);
        tryVerify(() => remove.mapToItem(row, remove.width, remove.height).x <= row.width);
        compare(dvr.action, "");
        remove.clicked();
        compare(dvr.action, "deleteSchedule");
        compare(dvr.fields.id, "r");
    }
}
