import QtQuick
import QtTest
import "../../ui" as Ui

Item {
    id: app
    width: 1310
    height: 990
    property string overlay: ""
    property string typeface: "sans"
    property color mint: "#7df4d2"
    readonly property color dialogShade: "#ad061020"
    readonly property color dialogSurface: "#fc10263c"
    readonly property color divider: "#39ffffff"
    property var switched: []
    property QtObject dvr: QtObject { property bool working: false }
    property QtObject session: QtObject {
        property QtObject player: QtObject { property bool canStop: false }
    }
    function switchImport(action, token) {
        switched = [action, token];
    }
    property QtObject migration: QtObject {
        property bool busy: false
        property string error: ""
        property string sports: ""
        property string radio: ""
        property var report: ({})
        property var request: []
        function run(action, sportChoice, radioChoice, token) {
            request = [action, sportChoice, radioChoice, token];
            sports = sportChoice;
            radio = radioChoice;
            busy = true;
        }
        function finish(changes) {
            report = Object.assign({
                sources: [{id: "desktop", name: "Sportray desktop", present: true, teams: 5, watches: 2},
                          {id: "widget", name: "Sportray widget", present: false},
                          {id: "radio", name: "Yakker desktop", present: true, stations: 3, favorites: 2,
                           recordings: 4, clips: 3, schedules: 2}],
                conflicts: ["Conflicting favorite"], warnings: ["Skipped an expired watch"],
                unavailable: 1, duplicates: 2, requiredBytes: 1048576, freeBytes: 1073741824,
                token: "reviewed", ready: true, active: "Original"
            }, changes);
            busy = false;
        }
    }
    Loader {
        id: loader
        anchors.fill: parent
        active: app.overlay === "Import"
        sourceComponent: Ui.ImportDialog {}
    }
    TestCase {
        name: "ImportDialog"
        when: windowShown
        function control(name) {
            const item = findChild(loader.item, name);
            verify(!!item, "Missing " + name);
            return item;
        }
        function open() {
            app.overlay = "Import";
            tryCompare(loader, "status", Loader.Ready);
            wait(20);
        }
        function init() {
            failOnWarning(/.*/);
            app.switched = [];
            app.dvr.working = false;
            app.session.player.canStop = false;
            migration.busy = false;
            migration.sports = "";
            migration.radio = "";
            migration.report = {};
            migration.error = "";
            open();
        }
        function cleanup() {
            app.overlay = "";
        }
        function test_review() {
            compare(migration.request, ["preview", "desktop", "desktop", ""]);
            verify(!control("importStage").enabled);
            migration.finish({ready: false});
            wait(30);
            verify(!control("importStage").enabled);
            verify(control("importSource-widget").missing);
            verify(!control("importSource-desktop").missing);
            mouseClick(control("import-sports-widget"));
            compare(migration.request, ["preview", "widget", "desktop", ""]);
            migration.finish({});
            mouseClick(control("import-radio-current"));
            compare(migration.request, ["preview", "widget", "current", ""]);
            migration.finish({});
            mouseClick(control("importStage"));
            compare(migration.request, ["stage", "widget", "current", "reviewed"]);
            app.overlay = "";
            open();
            compare(migration.request[0], "stage");
            migration.finish({staged: true, token: "copy"});
            app.overlay = "";
            open();
            compare(migration.request[0], "stage");
            compare(loader.item.sports, "widget");
            compare(loader.item.radio, "current");
            verify(!control("import-sports-desktop").enabled);
            app.session.player.canStop = true;
            verify(!control("importActivate").enabled);
            app.session.player.canStop = false;
            mouseClick(control("importActivate"));
            wait(30);
            compare(app.switched, []);
            app.dvr.working = true;
            verify(!control("importConfirm").enabled);
            app.dvr.working = false;
            mouseClick(control("importConfirm"));
            compare(app.switched, ["activate", "copy"]);
        }
        function test_allConflictsAvailable() {
            migration.finish({conflicts: Array.from({length: 120}, (_, i) => "Difference " + (i + 1)), warnings: []});
            const details = control("importDetails");
            tryCompare(details, "count", 120);
            const originalHeight = details.height;
            tryVerify(() => control("importExpand").visible);
            mouseClick(control("importExpand"));
            tryVerify(() => details.height > originalHeight);
            details.positionViewAtEnd();
            tryVerify(() => details.itemAtIndex(119) !== null);
            compare(details.itemAtIndex(119).modelData, "Difference 120");
        }
        function test_rollback() {
            migration.finish({canRollback: true, ready: false});
            wait(30);
            mouseClick(control("importRollback"));
            wait(30);
            mouseClick(control("importCancel"));
            wait(30);
            compare(app.switched, []);
            mouseClick(control("importRollback"));
            wait(30);
            migration.finish({canRollback: true, token: "changed"});
            verify(!control("importConfirm").enabled);
            mouseClick(control("importCancel"));
            wait(30);
            mouseClick(control("importRollback"));
            wait(30);
            mouseClick(control("importConfirm"));
            compare(app.switched, ["rollback", "changed"]);
        }
    }
}
