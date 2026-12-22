import QtQuick
import QtTest
import "../../ui" as Ui

Item {
    id: app
    width: 1310
    height: 990
    property string overlay: ""
    property string typeface: Qt.application.font.family
    property color mint: "#7df4d2"
    function accentFill(alpha, original = "") { return original || Qt.rgba(mint.r, mint.g, mint.b, alpha / 255); }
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
        function clickControl(name) {
            // Changing review/confirmation rows repacks the footer on the next polish pass.
            verify(waitForPolish(app.Window.window));
            const button = control(name);
            verify(button.visible && button.enabled, "Unavailable " + name);
            mouseClick(button);
        }
        function open() {
            app.overlay = "Import";
            tryCompare(loader, "status", Loader.Ready);
            verify(waitForPolish(app.Window.window));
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
            verify(!control("importStage").enabled);
            verify(control("importSource-widget").missing);
            verify(!control("importSource-desktop").missing);
            clickControl("import-sports-widget");
            compare(migration.request, ["preview", "widget", "desktop", ""]);
            migration.finish({});
            clickControl("import-radio-current");
            compare(migration.request, ["preview", "widget", "current", ""]);
            migration.finish({});
            clickControl("importStage");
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
            clickControl("importActivate");
            compare(app.switched, []);
            app.dvr.working = true;
            verify(!control("importConfirm").enabled);
            app.dvr.working = false;
            clickControl("importConfirm");
            compare(app.switched, ["activate", "copy"]);
        }
        function test_allConflictsAvailable() {
            migration.finish({conflicts: Array.from({length: 120}, (_, i) => "Difference " + (i + 1)), warnings: []});
            const details = control("importDetails");
            tryCompare(details, "count", 120);
            const originalHeight = details.height;
            tryVerify(() => control("importExpand").visible);
            clickControl("importExpand");
            tryVerify(() => details.height > originalHeight);
            details.positionViewAtEnd();
            tryVerify(() => details.itemAtIndex(119) !== null);
            compare(details.itemAtIndex(119).modelData, "Difference 120");
        }
        function test_rollback() {
            migration.finish({canRollback: true, ready: false});
            clickControl("importRollback");
            clickControl("importCancel");
            compare(app.switched, []);
            clickControl("importRollback");
            migration.finish({canRollback: true, token: "changed"});
            verify(!control("importConfirm").enabled);
            clickControl("importCancel");
            clickControl("importRollback");
            clickControl("importConfirm");
            compare(app.switched, ["rollback", "changed"]);
        }
    }
}
